import GameCore
import Testing

private struct ManualClock: Clock {
  struct Instant: InstantProtocol {
    var offset: Duration

    func advanced(by duration: Duration) -> Instant {
      Instant(offset: offset + duration)
    }

    func duration(to other: Instant) -> Duration {
      other.offset - offset
    }

    static func < (lhs: Instant, rhs: Instant) -> Bool {
      lhs.offset < rhs.offset
    }
  }

  var now: Instant
  var minimumResolution: Duration = .milliseconds(1)

  func sleep(until deadline: Instant, tolerance: Duration?) async throws {}
}

@Suite("Timeouts, Missed Turns, and TurnTimer")
struct TimerAndTimeoutTests {
  @Test("One missed turn awards 2 half-points to the submitting player")
  func singleMissedTurn() throws {
    let initial = MatchState(p1Base: .radical, p2Base: .conservative)

    // P1 submits, P2 misses
    let (p1Only, _) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(
        seat: .playerOne, turnIndex: initial.currentTurnIndex ?? 0, ideology: .moderate)
    )
    let (afterP2Miss, res1) = try MatchReducer.reduce(
      state: p1Only, event: .turnTimedOut(turnIndex: p1Only.currentTurnIndex ?? 0))
    let r1 = try #require(res1)
    #expect(r1.p1Move == .moderate)
    #expect(r1.p2Move == nil)
    #expect(r1.p1DeltaHalfPoints == 2)
    #expect(r1.p2DeltaHalfPoints == 0)

    // P2 submits, P1 misses
    let (p2Only, _) = try MatchReducer.reduce(
      state: afterP2Miss,
      event: .submitMove(
        seat: .playerTwo, turnIndex: afterP2Miss.currentTurnIndex ?? 0, ideology: .radical)
    )
    let (_, res2) = try MatchReducer.reduce(
      state: p2Only, event: .turnTimedOut(turnIndex: p2Only.currentTurnIndex ?? 0))
    let r2 = try #require(res2)
    #expect(r2.p1Move == nil)
    #expect(r2.p2Move == .radical)
    #expect(r2.p1DeltaHalfPoints == 0)
    #expect(r2.p2DeltaHalfPoints == 2)
  }

  @Test("Both missing a turn scores 0 vs 0 and advances turn count into sudden death and draw")
  func bothMissAdvancesTurns() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal)
    for turn in 0..<5 {
      let (next, res) = try MatchReducer.reduce(
        state: state, event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0))
      let resolution = try #require(res)
      #expect(resolution.turnIndex == turn)
      #expect(resolution.p1Move == nil)
      #expect(resolution.p2Move == nil)
      #expect(resolution.p1DeltaHalfPoints == 0)
      #expect(resolution.p2DeltaHalfPoints == 0)
      state = next
    }
    #expect(state.phase == .awaitingMoves(turnIndex: 5, isSuddenDeath: true))

    for _ in 0..<3 {
      let (next, _) = try MatchReducer.reduce(
        state: state, event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0))
      state = next
    }
    #expect(state.phase == .finished(.draw))
  }

  @Test("TurnTimer with injected Clock respects offline nil and online 15s limit")
  func turnTimerWithManualClock() {
    let start = ManualClock.Instant(offset: .zero)
    var clock = ManualClock(now: start)

    // Offline rules never expire
    #expect(TurnTimer.remainingTime(startedAt: start, clock: clock, rules: .standardOffline) == nil)
    #expect(!TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOffline))
    clock.now = start.advanced(by: .seconds(1000))
    #expect(!TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOffline))

    // Online rules: 15s limit
    clock.now = start
    #expect(
      TurnTimer.remainingTime(startedAt: start, clock: clock, rules: .standardOnline)
        == .seconds(15))
    #expect(!TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOnline))

    clock.now = start.advanced(by: .seconds(10))
    #expect(
      TurnTimer.remainingTime(startedAt: start, clock: clock, rules: .standardOnline) == .seconds(5)
    )
    #expect(!TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOnline))

    clock.now = start.advanced(by: .seconds(14))
    #expect(!TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOnline))

    clock.now = start.advanced(by: .seconds(15))
    #expect(
      TurnTimer.remainingTime(startedAt: start, clock: clock, rules: .standardOnline) == .zero)
    #expect(TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOnline))

    clock.now = start.advanced(by: .seconds(20))
    #expect(
      TurnTimer.remainingTime(startedAt: start, clock: clock, rules: .standardOnline) == .zero)
    #expect(TurnTimer.isExpired(startedAt: start, clock: clock, rules: .standardOnline))
  }
}
