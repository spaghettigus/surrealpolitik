import Foundation
import GameCore
import GameWire
import Logging

/// Who sits in a match and how they look.
public struct RoomSeats: Sendable {
  public var p1UserId: UUID?
  public var p2UserId: UUID?
  public var p1ComputerDifficulty: ComputerMatchDifficulty?
  public var p2ComputerDifficulty: ComputerMatchDifficulty?
  public var p1Look: CandidateLook
  public var p2Look: CandidateLook
  public var p1Username: String?
  public var p2Username: String?
  public var stageHostSeat: PlayerSeat?
  public var p1StageLook: StageLook
  public var p2StageLook: StageLook
  public var series: RematchSeriesState?
  public var p1ReportCard: WirePlayerReportCard?
  public var p2ReportCard: WirePlayerReportCard?
  public var p1PartyId: String?
  public var p2PartyId: String?
  public var matchOrigin: MatchOrigin
  public var p1ElectionBanner: WireMatchElectionBanner?
  public var p2ElectionBanner: WireMatchElectionBanner?
  /// In-memory full 7-category profiles strictly for Best-of-3 rematch category rotation.
  /// Never persisted unpruned to Postgres and never sent over the wire.
  public var rematchP1Bases: CategoryBaseProfile?
  public var rematchP2Bases: CategoryBaseProfile?
  public var rematchP1PartyBases: CategoryBaseProfile?
  public var rematchP2PartyBases: CategoryBaseProfile?

  public init(
    p1UserId: UUID?, p2UserId: UUID?, p1Look: CandidateLook, p2Look: CandidateLook,
    p1Username: String? = nil, p2Username: String? = nil,
    stageHostSeat: PlayerSeat? = nil,
    p1StageLook: StageLook = .standardBroadsheet,
    p2StageLook: StageLook = .standardBroadsheet,
    p1ComputerDifficulty: ComputerMatchDifficulty? = nil,
    p2ComputerDifficulty: ComputerMatchDifficulty? = nil,
    series: RematchSeriesState? = nil,
    p1ReportCard: WirePlayerReportCard? = nil,
    p2ReportCard: WirePlayerReportCard? = nil,
    p1PartyId: String? = nil,
    p2PartyId: String? = nil,
    matchOrigin: MatchOrigin = .publicQueue,
    p1ElectionBanner: WireMatchElectionBanner? = nil,
    p2ElectionBanner: WireMatchElectionBanner? = nil,
    rematchP1Bases: CategoryBaseProfile? = nil,
    rematchP2Bases: CategoryBaseProfile? = nil,
    rematchP1PartyBases: CategoryBaseProfile? = nil,
    rematchP2PartyBases: CategoryBaseProfile? = nil
  ) {
    self.p1UserId = p1UserId
    self.p2UserId = p2UserId
    self.p1ComputerDifficulty = p1ComputerDifficulty
    self.p2ComputerDifficulty = p2ComputerDifficulty
    self.p1Look = p1Look
    self.p2Look = p2Look
    self.p1Username = p1Username
    self.p2Username = p2Username
    self.stageHostSeat = stageHostSeat
    self.p1StageLook = p1StageLook
    self.p2StageLook = p2StageLook
    self.series = series
    self.p1ReportCard = p1ReportCard
    self.p2ReportCard = p2ReportCard
    self.p1PartyId = p1PartyId
    self.p2PartyId = p2PartyId
    self.matchOrigin = matchOrigin
    self.p1ElectionBanner = p1ElectionBanner
    self.p2ElectionBanner = p2ElectionBanner
    self.rematchP1Bases = rematchP1Bases
    self.rematchP2Bases = rematchP2Bases
    self.rematchP1PartyBases = rematchP1PartyBases
    self.rematchP2PartyBases = rematchP2PartyBases
  }

  public var isComputerMatch: Bool {
    p1ComputerDifficulty != nil || p2ComputerDifficulty != nil
  }

  func seat(of userId: UUID) -> PlayerSeat? {
    if p1UserId == userId { return .playerOne }
    if p2UserId == userId { return .playerTwo }
    return nil
  }

  func userId(for seat: PlayerSeat) -> UUID? {
    seat == .playerOne ? p1UserId : p2UserId
  }

  func computerDifficulty(for seat: PlayerSeat) -> ComputerMatchDifficulty? {
    seat == .playerOne ? p1ComputerDifficulty : p2ComputerDifficulty
  }

  func look(for seat: PlayerSeat) -> CandidateLook {
    seat == .playerOne ? p1Look : p2Look
  }

  func stageLook(for seat: PlayerSeat) -> StageLook {
    seat == .playerOne ? p1StageLook : p2StageLook
  }

  func username(for seat: PlayerSeat) -> String? {
    seat == .playerOne ? p1Username : p2Username
  }

  func reportCard(for seat: PlayerSeat) -> WirePlayerReportCard? {
    seat == .playerOne ? p1ReportCard : p2ReportCard
  }

