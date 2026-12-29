import Foundation
import GameCore
import GameWire
import Logging

/// Pairs waiting players by rating.
///
/// A ticket freezes the bases and look sent with `joinQueue`, and a user has at most one. Paired
/// tickets leave the queue before their match is written, so nobody is paired twice; if the write
/// fails they come back with the wait they had already served.
public actor MatchmakerActor<C: Clock> where C.Duration == Duration {
  private struct Ticket: Sendable {
    let userId: UUID
    let username: String?
    let channel: any OutboundChannel
    let bases: CategoryBaseProfile
    let look: CandidateLook
    let rating: Int
    let joinedAt: C.Instant
    /// Orders tickets that joined at the same instant.
    let order: Int
    let clientSeq: Int

    var player: NewMatchPlayer {
      NewMatchPlayer(
        userId: userId, bases: bases, look: look, eloBefore: rating, username: username)
    }
  }

  /// What a player did while their match was being written.
  private enum Departure {
    case none
    case left
    case disconnected
  }

  private let store: any MatchStore
  private let registry: RoomRegistry<C>
  private let clock: C
  private let drawSchedule: @Sendable () -> TopicSchedule
  private let logger: Logger
  private var tickets: [UUID: Ticket] = [:]
  private var ticketsIssued = 0
  /// Keyed by user. While a pairing is in flight that user's newer ticket is not paired.
  private var pairing: [UUID: (connectionId: UUID, departure: Departure)] = [:]
  private var pairingTasks: [UUID: (users: (UUID, UUID), task: Task<Void, Never>)] = [:]
  private var sweepLoop: Task<Void, Never>?
  private var isDraining = false

  public init(
    store: any MatchStore, registry: RoomRegistry<C>, clock: C, logger: Logger,
    drawSchedule: @escaping @Sendable () -> TopicSchedule = MatchmakerSchedule.random
  ) {
    self.store = store
    self.registry = registry
    self.clock = clock
    self.logger = logger
    self.drawSchedule = drawSchedule
  }

  public func start() {
    guard sweepLoop == nil, !isDraining else { return }
    sweepLoop = Task {
      while !Task.isCancelled {
        do { try await clock.sleep(for: .seconds(1)) } catch { return }
        pairWaiting()
        await reportWaits()
      }
    }
  }

  // MARK: - Queue

  public func joinQueue(
    userId: UUID, channel: any OutboundChannel, join: JoinQueue, clientSeq: Int
  ) async {
    let bases: CategoryBaseProfile
    let look: CandidateLook
    switch JoinQueueValidator.validate(join) {
    case .valid(let validBases, let validLook):
      (bases, look) = (validBases, validLook)
    case .incompleteBases:
      return await fail(channel, .incompleteBases, clientSeq)
    case .invalidLook(let unknownParts):
      return await channel.send(
        .error(WireError(code: .invalidLook, clientSeq: clientSeq, unknownParts: unknownParts)))
    }

    let queueInfo: UserQueueInfo?
    do {
      if let matchId = try await store.findActiveMatch(for: userId) {
        await fail(channel, .alreadyInMatch, clientSeq)
        return await registry.reattach(
          userId: userId, to: matchId, channel: channel, clientSeq: clientSeq)
      }
      queueInfo = try await store.loadUserQueueInfo(userId: userId)
    } catch {
      logger.error("Could not queue \(userId): \(String(reflecting: error))")
      return await fail(channel, .serverBusy, clientSeq)
    }
    guard let username = queueInfo?.username, !username.isEmpty else {
      return await fail(channel, .usernameRequired, clientSeq)
    }
    guard queueInfo?.consentVersion == GameWire.currentConsentVersion else {
      return await fail(channel, .consentRequired, clientSeq)
    }
    let rating = queueInfo?.rating ?? 1_200
    guard !isDraining else { return await turnAway(channel) }

    ticketsIssued += 1
    let ticket = Ticket(
      userId: userId, username: username, channel: channel, bases: bases, look: look,
      rating: rating, joinedAt: clock.now, order: ticketsIssued, clientSeq: clientSeq)
    let replaced = tickets.updateValue(ticket, forKey: userId)
    if let replaced, replaced.channel.id != channel.id {
      await replaced.channel.send(.queueLeft(QueueLeft(reason: .replaced)))
      // Paired, replaced or removed during that send: there is no queued status left to report.
      guard tickets[userId]?.order == ticket.order else { return }
    }
    await channel.send(.queueStatus(QueueStatus(waitedMs: 0, ratingBracket: Self.bracket(.zero))))
    pairWaiting()
  }

  public func leaveQueue(userId: UUID, connectionId: UUID) async {
    if let ticket = tickets[userId], ticket.channel.id == connectionId {
      tickets[userId] = nil
      await ticket.channel.send(.queueLeft(QueueLeft(reason: .requested)))
    } else if pairing[userId]?.connectionId == connectionId {
      // Too late to refuse a match being written; it decides what the player hears.
      pairing[userId]?.departure = .left
    }
  }

  /// Removes any queued ticket for `userId`. When `waitForInFlightPairing` is true (used by
  /// account deletion), also waits for any in-flight pairing task involving `userId` to settle.
  public func evictUser(_ userId: UUID, waitForInFlightPairing: Bool = false) async {
    if let ticket = tickets.removeValue(forKey: userId) {
      await ticket.channel.send(.queueLeft(QueueLeft(reason: .requested)))
    }
    if let current = pairing[userId], current.departure == .none {
      pairing[userId]?.departure = .left
    }
    guard waitForInFlightPairing else { return }
    let matchingTasks = pairingTasks.values.compactMap { entry -> Task<Void, Never>? in
      (entry.users.0 == userId || entry.users.1 == userId) ? entry.task : nil
    }
    for task in matchingTasks {
      await task.value
    }
  }

  /// Ignored when a newer connection has replaced this one's ticket.
  public func disconnect(userId: UUID, connectionId: UUID) {
    if tickets[userId]?.channel.id == connectionId { tickets[userId] = nil }
    if pairing[userId]?.connectionId == connectionId {
      pairing[userId]?.departure = .disconnected
    }
  }

  // MARK: - Pairing

  /// The rating gap a player accepts after waiting; it widens by 50 every 10 seconds, uncapped.
  static func bracket(_ waited: Duration) -> Int {
    100 + 50 * Int(max(0, waited.components.seconds) / 10)
  }

  private func bracket(_ ticket: Ticket, at now: C.Instant) -> Int {
    Self.bracket(ticket.joinedAt.duration(to: now))
  }

  /// Oldest ticket first; each takes the closest rating, then the longer wait.
  private func pairWaiting() {
    let now = clock.now
    var waiting = tickets.values.filter { pairing[$0.userId] == nil }.sorted {
      ($0.joinedAt, $0.order) < ($1.joinedAt, $1.order)
    }
    while !waiting.isEmpty {
      let ticket = waiting.removeFirst()
      let match = waiting.indices
        .map { index in (index: index, gap: abs(ticket.rating - waiting[index].rating)) }
        .filter { $0.gap <= min(bracket(ticket, at: now), bracket(waiting[$0.index], at: now)) }
        .min { ($0.gap, $0.index) < ($1.gap, $1.index) }
      if let match { startMatch(ticket, waiting.remove(at: match.index)) }
    }
  }

  private func startMatch(_ first: Ticket, _ second: Ticket) {
    for ticket in [first, second] {
      tickets[ticket.userId] = nil
      pairing[ticket.userId] = (ticket.channel.id, .none)
    }
    // Not awaited by the caller: a player's connection may end while the match is being written.
    let id = UUID()
    let task = Task {
      await createMatch(first, second)
      pairingTasks[id] = nil
    }
    pairingTasks[id] = (users: (first.userId, second.userId), task: task)
  }

  private func createMatch(_ first: Ticket, _ second: Ticket) async {
    do {
      _ = try await registry.createRoom(
        schedule: drawSchedule(), playerOne: first.player, playerTwo: second.player,
        looks: (first.look, second.look), channels: (first.channel, second.channel))
      for ticket in [first, second] { await settleIntoMatch(ticket) }
    } catch MatchStoreError.userAlreadyInActiveMatch(let offender) {
      for ticket in [first, second] {
        if ticket.userId == offender {
          await sendToActiveMatch(ticket)
        } else {
          await restore(ticket, telling: nil)
        }
      }
    } catch MatchStoreError.consentRequired(let offender) {
      for ticket in [first, second] {
        if ticket.userId == offender {
          let departure = pairing.removeValue(forKey: ticket.userId)?.departure
          if departure != .disconnected {
            await fail(ticket.channel, .consentRequired, ticket.clientSeq)
          }
        } else {
          await restore(ticket, telling: nil)
        }
      }
    } catch MatchStoreError.usernameRequired(let offender) {
      for ticket in [first, second] {
        if ticket.userId == offender {
          let departure = pairing.removeValue(forKey: ticket.userId)?.departure
          if departure != .disconnected {
            await fail(ticket.channel, .usernameRequired, ticket.clientSeq)
          }
        } else {
          await restore(ticket, telling: nil)
        }
      }
    } catch MatchStoreError.accountNotFound {
      // One of the paired accounts was deleted while the match was being written.
      // Silently restore whichever player is still active; the deleted user's departure is handled.
      for ticket in [first, second] {
        do {
          if try await store.loadUserQueueInfo(userId: ticket.userId) != nil {
            await restore(ticket, telling: nil)
          } else {
            pairing.removeValue(forKey: ticket.userId)
          }
        } catch {
          logger.error(
            "Could not verify remaining player \(ticket.userId) after accountNotFound: \(String(reflecting: error))"
          )
          await restore(ticket, telling: .serverBusy)
        }
      }
    } catch {
      logger.error("Could not create a match: \(String(reflecting: error))")
      for ticket in [first, second] { await restore(ticket, telling: .serverBusy) }
    }
  }

  private func settleIntoMatch(_ ticket: Ticket) async {
    let departure = pairing.removeValue(forKey: ticket.userId)?.departure
    let newer = tickets.removeValue(forKey: ticket.userId)
    if let newer, newer.channel.id != ticket.channel.id {
      // The player queued again from another connection meanwhile; the match follows them there.
      await reattach(newer)
    } else if departure == .disconnected {
      await registry.detach(userId: ticket.userId, connectionId: ticket.channel.id)
    }
  }

  private func sendToActiveMatch(_ ticket: Ticket) async {
    let departure = pairing.removeValue(forKey: ticket.userId)?.departure
    guard departure != .disconnected else { return }
    await fail(ticket.channel, .alreadyInMatch, ticket.clientSeq)
    await reattach(ticket)
  }

  private func reattach(_ ticket: Ticket) async {
    do {
      guard let matchId = try await store.findActiveMatch(for: ticket.userId) else { return }
      await registry.reattach(
        userId: ticket.userId, to: matchId, channel: ticket.channel, clientSeq: ticket.clientSeq)
    } catch {
      logger.error("Could not find a match for \(ticket.userId): \(String(reflecting: error))")
      await fail(ticket.channel, .serverBusy, ticket.clientSeq)
    }
  }

  /// Puts a ticket back with its original wait, unless its player has moved on.
  private func restore(_ ticket: Ticket, telling code: WireErrorCode?) async {
    switch pairing.removeValue(forKey: ticket.userId)?.departure ?? .none {
    case .disconnected:
      return
    case .left:
      return await ticket.channel.send(.queueLeft(QueueLeft(reason: .requested)))
    case .none:
      guard tickets[ticket.userId] == nil else { return }
      guard !isDraining else { return await turnAway(ticket.channel) }
      tickets[ticket.userId] = ticket
      if let code { await fail(ticket.channel, code, ticket.clientSeq) }
    }
  }

  // MARK: - Messages

  private func reportWaits() async {
    let now = clock.now
    for ticket in tickets.values.sorted(by: { $0.order < $1.order }) {
      // Skip tickets that were paired or replaced while the last status was being sent.
      guard tickets[ticket.userId]?.order == ticket.order else { continue }
      let waited = ticket.joinedAt.duration(to: now)
      await ticket.channel.send(
        .queueStatus(
          QueueStatus(waitedMs: waited.wholeMilliseconds, ratingBracket: Self.bracket(waited))))
    }
  }

  private func fail(
    _ channel: any OutboundChannel, _ code: WireErrorCode, _ clientSeq: Int
  ) async {
    await channel.send(.error(WireError(code: code, clientSeq: clientSeq)))
  }

  private func turnAway(_ channel: any OutboundChannel) async {
    await channel.send(.queueLeft(QueueLeft(reason: .serverDraining)))
    await channel.close(code: .serverDraining)
  }

  // MARK: - Shutdown

  /// Everyone queued, or being written into a match.
  var waitingUsers: Set<UUID> { Set(tickets.keys).union(pairing.keys) }

  /// Empties the queue and waits for matches already being written.
  public func drain() async {
    isDraining = true
    sweepLoop?.cancel()
    await sweepLoop?.value
    sweepLoop = nil
    let waiting = tickets.values.sorted { $0.order < $1.order }
    tickets = [:]
    for ticket in waiting { await turnAway(ticket.channel) }
    for entry in Array(pairingTasks.values) { await entry.task.value }
  }
}

public enum MatchmakerSchedule {
  /// Draws topics for one match with system randomness.
  public static let random: @Sendable () -> TopicSchedule = {
    var generator = SystemRandomNumberGenerator()
    let rules = RuleSet.standardOnline
    return DebatePrompts.drawSchedule(
      categoriesCount: rules.categoriesPerMatch, questionsPerCategory: rules.questionsPerCategory,
      totalStandardTurns: rules.standardTurns, suddenDeathTurns: rules.maxSuddenDeathTurns,
      using: &generator)
  }
}
