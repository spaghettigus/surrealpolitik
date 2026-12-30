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

    public init(
      userId: UUID,
      username: String?,
      bases: CategoryBaseProfile,
      look: CandidateLook,
      stageLook: StageLook,
      channel: any OutboundChannel
    ) {
      self.userId = userId
      self.username = username
      self.bases = bases
      self.look = look
      self.stageLook = stageLook
      self.channel = channel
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
    var departed: Set<UUID> = []
  }

  private let store: any MatchStore
  private let registry: RoomRegistry<C>
  private let clock: C
  private let logger: Logger
  private let windowDuration: Duration
  private let drawSchedule: @Sendable (RuleSet, Set<String>) -> TopicSchedule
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
    drawSchedule: @escaping @Sendable (RuleSet, Set<String>) -> TopicSchedule = {
      MatchmakerSchedule.random(rules: $0, excludedPromptIds: $1)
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
    markLaunchingDeparture(userId: userId, connectionId: connectionId)
    await cancelForDeparture(userId: userId, connectionId: connectionId, reason: .opponentLeft)
  }

  public func handleJoinQueue(userId: UUID, connectionId: UUID) async {
    markLaunchingDeparture(userId: userId, connectionId: connectionId)
    await cancelForDeparture(
      userId: userId, connectionId: connectionId, reason: .opponentDeclined)
  }

  /// Cancels any active or in-flight rematch session involving `userId` (e.g. consent withdrawal,
  /// account deletion, or block) and closes idle sockets after sending `.rematchUnavailable`.
  public func cancelUser(_ userId: UUID, reason: WireRematchUnavailableReason) async {
    for (matchId, var entry) in launching
    where entry.p1UserId == userId || entry.p2UserId == userId {
      entry.departed.insert(userId)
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
        entry.departed.insert(userA)
        entry.departed.insert(userB)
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

  private func markLaunchingDeparture(userId: UUID, connectionId: UUID) {
    for (matchId, var entry) in launching {
      if (entry.p1UserId == userId && entry.p1ConnId == connectionId)
        || (entry.p2UserId == userId && entry.p2ConnId == connectionId)
      {
        entry.departed.insert(userId)
        launching[matchId] = entry
      }
    }
  }

  private func handleOfferOrAccept(
    userId: UUID, connectionId: UUID, channel: any OutboundChannel
  ) async {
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
      if try await store.areUsersBlocked(session.p1.userId, session.p2.userId) {
        await notifyAndCloseIdle(session.p1.channel, reason: .notEligible)
        await notifyAndCloseIdle(session.p2.channel, reason: .notEligible)
        return
      }

      // Re-verify cosmetic ownership for both seats before launching the next game.
      for snap in [session.p1, session.p2] {
        let lib = try await store.loadUserPassLibrary(userId: snap.userId)
        let entitlements = lib.entitlementsBySeason
        let unownedLook = snap.look.unownedPartReasons(entitlements: entitlements)
        let unownedStage = snap.stageLook.unownedStageReasons(entitlements: entitlements)
        if !unownedLook.isEmpty || !unownedStage.isEmpty {
          await notifyAndCloseIdle(session.p1.channel, reason: .notEligible)
          await notifyAndCloseIdle(session.p2.channel, reason: .notEligible)
          return
        }
      }

      let p1Rating = try await store.loadUserRating(userId: session.p1.userId) ?? 1_200
      let p2Rating = try await store.loadUserRating(userId: session.p2.userId) ?? 1_200

      // Abort cleanly if either player disconnected/cancelled or the server started draining.
      let departedBeforeCreate = launching[session.matchId]?.departed ?? []
      if isDraining || !departedBeforeCreate.isEmpty {
        let reason: WireRematchUnavailableReason = isDraining ? .expired : .opponentLeft
        let closeCode: WireCloseCode = isDraining ? .serverDraining : .roomMoved
        if !departedBeforeCreate.contains(session.p1.userId) {
          await notifyAndCloseIdle(session.p1.channel, reason: reason, closeCode: closeCode)
        }
        if !departedBeforeCreate.contains(session.p2.userId) {
          await notifyAndCloseIdle(session.p2.channel, reason: reason, closeCode: closeCode)
        }
        return
      }

      let schedule = drawSchedule(session.rules, Set(session.nextSeries.usedPromptIds))
      let p1Player = NewMatchPlayer(
        userId: session.p1.userId,
        bases: session.p1.bases,
        look: session.p1.look,
        eloBefore: p1Rating,
        username: session.p1.username,
        stageLook: session.p1.stageLook
      )
      let p2Player = NewMatchPlayer(
        userId: session.p2.userId,
        bases: session.p2.bases,
        look: session.p2.look,
        eloBefore: p2Rating,
        username: session.p2.username,
        stageLook: session.p2.stageLook
      )
      _ = try await registry.createRoom(
        rules: session.rules,
        schedule: schedule,
        playerOne: p1Player,
        playerTwo: p2Player,
        looks: (session.p1.look, session.p2.look),
        channels: (session.p1.channel, session.p2.channel),
        stageHostSeat: pickStageHost(),
        stageLooks: (session.p1.stageLook, session.p2.stageLook),
        seriesState: session.nextSeries
      )

      // If either player departed while `createRoom` was in flight, detach their dead channel.
      let departedAfterCreate = launching[session.matchId]?.departed ?? []
      if departedAfterCreate.contains(session.p1.userId) {
        await registry.detach(userId: session.p1.userId, connectionId: session.p1.channel.id)
      }
      if departedAfterCreate.contains(session.p2.userId) {
        await registry.detach(userId: session.p2.userId, connectionId: session.p2.channel.id)
      }
    } catch {
      logger.warning("Could not launch rematch for series \(session.nextSeries.seriesId): \(error)")
      await notifyAndCloseIdle(session.p1.channel, reason: .notEligible)
      await notifyAndCloseIdle(session.p2.channel, reason: .notEligible)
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
