import Foundation
import GameCore
import GameWire
import Logging

/// Pairs waiting players by rating.
///
/// A ticket freezes the bases and look sent with `joinQueue`, and a user has at most one. Paired
/// tickets leave the queue before their match is written, so nobody is paired twice; if the write
/// fails they come back with the wait they had already served. While a season is rolling over the
/// store refuses new matches, so pairing pauses and the queue says why.
public actor MatchmakerActor<C: Clock> where C.Duration == Duration {
  private struct Ticket: Sendable {
    let userId: UUID
    let username: String?
    let channel: any OutboundChannel
    let bases: CategoryBaseProfile
    let partyId: String
    let partyBases: CategoryBaseProfile
    let look: CandidateLook
    let stageLook: StageLook
    var rating: Int
    var seasonComputerNetGain: Int
    var blockedUserIds: Set<UUID>
    let joinedAt: C.Instant
    /// Orders tickets that joined at the same instant.
    let order: Int
    let clientSeq: Int

    var player: NewMatchPlayer {
      NewMatchPlayer(
        userId: userId, bases: bases, look: look, eloBefore: rating, username: username,
        stageLook: stageLook, partyId: partyId, partyBases: partyBases)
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
  private let matchRules: RuleSet
  private let computerOfferDelay: Duration
  private let wallNow: @Sendable () -> Date
  private let drawSchedule: @Sendable () -> TopicSchedule
  private let pickStageHost: @Sendable () -> PlayerSeat
  private let logger: Logger
  private var tickets: [UUID: Ticket] = [:]
  private var ticketsIssued = 0
  /// Keyed by user. While a pairing is in flight that user's newer ticket is not paired.
  private var pairing: [UUID: (connectionId: UUID, departure: Departure)] = [:]
  private var pairingTasks: [UUID: (users: (UUID, UUID?), task: Task<Void, Never>)] = [:]
  private var recentOpponents: [UUID: [UUID: C.Instant]] = [:]
  private var lastRecentPrunedAt: C.Instant?
  /// In-memory background-refreshed cache of party multiplier ranks so pairing never blocks on
  /// the 1-connection `.reports` analytics pool.
  private var cachedPartyRanks: (snapshotId: Int64?, ranks: [String: Int], refreshedAt: C.Instant)?
  private var partyRankRefreshTask: Task<Void, Never>?
  private var sweepLoop: Task<Void, Never>?
  private var isDraining = false
  private var onSeasonRollingOver: (@Sendable () async -> Void)?
  private var seasonHookTask: Task<Void, Never>?
  private var seasonHoldUntil: C.Instant?
  /// Counts finished rollovers, so ratings read before one are read again.
  private var ratingsGeneration = 0

  public init(
    store: any MatchStore, registry: RoomRegistry<C>, clock: C, logger: Logger,
    matchRules: RuleSet = .v6Online,
    computerOfferDelay: Duration = .seconds(30),
    wallNow: @escaping @Sendable () -> Date = { Date() },
    drawSchedule: (@Sendable () -> TopicSchedule)? = nil,
    pickStageHost: @escaping @Sendable () -> PlayerSeat = MatchmakerStageHost.random,
    onSeasonRollingOver: (@Sendable () async -> Void)? = nil
  ) {
    self.store = store
    self.registry = registry
    self.clock = clock
    self.matchRules = matchRules
    self.computerOfferDelay = computerOfferDelay
    self.wallNow = wallNow
    self.logger = logger
    self.drawSchedule =
      drawSchedule ?? { MatchmakerSchedule.random(rules: matchRules, excludedPromptIds: []) }
    self.pickStageHost = pickStageHost
    self.onSeasonRollingOver = onSeasonRollingOver
  }

  /// For an owner whose hook needs the matchmaker it belongs to.
  public func setOnSeasonRollingOver(_ hook: @escaping @Sendable () async -> Void) {
    onSeasonRollingOver = hook
  }

  public func start() {
    guard sweepLoop == nil, !isDraining else { return }
    triggerPartyRankRefreshIfNeeded()
    sweepLoop = Task {
      while !Task.isCancelled {
        do { try await clock.sleep(for: .seconds(1)) } catch { return }
        pairWaiting()
        await reportWaits()
        pruneExpiredRecentOpponentsIfNeeded()
        triggerPartyRankRefreshIfNeeded()
      }
    }
  }

  // MARK: - Queue

  public func joinQueue(
    userId: UUID, channel: any OutboundChannel, join: JoinQueue, clientSeq: Int
  ) async {
    let bases: CategoryBaseProfile
    let look: CandidateLook
    let stageLook: StageLook
    let party: PoliticalParty
    switch JoinQueueValidator.validate(join) {
    case .valid(let validBases, let validLook, let validStageLook, let validParty):
      (bases, look, stageLook, party) = (
        validBases, validLook.sanitizedToKnownSlots(), validStageLook, validParty
      )
    case .incompleteBases:
      return await fail(channel, .incompleteBases, clientSeq)
    case .invalidLook(let unknownParts):
      return await channel.send(
        .error(WireError(code: .invalidLook, clientSeq: clientSeq, unknownParts: unknownParts)))
    case .invalidParty:
      return await fail(channel, .invalidParty, clientSeq)
    }

    let queueInfo: UserQueueInfo?
    let passLibrary: UserPassLibrary
    let suspended: Bool
    do {
      suspended = try await store.isUserSuspended(userId: userId)
      if suspended {
        await channel.close(code: .unauthorized)
        return
      }
      if let matchId = try await store.findActiveMatch(for: userId) {
        await fail(channel, .alreadyInMatch, clientSeq)
        return await registry.reattach(
          userId: userId, to: matchId, channel: channel, clientSeq: clientSeq)
      }
      queueInfo = try await store.loadUserQueueInfo(userId: userId)
      if queueInfo != nil {
        passLibrary = try await store.loadUserPassLibrary(userId: userId)
      } else {
        passLibrary = UserPassLibrary()
      }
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
    if let remainingSeconds = queueInfo?.cooldownRemainingSeconds, remainingSeconds > 0 {
      return await channel.send(
        .error(
          WireError(
            code: .queueCooldown, clientSeq: clientSeq,
            retryAfterSeconds: remainingSeconds)))
    }
    if queueInfo?.requiresExplicitPartySelection == true {
      return await fail(channel, .invalidParty, clientSeq)
    }
    if let activeParty = queueInfo?.activeSeasonPartyId, activeParty != party.id {
      return await fail(channel, .invalidParty, clientSeq)
    }
    let entitlements = passLibrary.entitlementsBySeason
    var unowned = look.unownedPartReasons(entitlements: entitlements)
    for (slot, itemId) in stageLook.unownedStageReasons(entitlements: entitlements) {
      unowned[slot] = itemId
    }
    for (slot, itemId) in ObjectMasteryEngine.unmasteredInkReasons(
      look: look, stageLook: stageLook, mastery: passLibrary.itemMastery)
    {
      unowned[slot] = itemId
    }
    if !unowned.isEmpty {
      return await channel.send(
        .error(WireError(code: .unownedItem, clientSeq: clientSeq, unknownParts: unowned)))
    }
    let rating = queueInfo?.rating ?? 1_200
    let seasonComputerNetGain = queueInfo?.seasonComputerNetGain ?? 0
    let blockedUserIds = queueInfo?.blockedUserIds ?? []
    guard !isDraining else { return await turnAway(channel) }

    let authoritativeBases: CategoryBaseProfile
    do {
      authoritativeBases = try await store.loadOrBindUserBases(
        userId: userId, candidateBases: bases)
    } catch MatchStoreError.consentRequired {
      return await fail(channel, .consentRequired, clientSeq)
    } catch MatchStoreError.basesCooldown(let retryAfter) {
      let remaining = max(1, Int(ceil(retryAfter.timeIntervalSinceNow)))
      return await channel.send(
        .error(
          WireError(
            code: .queueCooldown, clientSeq: clientSeq, retryAfterSeconds: remaining)))
    } catch {
      logger.error("Could not load/bind bases for \(userId): \(String(reflecting: error))")
      return await fail(channel, .serverBusy, clientSeq)
    }
    guard !isDraining else { return await turnAway(channel) }
    guard party.isQualified(by: authoritativeBases) else {
      return await fail(channel, .invalidParty, clientSeq)
    }
    let authoritativePartyBases = party.platformProfile(for: authoritativeBases)

    ticketsIssued += 1
    let ticket = Ticket(
      userId: userId, username: username, channel: channel, bases: authoritativeBases,
      partyId: party.id, partyBases: authoritativePartyBases, look: look,
      stageLook: stageLook, rating: rating, seasonComputerNetGain: seasonComputerNetGain,
      blockedUserIds: blockedUserIds, joinedAt: clock.now, order: ticketsIssued,
      clientSeq: clientSeq)
    let replaced = tickets.updateValue(ticket, forKey: userId)
    if let replaced, replaced.channel.id != channel.id {
      await replaced.channel.send(.queueLeft(QueueLeft(reason: .replaced)))
      // Paired, replaced or removed during that send: there is no queued status left to report.
      guard tickets[userId]?.order == ticket.order else { return }
    }
    await channel.send(
      .queueStatus(status(waited: .zero, seasonComputerNetGain: ticket.seasonComputerNetGain)))
    pairWaiting()
  }

  /// Accepts the server-measured 30s computer fallback offer.
  /// Atomically removes the queued ticket BEFORE any `await` so a concurrent human pair cannot
  /// double-pair. If a human pair already claimed the ticket, returns cleanly without error.
  public func acceptComputerMatch(
    userId: UUID, connectionId: UUID, difficulty: WireComputerDifficulty, clientSeq: Int
  ) async {
    guard !isDraining else { return }
    // Human pair already claimed the ticket in flight: human wins cleanly without creating a 2nd match!
    if tickets[userId] == nil, pairing[userId] != nil {
      return
    }
    guard let ticket = tickets[userId], ticket.channel.id == connectionId else {
      return
    }
    guard !isHeldForSeason,
      let coreDifficulty = difficulty.coreDifficulty,
      ticket.joinedAt.duration(to: clock.now) >= computerOfferDelay
    else {
      await fail(ticket.channel, .computerOfferNotReady, clientSeq)
      return
    }

    // Atomic removal before any await!
    tickets[userId] = nil
    pairing[userId] = (ticket.channel.id, .none)

    let id = UUID()
    let task = Task {
      await createComputerMatch(ticket, difficulty: coreDifficulty)
      pairingTasks[id] = nil
    }
    pairingTasks[id] = (users: (ticket.userId, nil), task: task)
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

  /// The 4-phase Elo tolerance a player accepts after waiting (`75 + 25*w` for `0..25s`,
  /// `1_000` rescue at `26+s`).
  static func bracket(_ waited: Duration) -> Int {
    let config = PartyElectionConfig.v1
    let sec = Int(max(0, waited.components.seconds))
    if sec >= config.mmRescueStartSec {
      return config.mmRescueTol
    }
    return config.mmTolBase + config.mmTolPerSec * sec
  }

  /// Oldest ticket first; evaluates every candidate with `GameCore.CrossPartyMatchmaker`, skips
  /// blocked pairs, prefers non-recent rivals, then lowest penalized score, then longer wait.
  private func pairWaiting() {
    guard !isHeldForSeason else { return }
    let now = clock.now
    var waiting = tickets.values.filter { pairing[$0.userId] == nil }.sorted {
      ($0.joinedAt, $0.order) < ($1.joinedAt, $1.order)
    }
    while !waiting.isEmpty {
      let ticket = waiting.removeFirst()
      let waitSecA = Int(max(0, ticket.joinedAt.duration(to: now).components.seconds))
      let match = waiting.indices
        .compactMap {
          index -> (index: Int, recentRank: Int, score: Int, matchKind: MatchElectionKind)? in
          let candidate = waiting[index]
          guard !ticket.blockedUserIds.contains(candidate.userId),
            !candidate.blockedUserIds.contains(ticket.userId)
          else { return nil }
          let waitSecB = Int(max(0, candidate.joinedAt.duration(to: now).components.seconds))
          let evaluation = CrossPartyMatchmaker.evaluatePair(
            eloA: ticket.rating,
            partyA: ticket.partyId,
            waitSecA: waitSecA,
            eloB: candidate.rating,
            partyB: candidate.partyId,
            waitSecB: waitSecB
          )
          guard evaluation.isEligible else { return nil }
          let recentRank = hasPlayedRecently(ticket.userId, candidate.userId, at: now) ? 1 : 0
          return (
            index: index, recentRank: recentRank, score: evaluation.score,
            matchKind: evaluation.matchKind
          )
        }
        .min { ($0.recentRank, $0.score, $0.index) < ($1.recentRank, $1.score, $1.index) }
      if let match {
        startMatch(ticket, waiting.remove(at: match.index), matchKind: match.matchKind)
      }
    }
  }

  private func hasPlayedRecently(_ a: UUID, _ b: UUID, at now: C.Instant) -> Bool {
    guard let last = recentOpponents[a]?[b] else { return false }
    return last.duration(to: now) < .seconds(86_400)
  }

  private func recordRecentPairing(_ a: UUID, _ b: UUID) {
    let now = clock.now
    recentOpponents[a, default: [:]][b] = now
    recentOpponents[b, default: [:]][a] = now
  }

  private func pruneExpiredRecentOpponentsIfNeeded() {
    let now = clock.now
    if let last = lastRecentPrunedAt, last.duration(to: now) < .seconds(300) {
      return
    }
    lastRecentPrunedAt = now
    for (userId, opponents) in recentOpponents {
      let active = opponents.filter { $0.value.duration(to: now) < .seconds(86_400) }
      if active.isEmpty {
        recentOpponents.removeValue(forKey: userId)
      } else {
        recentOpponents[userId] = active
      }
    }
  }

  private func triggerPartyRankRefreshIfNeeded() {
    guard !isDraining, partyRankRefreshTask == nil else { return }
    let now = clock.now
    if let cached = cachedPartyRanks, cached.refreshedAt.duration(to: now) < .seconds(15) {
      return
    }
    let storeRef = store
    partyRankRefreshTask = Task { [weak self] in
      do {
        let latest = try await storeRef.loadLatestPartyMultiplierRanks()
        await self?.storeRefreshedPartyRanks(snapshotId: latest.snapshotId, ranks: latest.ranks)
      } catch {
        await self?.clearPartyRankRefreshTask(error: error)
      }
    }
  }

  private func storeRefreshedPartyRanks(snapshotId: Int64?, ranks: [String: Int]) {
    cachedPartyRanks = (snapshotId: snapshotId, ranks: ranks, refreshedAt: clock.now)
    partyRankRefreshTask = nil
  }

  private func clearPartyRankRefreshTask(error: any Error) {
    logger.warning("Background party multiplier rank refresh failed: \(String(reflecting: error))")
    partyRankRefreshTask = nil
  }

  private func startMatch(_ first: Ticket, _ second: Ticket, matchKind: MatchElectionKind) {
    for ticket in [first, second] {
      tickets[ticket.userId] = nil
      pairing[ticket.userId] = (ticket.channel.id, .none)
    }
    // Not awaited by the caller: a player's connection may end while the match is being written.
    let id = UUID()
    let task = Task {
      await createMatch(first, second, matchKind: matchKind)
      pairingTasks[id] = nil
    }
    pairingTasks[id] = (users: (first.userId, second.userId), task: task)
  }

  /// Re-checks cosmetic ownership for a queued ticket before creating a match.
  private func unownedCosmetics(for ticket: Ticket) async throws -> [String: String] {
    do {
      let lib = try await store.loadUserPassLibrary(userId: ticket.userId)
      let entitlements = lib.entitlementsBySeason
      var unowned = ticket.look.unownedPartReasons(entitlements: entitlements)
      for (slot, itemId) in ticket.stageLook.unownedStageReasons(entitlements: entitlements) {
        unowned[slot] = itemId
      }
      for (slot, itemId) in ObjectMasteryEngine.unmasteredInkReasons(
        look: ticket.look, stageLook: ticket.stageLook, mastery: lib.itemMastery)
      {
        unowned[slot] = itemId
      }
      return unowned
    } catch MatchStoreError.accountNotFound {
      return [:]
    }
  }

  private func createMatch(_ first: Ticket, _ second: Ticket, matchKind: MatchElectionKind) async {
    // Re-check bidirectional block immediately before pairing to close mid-queue block races.
    do {
      if try await store.areUsersBlocked(first.userId, second.userId) {
        for ticket in [first, second] {
          if let refreshed = await withCurrentRating(ticket) {
            await restore(refreshed, telling: nil)
          } else {
            pairing.removeValue(forKey: ticket.userId)
          }
        }
        return
      }
    } catch {
      logger.error(
        "Could not re-check block state for \(first.userId)/\(second.userId): \(String(reflecting: error))"
      )
      for t in [first, second] { await restore(t, telling: .serverBusy) }
      return
    }

    // Re-check ownership immediately before pairing to close any mid-queue refund/revocation race.
    var unownedByUser: [UUID: [String: String]] = [:]
    for ticket in [first, second] {
      do {
        let unowned = try await unownedCosmetics(for: ticket)
        if !unowned.isEmpty {
          unownedByUser[ticket.userId] = unowned
        }
      } catch {
        logger.error(
          "Could not re-check pass ownership for \(ticket.userId): \(String(reflecting: error))")
        for t in [first, second] { await restore(t, telling: .serverBusy) }
        return
      }
    }
    if !unownedByUser.isEmpty {
      for ticket in [first, second] {
        if let unowned = unownedByUser[ticket.userId] {
          let departure = pairing.removeValue(forKey: ticket.userId)?.departure
          if departure != .disconnected {
            await ticket.channel.send(
              .error(
                WireError(
                  code: .unownedItem, clientSeq: ticket.clientSeq, unknownParts: unowned)))
          }
        } else {
          await restore(ticket, telling: nil)
        }
      }
      return
    }

    do {
      let hostSeat = pickStageHost()
      let snapshotId: Int64?
      let ranks: [String: Int]
      if let cached = cachedPartyRanks {
        snapshotId = cached.snapshotId
        ranks = cached.ranks
        triggerPartyRankRefreshIfNeeded()
      } else {
        do {
          let latest = try await store.loadLatestPartyMultiplierRanks()
          cachedPartyRanks = (
            snapshotId: latest.snapshotId, ranks: latest.ranks, refreshedAt: clock.now
          )
          snapshotId = latest.snapshotId
          ranks = latest.ranks
        } catch {
          logger.error("Could not load party multiplier ranks: \(String(reflecting: error))")
          snapshotId = nil
          ranks = [:]
        }
      }
      let electionContext: PersistedElectionContext =
        matchKind == .partyPrimary ? .partyPrimary : .generalElection
      _ = try await registry.createRoom(
        rules: matchRules,
        schedule: drawSchedule(), playerOne: first.player, playerTwo: second.player,
        looks: (first.look, second.look), channels: (first.channel, second.channel),
        stageHostSeat: hostSeat, stageLooks: (first.stageLook, second.stageLook),
        matchOrigin: .publicQueue,
        electionContext: electionContext,
        standingsSnapshotId: snapshotId,
        p1PartyMultRank: ranks[first.partyId],
        p2PartyMultRank: ranks[second.partyId])
      recordRecentPairing(first.userId, second.userId)
      for ticket in [first, second] { await settleIntoMatch(ticket) }
    } catch MatchStoreError.seasonRollingOver {
      await holdForSeason([first, second])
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
    } catch MatchStoreError.invalidParty {
      for ticket in [first, second] {
        let departure = pairing.removeValue(forKey: ticket.userId)?.departure
        if departure != .disconnected {
          await fail(ticket.channel, .invalidParty, ticket.clientSeq)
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

  private func createComputerMatch(_ ticket: Ticket, difficulty: ComputerMatchDifficulty) async {
    do {
      let unowned = try await unownedCosmetics(for: ticket)
      if !unowned.isEmpty {
        let departure = pairing.removeValue(forKey: ticket.userId)?.departure
        if departure != .disconnected {
          await ticket.channel.send(
            .error(
              WireError(
                code: .unownedItem, clientSeq: ticket.clientSeq, unknownParts: unowned)))
        }
        return
      }
    } catch {
      logger.error(
        "Could not re-check pass ownership for \(ticket.userId): \(String(reflecting: error))")
      await restore(ticket, telling: .serverBusy)
      return
    }

    do {
      let hostSeat = pickStageHost()
      _ = try await registry.createComputerRoom(
        rules: matchRules,
        schedule: drawSchedule(),
        human: ticket.player,
        humanLook: ticket.look,
        humanStageLook: ticket.stageLook,
        humanChannel: ticket.channel,
        difficulty: difficulty,
        stageHostSeat: hostSeat)
      await settleIntoMatch(ticket)
    } catch MatchStoreError.seasonRollingOver {
      await holdForSeason([ticket])
    } catch MatchStoreError.userAlreadyInActiveMatch {
      await sendToActiveMatch(ticket)
    } catch MatchStoreError.consentRequired {
      let departure = pairing.removeValue(forKey: ticket.userId)?.departure
      if departure != .disconnected {
        await fail(ticket.channel, .consentRequired, ticket.clientSeq)
      }
    } catch MatchStoreError.usernameRequired {
      let departure = pairing.removeValue(forKey: ticket.userId)?.departure
      if departure != .disconnected {
        await fail(ticket.channel, .usernameRequired, ticket.clientSeq)
      }
    } catch MatchStoreError.invalidParty {
      let departure = pairing.removeValue(forKey: ticket.userId)?.departure
      if departure != .disconnected {
        await fail(ticket.channel, .invalidParty, ticket.clientSeq)
      }
    } catch MatchStoreError.accountNotFound {
      pairing.removeValue(forKey: ticket.userId)
    } catch {
      logger.error("Could not create a computer match: \(String(reflecting: error))")
      await restore(ticket, telling: .serverBusy)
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

  // MARK: - Season rollover

  private var isHeldForSeason: Bool {
    guard let seasonHoldUntil else { return false }
    return clock.now < seasonHoldUntil
  }

  /// Puts both tickets back with their waits and fresh ratings, pauses pairing and starts a
  /// rollover attempt.
  private func holdForSeason(_ refused: [Ticket]) async {
    // Before any await, so no sweep pairs while these tickets are on their way back.
    seasonHoldUntil = clock.now.advanced(by: .seconds(5))

    var refreshed: [Ticket] = []
    var generation: Int
    repeat {
      generation = ratingsGeneration
      refreshed = []
      for ticket in refused {
        if let current = await withCurrentRating(ticket) { refreshed.append(current) }
      }
    } while generation != ratingsGeneration
    for ticket in refused where !refreshed.contains(where: { $0.userId == ticket.userId }) {
      pairing[ticket.userId] = nil
    }
    for ticket in refreshed { await restore(ticket, telling: nil) }
    for ticket in refreshed where tickets[ticket.userId]?.order == ticket.order {
      await ticket.channel.send(
        .queueStatus(
          status(
            waited: ticket.joinedAt.duration(to: clock.now),
            seasonComputerNetGain: ticket.seasonComputerNetGain)))
    }
    startSeasonHook()
  }

  /// The ticket with the player's stored rating, or `nil` once their account is gone. A failed
  /// lookup keeps the rating they had.
  private func withCurrentRating(_ ticket: Ticket) async -> Ticket? {
    do {
      guard let info = try await store.loadUserQueueInfo(userId: ticket.userId) else { return nil }
      var current = ticket
      current.rating = info.rating
      current.seasonComputerNetGain = info.seasonComputerNetGain
      current.blockedUserIds = info.blockedUserIds
      return current
    } catch {
      logger.error("Could not refresh \(ticket.userId): \(String(reflecting: error))")
      return ticket
    }
  }

  /// One attempt at a time, however many pairings were refused.
  private func startSeasonHook() {
    guard seasonHookTask == nil, !isDraining, let hook = onSeasonRollingOver else { return }
    seasonHookTask = Task {
      await hook()
      seasonHookTask = nil
    }
  }

  /// Reads every waiting player's rating again, which the reset has moved, then resumes pairing.
  public func clearSeasonHold() async {
    ratingsGeneration += 1
    if seasonHoldUntil != nil { seasonHoldUntil = clock.now.advanced(by: .seconds(5)) }
    for ticket in Array(tickets.values) {
      let current = await withCurrentRating(ticket)
      // Skip tickets that left or were replaced during the lookup.
      guard let current, tickets[ticket.userId]?.order == ticket.order else { continue }
      tickets[ticket.userId] = current
    }
    seasonHoldUntil = nil
    guard !isDraining else { return }
    pairWaiting()
  }

  // MARK: - Messages

  private func status(waited: Duration, seasonComputerNetGain: Int) -> QueueStatus {
    let computerOffer: WireComputerOffer?
    if !isHeldForSeason && waited >= computerOfferDelay {
      let cap = RatingSystem.computerSeasonNetGainCap
      let isCapped = seasonComputerNetGain >= cap
      let options = ComputerMatchDifficulty.allCases.map { diff in
        WireComputerStakeOption(
          difficulty: WireComputerDifficulty(core: diff),
          winDelta: isCapped ? 0 : min(diff.winDelta, cap - seasonComputerNetGain),
          lossDelta: isCapped ? 0 : diff.lossDelta
        )
      }
      computerOffer = WireComputerOffer(
        options: options,
        isCapped: isCapped,
        seasonNetGain: seasonComputerNetGain,
        seasonCap: cap
      )
    } else {
      computerOffer = nil
    }
    return QueueStatus(
      waitedMs: waited.wholeMilliseconds, ratingBracket: Self.bracket(waited),
      hold: isHeldForSeason ? .seasonRollingOver : nil,
      computerOffer: computerOffer)
  }

  private func reportWaits() async {
    let now = clock.now
    for ticket in tickets.values.sorted(by: { $0.order < $1.order }) {
      // Skip tickets that were paired or replaced while the last status was being sent.
      guard tickets[ticket.userId]?.order == ticket.order else { continue }
      await ticket.channel.send(
        .queueStatus(
          status(
            waited: ticket.joinedAt.duration(to: now),
            seasonComputerNetGain: ticket.seasonComputerNetGain)))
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
    partyRankRefreshTask?.cancel()
    await partyRankRefreshTask?.value
    partyRankRefreshTask = nil
    let waiting = tickets.values.sorted { $0.order < $1.order }
    tickets = [:]
    for ticket in waiting { await turnAway(ticket.channel) }
    for entry in Array(pairingTasks.values) { await entry.task.value }
    await seasonHookTask?.value
  }
}

public enum MatchmakerSchedule {
  /// Draws topics for one match with system randomness, excluding previously played prompts
  /// and prioritizing categories that sat out the previous game of a Best-of-3 series.
  public static func random(
    rules: RuleSet = .v6Online,
    excludedPromptIds: Set<String> = [],
    priorCategories: Set<TopicCategory> = [],
    allowedCategories: [TopicCategory]? = nil
  ) -> TopicSchedule {
    var generator = SystemRandomNumberGenerator()
    if let allowedCategories {
      return DebatePrompts.drawSchedule(
        categoriesCount: rules.categoriesPerMatch, questionsPerCategory: rules.questionsPerCategory,
        totalStandardTurns: rules.standardTurns, suddenDeathTurns: rules.maxSuddenDeathTurns,
        using: &generator, excludedPromptIds: excludedPromptIds,
        priorCategories: priorCategories, allowedCategories: allowedCategories)
    }
    return DebatePrompts.drawSchedule(
      rules: rules, using: &generator, excludedPromptIds: excludedPromptIds,
      priorCategories: priorCategories)
  }

  /// Draws topics for one v6 online match with system randomness.
  public static let random: @Sendable () -> TopicSchedule = {
    random(rules: .v6Online, excludedPromptIds: [])
  }
}

public enum MatchmakerStageHost {
  /// Fair 50/50 server coin flip deciding whether playerOne or playerTwo hosts the stage.
  public static let random: @Sendable () -> PlayerSeat = {
    var generator = SystemRandomNumberGenerator()
    return StageHostCoinFlip.pickHost(using: &generator)
  }
}
