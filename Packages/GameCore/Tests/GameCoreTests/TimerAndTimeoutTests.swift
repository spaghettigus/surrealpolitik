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
  @Test("One missed turn awards 2 half-points and preserves the missing player's anchor")
  func singleMissedTurn() throws {
    let initial = MatchState(p1Base: .radical, p2Base: .conservative)
    #expect(initial.p1Anchor == .radical)
    #expect(initial.p2Anchor == .conservative)

    // P1 submits .liberal (in window), P2 misses
    let (p1Only, _) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(
        seat: .playerOne, turnIndex: initial.currentTurnIndex ?? 0, ideology: .liberal)
    )
    let (afterP2Miss, res1) = try MatchReducer.reduce(
      state: p1Only, event: .turnTimedOut(turnIndex: p1Only.currentTurnIndex ?? 0))
    let r1 = try #require(res1)
    #expect(r1.p1Move == .liberal)
    #expect(r1.p2Move == nil)
    #expect(r1.p1DeltaHalfPoints == 2)
    #expect(r1.p2DeltaHalfPoints == 0)
    #expect(r1.p1AnchorAfter == .liberal)
    #expect(r1.p2AnchorAfter == .conservative)
    #expect(afterP2Miss.p1Anchor == .liberal)
    #expect(afterP2Miss.p2Anchor == .conservative)

    // P2 submits .reactionary (in window from .conservative), P1 misses
    let (p2Only, _) = try MatchReducer.reduce(
      state: afterP2Miss,
      event: .submitMove(
        seat: .playerTwo, turnIndex: afterP2Miss.currentTurnIndex ?? 0, ideology: .reactionary)
    )
    let (afterP1Miss, res2) = try MatchReducer.reduce(
      state: p2Only, event: .turnTimedOut(turnIndex: p2Only.currentTurnIndex ?? 0))
    let r2 = try #require(res2)
    #expect(r2.p1Move == nil)
    #expect(r2.p2Move == .reactionary)
    #expect(r2.p1DeltaHalfPoints == 0)
    #expect(r2.p2DeltaHalfPoints == 2)
    #expect(r2.p1AnchorAfter == .liberal)
    #expect(r2.p2AnchorAfter == .reactionary)
    #expect(afterP1Miss.p1Anchor == .liberal)
    #expect(afterP1Miss.p2Anchor == .reactionary)
  }

  @Test("Both missing a turn scores 0 vs 0, preserves anchors, and advances into sudden death")
  func bothMissAdvancesTurns() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal)
    for turn in 0..<state.rules.standardTurns {
      let (next, res) = try MatchReducer.reduce(
        state: state, event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0))
      let resolution = try #require(res)
      #expect(resolution.turnIndex == turn)
      #expect(resolution.p1Move == nil)
      #expect(resolution.p2Move == nil)
      #expect(resolution.p1DeltaHalfPoints == 0)
      #expect(resolution.p2DeltaHalfPoints == 0)
      #expect(resolution.p1AnchorAfter == .radical)
      #expect(resolution.p2AnchorAfter == .liberal)
      state = next
    }
    #expect(state.phase == .awaitingMoves(turnIndex: 9, isSuddenDeath: true))

    for _ in 0..<3 {
      let (next, _) = try MatchReducer.reduce(
        state: state, event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0))
      state = next
    }
    #expect(state.phase == .finished(.draw))
    #expect(state.p1Anchor == .radical)
    #expect(state.p2Anchor == .liberal)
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
