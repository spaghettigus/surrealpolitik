import Foundation
import GameCore
import Testing

@Suite("Online forfeit rules and match end reasons")
struct ForfeitTests {
  private func rules(
    standardTurns: Int = 9,
    maxSuddenDeathTurns: Int = 3,
    forfeitAfter limit: Int? = 2
  ) -> RuleSet {
    RuleSet(
      standardTurns: standardTurns,
      maxSuddenDeathTurns: maxSuddenDeathTurns,
      enforceDialWindow: false,
      forfeitAfterConsecutiveMisses: limit
    )
  }

  private func match(_ rules: RuleSet) -> MatchState {
    MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
  }

  private func submit(
    _ state: MatchState, _ seat: PlayerSeat, _ ideology: Ideology
  ) throws -> MatchState {
    let turnIndex = try #require(state.currentTurnIndex)
    return try MatchReducer.reduce(
      state: state, event: .submitMove(seat: seat, turnIndex: turnIndex, ideology: ideology)
    ).state
  }

  private func timeOut(_ state: MatchState) throws -> MatchState {
    let turnIndex = try #require(state.currentTurnIndex)
    return try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: turnIndex)).state
  }

  /// Plays one turn; a `nil` move is a miss, resolved by the turn timer.
  private func turn(_ state: MatchState, p1: Ideology?, p2: Ideology?) throws -> MatchState {
    var next = state
    if let p1 { next = try submit(next, .playerOne, p1) }
    if let p2 { next = try submit(next, .playerTwo, p2) }
    if p1 == nil || p2 == nil { next = try timeOut(next) }
    return next
  }

  @Test("Rule presets carry consistent version defaults and legacy v3 presets forfeit only online")
  func rulePresets() {
    #expect(RuleSet.currentVersion == 6)
    #expect(RuleSet().version == 3)
    #expect(RuleSet().useDualPartyScoring == false)
    #expect(RuleSet(version: 5).useDualPartyScoring == true)
    #expect(RuleSet.standardOffline.version == 3)
    #expect(RuleSet.standardOnline.version == 3)
    #expect(RuleSet.standardOffline.forfeitAfterConsecutiveMisses == nil)
    #expect(RuleSet.standardOnline.forfeitAfterConsecutiveMisses == 2)
  }

  @Test("The Duration initializer keeps the forfeit limit")
  func durationInitializer() {
    let rules = RuleSet(turnTimeLimit: .seconds(15), forfeitAfterConsecutiveMisses: 4)
    #expect(rules.forfeitAfterConsecutiveMisses == 4)
  }

  @Test("RuleSet survives a Codable round trip", arguments: [nil, 2])
  func ruleSetRoundTrip(limit: Int?) throws {
    let original = rules(forfeitAfter: limit)
    let decoded = try JSONDecoder().decode(
      RuleSet.self, from: JSONEncoder().encode(original))
    #expect(decoded == original)
    #expect(decoded.forfeitAfterConsecutiveMisses == limit)
  }

  @Test("A forfeit event survives a Codable round trip")
  func forfeitEventRoundTrip() throws {
    let event = MatchEvent.forfeit(seat: .playerTwo, turnIndex: 4)
    let decoded = try JSONDecoder().decode(MatchEvent.self, from: JSONEncoder().encode(event))
    #expect(decoded == event)
  }

  @Test("A new match has no end reason, no forfeiter and no misses")
  func initialState() {
    let state = match(rules())
    #expect(state.endReason == nil)
    #expect(state.forfeitedBy == nil)
    #expect(state.consecutiveMisses(for: .playerOne) == 0)
    #expect(state.consecutiveMisses(for: .playerTwo) == 0)
  }

  @Test("A match won on points ends as completed")
  func completedWin() throws {
    var state = match(rules(standardTurns: 1))
    state = try turn(state, p1: .radical, p2: .liberal)
    #expect(state.phase == .finished(.winner(.playerOne)))
    #expect(state.endReason == .completed)
    #expect(state.forfeitedBy == nil)
  }

  @Test("A draw with no sudden death ends as completed")
  func completedStandardDraw() throws {
    var state = match(rules(standardTurns: 1, maxSuddenDeathTurns: 0))
    state = try turn(state, p1: .moderate, p2: .moderate)
    #expect(state.phase == .finished(.draw))
    #expect(state.endReason == .completed)
    #expect(state.forfeitedBy == nil)
  }

  @Test("Sudden death ends as completed, both on a win and on a draw")
  func completedSuddenDeath() throws {
    var tied = match(rules(standardTurns: 1, maxSuddenDeathTurns: 2))
    tied = try turn(tied, p1: .moderate, p2: .moderate)
    #expect(tied.endReason == nil)

    let won = try turn(tied, p1: .radical, p2: .liberal)
    #expect(won.phase == .finished(.winner(.playerOne)))
    #expect(won.endReason == .completed)
    #expect(won.forfeitedBy == nil)

    var drawn = try turn(tied, p1: .moderate, p2: .moderate)
    drawn = try turn(drawn, p1: .moderate, p2: .moderate)
    #expect(drawn.phase == .finished(.draw))
    #expect(drawn.endReason == .completed)
    #expect(drawn.forfeitedBy == nil)
  }

  @Test("Quitting hands the win to the opponent", arguments: PlayerSeat.allCases)
  func quit(seat: PlayerSeat) throws {
    var state = match(rules())
    state = try turn(state, p1: .radical, p2: .liberal)
    state = try submit(state, seat, .moderate)
    let (next, resolution) = try MatchReducer.reduce(
      state: state, event: .forfeit(seat: seat, turnIndex: 1))
    #expect(resolution == nil)
    #expect(next.phase == .finished(.winner(seat.opponent)))
    #expect(next.endReason == .forfeitQuit)
    #expect(next.forfeitedBy == seat)
    #expect(next.pendingP1Move == nil)
    #expect(next.pendingP2Move == nil)
    #expect(next.history == state.history)
    #expect(next.p1HalfPoints == state.p1HalfPoints)
    #expect(next.p2HalfPoints == state.p2HalfPoints)
  }

  @Test("Quitting clears the opponent's pending move too")
  func quitClearsOpponentMove() throws {
    let state = try submit(match(rules()), .playerTwo, .liberal)
    let next = try MatchReducer.reduce(
      state: state, event: .forfeit(seat: .playerOne, turnIndex: 0)
    ).state
    #expect(next.pendingP2Move == nil)
  }

  @Test("A forfeit for another turn is stale")
  func staleForfeit() {
    let state = match(rules())
    #expect(throws: MatchError.staleTurn(expected: 0, actual: 1)) {
      try MatchReducer.reduce(state: state, event: .forfeit(seat: .playerOne, turnIndex: 1))
    }
  }

  @Test("A finished match cannot be forfeited")
  func forfeitAfterFinish() throws {
    let finished = try MatchReducer.reduce(
      state: match(rules()), event: .forfeit(seat: .playerOne, turnIndex: 0)
    ).state
    #expect(throws: MatchError.matchFinished) {
      try MatchReducer.reduce(state: finished, event: .forfeit(seat: .playerTwo, turnIndex: 0))
    }
  }

  @Test("One miss counts but does not forfeit, and the next move resets it")
  func missThenReturn() throws {
    var state = match(rules())
    state = try turn(state, p1: nil, p2: .liberal)
    #expect(state.consecutiveMisses(for: .playerOne) == 1)
    #expect(state.consecutiveMisses(for: .playerTwo) == 0)
    #expect(!state.isFinished)

    state = try turn(state, p1: .radical, p2: nil)
    #expect(state.consecutiveMisses(for: .playerOne) == 0)
    #expect(state.consecutiveMisses(for: .playerTwo) == 1)

    state = try turn(state, p1: nil, p2: .liberal)
    #expect(state.consecutiveMisses(for: .playerOne) == 1)
    #expect(state.consecutiveMisses(for: .playerTwo) == 0)
    #expect(!state.isFinished)
  }

  @Test("Two consecutive misses forfeit even when ahead on points", arguments: PlayerSeat.allCases)
  func missedTurnForfeit(seat: PlayerSeat) throws {
    var state = match(rules())
    // The forfeiting seat builds a lead first.
    for _ in 0..<3 {
      state =
        try seat == .playerOne
        ? turn(state, p1: .radical, p2: .liberal)
        : turn(state, p1: .moderate, p2: .liberal)
    }
    let other: Ideology = .moderate
    for _ in 0..<2 {
      state =
        try seat == .playerOne
        ? turn(state, p1: nil, p2: other)
        : turn(state, p1: other, p2: nil)
    }
    let mine = seat == .playerOne ? state.p1HalfPoints : state.p2HalfPoints
    let theirs = seat == .playerOne ? state.p2HalfPoints : state.p1HalfPoints
    #expect(mine > theirs)
    #expect(state.phase == .finished(.winner(seat.opponent)))
    #expect(state.endReason == .forfeitMissedTurns)
    #expect(state.forfeitedBy == seat)
    #expect(state.history.count == 5)
    #expect(state.history.last?.turnIndex == 4)
  }

  @Test("A second miss on the final standard turn forfeits instead of scoring the match")
  func forfeitOnFinalTurn() throws {
    var state = match(rules(standardTurns: 3))
    state = try turn(state, p1: .radical, p2: .liberal)
    state = try turn(state, p1: nil, p2: .moderate)
    state = try turn(state, p1: nil, p2: .moderate)
    #expect(state.phase == .finished(.winner(.playerTwo)))
    #expect(state.endReason == .forfeitMissedTurns)
    #expect(state.forfeitedBy == .playerOne)
    #expect(state.history.count == 3)
  }

  @Test("Both seats missing two turns is a double forfeit draw")
  func doubleForfeit() throws {
    var state = match(rules())
    // A lead on points must not turn the double forfeit into a win.
    state = try turn(state, p1: .radical, p2: .liberal)
    state = try timeOut(state)
    state = try timeOut(state)
    #expect(state.p1HalfPoints > state.p2HalfPoints)
    #expect(state.phase == .finished(.draw))
    #expect(state.endReason == .doubleForfeit)
    #expect(state.forfeitedBy == nil)
    #expect(state.history.count == 3)
  }

  @Test("Without a positive limit, repeated misses never forfeit", arguments: [nil, 0, -1])
  func noForfeit(limit: Int?) throws {
    var state = match(rules(forfeitAfter: limit))
    for _ in 0..<3 {
      state = try timeOut(state)
    }
    #expect(state.consecutiveMisses(for: .playerOne) == 3)
    #expect(state.consecutiveMisses(for: .playerTwo) == 3)
    #expect(state.phase == .awaitingMoves(turnIndex: 3, isSuddenDeath: false))
    #expect(state.endReason == nil)
    #expect(state.forfeitedBy == nil)
  }

  @Test("Visible state mirrors misses and end reason for both seats")
  func visibleState() throws {
    var state = match(rules())
    state = try turn(state, p1: nil, p2: .liberal)
    let one = state.visibleState(for: .playerOne)
    let two = state.visibleState(for: .playerTwo)
    #expect(one.myConsecutiveMisses == 1)
    #expect(one.opponentConsecutiveMisses == 0)
    #expect(two.myConsecutiveMisses == 0)
    #expect(two.opponentConsecutiveMisses == 1)
    #expect(one.endReason == nil)
    #expect(two.endReason == nil)

    state = try turn(state, p1: nil, p2: .liberal)
    #expect(state.visibleState(for: .playerOne).endReason == .forfeitMissedTurns)
    #expect(state.visibleState(for: .playerTwo).endReason == .forfeitMissedTurns)
  }
}