  func electionBanner(for seat: PlayerSeat) -> WireMatchElectionBanner? {
    seat == .playerOne ? p1ElectionBanner : p2ElectionBanner
  }
}

/// The open turn's window as Postgres recorded it, with the clock reading it is relative to.
public struct StoredTurnWindow: Sendable {
  public var txnNow: Date
  public var openedAt: Date
  public var deadlineAt: Date

  public init(txnNow: Date, openedAt: Date, deadlineAt: Date) {
    self.txnNow = txnNow
    self.openedAt = openedAt
    self.deadlineAt = deadlineAt
  }
}

/// How a room tells its registry that it is done.
public struct RoomLifecycle: Sendable {
  let finished: @Sendable (_ matchId: UUID) async -> Void
  let evicted: @Sendable (_ matchId: UUID, _ epoch: Int) async -> Void

  public init(
    finished: @escaping @Sendable (_ matchId: UUID) async -> Void,
    evicted: @escaping @Sendable (_ matchId: UUID, _ epoch: Int) async -> Void
  ) {
    self.finished = finished
    self.evicted = evicted
  }
}

/// One step of a room's outbox: at most one write, then the messages that depend on it.
private struct RoomEffect: Sendable {
  enum Write: Sendable {
    case firstPick(FirstPickWrite)
    case resolve(TurnResolutionWrite)
    case quit(QuitForfeitWrite)
  }

  /// Bound to the channel that held the seat when the message was made. A later connection starts
  /// from its own snapshot and must not hear about anything before it.
  struct Delivery: Sendable {
    let seat: PlayerSeat
    let channel: any OutboundChannel
    let message: ServerMessage
  }

  var write: Write?
  var deliveries: [Delivery]
  var endsMatch = false
}

