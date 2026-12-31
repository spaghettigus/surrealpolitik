import Foundation
import GameCore
import GameWire
import Testing

@testable import App

/// Timeline of a fresh match: turn 0 opens at 6 s, its shown limit ends at 21 s, and its deadline
/// with grace is 21.75 s.
@Suite("Match room", .timeLimit(.minutes(1)))
struct MatchRoomTests {
  // MARK: - Moves

  @Test("Two concurrent picks from one seat store one and refuse the other")
  func duplicatePick() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()

    async let first: Void = match.room.submitMove(
      seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    async let second: Void = match.room.submitMove(
      seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 2)
    _ = await (first, second)
    try await gate.waitForArrivals(1)
    await gate.open()

    guard case .moveAccepted(let accepted) = try await match.p1.next(),
      case .moveRejected(let rejected) = try await match.p1.next()
    else { throw UnexpectedMessage() }
    #expect(rejected.reason == .alreadySubmitted)
    #expect(Set([accepted.clientSeq, rejected.clientSeq]) == [1, 2])
    let turns = try await engine.store.loadMatch(matchId: match.room.matchId).turns
    #expect(turns.map(\.p1Move) == [accepted.clientSeq == 1 ? .moderate : .liberal])
    #expect(try await match.p2.next() == .opponentLocked(TurnRef(turnIndex: 0)))
    #expect(await gate.arrivals == 1)
  }

  @Test("Both seats picking during one suspended write resolve the turn once")
  func simultaneousPicks() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()

    async let first: Void = match.room.submitMove(
      seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 1)
    async let second: Void = match.room.submitMove(
      seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    _ = await (first, second)
    await gate.open()

    for channel in [match.p1, match.p2] {
      _ = try await channel.next("turnResolved")
      #expect(await channel.count("moveAccepted") == 1)
      #expect(await channel.count("turnResolved") == 1)
    }
    let turns = try await engine.store.loadMatch(matchId: match.room.matchId).turns
    #expect(turns.map { $0.result != nil } == [true, false])
    #expect(turns[0].p1Move == .liberal)
    #expect(turns[0].p2Move == .moderate)
  }

