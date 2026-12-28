import GameCore
import Testing

@Suite("Seat-relative visible state")
struct VisibleStateTests {
  private func play(
    _ state: MatchState,
    _ p1: Ideology,
    _ p2: Ideology
  ) throws -> MatchState {
    let turnIndex = try #require(state.currentTurnIndex)
    let (afterP1, _) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: p1))
    return try MatchReducer.reduce(
      state: afterP1, event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: p2)
    ).state
  }

  @Test("A playerTwo win reads as youWon for playerTwo and opponentWon for playerOne")
  func winnerProjectionMirrors() throws {
    let rules = RuleSet(standardTurns: 5, enforceDialWindow: false)
    var state = MatchState(
      p1Base: .radical, p2Base: .liberal, rules: rules, prompts: DebatePrompts.all)
    // One playerOne point first, so totals differ on both sides and a swap cannot hide.
    state = try play(state, .radical, .liberal)
    for _ in 0..<4 {
      state = try play(state, .moderate, .liberal)
    }
    #expect(state.p1HalfPoints == 4)
    #expect(state.p2HalfPoints == 16)

    let mine = state.visibleState(for: .playerTwo)
    let theirs = state.visibleState(for: .playerOne)
    #expect(mine.phase == .finished(.youWon))
    #expect(theirs.phase == .finished(.opponentWon))
    #expect(mine.isFinished)
    #expect(theirs.isFinished)
    #expect(mine.myHalfPoints == state.p2HalfPoints)
    #expect(mine.opponentHalfPoints == state.p1HalfPoints)
    #expect(theirs.myHalfPoints == state.p1HalfPoints)
    #expect(theirs.opponentHalfPoints == state.p2HalfPoints)
    #expect(mine.history.count == state.history.count)
    #expect(theirs.history.count == state.history.count)

    for (index, raw) in state.history.enumerated() {
      let p2 = mine.history[index]
      #expect(p2.turnIndex == raw.turnIndex)
      #expect(p2.isSuddenDeath == raw.isSuddenDeath)
      #expect(p2.category == raw.category)
      #expect(p2.prompt == raw.prompt)
      #expect(p2.yourBase == raw.p2Base)
      #expect(p2.opponentBase == raw.p1Base)
      #expect(p2.yourMove == raw.p2Move)
      #expect(p2.opponentMove == raw.p1Move)
      #expect(p2.yourAnchorAfter == raw.p2AnchorAfter)
      #expect(p2.opponentAnchorAfter == raw.p1AnchorAfter)
      #expect(p2.yourDeltaHalfPoints == raw.p2DeltaHalfPoints)
      #expect(p2.opponentDeltaHalfPoints == raw.p1DeltaHalfPoints)
      #expect(p2.yourTotalHalfPoints == raw.p2TotalHalfPoints)
      #expect(p2.opponentTotalHalfPoints == raw.p1TotalHalfPoints)

      let p1 = theirs.history[index]
      #expect(p1.yourBase == raw.p1Base)
      #expect(p1.opponentBase == raw.p2Base)
      #expect(p1.yourMove == raw.p1Move)
      #expect(p1.opponentMove == raw.p2Move)
      #expect(p1.yourAnchorAfter == raw.p1AnchorAfter)
      #expect(p1.opponentAnchorAfter == raw.p2AnchorAfter)
      #expect(p1.yourDeltaHalfPoints == raw.p1DeltaHalfPoints)
      #expect(p1.opponentDeltaHalfPoints == raw.p2DeltaHalfPoints)
      #expect(p1.yourTotalHalfPoints == raw.p1TotalHalfPoints)
      #expect(p1.opponentTotalHalfPoints == raw.p2TotalHalfPoints)
    }

    #expect(mine.history.map(\.winner) == [.opponent, .you, .you, .you, .you])
    #expect(theirs.history.map(\.winner) == [.you, .opponent, .opponent, .opponent, .opponent])
  }

  @Test("Standoffs have no winner and a drawn match reads as draw for both seats")
  func drawAndStandoffProjection() throws {
    let rules = RuleSet(standardTurns: 2, maxSuddenDeathTurns: 0, enforceDialWindow: false)
    var state = MatchState(p1Base: .radical, p2Base: .radical, rules: rules)
    state = try play(state, .moderate, .moderate)
    #expect(
      state.visibleState(for: .playerOne).phase
        == .awaitingMoves(turnIndex: 1, isSuddenDeath: false))
    #expect(!state.visibleState(for: .playerOne).isFinished)
    state = try play(state, .liberal, .liberal)

    for seat in PlayerSeat.allCases {
      let view = state.visibleState(for: seat)
      #expect(view.phase == .finished(.draw))
      #expect(view.history.map(\.winner) == [.none, .none])
    }
  }

  @Test(
    "V2 visible state exposes seat-relative anchors, available dial options, bases, and schedule")
  func v2VisibleStateFields() throws {
    let p1Bases = CategoryBaseProfile(
      bases: [.monetarySurrealism: .radical, .impossibleTransit: .conservative],
      defaultBase: .moderate
    )
    let p2Bases = CategoryBaseProfile(
      bases: [.monetarySurrealism: .moderate, .impossibleTransit: .liberal],
      defaultBase: .reactionary
    )
    var rng = SeededRandomNumberGenerator(seed: 17)
    let state = MatchState.start(p1Bases: p1Bases, p2Bases: p2Bases, using: &rng)
    let p1 = state.visibleState(for: .playerOne)
    let p2 = state.visibleState(for: .playerTwo)

    #expect(p1.currentCategory == state.currentCategory)
    #expect(p2.currentCategory == state.currentCategory)
    #expect(p1.schedule == state.schedule)
    #expect(p2.schedule == state.schedule)
    #expect(p1.myBases == p1Bases)
    #expect(p1.opponentBases == p2Bases)
    #expect(p2.myBases == p2Bases)
    #expect(p2.opponentBases == p1Bases)
    #expect(p1.myAnchor == state.p1Anchor)
    #expect(p1.opponentAnchor == state.p2Anchor)
    #expect(p2.myAnchor == state.p2Anchor)
    #expect(p2.opponentAnchor == state.p1Anchor)
    #expect(p1.myAvailableOptions == state.p1Anchor.availableDialOptions)
    #expect(p1.opponentAvailableOptions == state.p2Anchor.availableDialOptions)
    #expect(p2.myAvailableOptions == state.p2Anchor.availableDialOptions)
    #expect(p2.opponentAvailableOptions == state.p1Anchor.availableDialOptions)
  }
}
