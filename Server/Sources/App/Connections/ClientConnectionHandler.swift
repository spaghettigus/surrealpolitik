import Foundation
import GameCore
import GameWire
import Logging

/// Runs one authenticated connection from attach to disconnect.
///
/// It sees only a text stream and an `OutboundChannel`, so tests drive it without a socket.
public struct ClientConnectionHandler<C: Clock>: Sendable where C.Duration == Duration {
  private let user: AuthenticatedUser
  /// Whoever closes this connection must do it here, not on the transport, so that messages already
  /// read from the socket are dropped too.
  let channel: SequencedChannel
  private let heartbeat: Heartbeat
  private let store: any MatchStore
  private let matchmaker: MatchmakerActor<C>
  private let registry: RoomRegistry<C>
  private let rematchCoordinator: RematchCoordinatorActor<C>?
  private let clock: C
  private let config: ConnectionConfig
  private let logger: Logger

  public init(
    user: AuthenticatedUser, transport: any OutboundChannel, heartbeat: Heartbeat,
    store: any MatchStore, matchmaker: MatchmakerActor<C>, registry: RoomRegistry<C>, clock: C,
    config: ConnectionConfig, logger: Logger,
    rematchCoordinator: RematchCoordinatorActor<C>? = nil
  ) {
    self.user = user
    channel = SequencedChannel(transport: transport)
    self.heartbeat = heartbeat
    self.store = store
    self.matchmaker = matchmaker
    self.registry = registry
    self.rematchCoordinator = rematchCoordinator
    self.clock = clock
    self.config = config
    self.logger = logger
  }

  /// Returns once the connection has closed and left the queue and its room.
  public func run(incoming: AsyncStream<String>) async {
    let pings = Task {
      let isSilent = await heartbeat.runUntilSilent(
        every: config.pingInterval, maxMissed: config.maxMissedPongs, clock: clock)
      // If the client is in fact alive, reconnecting straight away is what it should do.
      if isSilent { await channel.close(code: .roomMoved) }
    }
    let lifetime = Task {
      do { try await clock.sleep(for: config.maxSocketLifetime) } catch { return }
      await channel.close(code: .roomMoved)
    }

    if await attach() {
      var limiter = RateLimiter(
        limit: config.rateLimit, window: config.rateLimitWindow, startingAt: clock.now)
      for await text in incoming {
        // Frames that were already buffered when the server closed the connection.
        guard await !channel.isClosed else { break }
        guard limiter.allow(at: clock.now) else {
          await channel.close(code: .protocolError)
          break
        }
        await receive(text)
      }
    }

    pings.cancel()
    lifetime.cancel()
    await pings.value
    await lifetime.value
    await rematchCoordinator?.handleDisconnect(userId: user.userId, connectionId: channel.id)
    await matchmaker.disconnect(userId: user.userId, connectionId: channel.id)
    await registry.detach(userId: user.userId, connectionId: channel.id)
  }

  /// Greets the client and puts it straight back into a running match.
  private func attach() async -> Bool {
    if let tokenHash = user.sessionTokenHash {
      let isActive: Bool
      do {
        isActive = try await store.isSessionActive(tokenHash: tokenHash)
      } catch {
        logger.error("Could not verify session activity: \(String(reflecting: error))")
        await reply(.serverBusy, to: nil)
        await channel.close(code: .serverDraining)
        return false
      }
      guard isActive else {
        await channel.close(code: .unauthorized)
        return false
      }
    }
    let matchId: UUID?
    do {
      matchId = try await store.findActiveMatch(for: user.userId)
    } catch {
      logger.error("Could not look up the active match: \(String(reflecting: error))")
      await reply(.serverBusy, to: nil)
      await channel.close(code: .serverDraining)
      return false
    }
    await channel.send(
      .hello(
        Hello(
          supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: matchId != nil)))
    if let matchId {
      await registry.reattach(userId: user.userId, to: matchId, channel: channel, clientSeq: nil)
    }
    return true
  }

  /// The envelope fields that stay readable when the message itself is not.
  private struct Header: Decodable {
    let protocolVersion: Int
    let seq: Int?
  }

  private func receive(_ text: String) async {
    let data = Data(text.utf8)
    let decoder = JSONDecoder()
    let header: Header
    do {
      header = try decoder.decode(Header.self, from: data)
    } catch {
      return await reply(.invalidPayload, to: nil)
    }
    guard header.protocolVersion == GameWire.protocolVersion else {
      await reply(.unsupportedProtocol, to: header.seq)
      return await channel.close(code: .protocolError)
    }
    let envelope: WireEnvelope<ClientMessage>
    do {
      envelope = try decoder.decode(WireEnvelope<ClientMessage>.self, from: data)
    } catch {
      return await reply(.invalidPayload, to: header.seq)
    }
    await dispatch(envelope)
  }

  private func dispatch(_ envelope: WireEnvelope<ClientMessage>) async {
    let seq = envelope.seq
    switch envelope.message {
    case .joinQueue(let join):
      await rematchCoordinator?.handleJoinQueue(userId: user.userId, connectionId: channel.id)
      await matchmaker.joinQueue(
        userId: user.userId, channel: channel, join: join, clientSeq: seq)
    case .leaveQueue:
      await matchmaker.leaveQueue(userId: user.userId, connectionId: channel.id)
    case .submitMove(let move):
      await inMatch(envelope) { room, seat in
        await room.submitMove(
          seat: seat, turnIndex: move.turnIndex, ideology: move.ideology, clientSeq: seq)
      }
    case .quitMatch:
      await inMatch(envelope) { room, seat in await room.quitMatch(seat: seat) }
    case .requestSnapshot:
      await inMatch(envelope) { room, seat in await room.requestSnapshot(seat: seat) }
    case .acceptComputerMatch(let payload):
      await matchmaker.acceptComputerMatch(
        userId: user.userId, connectionId: channel.id, difficulty: payload.difficulty,
        clientSeq: seq)
    case .offerRematch:
      if let rematchCoordinator {
        await rematchCoordinator.offerRematch(
          userId: user.userId, connectionId: channel.id, channel: channel)
      } else {
        await reply(.rematchUnavailable, to: seq)
      }
    case .acceptRematch:
      if let rematchCoordinator {
        await rematchCoordinator.acceptRematch(
          userId: user.userId, connectionId: channel.id, channel: channel)
      } else {
        await reply(.rematchUnavailable, to: seq)
      }
    case .declineRematch:
      await rematchCoordinator?.declineRematch(userId: user.userId, connectionId: channel.id)
    case .unknown:
      await reply(.unknownMessageType, to: seq)
    }
  }

  /// Only the connection holding the seat may act in it, and only on the match it names: turn
  /// indices restart at 0, so a pick re-sent after a reconnect could otherwise land in a later match.
  private func inMatch(
    _ envelope: WireEnvelope<ClientMessage>,
    _ body: (MatchRoomActor<C>, PlayerSeat) async -> Void
  ) async {
    guard let (room, seat) = await registry.seat(of: user.userId),
      envelope.matchId == room.matchId,
      await room.isAttached(seat: seat, connectionId: channel.id)
    else { return await reply(.notInMatch, to: envelope.seq) }
    await body(room, seat)
  }

  private func reply(_ code: WireErrorCode, to seq: Int?) async {
    await channel.send(.error(WireError(code: code, clientSeq: seq)))
  }
}
