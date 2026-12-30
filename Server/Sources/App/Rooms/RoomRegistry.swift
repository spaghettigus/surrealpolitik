import Foundation
import GameCore
import GameWire
import Logging

public enum RoomRegistryError: Error, Equatable, Sendable {
  case draining
  case notAPlayer
}

/// The live rooms on this server.
///
/// Creating a match and taking one over both run as one in-flight task per match, so callers that
/// ask for the same match meanwhile wait for that task instead of bumping the epoch again.
public actor RoomRegistry<C: Clock> where C.Duration == Duration {
  public typealias Room = MatchRoomActor<C>

  private let store: any MatchStore
  private let clock: C
  private let config: ConnectionConfig
  private let instanceId: UUID
  private let logger: Logger
  private var rooms: [UUID: Room] = [:]
  private var matchIdByUser: [UUID: UUID] = [:]
  private var inFlight: [UUID: Task<Room, any Error>] = [:]
  private var isDraining = false

  public init(
    store: any MatchStore, clock: C, config: ConnectionConfig, instanceId: UUID, logger: Logger
  ) {
    self.store = store
    self.clock = clock
    self.config = config
    self.instanceId = instanceId
    self.logger = logger
  }

  // MARK: - Rooms

  /// Commits a new match (W0), then opens its room and sends `matchFound` to both players.
  public func createRoom(
    schedule: TopicSchedule, playerOne: NewMatchPlayer, playerTwo: NewMatchPlayer,
    looks: (CandidateLook, CandidateLook),
    channels: (any OutboundChannel, any OutboundChannel),
    stageHostSeat: PlayerSeat? = nil,
    stageLooks: (StageLook, StageLook) = (.standardBroadsheet, .standardBroadsheet)
  ) async throws -> Room {
    let input = NewMatchInput(
      matchId: UUID(), ownerInstance: instanceId, rules: .standardOnline, schedule: schedule,
      playerOne: playerOne, playerTwo: playerTwo, stageHostSeat: stageHostSeat,
      introMs: config.introMs, revealMs: config.revealMs, graceMs: config.graceMs)
    let seats = RoomSeats(
      p1UserId: playerOne.userId, p2UserId: playerTwo.userId, p1Look: looks.0, p2Look: looks.1,
      p1Username: playerOne.username, p2Username: playerTwo.username,
      stageHostSeat: stageHostSeat, p1StageLook: stageLooks.0, p2StageLook: stageLooks.1)
    return try await run(input.matchId) { [self] in
      let created = try await store.createMatch(input)
      let room = try makeRoom(
        matchId: created.matchId, epoch: created.roomEpoch,
        state: MatchState(
          p1Bases: created.p1Bases, p2Bases: created.p2Bases, rules: input.rules,
          schedule: input.schedule),
        seats: seats, revealMs: input.revealMs, graceMs: input.graceMs,
        window: StoredTurnWindow(
          txnNow: created.txnNow, openedAt: created.openedAt, deadlineAt: created.deadlineAt),
        seatChannels: [.playerOne: channels.0, .playerTwo: channels.1])
      // Before `matchFound` goes out: the client may act on it at once.
      await publish(room)
      await room.open()
      return room
    }
  }

  /// The local room, or one rebuilt from Postgres by taking the match over.
  public func roomForReconnect(matchId: UUID) async throws -> Room {
    if let room = rooms[matchId] { return room }
    if let task = inFlight[matchId] { return try await task.value }
    return try await run(matchId) { [self] in
      let taken = try await store.takeoverMatch(
        matchId: matchId, newOwnerInstance: instanceId, resumeWindowMs: config.resumeWindowMs)
      let room = try makeRoom(
        matchId: matchId, epoch: taken.newEpoch, state: taken.rebuiltState,
        seats: Self.seats(in: taken.bundle), revealMs: taken.bundle.revealMs,
        graceMs: taken.bundle.graceMs,
        window: StoredTurnWindow(
          txnNow: taken.txnNow, openedAt: taken.openTurnOpenedAt,
          deadlineAt: taken.openTurnDeadlineAt))
      await publish(room)
      await room.resume()
      return room
    }
  }

  private func run(
    _ matchId: UUID, _ build: @escaping @Sendable () async throws -> Room
  ) async throws -> Room {
    guard !isDraining else { throw RoomRegistryError.draining }
    let task = Task { [self] in
      // `build` publishes the room itself. Publishing again here could bring back one that has
      // already finished.
      defer { inFlight[matchId] = nil }
      return try await build()
    }
    inFlight[matchId] = task
    return try await task.value
  }

  private func publish(_ room: Room) {
    rooms[room.matchId] = room
    for userId in [room.seats.p1UserId, room.seats.p2UserId].compactMap(\.self) {
      matchIdByUser[userId] = room.matchId
    }
  }

  private nonisolated func makeRoom(
    matchId: UUID, epoch: Int, state: MatchState, seats: RoomSeats, revealMs: Int, graceMs: Int,
    window: StoredTurnWindow, seatChannels: [PlayerSeat: any OutboundChannel] = [:]
  ) throws -> Room {
    // Both stores refuse such a match before it gets this far.
    guard let limitMs = state.rules.turnTimeLimitMilliseconds else {
      throw MatchStoreError.invalidRules("an online match needs a positive turn time limit")
    }
    return Room(
      matchId: matchId, roomEpoch: epoch, state: state, seats: seats, revealMs: revealMs,
      graceMs: graceMs, turnTimeLimitMs: limitMs, window: window, store: store, clock: clock,
      lifecycle: RoomLifecycle(
        finished: { [weak self] in await self?.roomFinished($0) },
        evicted: { [weak self] in await self?.evict(matchId: $0, epoch: $1) }),
      logger: logger, seatChannels: seatChannels)
  }

  private static func seats(in bundle: PersistedMatchBundle) -> RoomSeats {
    let first = bundle.players.first { $0.seat == .playerOne }
    let second = bundle.players.first { $0.seat == .playerTwo }
    // A look is only drawn, so a missing one gets a stand-in instead of blocking the match.
    return RoomSeats(
      p1UserId: first?.userId, p2UserId: second?.userId,
      p1Look: first?.look ?? .boarMagnate, p2Look: second?.look ?? .vultureSenator,
      p1Username: first?.username, p2Username: second?.username,
      stageHostSeat: bundle.stageHostSeat,
      p1StageLook: first?.stageLook ?? .standardBroadsheet,
      p2StageLook: second?.stageLook ?? .standardBroadsheet)
  }

  public func roomFinished(_ matchId: UUID) {
    remove(matchId)
  }

  /// Leaves a newer room for the same match in place.
  public func evict(matchId: UUID, epoch: Int) {
    guard rooms[matchId]?.roomEpoch == epoch else { return }
    remove(matchId)
  }

  private func remove(_ matchId: UUID) {
    rooms[matchId] = nil
    matchIdByUser = matchIdByUser.filter { $0.value != matchId }
  }

  /// A takeover announced on the Postgres channel, by this server or another.
  public func handleRoomNotification(matchId: UUID, epoch: Int, ownerInstance: UUID) async {
    guard let room = rooms[matchId], room.roomEpoch < epoch else { return }
    logger.notice("Match \(matchId) moved to \(ownerInstance) at epoch \(epoch)")
    await room.handleExternalEpochNotice(epoch: epoch)
  }

  /// Catches up on takeovers announced while nobody was listening.
  func reconcile() async {
    for room in Array(rooms.values) {
      do {
        let match = try await store.loadMatch(matchId: room.matchId)
        await handleRoomNotification(
          matchId: match.matchId, epoch: match.roomEpoch, ownerInstance: match.ownerInstance)
      } catch {
        logger.error("Could not check \(room.matchId): \(String(reflecting: error))")
      }
    }
  }

  // MARK: - Players

  public func seat(of userId: UUID) -> (Room, PlayerSeat)? {
    guard let matchId = matchIdByUser[userId], let room = rooms[matchId],
      let seat = room.seats.seat(of: userId)
    else { return nil }
    return (room, seat)
  }

  public func detach(userId: UUID, connectionId: UUID) async {
    guard let (room, seat) = seat(of: userId) else { return }
    await room.detach(seat: seat, connectionId: connectionId)
  }

  /// Seats a connection in the player's running match, or tells it why that failed.
  func reattach(
    userId: UUID, to matchId: UUID, channel: any OutboundChannel, clientSeq: Int?
  ) async {
    do {
      let room = try await roomForReconnect(matchId: matchId)
      guard let seat = room.seats.seat(of: userId) else { throw RoomRegistryError.notAPlayer }
      await room.attach(seat: seat, channel: channel)
    } catch MatchStoreError.matchNotInProgress, MatchStoreError.matchVoided {
      // It ended between the lookup and the takeover, or because of it.
      await channel.send(.error(WireError(code: .notInMatch, clientSeq: clientSeq)))
    } catch {
      if error as? RoomRegistryError != .draining {
        logger.error("Could not reattach to \(matchId): \(String(reflecting: error))")
      }
      await channel.send(.error(WireError(code: .serverBusy, clientSeq: clientSeq)))
      await channel.close(code: .serverDraining)
    }
  }

  // MARK: - Shutdown

  /// Everyone seated in a room here.
  var seatedUsers: Set<UUID> { Set(matchIdByUser.keys) }

  /// Refuses new rooms, then commits and closes every room, including those still being built.
  /// Each room drains on its own, so one slow write does not hold up the others.
  public func drain() async {
    isDraining = true
    await withTaskGroup { group in
      for room in rooms.values { group.addTask { await room.drainForShutdown() } }
      for task in inFlight.values {
        group.addTask {
          if case .success(let room) = await task.result { await room.drainForShutdown() }
        }
      }
    }
  }

  /// Closes every room without waiting for its writes.
  func stopAll() async {
    isDraining = true
    for room in Array(rooms.values) { await room.stop() }
  }
}