/// Runs one live match.
///
/// Postgres is the source of truth and this actor its cache. Every event is reduced and assigned to
/// `state` before anything suspends, then queued as one `RoomEffect`; a single drain task commits
/// each write before it sends the messages that depend on it. If a write cannot be made the room
/// stops instead of rolling back, and the next reconnect rebuilds the match from Postgres.
public actor MatchRoomActor<C: Clock> where C.Duration == Duration {
  public nonisolated let matchId: UUID
  public nonisolated let roomEpoch: Int
  public nonisolated let seats: RoomSeats

  private let store: any MatchStore
  private let clock: C
  private let lifecycle: RoomLifecycle
  private let logger: Logger
  private let rematchCoordinator: RematchCoordinatorActor<C>?
  private let revealMs: Int
  private let graceMs: Int
  private let limitMs: Int
  private let matchStartedAt: Date
  private let attachedFastForwardGrace: Duration

  private var state: MatchState
  private var computerRNG = SystemRandomNumberGenerator()
  /// Estimated when a turn resolves, then corrected by the stored window once its write commits.
  private var openedAtInstant: C.Instant
  private var deadlineAtInstant: C.Instant
  private var pendingLatency: [PlayerSeat: Int] = [:]
  private var seatChannels: [PlayerSeat: any OutboundChannel] = [:]
  private var outbox: [RoomEffect] = []
  private var drainTask: Task<Void, Never>?
  private var timerTask: Task<Void, Never>?
  /// The pause before a failed write is tried again. Cancelled when the room closes.
  private var retryPause: Task<Void, Never>?
  private var isStopped = false
  private var isShuttingDown = false

  /// A new match passes both `seatChannels` here, so a reconnect that reaches the room before
  /// `open` replaces a seat's connection instead of being overwritten by it.
  public init(
    matchId: UUID, roomEpoch: Int, state: MatchState, seats: RoomSeats, revealMs: Int, graceMs: Int,
    turnTimeLimitMs: Int, window: StoredTurnWindow, matchStartedAt: Date? = nil,
    store: any MatchStore, clock: C,
    lifecycle: RoomLifecycle, logger: Logger,
    seatChannels: [PlayerSeat: any OutboundChannel] = [:],
    rematchCoordinator: RematchCoordinatorActor<C>? = nil,
    attachedFastForwardGrace: Duration = .seconds(3)
  ) {
    self.matchId = matchId
    self.roomEpoch = roomEpoch
    self.state = state
    self.seats = seats
    self.revealMs = revealMs
    self.graceMs = graceMs
    limitMs = turnTimeLimitMs
    self.matchStartedAt = matchStartedAt ?? window.txnNow
    self.attachedFastForwardGrace = attachedFastForwardGrace
    self.store = store
    self.clock = clock
    self.lifecycle = lifecycle
    self.logger = logger
    self.seatChannels = seatChannels
    self.rematchCoordinator = rematchCoordinator
    (openedAtInstant, deadlineAtInstant) = Self.anchor(window, at: clock.now)
  }

  // MARK: - Opening

  /// Sends `matchFound` to the seated players and starts turn 0. A player may act as soon as it
  /// arrives, so the room must already be findable. Returns once the messages are handed over.
  public func open() async {
    let timer = timerSnapshot(at: clock.now)
    enqueue(
      deliveries: PlayerSeat.allCases.compactMap { seat in
        delivery(
          to: seat,
          .matchFound(MatchFound(setup: setup(for: seat), progress: progress(for: seat, timer))))
      })
    scheduleTimer()
    maybeSubmitComputerMoveIfNeeded()
    await drainTask?.value
  }

  /// Starts the open turn's timer after a takeover. Players attach as they reconnect.
  public func resume() {
    scheduleTimer()
    maybeSubmitComputerMoveIfNeeded(allowFastForward: false)
  }

  // MARK: - Moves

  public func submitMove(seat: PlayerSeat, turnIndex: Int, ideology: Ideology, clientSeq: Int) {
    guard !isStopped, !isShuttingDown else { return }
    let resolution: TurnResolution?
    do {
      let step = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: seat, turnIndex: turnIndex, ideology: ideology))
      state = step.state
      resolution = step.resolution
    } catch {
      // Proof of active presence: if an absent seat in fast-forward sends a stale/out-of-window
      // move, clear fast-forward so they get the full turn timer.
      switch error {
      case .staleTurn, .ideologyOutOfRange:
        clearFastForwardIfReturned(seat: seat)
      case .alreadySubmitted, .matchFinished:
        break
      }
      let rejection = Self.rejection(error, turnIndex: turnIndex, clientSeq: clientSeq)
      return enqueue(deliveries: [delivery(to: seat, .moveRejected(rejection))])
    }

    let latencyMs = max(0, openedAtInstant.duration(to: clock.now).wholeMilliseconds)
    pendingLatency[seat] = latencyMs
    let accepted = delivery(
      to: seat, .moveAccepted(MoveAck(turnIndex: turnIndex, clientSeq: clientSeq)))
    if let resolution {
      turnResolved(resolution, after: accepted)
    } else if MatchReducer.shouldFastForwardResolve(state: state) {
      let absentSeat = seat.opponent
      if seatChannels[absentSeat] == nil {
        // Detached/disconnected absent rival: fast-forward immediately (0ms stall) before any await!
        do {
          let ffStep = try MatchReducer.reduce(
            state: state, event: .turnTimedOut(turnIndex: turnIndex))
          state = ffStep.state
          if let ffResolution = ffStep.resolution {
            turnResolved(ffResolution, after: accepted)
            return
          }
        } catch {
          logger.error("Fast-forward resolution failed on turn \(turnIndex): \(error)")
        }
      } else {
        // Socket still attached: give a real post-open grace window before fast-forwarding so a
        // player watching their screen is never locked out before reveal finishes.
        let graceDeadline = max(clock.now, openedAtInstant.advanced(by: attachedFastForwardGrace))
        if graceDeadline < deadlineAtInstant {
          scheduleTimer(until: graceDeadline)
        }
      }
      enqueue(
        write: .firstPick(
          FirstPickWrite(
            matchId: matchId, roomEpoch: roomEpoch, turnIndex: turnIndex, seat: seat,
            move: ideology, latencyMs: latencyMs)),
        deliveries: [
          accepted, delivery(to: seat.opponent, .opponentLocked(TurnRef(turnIndex: turnIndex))),
        ])
    } else {
      enqueue(
        write: .firstPick(
          FirstPickWrite(
            matchId: matchId, roomEpoch: roomEpoch, turnIndex: turnIndex, seat: seat,
            move: ideology, latencyMs: latencyMs)),
        deliveries: [
          accepted, delivery(to: seat.opponent, .opponentLocked(TurnRef(turnIndex: turnIndex))),
        ])
    }
  }

  /// Picks and submits the server-hosted computer's move synchronously using strictly public
  /// information (`state.visibleState(for: .playerTwo)`), before the human even picks (§4.5 #5).
  private func maybeSubmitComputerMoveIfNeeded(allowFastForward: Bool = true) {
    guard !isStopped, !isShuttingDown,
      let difficulty = seats.p2ComputerDifficulty,
      let turnIndex = state.currentTurnIndex,
      state.pendingP2Move == nil
    else { return }

    let visible = state.visibleState(for: .playerTwo)
    let move = RatingSystem.choosePublicComputerMove(
      difficulty: difficulty,
      visibleState: visible,
      rules: state.rules,
      using: &computerRNG
    )
    do {
      let step = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: move))
      state = step.state
      pendingLatency[.playerTwo] = 0
      if let resolution = step.resolution {
        turnResolved(resolution, after: nil)
      } else if allowFastForward, MatchReducer.shouldFastForwardResolve(state: state),
        seatChannels[.playerOne] == nil
      {
        // Detached absent human in a computer match: fast-forward resolve immediately so
        // abandoned computer matches never stall season rollover.
        let ffStep = try MatchReducer.reduce(
          state: state, event: .turnTimedOut(turnIndex: turnIndex))
        state = ffStep.state
        if let ffResolution = ffStep.resolution {
          turnResolved(ffResolution, after: nil)
          return
        }
      } else {
        enqueue(
          write: .firstPick(
            FirstPickWrite(
              matchId: matchId, roomEpoch: roomEpoch, turnIndex: turnIndex, seat: .playerTwo,
              move: move, latencyMs: 0)),
          deliveries: [
            delivery(to: .playerOne, .opponentLocked(TurnRef(turnIndex: turnIndex)))
          ])
      }
    } catch {
      logger.error("Computer move submission failed on turn \(turnIndex): \(error)")
    }
  }

  func turnTimedOut(turnIndex: Int) {
    guard !isStopped, !isShuttingDown else { return }
    do {
      let step = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: turnIndex))
      state = step.state
      if let resolution = step.resolution { turnResolved(resolution, after: nil) }
    } catch {
      // The turn resolved while this timer was already waking up.
      logger.debug("Ignored the timer for turn \(turnIndex): \(error)")
    }
  }

  public func quitMatch(seat: PlayerSeat) {
    guard !isStopped, !isShuttingDown, let turnIndex = state.currentTurnIndex else {
      // The ending is already on its way to the client, or its socket is closing.
      return
    }
    do {
      state = try MatchReducer.reduce(
        state: state, event: .forfeit(seat: seat, turnIndex: turnIndex)
      ).state
    } catch {
      return logger.error("The reducer refused a quit on the open turn: \(error)")
    }
    cancelTimer()
    enqueue(
      write: .quit(QuitForfeitWrite(matchId: matchId, roomEpoch: roomEpoch, quitter: seat)),
      deliveries: matchFinishedDeliveries(), endsMatch: true)
  }

  /// Quits the match on behalf of `seat` and waits until the forfeit write commits and broadcasts.
  public func forfeitQuitAndWait(seat: PlayerSeat) async {
    quitMatch(seat: seat)
    while let drainTask { await drainTask.value }
  }

  private func turnResolved(_ resolution: TurnResolution, after accepted: RoomEffect.Delivery?) {
    cancelTimer()
    let write = TurnResolutionWrite(
      matchId: matchId, roomEpoch: roomEpoch, resolution: resolution,
      p1LatencyMs: pendingLatency[.playerOne], p2LatencyMs: pendingLatency[.playerTwo],
      continuation: continuation)
    pendingLatency = [:]

    // The stored window arrives with the receipt. Until then picks and snapshots for the next turn
    // must not be measured against the turn that just ended.
    openedAtInstant = clock.now.advanced(by: .milliseconds(revealMs))
    deadlineAtInstant = openedAtInstant.advanced(by: .milliseconds(limitMs + graceMs))
    let timer = state.currentTurnIndex.map {
      WireTurnTimer(turnIndex: $0, opensInMs: revealMs, remainingMs: limitMs, limitMs: limitMs)
    }
    let resolved = PlayerSeat.allCases.map { seat in
      delivery(
        to: seat,
        .turnResolved(
          TurnResolved(
            result: WireProjector.turnResult(resolution, for: seat),
            progress: progress(for: seat, timer))))
    }
    enqueue(
      write: .resolve(write), deliveries: [accepted] + resolved + matchFinishedDeliveries(),
      endsMatch: state.isFinished)
    if !state.isFinished {
      maybeSubmitComputerMoveIfNeeded()
    }
  }

  private var continuation: TurnResolutionWrite.Continuation {
    if let next = NextTurnInput(
      state: state, revealMs: revealMs, graceMs: graceMs, turnTimeLimitMs: limitMs)
    {
      return .nextTurn(next)
    }
    guard case .finished(let outcome) = state.phase else {
      preconditionFailure("a match is either awaiting moves or finished")
    }
    return .finish(MatchFinishInput(outcome: outcome, endReason: state.endReason ?? .completed))
  }

  private static func rejection(
    _ error: MatchError, turnIndex: Int, clientSeq: Int
  ) -> MoveRejection {
    var allowed: [Ideology]?
    let reason: MoveRejectionReason
    switch error {
    case .matchFinished: reason = .matchFinished
    case .alreadySubmitted: reason = .alreadySubmitted
    case .staleTurn: reason = .staleTurn
    case .ideologyOutOfRange(_, _, let options):
      reason = .outOfWindow
      allowed = options
    }
    return MoveRejection(
      turnIndex: turnIndex, clientSeq: clientSeq, reason: reason, allowed: allowed)
  }

  // MARK: - Connections

  /// Seats a connection, closing the one it replaces. Its first match message is a full snapshot.
  public func attach(seat: PlayerSeat, channel: any OutboundChannel) async {
    guard !isStopped, !isShuttingDown else { return await channel.close(code: .roomMoved) }
    // v4: if the reconnecting player was in fast-forward absence, clear fast-forward synchronously
    // and restore the full turn timer BEFORE enqueuing the snapshot.
    clearFastForwardIfReturned(seat: seat)
    let previous = seatChannels.updateValue(channel, forKey: seat)
    let opponentIsConnected = seats.isComputerMatch || seatChannels[seat.opponent] != nil
    enqueue(deliveries: [
      snapshot(for: seat),
      delivery(to: seat, .opponentPresence(Presence(isConnected: opponentIsConnected))),
      delivery(to: seat.opponent, .opponentPresence(Presence(isConnected: true))),
    ])
    if seats.matchOrigin == .friendMatch {
      do {
        try await store.markSeatJoined(matchId: matchId, roomEpoch: roomEpoch, seat: seat)
      } catch {
        logger.error(
          "Could not mark seat \(seat) joined for friend match \(matchId): \(String(reflecting: error))"
        )
      }
    }
    if let previous, previous.id != channel.id {
      await previous.close(code: .sessionReplaced)
    }
  }

  /// Ignored when a newer connection already holds the seat.
  public func detach(seat: PlayerSeat, connectionId: UUID) {
    guard isAttached(seat: seat, connectionId: connectionId) else { return }
    seatChannels[seat] = nil
    enqueue(deliveries: [
      delivery(to: seat.opponent, .opponentPresence(Presence(isConnected: false)))
    ])
  }

  public func isAttached(seat: PlayerSeat, connectionId: UUID) -> Bool {
    seatChannels[seat]?.id == connectionId
  }

  public func requestSnapshot(seat: PlayerSeat) {
    clearFastForwardIfReturned(seat: seat)
    enqueue(deliveries: [snapshot(for: seat)])
  }

  private func clearFastForwardIfReturned(seat: PlayerSeat) {
    guard state.isFastForwardAutoPick(for: seat), let currentTurn = state.currentTurnIndex else {
      return
    }
    if let step = try? MatchReducer.reduce(
      state: state, event: .playerReturned(seat: seat, turnIndex: currentTurn))
    {
      state = step.state
      scheduleTimer()
    }
  }

  // MARK: - Stopping

  /// Another server took the match over.
  public func handleExternalEpochNotice(epoch: Int) async {
    guard epoch > roomEpoch else { return }
    await stop()
  }

  /// Gives each queued write one try, sends what depends on it, then closes the sockets.
  public func drainForShutdown() async {
    isShuttingDown = true
    cancelTimer()
    retryPause?.cancel()
    while let drainTask { await drainTask.value }
    await stop()
  }

  /// Closes the sockets now, without waiting for a write in flight. Nothing it would have
  /// acknowledged goes out; the next reconnect rebuilds the match from whatever was committed.
  func stop() async {
    guard !isStopped else { return }
    isStopped = true
    cancelTimer()
    retryPause?.cancel()
    outbox = []
    let channels = Array(seatChannels.values)
    seatChannels = [:]
    for channel in channels { await channel.close(code: .roomMoved) }
    await lifecycle.evicted(matchId, roomEpoch)
  }

  // MARK: - Outbox

  private func enqueue(
    write: RoomEffect.Write? = nil, deliveries: [RoomEffect.Delivery?], endsMatch: Bool = false
  ) {
    guard !isStopped else { return }
    outbox.append(
      RoomEffect(write: write, deliveries: deliveries.compactMap(\.self), endsMatch: endsMatch))
    if drainTask == nil { drainTask = Task { await drain() } }
  }

  private func drain() async {
    while !isStopped, !outbox.isEmpty {
      let effect = outbox.removeFirst()
      var ratingChanges: MatchRatingChanges?
      if let write = effect.write {
        do {
          ratingChanges = try await commit(write)
        } catch {
          // If a final match write actually committed in Postgres under THIS exact roomEpoch and
          // only the reply/ack was lost (so retry saw `fencedOut` because status is already
          // `finished`), verify epoch, endReason, turn count, and final scores match before
          // recovering the persisted result. If another server took over (different epoch or
          // outcome details), stop cleanly so clients reconnect to the authoritative outcome.
          if effect.endsMatch,
            case .finished(let localOutcome) = state.phase,
            let stored = try? await store.loadMatch(matchId: matchId),
            stored.status == .finished,
            stored.roomEpoch == roomEpoch,
            stored.outcome == localOutcome,
            stored.endReason == state.endReason,
            stored.turns.count == state.history.count,
            let p1 = stored.players.first(where: { $0.seat == .playerOne }),
            let p2 = stored.players.first(where: { $0.seat == .playerTwo }),
            p1.halfPoints == state.p1HalfPoints,
            p2.halfPoints == state.p2HalfPoints
          {
            let p1Change: WireRatingChange? =
              if let b1 = p1.eloBefore, let a1 = p1.eloAfter {
                WireRatingChange(before: b1, after: a1)
              } else { nil }
            let p2Change: WireRatingChange? =
              if let b2 = p2.eloBefore, let a2 = p2.eloAfter {
                WireRatingChange(before: b2, after: a2)
              } else { nil }
            let wireContext = stored.electionContext.wireContext(origin: stored.matchOrigin)
            let friendBps: Int? =
              stored.matchOrigin == .friendMatch ? stored.friendEfficiencyBps : nil
            let p1Election: WireMatchElectionResult? =
              if let delta = p1.partyVotesDelta,
                let total = p1.seasonPartyVotesTotal,
                let effective = p1.seasonEffectiveVotes
              {
                WireMatchElectionResult(
                  context: wireContext,
                  yourPartyVotesDelta: delta,
                  yourPartyVotesTotal: total,
                  yourEffectiveVotes: effective,
                  friendEfficiencyBps: friendBps
                )
              } else { nil }
            let p2Election: WireMatchElectionResult? =
              if let delta = p2.partyVotesDelta,
                let total = p2.seasonPartyVotesTotal,
                let effective = p2.seasonEffectiveVotes
              {
                WireMatchElectionResult(
                  context: wireContext,
                  yourPartyVotesDelta: delta,
                  yourPartyVotesTotal: total,
                  yourEffectiveVotes: effective,
                  friendEfficiencyBps: friendBps
                )
              } else { nil }
            if let p1Change, let p2Change {
              ratingChanges = MatchRatingChanges(
                playerOne: p1Change,
                playerTwo: p2Change,
                p1ElectionResult: p1Election,
                p2ElectionResult: p2Election
              )
            } else if stored.isComputerMatch, let p1Change {
              ratingChanges = MatchRatingChanges(
                playerOne: p1Change,
                playerTwo: WireRatingChange(before: 0, after: 0)
              )
            } else if stored.isComputerMatch, let p2Change {
              ratingChanges = MatchRatingChanges(
                playerOne: WireRatingChange(before: 0, after: 0),
                playerTwo: p2Change
              )
            }
            logger.warning(
              "Recovered committed final match result for \(matchId) at epoch \(roomEpoch) after write error: \(String(reflecting: error))"
            )
          } else {
            logger.error("Match \(matchId) stopped on a failed write: \(String(reflecting: error))")
            await stop()
            break
          }
        }
        // Another server may have taken over while the write was in flight.
        guard !isStopped else { break }
      }
      var rematchWindowMs: Int?
      var nextStage: RematchStage?
      if effect.endsMatch, !seats.isComputerMatch, seats.matchOrigin != .friendMatch,
        state.endReason == .completed,
        case .finished(let outcome) = state.phase,
        let p1Id = seats.p1UserId, let p2Id = seats.p2UserId,
        let p1Channel = seatChannels[.playerOne], let p2Channel = seatChannels[.playerTwo],
        let rematchCoordinator
      {
        let currentSeries =
          seats.series ?? RematchSeriesState.start(seriesId: matchId.uuidString.lowercased())
        let playedPromptIds = state.history.compactMap { $0.prompt?.id }
        let playedCategories = state.schedule.blocks.map(\.category)
        if let nextSeries = currentSeries.advancing(
          after: outcome,
          endReason: .completed,
          playedPromptIds: playedPromptIds,
          playedCategories: playedCategories,
          isComputerMatch: false
        ) {
          let blocked = (try? await store.areUsersBlocked(p1Id, p2Id)) ?? true
          let priorSeries =
            (try? await store.countPriorRatedSeriesLast24h(
              between: p1Id, and: p2Id,
              excludingSeriesId: UUID(uuidString: currentSeries.seriesId))) ?? 1
          let p1QueueInfo = try? await store.loadUserQueueInfo(userId: p1Id)
          let p2QueueInfo = try? await store.loadUserQueueInfo(userId: p2Id)
          let p1ConsentContinuous =
            p1QueueInfo?.consentVersion == GameWire.currentConsentVersion
            && (p1QueueInfo?.consentAt.map { $0 <= matchStartedAt } ?? true)
          let p2ConsentContinuous =
            p2QueueInfo?.consentVersion == GameWire.currentConsentVersion
            && (p2QueueInfo?.consentAt.map { $0 <= matchStartedAt } ?? true)
          let bothConsented = p1ConsentContinuous && p2ConsentContinuous
          if !blocked && priorSeries == 0 && bothConsented {
            let p1FullBases = seats.rematchP1Bases
            let p2FullBases = seats.rematchP2Bases
            let p1HasFullSeven =
              p1FullBases.map { $0.bases.count == TopicCategory.allCases.count } ?? false
            let p2HasFullSeven =
              p2FullBases.map { $0.bases.count == TopicCategory.allCases.count } ?? false
            let p1Snap = RematchCoordinatorActor<C>.SeatSnapshot(
              userId: p1Id, username: seats.p1Username,
              bases: p1HasFullSeven ? (p1FullBases ?? state.p1Bases) : state.p1Bases,
              look: seats.p1Look, stageLook: seats.p1StageLook, channel: p1Channel,
              partyId: seats.p1PartyId ?? state.p1PartyId,
              partyBases: p1HasFullSeven
                ? (seats.rematchP1PartyBases ?? state.p1PartyBases) : state.p1PartyBases,
              hasFullSevenBases: p1HasFullSeven)
            let p2Snap = RematchCoordinatorActor<C>.SeatSnapshot(
              userId: p2Id, username: seats.p2Username,
              bases: p2HasFullSeven ? (p2FullBases ?? state.p2Bases) : state.p2Bases,
              look: seats.p2Look, stageLook: seats.p2StageLook, channel: p2Channel,
              partyId: seats.p2PartyId ?? state.p2PartyId,
              partyBases: p2HasFullSeven
                ? (seats.rematchP2PartyBases ?? state.p2PartyBases) : state.p2PartyBases,
              hasFullSevenBases: p2HasFullSeven)
            if let windowMs = await rematchCoordinator.openWindow(
              matchId: matchId, rules: state.rules, nextSeries: nextSeries,
              p1: p1Snap, p2: p2Snap)
            {
              rematchWindowMs = windowMs
              nextStage = nextSeries.stage
            }
          }
        }
      }

      var postMatchSeries: RematchSeriesState?
      if effect.endsMatch, !seats.isComputerMatch, case .finished(let outcome) = state.phase {
        let baseSeries =
          seats.series ?? RematchSeriesState.start(seriesId: matchId.uuidString.lowercased())
        var p1Wins = baseSeries.p1Wins
        var p2Wins = baseSeries.p2Wins
        var draws = baseSeries.draws
        switch outcome {
        case .winner(.playerOne): p1Wins += 1
        case .winner(.playerTwo): p2Wins += 1
        case .draw: draws += 1
        }
        postMatchSeries = RematchSeriesState(
          seriesId: baseSeries.seriesId,
          gameNumber: baseSeries.gameNumber,
          p1Wins: p1Wins,
          p2Wins: p2Wins,
          draws: draws,
          usedPromptIds: baseSeries.usedPromptIds
        )
      }

      for delivery in effect.deliveries {
        let message: ServerMessage
        if case .matchFinished(let finished) = delivery.message {
          let seriesForSeat: WireRematchSeries? =
            postMatchSeries.map {
              WireRematchSeries(from: $0.visible(for: delivery.seat, nextStage: nextStage))
            } ?? finished.series
          message = .matchFinished(
            MatchFinished(
              outcome: finished.outcome,
              reason: finished.reason,
              forfeitedBy: finished.forfeitedBy,
              yourTotalHalfPoints: finished.yourTotalHalfPoints,
              opponentTotalHalfPoints: finished.opponentTotalHalfPoints,
              yourRating: ratingChanges?.rating(for: delivery.seat) ?? finished.yourRating,
              series: seriesForSeat,
              rematchWindowMs: rematchWindowMs,
              opponentIsComputer: seats.isComputerMatch ? true : nil,
              electionResult: ratingChanges?.electionResult(for: delivery.seat)
                ?? finished.electionResult
            )
          )
        } else {
          message = delivery.message
        }
        await delivery.channel.send(message, matchId: matchId)
      }
      if effect.endsMatch { await lifecycle.finished(matchId) }
    }
    drainTask = nil
  }

  private func commit(_ write: RoomEffect.Write) async throws -> MatchRatingChanges? {
    var delays: [Duration] = [.milliseconds(100), .milliseconds(400)]
    while true {
      do {
        switch write {
        case .firstPick(let write):
          try await store.recordFirstPick(write)
          return nil
        case .quit(let write):
          return try await store.recordQuitForfeit(write)
        case .resolve(let write):
          let receipt = try await store.resolveTurn(write)
          turnOpened(receipt, after: write)
          return receipt.ratingChanges
        }
      } catch let error as MatchStoreError {
        // The store answered, fenced out or otherwise; asking again cannot change that.
        throw error
      } catch {
        guard !delays.isEmpty, canRetry else { throw error }
        logger.warning("Will retry a write for \(matchId): \(String(reflecting: error))")
        await pause(for: delays.removeFirst())
        guard canRetry else { throw error }
      }
    }
  }

  /// A server that is shutting down has no time left to spend on retries.
  private var canRetry: Bool { !isStopped && !isShuttingDown }

  /// Its own task, so that closing the room can cut the wait short without cancelling a write.
  private func pause(for delay: Duration) async {
    let pause = Task { [clock] in
      do { try await clock.sleep(for: delay) } catch { return }
    }
    retryPause = pause
    await pause.value
    retryPause = nil
  }

  /// Moves the open turn onto its stored window.
  private func turnOpened(_ receipt: TurnResolutionReceipt, after write: TurnResolutionWrite) {
    guard let openedAt = receipt.nextOpenedAt, let deadlineAt = receipt.nextDeadlineAt,
      // Both players may already have picked again while this write was in flight.
      state.currentTurnIndex == write.resolution.turnIndex + 1
    else { return }
    (openedAtInstant, deadlineAtInstant) = Self.anchor(
      StoredTurnWindow(txnNow: receipt.txnNow, openedAt: openedAt, deadlineAt: deadlineAt),
      at: clock.now)
    scheduleTimer()
  }

  // MARK: - Timer

  /// Database times become offsets from the local clock, so the two never need to agree.
  private static func anchor(
    _ window: StoredTurnWindow, at now: C.Instant
  ) -> (openedAt: C.Instant, deadlineAt: C.Instant) {
    func instant(_ date: Date) -> C.Instant {
      let offsetMs = (date.timeIntervalSince(window.txnNow) * 1_000).rounded()
      return now.advanced(by: .milliseconds(Int(offsetMs)))
    }
    return (instant(window.openedAt), instant(window.deadlineAt))
  }

  /// What a client should show at `now`. The grace period is never shown.
  func timerSnapshot(at now: C.Instant) -> WireTurnTimer? {
    guard let turnIndex = state.currentTurnIndex else { return nil }
    guard now >= openedAtInstant else {
      return WireTurnTimer(
        turnIndex: turnIndex,
        opensInMs: max(1, now.duration(to: openedAtInstant).wholeMilliseconds),
        remainingMs: limitMs, limitMs: limitMs)
    }
    let closesAt = openedAtInstant.advanced(by: .milliseconds(limitMs))
    return WireTurnTimer(
      turnIndex: turnIndex, opensInMs: 0,
      remainingMs: max(0, now.duration(to: closesAt).wholeMilliseconds), limitMs: limitMs)
  }

  private func scheduleTimer(until target: C.Instant? = nil) {
    cancelTimer()
    guard !isStopped, !isShuttingDown, let turnIndex = state.currentTurnIndex else { return }
    let deadline = target ?? deadlineAtInstant
    timerTask = Task { [weak self, clock, deadline] in
      do { try await clock.sleep(until: deadline, tolerance: nil) } catch { return }
      await self?.turnTimedOut(turnIndex: turnIndex)
    }
  }

  private func cancelTimer() {
    timerTask?.cancel()
    timerTask = nil
  }

  // MARK: - Projection

  private func delivery(to seat: PlayerSeat, _ message: ServerMessage) -> RoomEffect.Delivery? {
    seatChannels[seat].map { RoomEffect.Delivery(seat: seat, channel: $0, message: message) }
  }

  private func snapshot(for seat: PlayerSeat) -> RoomEffect.Delivery? {
    delivery(
      to: seat,
      .matchSnapshot(
        MatchSnapshot(
          setup: setup(for: seat), progress: progress(for: seat, timerSnapshot(at: clock.now)),
          history: state.history.map { WireProjector.turnResult($0, for: seat) })))
  }

  private func matchFinishedDeliveries() -> [RoomEffect.Delivery?] {
    PlayerSeat.allCases.map { seat in
      WireProjector.matchFinished(
        state: state,
        seat: seat,
        series: seats.series.map { WireRematchSeries(from: $0.visible(for: seat)) },
        opponentIsComputer: seats.isComputerMatch ? true : nil
      ).flatMap {
        delivery(to: seat, .matchFinished($0))
      }
    }
  }

  private func setup(for seat: PlayerSeat) -> WireMatchSetup {
    let stage = seats.stageHostSeat.map { hostSeat in
      WireProjector.stage(
        hostSeat: hostSeat,
        p1Stage: seats.p1StageLook,
        p2Stage: seats.p2StageLook,
        viewer: seat
      )
    }
    let opponent = seat.opponent
    return WireProjector.setup(
      state: state, seat: seat, yourLook: seats.look(for: seat),
      opponentLook: seats.look(for: opponent),
      yourUsername: seats.username(for: seat),
      opponentUsername: seats.username(for: opponent),
      opponentUserId: seats.userId(for: opponent),
      stage: stage,
      opponentIsComputer: seats.isComputerMatch ? true : nil,
      opponentComputerDifficulty: seats.computerDifficulty(for: opponent)
        .map(WireComputerDifficulty.init(core:)),
      series: seats.series.map { WireRematchSeries(from: $0.visible(for: seat)) },
      opponentReportCard: seats.reportCard(for: opponent),
      opponentStageLook: seats.stageLook(for: opponent),
      electionBanner: seats.electionBanner(for: seat))
  }

  private func progress(for seat: PlayerSeat, _ timer: WireTurnTimer?) -> WireMatchProgress {
    WireProjector.progress(state: state, seat: seat, timer: timer)
  }
}