  @Test("Nothing is acknowledged until its write has committed")
  func writeAhead() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()

    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 5)
    try await gate.waitForArrivals(1)
    #expect(await match.p1.count("moveAccepted") == 0)
    #expect(await match.p2.count("opponentLocked") == 0)
    #expect(
      try await engine.store.loadMatch(matchId: match.room.matchId).turns[0].p1Move == nil)

    await gate.releaseOne()
    #expect(try await match.p1.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 5)))
    #expect(
      try await engine.store.loadMatch(matchId: match.room.matchId).turns[0].p1Move == .liberal)

    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    try await gate.waitForArrivals(2)
    #expect(await match.p1.count("turnResolved") == 0)
    #expect(await match.p2.count("moveAccepted") == 0)
    await gate.open()
    #expect(try await match.p2.next("moveAccepted").type == "moveAccepted")
    #expect(try await match.p2.next().type == "turnResolved")
  }

  @Test("A pick outside the dial window is refused with the allowed ones")
  func outOfWindow() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical, clientSeq: 3)
    #expect(
      try await match.p1.next()
        == .moveRejected(
          MoveRejection(
            turnIndex: 0, clientSeq: 3, reason: .outOfWindow,
            allowed: Ideology.moderate.availableDialOptions)))
    #expect(
      try await engine.store.loadMatch(matchId: match.room.matchId).turns[0].p1Move == nil)
  }

  @Test("A player can act the moment matchFound reaches them")
  func actsOnMatchFound() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let connectionId = UUID()
    let seated = Recorder<Bool>()
    // What `ClientConnectionHandler` checks before it acts, run from inside the delivery.
    let eager = FakeOutboundChannel(
      id: connectionId,
      onSend: { [registry = engine.registry] message in
        guard message.type == "matchFound" else { return }
        guard let (room, seat) = await registry.seat(of: first),
          await room.isAttached(seat: seat, connectionId: connectionId)
        else { return await seated.record(false) }
        await seated.record(true)
        await room.submitMove(seat: seat, turnIndex: 0, ideology: .moderate, clientSeq: 1)
        await room.requestSnapshot(seat: seat)
      })
    func player(_ userId: UUID) -> NewMatchPlayer {
      NewMatchPlayer(
        userId: userId, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)
    }
    _ = try await engine.registry.createRoom(
      schedule: Fixtures.schedule, playerOne: player(first), playerTwo: player(second),
      looks: (.boarMagnate, .octopusDiva), channels: (eager, FakeOutboundChannel()))

    try await eventually { await seated.value != nil }
    try #require(await seated.value == true)
    #expect(try await eager.next("moveAccepted").type == "moveAccepted")
    #expect(try await eager.next("matchSnapshot").progress?.yourPendingMove == .moderate)
  }

  // MARK: - Timer

  @Test("A pick counts through the grace period, and a miss is scored when it ends")
  func lateMove() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    try await engine.clock.waitForSleeper(at: .milliseconds(21_750))
    engine.clock.advance(by: .milliseconds(21_749))
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    #expect(try await match.p1.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 1)))

    engine.clock.advance(by: .milliseconds(1))
    guard case .turnResolved(let resolved) = try await match.p2.next("turnResolved") else {
      throw UnexpectedMessage()
    }
    #expect(resolved.result.yourMove == nil)
    #expect(resolved.result.opponentMove == .moderate)
    #expect(
      resolved.result.opponentDeltaHalfPoints == RuleSet.standardOnline.missedTurnOpponentHalfPoints
    )
    #expect(resolved.progress.yourConsecutiveMisses == 1)

    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 9)
    #expect(
      try await match.p2.next()
        == .moveRejected(MoveRejection(turnIndex: 0, clientSeq: 9, reason: .staleTurn)))
  }

  @Test("The shown timer waits for the turn to open, then counts down without the grace period")
  func timerSemantics() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    func timer(opensInMs: Int, remainingMs: Int, turn: Int = 0) -> WireTurnTimer {
      WireTurnTimer(
        turnIndex: turn, opensInMs: opensInMs, remainingMs: remainingMs, limitMs: 15_000)
    }
    func snapshotTimer() async throws -> WireTurnTimer? {
      await match.room.requestSnapshot(seat: .playerOne)
      return try await match.p1.next("matchSnapshot").progress?.timer
    }

    #expect(
      await match.p1.sent[0].message.progress?.timer == timer(opensInMs: 6_000, remainingMs: 15_000)
    )
    engine.clock.advance(by: .milliseconds(5_999))
    #expect(try await snapshotTimer() == timer(opensInMs: 1, remainingMs: 15_000))
    engine.clock.advance(by: .milliseconds(1))
    #expect(try await snapshotTimer() == timer(opensInMs: 0, remainingMs: 15_000))
    engine.clock.advance(by: .seconds(4))
    #expect(try await snapshotTimer() == timer(opensInMs: 0, remainingMs: 11_000))
    engine.clock.advance(by: .milliseconds(11_500))
    #expect(try await snapshotTimer() == timer(opensInMs: 0, remainingMs: 0))

    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    let reveal = timer(opensInMs: 4_000, remainingMs: 15_000, turn: 1)
    #expect(try await match.p1.next("turnResolved").progress?.timer == reveal)
    #expect(try await snapshotTimer() == reveal)
    // 21.5 s + 4 s reveal + 15 s limit + 0.75 s grace.
    try await engine.clock.waitForSleeper(at: .milliseconds(41_250))
    #expect(engine.clock.deadlines == [.milliseconds(41_250)])
  }

  @Test("A snapshot taken while a resolution is being written shows the next turn's reveal")
  func timerDuringResolution() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.clock.advance(by: .seconds(10))
    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    let timer = await match.room.timerSnapshot(at: engine.clock.now)
    #expect(timer?.turnIndex == 1)
    #expect(timer?.opensInMs == 4_000)
    #expect(timer?.remainingMs == 15_000)
    await gate.open()
  }

  @Test("A late receipt for one turn does not set the clock of the turn after it")
  func receiptForPassedTurn() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.clock.advance(by: .seconds(10))
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    _ = try await match.p1.next("moveAccepted")
    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    try await gate.waitForArrivals(1)
    await match.room.submitMove(seat: .playerOne, turnIndex: 1, ideology: .moderate, clientSeq: 2)
    await match.room.submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate, clientSeq: 2)

    engine.clock.advance(by: .seconds(3))
    await gate.releaseOne()
    try await gate.waitForArrivals(2)
    // Turn 2 was projected at 10 s to open at 14 s; turn 1's receipt says 17 s.
    #expect(await match.room.timerSnapshot(at: engine.clock.now)?.opensInMs == 1_000)
    #expect(engine.clock.deadlines.isEmpty)
    await gate.open()
    try await engine.clock.waitForSleeper(at: .milliseconds(13_000 + 4_000 + 15_750))
  }

  @Test("Latency runs from the turn opening, and a pick during the reveal records zero")
  func latency() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.clock.advance(by: .seconds(2))
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    #expect(try await match.p1.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 1)))
    engine.clock.advance(by: .milliseconds(5_500))
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    _ = try await match.p2.next("turnResolved")

    let turn = try await engine.store.loadMatch(matchId: match.room.matchId).turns[0]
    #expect(turn.p1LatencyMs == 0)
    #expect(turn.p2LatencyMs == 1_500)
  }

  // MARK: - Fencing

  @Test("A write refused by the epoch fence closes the room without acknowledging it")
  func fencedWrite() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    _ = try await engine.store.takeoverMatch(
      matchId: match.room.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    #expect(try await match.p1.waitForClose() == .roomMoved)
    #expect(try await match.p2.waitForClose() == .roomMoved)
    #expect(await match.p1.count("moveAccepted") == 0)
    #expect(await match.p2.count("opponentLocked") == 0)
    try await eventually { await engine.registry.seat(of: match.p1User) == nil }
    try await eventually { engine.clock.deadlines.isEmpty }
  }

  @Test("Only a newer epoch notice stops a room, and it drops whatever was queued")
  func externalNotice() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    await engine.registry.handleRoomNotification(
      matchId: match.room.matchId, epoch: 1, ownerInstance: UUID())
    #expect(await match.p1.closeCodes.isEmpty)

    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    try await gate.waitForArrivals(1)
    await engine.registry.handleRoomNotification(
      matchId: match.room.matchId, epoch: 2, ownerInstance: UUID())
    #expect(await match.p1.closeCodes == [.roomMoved])
    #expect(await match.p2.closeCodes == [.roomMoved])
    #expect(await engine.registry.seat(of: match.p2User) == nil)
    await gate.open()
    await match.room.drainForShutdown()
    #expect(await match.p1.count("moveAccepted") == 0)
  }

  @Test("Reconciling stops a room whose takeover notice was missed")
  func reconcile() async throws {
    let engine = Engine()
    let (moved, kept) = (try await engine.startMatch(), try await engine.startMatch())
    _ = try await engine.store.takeoverMatch(
      matchId: moved.room.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
    await engine.registry.reconcile()
    #expect(await moved.p1.closeCodes == [.roomMoved])
    #expect(await kept.p1.closeCodes.isEmpty)
  }

  @Test("A dropped connection is retried after 100 ms, then after 400 ms")
  func retry() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.flaky.failNextWrites([ConnectionDropped(), ConnectionDropped()])
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    try await engine.clock.waitForSleeper(at: .milliseconds(100))
    engine.clock.advance(by: .milliseconds(100))
    try await engine.clock.waitForSleeper(at: .milliseconds(500))
    #expect(await match.p1.count("moveAccepted") == 0)
    engine.clock.advance(by: .milliseconds(400))
    #expect(try await match.p1.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 1)))
  }

  @Test("A write that keeps failing closes the room, and reconnecting rebuilds it from the store")
  func retriesExhausted() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.flaky.failNextWrites([ConnectionDropped(), ConnectionDropped(), ConnectionDropped()])
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    for deadline in [100, 500] {
      try await engine.clock.waitForSleeper(at: .milliseconds(deadline))
      engine.clock.advance(by: .milliseconds(deadline) - engine.clock.now.offset)
    }
    #expect(try await match.p1.waitForClose() == .roomMoved)
    #expect(await match.p1.count("moveAccepted") == 0)
    try await eventually { await engine.registry.seat(of: match.p1User) == nil }

    let channel = FakeOutboundChannel()
    await engine.registry.reattach(
      userId: match.p1User, to: match.room.matchId, channel: channel, clientSeq: nil)
    let progress = try #require(try await channel.next().progress)
    #expect(progress.yourPendingMove == nil)
    #expect(progress.timer?.opensInMs == 5_000)
  }

  @Test("Simultaneous reconnects share one takeover")
  func coalescedTakeover() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let matchId = try await engine.storedMatch(first, second)
    let gate = await engine.holdWrites()
    let rooms = Task {
      try await withThrowingTaskGroup(of: ObjectIdentifier.self) { group in
        for _ in 0..<8 {
          group.addTask {
            ObjectIdentifier(try await engine.registry.roomForReconnect(matchId: matchId))
          }
        }
        return try await group.reduce(into: Set()) { $0.insert($1) }
      }
    }
    try await gate.waitForArrivals(1)
    for _ in 0..<100 { await Task.yield() }
    await gate.open()
    #expect(try await rooms.value.count == 1)
    #expect(try await engine.store.loadMatch(matchId: matchId).roomEpoch == 2)
  }

  // MARK: - Connections

  @Test("A reconnecting player gets a snapshot first and the old socket is told why it closed")
  func reattach() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 1)
    try await gate.waitForArrivals(1)

    let newer = FakeOutboundChannel()
    await match.room.attach(seat: .playerTwo, channel: newer)
    #expect(await match.p2.closeCodes == [.sessionReplaced])
    #expect(await newer.sent.isEmpty)
    await gate.open()
    let envelope = try await newer.nextEnvelope()
    #expect(envelope.matchId == match.room.matchId)
    guard case .matchSnapshot(let snapshot) = envelope.message else { throw UnexpectedMessage() }
    #expect(snapshot.progress.opponentHasLocked)
    #expect(snapshot.progress.yourPendingMove == nil)
    #expect(snapshot.setup.opponentLook == .boarMagnate)
    #expect(snapshot.setup.yourLook == .octopusDiva)
    #expect(
      try await match.p1.next("opponentPresence") == .opponentPresence(.init(isConnected: true)))

    // The replaced socket's own disconnect must not clear the newer one.
    await match.room.detach(seat: .playerTwo, connectionId: match.p2.id)
    #expect(await match.room.isAttached(seat: .playerTwo, connectionId: newer.id))
    await match.room.detach(seat: .playerTwo, connectionId: newer.id)
    #expect(
      try await match.p1.next("opponentPresence") == .opponentPresence(.init(isConnected: false)))
    #expect(await newer.count("opponentLocked") == 0)
  }

  @Test("A reconnecting player is told whether the opponent is there", arguments: [true, false])
  func presenceOnReconnect(opponentConnected: Bool) async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    if !opponentConnected {
      await match.room.detach(seat: .playerOne, connectionId: match.p1.id)
    }
    let newer = FakeOutboundChannel()
    await match.room.attach(seat: .playerTwo, channel: newer)
    #expect(try await newer.next().type == "matchSnapshot")
    // A later message, so a missing presence fails here instead of hanging.
    await match.room.requestSnapshot(seat: .playerTwo)
    #expect(
      try await newer.next() == .opponentPresence(.init(isConnected: opponentConnected)))
  }

  @Test("Shutdown commits a pick in flight before closing the sockets")
  func shutdown() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 1)
    try await gate.waitForArrivals(1)
    let drain = Task { await engine.registry.drain() }
    try await eventually { engine.clock.deadlines.isEmpty }
    #expect(await match.p1.closeCodes.isEmpty)
    await gate.open()
    await drain.value
    #expect(await match.p1.count("moveAccepted") == 1)
    #expect(await match.p1.closeCodes == [.roomMoved])
    #expect(
      try await engine.store.loadMatch(matchId: match.room.matchId).turns[0].p1Move == .liberal)
    await #expect(throws: RoomRegistryError.draining) {
      try await engine.registry.roomForReconnect(matchId: match.room.matchId)
    }
  }

  // The clock never moves in the next two, so a retry that waited for it would hang them.

  @Test("Shutdown cuts short the wait before a retry")
  func shutdownDuringRetry() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    engine.flaky.failNextWrites([ConnectionDropped()])
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 1)
    try await engine.clock.waitForSleeper(at: .milliseconds(100))
    await engine.registry.drain()
    #expect(await match.p1.count("moveAccepted") == 0)
    #expect(await match.p1.closeCodes == [.roomMoved])
    #expect(engine.clock.deadlines.isEmpty)
  }

  @Test("A write that fails during shutdown is not retried")
  func noRetriesWhileDraining() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let gate = await engine.holdWrites()
    await match.room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal, clientSeq: 1)
    try await gate.waitForArrivals(1)
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    let drain = Task { await engine.registry.drain() }
    try await eventually { engine.clock.deadlines.isEmpty }
    engine.flaky.failNextWrites([ConnectionDropped()])
    await gate.open()
    await drain.value
    #expect(await match.p1.count("moveAccepted") == 1)
    #expect(await match.p1.count("turnResolved") == 0)
    #expect(await match.p2.closeCodes == [.roomMoved])
  }

  // MARK: - Matches that cannot be rebuilt

  /// A stored match whose first turn no replay can reach.
  private func corruptMatch(_ engine: Engine, _ user: UUID) async throws -> UUID {
    let matchId = try await engine.storedMatch(user, await engine.addUser())
    await engine.store.edit(matchId) { $0.turns[0].turnIndex = 5 }
    return matchId
  }

  @Test("Reconnecting to a match that cannot be rebuilt says so, and the player can queue again")
  func reattachToVoided() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let matchId = try await corruptMatch(engine, user)
    let channel = FakeOutboundChannel()
    await engine.registry.reattach(userId: user, to: matchId, channel: channel, clientSeq: nil)
    #expect(try await channel.next() == .error(WireError(code: .notInMatch)))
    #expect(await channel.closeCodes.isEmpty)
    await engine.join(user, on: channel)
    #expect(try await channel.next().type == "queueStatus")
  }

  @Test("The orphan sweep voids a corrupt match once and leaves a newer server's alone")
  func sweepVoids() async throws {
    let engine = Engine()
    let corrupt = try await corruptMatch(engine, await engine.addUser())
    let newer = try await engine.storedMatch(await engine.addUser(), await engine.addUser())
    await engine.store.edit(newer) {
      $0.rules = RuleSet(
        version: RuleSet.currentVersion + 1, turnTimeLimitMilliseconds: 15_000,
        forfeitAfterConsecutiveMisses: 2)
    }
    engine.clock.advance(by: .seconds(60))
    let sweep = OrphanSweep(
      store: engine.store, registry: engine.registry, clock: engine.clock, config: engine.config,
      logger: engine.logger)
    await sweep.start()
    try await engine.clock.waitForSleeper(at: .seconds(90))
    #expect(try await engine.store.loadMatch(matchId: corrupt).status == .voided)
    #expect(try await engine.store.loadMatch(matchId: newer).status == .inProgress)
    #expect(try await engine.store.findOrphanedMatches(slackSeconds: 30, limit: 10) == [newer])
    await sweep.stop()
  }

  // MARK: - Endings

  @Test("Two misses in a row forfeit the match", arguments: [false, true])
  func missedTurns(bothMiss: Bool) async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    for (turn, deadline) in [21_750, 41_500].enumerated() {
      try await engine.clock.waitForSleeper(at: .milliseconds(deadline))
      if !bothMiss {
        await match.room.submitMove(
          seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
        _ = try await match.p1.next("moveAccepted")
      }
      engine.clock.advance(by: .milliseconds(deadline) - engine.clock.now.offset)
      #expect(try await match.p1.next("turnResolved").type == "turnResolved")
    }
    guard case .matchFinished(let finished) = try await match.p1.next(),
      case .matchFinished(let opponent) = try await match.p2.next("matchFinished")
    else { throw UnexpectedMessage() }
    #expect(finished.outcome == (bothMiss ? .draw : .youWon))
    #expect(finished.reason == (bothMiss ? .doubleForfeit : .forfeitMissedTurns))
    #expect(finished.forfeitedBy == (bothMiss ? nil : .opponent))
    #expect(
      finished.yourRating
        == WireRatingChange(before: 1_200, after: bothMiss ? 1_200 : 1_212))
    #expect(opponent.outcome == (bothMiss ? .draw : .opponentWon))
    #expect(
      opponent.yourRating
        == WireRatingChange(before: 1_200, after: bothMiss ? 1_200 : 1_184))

    let stored = try await engine.store.loadMatch(matchId: match.room.matchId)
    #expect(stored.endReason == (bothMiss ? .doubleForfeit : .forfeitMissedTurns))
    #expect(stored.outcome == (bothMiss ? .draw : .winner(.playerOne)))
    try await eventually { await engine.registry.seat(of: match.p1User) == nil }
    #expect(await match.p1.closeCodes.isEmpty)
    #expect(engine.clock.deadlines.isEmpty)
  }

  @Test("Quitting forfeits at once and refuses later picks")
  func quit() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
    await match.room.quitMatch(seat: .playerOne)
    guard case .matchFinished(let mine) = try await match.p1.next("matchFinished"),
      case .matchFinished(let theirs) = try await match.p2.next("matchFinished")
    else { throw UnexpectedMessage() }
    #expect(mine.outcome == .opponentWon)
    #expect(mine.reason == .forfeitQuit)
    #expect(mine.forfeitedBy == .you)
    #expect(mine.yourRating == WireRatingChange(before: 1_200, after: 1_184))
    #expect(theirs.outcome == .youWon)
    #expect(theirs.yourRating == WireRatingChange(before: 1_200, after: 1_212))
    let stored = try await engine.store.loadMatch(matchId: match.room.matchId)
    #expect(stored.endReason == .forfeitQuit)
    try await eventually { await engine.registry.seat(of: match.p1User) == nil }
    #expect(stored.outcome == .winner(.playerTwo))

    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 2)
    #expect(
      try await match.p2.next()
        == .moveRejected(MoveRejection(turnIndex: 0, clientSeq: 2, reason: .matchFinished)))
    #expect(try await engine.store.findActiveMatch(for: match.p1User) == nil)
  }

  @Test("Normal match finish delivers seat-relative committed yourRating to both players")
  func normalFinishDeliversYourRating() async throws {
    let engine = Engine()
    let p1User = await engine.addUser(rating: 1_400)
    let p2User = await engine.addUser(rating: 1_200)
    let p1Channel = FakeOutboundChannel()
    let p2Channel = FakeOutboundChannel()
    let room = try await engine.registry.createRoom(
      rules: .legacyV3Online,
      schedule: Fixtures.schedule,
      playerOne: NewMatchPlayer(
        userId: p1User, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_400),
      playerTwo: NewMatchPlayer(
        userId: p2User, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200),
      looks: (.boarMagnate, .octopusDiva),
      channels: (p1Channel, p2Channel))
    _ = try await p1Channel.next("matchFound")
    _ = try await p2Channel.next("matchFound")

    // Play 9 turns where P1 wins turn 0 (moderate defeats conservative) and ties turns 1-8.
    for turn in 0..<9 {
      await room.submitMove(
        seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
      await room.submitMove(
        seat: .playerTwo, turnIndex: turn, ideology: turn == 0 ? .conservative : .moderate,
        clientSeq: turn + 1)
      _ = try await p1Channel.next("turnResolved")
      _ = try await p2Channel.next("turnResolved")
    }

    guard case .matchFinished(let p1Finished) = try await p1Channel.next("matchFinished"),
      case .matchFinished(let p2Finished) = try await p2Channel.next("matchFinished")
    else { throw UnexpectedMessage() }

    // 1400 beating 1200 on first match -> +7 (calibration dampener) / -8.
    #expect(p1Finished.outcome == .youWon)
    #expect(p1Finished.yourRating == WireRatingChange(before: 1_400, after: 1_407))
    #expect(p2Finished.outcome == .opponentWon)
    #expect(p2Finished.yourRating == WireRatingChange(before: 1_200, after: 1_192))
  }

  @Test("The orphan sweep takes over an abandoned match and lets the miss rules end it")
  func orphanSweep() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let matchId = try await engine.storedMatch(first, second)
    let sweep = OrphanSweep(
      store: engine.store, registry: engine.registry, clock: engine.clock, config: engine.config,
      logger: engine.logger)
    // The deadline is 21.75 s, so with 30 s of slack the match is an orphan after 51.75 s.
    engine.clock.advance(by: .seconds(51))
    await sweep.start()
    try await engine.clock.waitForSleeper(at: .seconds(81))
    #expect(try await engine.store.loadMatch(matchId: matchId).roomEpoch == 1)

    engine.clock.advance(by: .seconds(30))
    // Taken over at 81 s: 5 s to reconnect, 15 s limit, 0.75 s grace, then a second turn.
    try await engine.clock.waitForSleeper(at: .milliseconds(101_750))
    #expect(try await engine.store.loadMatch(matchId: matchId).roomEpoch == 2)
    engine.clock.advance(by: .milliseconds(20_750))
    try await engine.clock.waitForSleeper(at: .milliseconds(121_500))
    engine.clock.advance(by: .milliseconds(19_750))
    try await eventually {
      try await engine.store.loadMatch(matchId: matchId).status == .finished
    }
    #expect(try await engine.store.loadMatch(matchId: matchId).endReason == .doubleForfeit)
    await sweep.stop()
  }

  @Test("A takeover notice is read only in its exact form")
  func noticeFormat() throws {
    let (match, owner) = (UUID(), UUID())
    let notice = RoomNotice(
      payload: "\(match.uuidString.lowercased())|7|\(owner.uuidString.lowercased())")
    #expect(notice?.matchId == match)
    #expect(notice?.epoch == 7)
    #expect(notice?.owner == owner)
    for payload in ["", "\(match)|7", "\(match)|x|\(owner)", "\(match)|7|\(owner)|1"] {
      #expect(RoomNotice(payload: payload) == nil)
    }
  }
}

private actor Recorder<Value: Sendable> {
  private(set) var value: Value?

  func record(_ value: Value) {
    self.value = value
  }
}
