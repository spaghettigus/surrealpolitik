import Foundation
import GameCore
import GameWire
import Logging

/// Manages the 30-second post-match Double Down (2×) -> REALPOLITIK (3×) rematch window
/// for completed human debates.
public actor RematchCoordinatorActor<C: Clock> where C.Duration == Duration {
  public struct SeatSnapshot: Sendable {
    public let userId: UUID
    public let username: String?
    public let bases: CategoryBaseProfile
    public let look: CandidateLook
    public let stageLook: StageLook
    public let channel: any OutboundChannel
    public let partyId: String?
    public let partyBases: CategoryBaseProfile?
    public let hasFullSevenBases: Bool

    public init(
      userId: UUID,
      username: String?,
      bases: CategoryBaseProfile,
      look: CandidateLook,
      stageLook: StageLook,
      channel: any OutboundChannel,
      partyId: String? = nil,
      partyBases: CategoryBaseProfile? = nil,
      hasFullSevenBases: Bool = true
    ) {
      self.userId = userId
      self.username = username
      self.bases = bases
      self.look = look
      self.stageLook = stageLook
      self.channel = channel
      self.partyId = partyId
      self.partyBases = partyBases
      self.hasFullSevenBases = hasFullSevenBases
    }
  }

  private struct Session {
    let matchId: UUID
    let rules: RuleSet
    let nextSeries: RematchSeriesState
    let p1: SeatSnapshot
    let p2: SeatSnapshot
    var offeredBy: Set<PlayerSeat>
    let expiresAt: C.Instant
    var timerTask: Task<Void, Never>?

    func seat(for userId: UUID, connectionId: UUID) -> PlayerSeat? {
      if p1.userId == userId && p1.channel.id == connectionId { return .playerOne }
      if p2.userId == userId && p2.channel.id == connectionId { return .playerTwo }
      return nil
    }

    func snapshot(for seat: PlayerSeat) -> SeatSnapshot {
      seat == .playerOne ? p1 : p2
    }
  }

  private struct LaunchingSession {
    let p1UserId: UUID
    let p2UserId: UUID
    let p1ConnId: UUID
    let p2ConnId: UUID
    /// Seats whose connection already disconnected or moved on to matchmaking (never close/notify).
    var movedOn: Set<UUID> = []
    /// Seats that actually disconnected while launch was in flight (detach if room already opened).
    var disconnected: Set<UUID> = []
    /// Seats cancelled externally (block/consent/deletion) whose rematch socket is still open.
    var cancelled: [UUID: WireRematchUnavailableReason] = [:]
  }

  private let store: any MatchStore
  private let registry: RoomRegistry<C>
  private let clock: C
  private let logger: Logger
  private let windowDuration: Duration
  private let drawSchedule:
    @Sendable (RuleSet, Set<String>, Set<TopicCategory>, [TopicCategory]?) -> TopicSchedule
  private let pickStageHost: @Sendable () -> PlayerSeat

  private var sessions: [UUID: Session] = [:]
  private var sessionByUser: [UUID: UUID] = [:]
  private var launching: [UUID: LaunchingSession] = [:]
  private var isDraining = false

  /// Everyone currently waiting in a rematch window or mid-launch.
  public var waitingUsers: Set<UUID> {
    var users = Set(sessionByUser.keys)
    for entry in launching.values {
      users.insert(entry.p1UserId)
      users.insert(entry.p2UserId)
    }
    return users
  }

  public init(
    store: any MatchStore,
    registry: RoomRegistry<C>,
    clock: C,
    logger: Logger,
    windowDuration: Duration = .seconds(30),
    drawSchedule:
      @escaping @Sendable (
        RuleSet, Set<String>, Set<TopicCategory>, [TopicCategory]?
      ) -> TopicSchedule = {
        MatchmakerSchedule.random(
          rules: $0, excludedPromptIds: $1, priorCategories: $2, allowedCategories: $3)
      },
    pickStageHost: @escaping @Sendable () -> PlayerSeat = MatchmakerStageHost.random
  ) {
    self.store = store
    self.registry = registry
    self.clock = clock
    self.logger = logger
    self.windowDuration = windowDuration
    self.drawSchedule = drawSchedule
    self.pickStageHost = pickStageHost
  }

  /// Opens a rematch window for two live human seats and returns the window duration in ms.
  public func openWindow(
    matchId: UUID,
    rules: RuleSet,
    nextSeries: RematchSeriesState,
    p1: SeatSnapshot,
    p2: SeatSnapshot
  ) -> Int? {
    guard !isDraining else { return nil }
    // Clear any stale sessions for either user before registering the new one.
    if let oldId = sessionByUser[p1.userId] { removeSession(oldId) }
    if let oldId = sessionByUser[p2.userId] { removeSession(oldId) }

    let expiresAt = clock.now.advanced(by: windowDuration)
    let timer = Task { [weak self, clock, expiresAt, matchId] in
      do { try await clock.sleep(until: expiresAt, tolerance: nil) } catch { return }
      await self?.expire(matchId: matchId)
    }

    sessions[matchId] = Session(
      matchId: matchId,
      rules: rules,
      nextSeries: nextSeries,
      p1: p1,
      p2: p2,
      offeredBy: [],
      expiresAt: expiresAt,
      timerTask: timer
    )
    sessionByUser[p1.userId] = matchId
    sessionByUser[p2.userId] = matchId
    return windowDuration.wholeMilliseconds
  }

  public func offerRematch(userId: UUID, connectionId: UUID, channel: any OutboundChannel) async {
    await handleOfferOrAccept(userId: userId, connectionId: connectionId, channel: channel)
  }

  public func acceptRematch(userId: UUID, connectionId: UUID, channel: any OutboundChannel) async {
    await handleOfferOrAccept(userId: userId, connectionId: connectionId, channel: channel)
  }

  public func declineRematch(userId: UUID, connectionId: UUID) async {
    await cancelForDeparture(userId: userId, connectionId: connectionId, reason: .opponentDeclined)
  }

  public func handleDisconnect(userId: UUID, connectionId: UUID) async {
    markLaunchingDeparture(userId: userId, connectionId: connectionId, disconnected: true)
    await cancelForDeparture(userId: userId, connectionId: connectionId, reason: .opponentLeft)
  }

  public func handleJoinQueue(userId: UUID, connectionId: UUID) async {
    markLaunchingDeparture(userId: userId, connectionId: connectionId, disconnected: false)
    await cancelForDeparture(
      userId: userId, connectionId: connectionId, reason: .opponentDeclined)
  }

  /// Cancels any active or in-flight rematch session involving `userId` (e.g. consent withdrawal,
  /// account deletion, or block) and closes idle sockets after sending `.rematchUnavailable`.
  public func cancelUser(_ userId: UUID, reason: WireRematchUnavailableReason) async {
    for (matchId, var entry) in launching
    where entry.p1UserId == userId || entry.p2UserId == userId {
      entry.cancelled[entry.p1UserId] = reason
      entry.cancelled[entry.p2UserId] = reason
      launching[matchId] = entry
    }
    guard let matchId = sessionByUser[userId],
      let session = removeSession(matchId)
    else { return }
    await notifyAndCloseIdle(session.p1.channel, reason: reason)
    await notifyAndCloseIdle(session.p2.channel, reason: reason)
  }

  /// Cancels a rematch session only if `userA` and `userB` are currently paired in the same window.
  public func cancelPairIfMatching(
    _ userA: UUID, _ userB: UUID, reason: WireRematchUnavailableReason
  ) async {
    for (matchId, var entry) in launching {
      let pair: Set<UUID> = [entry.p1UserId, entry.p2UserId]
      if pair == [userA, userB] {
        entry.cancelled[userA] = reason
        entry.cancelled[userB] = reason
        launching[matchId] = entry
      }
    }
    guard let matchId = sessionByUser[userA],
      sessionByUser[userB] == matchId,
      let session = removeSession(matchId)
    else { return }
    await notifyAndCloseIdle(session.p1.channel, reason: reason)
    await notifyAndCloseIdle(session.p2.channel, reason: reason)
  }

  public func drain() async {
    isDraining = true
    let active = Array(sessions.values)
    sessions = [:]
    sessionByUser = [:]
    for session in active {
      session.timerTask?.cancel()
      await notifyAndCloseIdle(session.p1.channel, reason: .expired, closeCode: .serverDraining)
      await notifyAndCloseIdle(session.p2.channel, reason: .expired, closeCode: .serverDraining)
    }
  }

  // MARK: - Internal

  private func markLaunchingDeparture(
    userId: UUID, connectionId: UUID, disconnected: Bool
  ) {
    for (matchId, var entry) in launching {
      if (entry.p1UserId == userId && entry.p1ConnId == connectionId)
        || (entry.p2UserId == userId && entry.p2ConnId == connectionId)
      {
        entry.movedOn.insert(userId)
        if disconnected {
          entry.disconnected.insert(userId)
        }
        launching[matchId] = entry
      }
    }
  }

  private func handleOfferOrAccept(
    userId: UUID, connectionId: UUID, channel: any OutboundChannel
  ) async {
    guard !isDraining,
      let preMatchId = sessionByUser[userId],
      let preSession = sessions[preMatchId],
      preSession.seat(for: userId, connectionId: connectionId) != nil
    else {
      await channel.send(.rematchUnavailable(RematchUnavailable(reason: .notEligible)))
      return
    }
    let suspended: Bool
    do {
      suspended = try await store.isUserSuspended(userId: userId)
    } catch {
      logger.error(
        "Failed suspension check during rematch for \(userId): \(String(reflecting: error))")
      await channel.send(.rematchUnavailable(RematchUnavailable(reason: .notEligible)))
      return
    }
    if suspended {
      await cancelUser(userId, reason: .opponentLeft)
      await channel.close(code: .unauthorized)
      return
    }

    // Re-read authoritative actor state AFTER the suspension await so concurrent rematch clicks,
    // declines, expiries, or drains cannot be overwritten or resurrected (Swift concurrency §2).
    guard !isDraining,
      let matchId = sessionByUser[userId],
      var session = sessions[matchId],
      let seat = session.seat(for: userId, connectionId: connectionId)
    else {
      await channel.send(.rematchUnavailable(RematchUnavailable(reason: .notEligible)))
      return
    }

    guard session.offeredBy.insert(seat).inserted else { return }
    if session.offeredBy.count == 2 {
      // Atomically remove session and cancel timer BEFORE any await so concurrent clicks/expiry
      // cannot launch a duplicate game.
      let claimed = removeSession(matchId)
      if let claimed {
        await launchNextGame(claimed)
      }
      return
    }

    sessions[matchId] = session
    let remainingMs = max(1, clock.now.duration(to: session.expiresAt).wholeMilliseconds)
    let opponent = session.snapshot(for: seat.opponent)
    await opponent.channel.send(
      .rematchOffer(
        RematchOffer(
          seriesId: session.nextSeries.seriesId,
          nextStage: WireRematchStage(core: session.nextSeries.stage),
          stakesMultiplier: session.nextSeries.stakesMultiplier,
          offeredByOpponent: true,
          expiresInMs: remainingMs
        )))
  }

  private func launchNextGame(_ session: Session) async {
    launching[session.matchId] = LaunchingSession(
      p1UserId: session.p1.userId,
      p2UserId: session.p2.userId,
      p1ConnId: session.p1.channel.id,
      p2ConnId: session.p2.channel.id
    )
    defer { launching[session.matchId] = nil }

    do {
      let p1Suspended = try await store.isUserSuspended(userId: session.p1.userId)
      let p2Suspended = try await store.isUserSuspended(userId: session.p2.userId)
      if p1Suspended || p2Suspended {
        await notifyRemainingLaunchSeats(session, defaultReason: .notEligible)
        return
      }
      if try await store.areUsersBlocked(session.p1.userId, session.p2.userId) {
        await notifyRemainingLaunchSeats(session, defaultReason: .notEligible)
        return
      }

      // Re-verify cosmetic ownership for both seats before launching the next game.
      for snap in [session.p1, session.p2] {
        let lib = try await store.loadUserPassLibrary(userId: snap.userId)
        let entitlements = lib.entitlementsBySeason
        let unownedLook = snap.look.unownedPartReasons(entitlements: entitlements)
        let unownedStage = snap.stageLook.unownedStageReasons(entitlements: entitlements)
        let unmasteredInk = ObjectMasteryEngine.unmasteredInkReasons(
          look: snap.look, stageLook: snap.stageLook, mastery: lib.itemMastery)
        if !unownedLook.isEmpty || !unownedStage.isEmpty || !unmasteredInk.isEmpty {
          await notifyRemainingLaunchSeats(session, defaultReason: .notEligible)
          return
        }
      }

      let p1Rating = try await store.loadUserRating(userId: session.p1.userId) ?? 1_200
      let p2Rating = try await store.loadUserRating(userId: session.p2.userId) ?? 1_200

      // Abort cleanly if either player disconnected/requeued/cancelled or the server started draining.
      let launchState = launching[session.matchId]
      let hasDeparture = !(launchState?.movedOn.isEmpty ?? true)
      let hasCancellation = !(launchState?.cancelled.isEmpty ?? true)
      if isDraining || hasDeparture || hasCancellation {
        let defaultReason: WireRematchUnavailableReason =
          isDraining ? .expired : (hasDeparture ? .opponentLeft : .notEligible)
        let closeCode: WireCloseCode = isDraining ? .serverDraining : .roomMoved
        await notifyRemainingLaunchSeats(
          session, defaultReason: defaultReason, closeCode: closeCode)
        return
      }

      let priorCategories = Set(session.nextSeries.lastGameCategories)
      let allowedCategories: [TopicCategory]? =
        (!session.p1.hasFullSevenBases || !session.p2.hasFullSevenBases)
          && !session.nextSeries.lastGameCategories.isEmpty
        ? session.nextSeries.lastGameCategories
        : nil
      let schedule = drawSchedule(
        session.rules, Set(session.nextSeries.usedPromptIds), priorCategories, allowedCategories)
      let p1Player = NewMatchPlayer(
        userId: session.p1.userId,
        bases: session.p1.bases,
        look: session.p1.look,
        eloBefore: p1Rating,
        username: session.p1.username,
        stageLook: session.p1.stageLook,
        partyId: session.p1.partyId,
        partyBases: session.p1.partyBases
      )
      let p2Player = NewMatchPlayer(
        userId: session.p2.userId,
        bases: session.p2.bases,
        look: session.p2.look,
        eloBefore: p2Rating,
        username: session.p2.username,
        stageLook: session.p2.stageLook,
        partyId: session.p2.partyId,
        partyBases: session.p2.partyBases
      )
      let snapshotId: Int64?
      let ranks: [String: Int]
      do {
        let latest = try await store.loadLatestPartyMultiplierRanks()
        snapshotId = latest.snapshotId
        ranks = latest.ranks
      } catch {
        logger.error(
          "Could not load party multiplier ranks for rematch: \(String(reflecting: error))")
        snapshotId = nil
        ranks = [:]
      }
      _ = try await registry.createRoom(
        rules: session.rules,
        schedule: schedule,
        playerOne: p1Player,
        playerTwo: p2Player,
        looks: (session.p1.look, session.p2.look),
        channels: (session.p1.channel, session.p2.channel),
        stageHostSeat: pickStageHost(),
        stageLooks: (session.p1.stageLook, session.p2.stageLook),
        seriesState: session.nextSeries,
        standingsSnapshotId: snapshotId,
        p1PartyMultRank: session.p1.partyId.flatMap { ranks[$0] },
        p2PartyMultRank: session.p2.partyId.flatMap { ranks[$0] }
      )

      // Only detach channels that actually disconnected while `createRoom` was in flight.
      // Seats that requeued or received a block while `createRoom` committed already hold a live
      // match in Postgres and must not be silently detached without notification.
      let disconnectedAfterCreate = launching[session.matchId]?.disconnected ?? []
      if disconnectedAfterCreate.contains(session.p1.userId) {
        await registry.detach(userId: session.p1.userId, connectionId: session.p1.channel.id)
      }
      if disconnectedAfterCreate.contains(session.p2.userId) {
        await registry.detach(userId: session.p2.userId, connectionId: session.p2.channel.id)
      }
    } catch {
      logger.warning("Could not launch rematch for series \(session.nextSeries.seriesId): \(error)")
      await notifyRemainingLaunchSeats(session, defaultReason: .notEligible)
    }
  }

  private func notifyRemainingLaunchSeats(
    _ session: Session,
    defaultReason: WireRematchUnavailableReason,
    closeCode: WireCloseCode = .roomMoved
  ) async {
    let movedOn = launching[session.matchId]?.movedOn ?? []
    let cancelled = launching[session.matchId]?.cancelled ?? [:]
    for snap in [session.p1, session.p2] where !movedOn.contains(snap.userId) {
      let reason = cancelled[snap.userId] ?? defaultReason
      await notifyAndCloseIdle(snap.channel, reason: reason, closeCode: closeCode)
    }
  }

  private func cancelForDeparture(
    userId: UUID, connectionId: UUID, reason: WireRematchUnavailableReason
  ) async {
    guard let matchId = sessionByUser[userId],
      let session = sessions[matchId],
      let seat = session.seat(for: userId, connectionId: connectionId)
    else { return }
    _ = removeSession(matchId)
    let opponent = session.snapshot(for: seat.opponent)
    await notifyAndCloseIdle(opponent.channel, reason: reason)
  }

  private func expire(matchId: UUID) async {
    guard let session = removeSession(matchId) else { return }
    await notifyAndCloseIdle(session.p1.channel, reason: .expired)
    await notifyAndCloseIdle(session.p2.channel, reason: .expired)
  }

  private func notifyAndCloseIdle(
    _ channel: any OutboundChannel,
    reason: WireRematchUnavailableReason,
    closeCode: WireCloseCode = .roomMoved
  ) async {
    await channel.send(.rematchUnavailable(RematchUnavailable(reason: reason)))
    await channel.close(code: closeCode)
  }

  @discardableResult
  private func removeSession(_ matchId: UUID) -> Session? {
    guard let session = sessions.removeValue(forKey: matchId) else { return nil }
    session.timerTask?.cancel()
    if sessionByUser[session.p1.userId] == matchId {
      sessionByUser[session.p1.userId] = nil
    }
    if sessionByUser[session.p2.userId] == matchId {
      sessionByUser[session.p2.userId] = nil
    }
    return session
  }
}
