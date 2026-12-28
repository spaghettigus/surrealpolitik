import GameCore
import Testing

@Suite("MatchReducer, Secrecy, Dial Window, Multi-Category, Ties, and Sudden Death")
struct MatchReducerTests {
  @Test("Standard 5-turn match awards winner and updates history when configured")
  func standardFiveTurnWin() throws {
    let rules = RuleSet(standardTurns: 5, enforceDialWindow: false)
    let prompts = Array(DebatePrompts.all.prefix(8))
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules, prompts: prompts)
    #expect(state.currentTurnIndex == 0)
    #expect(!state.isFinished)
    #expect(state.currentPrompt == prompts[0])

    for turn in 0..<5 {
      #expect(state.currentTurnIndex == turn)
      let (s1, res1) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(
          seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: .radical)
      )
      #expect(res1 == nil)
      let (s2, res2) = try MatchReducer.reduce(
        state: s1,
        event: .submitMove(
          seat: .playerTwo, turnIndex: s1.currentTurnIndex ?? 0, ideology: .liberal)
      )
      let resolution = try #require(res2)
      #expect(resolution.turnIndex == turn)
      #expect(!resolution.isSuddenDeath)
      #expect(resolution.p1DeltaHalfPoints == 4)
      #expect(resolution.p2DeltaHalfPoints == 0)
      state = s2
    }

    #expect(state.isFinished)
    #expect(state.currentTurnIndex == nil)
    #expect(state.currentPrompt == nil)
    #expect(state.p1HalfPoints == 20)
    #expect(state.p2HalfPoints == 0)
    #expect(state.phase == .finished(.winner(.playerOne)))
    #expect(state.history.count == 5)
  }

  @Test("PlayerTwo can win a standard 5-turn match")
  func playerTwoWins() throws {
    let rules = RuleSet(standardTurns: 5, enforceDialWindow: false)
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
    for _ in 0..<5 {
      let (s1, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(
          seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: .moderate))
      let (s2, _) = try MatchReducer.reduce(
        state: s1,
        event: .submitMove(
          seat: .playerTwo, turnIndex: s1.currentTurnIndex ?? 0, ideology: .liberal))
      state = s2
    }
    #expect(state.phase == .finished(.winner(.playerTwo)))
    #expect(state.p2HalfPoints == 20)
    #expect(state.p1HalfPoints == 0)
  }

  @Test("Secrecy hides opponent pending move until both submit")
  func secrecyUntilResolution() throws {
    let initial = MatchState(p1Base: .radical, p2Base: .conservative)
    let (afterP1, res1) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(
        seat: .playerOne, turnIndex: initial.currentTurnIndex ?? 0, ideology: .liberal)
    )
    #expect(res1 == nil)

    let p1View = afterP1.visibleState(for: .playerOne)
    #expect(p1View.seat == .playerOne)
    #expect(p1View.myBase == .radical)
    #expect(p1View.opponentBase == .conservative)
    #expect(p1View.myPendingMove == .liberal)
    #expect(!p1View.opponentHasSubmitted)
    #expect(p1View.history.isEmpty)

    let p2View = afterP1.visibleState(for: .playerTwo)
    #expect(p2View.seat == .playerTwo)
    #expect(p2View.myBase == .conservative)
    #expect(p2View.opponentBase == .radical)
    #expect(p2View.myPendingMove == nil)
    #expect(p2View.opponentHasSubmitted)
    #expect(p2View.history.isEmpty)

    let (afterP2, res2) = try MatchReducer.reduce(
      state: afterP1,
      event: .submitMove(
        seat: .playerTwo, turnIndex: afterP1.currentTurnIndex ?? 0, ideology: .reactionary)
    )
    let resolution = try #require(res2)
    #expect(resolution.p1Move == .liberal)
    #expect(resolution.p2Move == .reactionary)
    #expect(resolution.p1AnchorAfter == .liberal)
    #expect(resolution.p2AnchorAfter == .reactionary)

    // Liberal defeats Reactionary; Liberal is adjacent to P1 base Radical -> 2 half-points
    let p1Resolved = afterP2.visibleState(for: .playerOne)
    #expect(p1Resolved.myPendingMove == nil)
    #expect(!p1Resolved.opponentHasSubmitted)
    #expect(p1Resolved.history.count == 1)
    #expect(p1Resolved.myHalfPoints == 2)
    #expect(p1Resolved.opponentHalfPoints == 0)

    let p2Resolved = afterP2.visibleState(for: .playerTwo)
    #expect(p2Resolved.myHalfPoints == 0)
    #expect(p2Resolved.opponentHalfPoints == 2)
  }

  @Test("Out-of-window picks throw ideologyOutOfRange and leave state untouched")
  func dialWindowEnforcementAndAnchorAdvancement() throws {
    let initial = MatchState(p1Base: .radical, p2Base: .moderate)
    #expect(initial.p1Anchor == .radical)
    #expect(initial.p2Anchor == .moderate)

    // P1 anchor is .radical -> allowed [.reactionary, .radical, .liberal]; .moderate is out of range
    #expect(
      throws: MatchError.ideologyOutOfRange(
        ideology: .moderate,
        anchor: .radical,
        allowed: [.reactionary, .radical, .liberal]
      )
    ) {
      try MatchReducer.reduce(
        state: initial,
        event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate)
      )
    }

    // P2 anchor is .moderate -> allowed [.liberal, .moderate, .conservative]; .radical is out of range
    #expect(
      throws: MatchError.ideologyOutOfRange(
        ideology: .radical,
        anchor: .moderate,
        allowed: [.liberal, .moderate, .conservative]
      )
    ) {
      try MatchReducer.reduce(
        state: initial,
        event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .radical)
      )
    }

    // P1 shifts right to .liberal; P2 shifts right to .conservative
    let (afterP1, _) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal)
    )
    let (turn1, res0) = try MatchReducer.reduce(
      state: afterP1,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .conservative)
    )
    let resolved0 = try #require(res0)
    #expect(resolved0.p1AnchorAfter == .liberal)
    #expect(resolved0.p2AnchorAfter == .conservative)
    #expect(turn1.p1Anchor == .liberal)
    #expect(turn1.p2Anchor == .conservative)

    // Now P1 (anchored on .liberal) CAN pick .moderate, but CANNOT pick .reactionary
    #expect(
      throws: MatchError.ideologyOutOfRange(
        ideology: .reactionary,
        anchor: .liberal,
        allowed: [.radical, .liberal, .moderate]
      )
    ) {
      try MatchReducer.reduce(
        state: turn1,
        event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .reactionary)
      )
    }
    let (afterP1Turn1, _) = try MatchReducer.reduce(
      state: turn1,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .moderate)
    )
    #expect(afterP1Turn1.pendingP1Move == .moderate)
  }

  @Test("Multi-category 3x3=9 match transitions bases across categories and scores accurately")
  func multiCategoryNineTurnTransitions() throws {
    let schedule = TopicSchedule(
      blocks: [
        TopicBlock(
          category: .monetarySurrealism,
          prompts: Array(DebatePrompts.prompts(for: .monetarySurrealism).prefix(3))
        ),
        TopicBlock(
          category: .impossibleTransit,
          prompts: Array(DebatePrompts.prompts(for: .impossibleTransit).prefix(3))
        ),
        TopicBlock(
          category: .publicSpectacle,
          prompts: Array(DebatePrompts.prompts(for: .publicSpectacle).prefix(3))
        ),
      ],
      suddenDeathCategory: .parlorBureaucracy,
      suddenDeathPrompts: Array(DebatePrompts.prompts(for: .parlorBureaucracy).prefix(3))
    )

    let p1Bases = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .moderate,
      ],
      defaultBase: .moderate
    )
    let p2Bases = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .liberal,
        .impossibleTransit: .moderate,
        .publicSpectacle: .conservative,
      ],
      defaultBase: .conservative
    )

    var state = MatchState(p1Bases: p1Bases, p2Bases: p2Bases, schedule: schedule)
    // Turn 0 starts anchored on Topic 1 base
    #expect(state.p1Anchor == .radical)
    #expect(state.p2Anchor == .liberal)
    #expect(state.currentCategory == .monetarySurrealism)
    #expect(state.currentP1Base == .radical)
    #expect(state.currentP2Base == .liberal)

    // Block 0 (turns 0, 1, 2): Monetary Surrealism (P1 base .radical, P2 base .liberal)
    // Turn 0: P1 .radical defeats P2 .liberal -> +4 (own base)
    // Turn 1: P1 .radical defeats P2 .liberal -> +4 (own base)
    // Turn 2: P1 steers to .liberal, P2 steers to .moderate -> .liberal defeats .moderate -> +2 (adjacent to .radical)
    let script: [(Ideology, Ideology, TopicCategory, Ideology, Ideology, Int, Int)] = [
      (.radical, .liberal, .monetarySurrealism, .radical, .liberal, 4, 0),
      (.radical, .liberal, .monetarySurrealism, .radical, .liberal, 4, 0),
      (.liberal, .moderate, .monetarySurrealism, .radical, .liberal, 2, 0),
      // Block 1 (turns 3, 4, 5): Impossible Transit (P1 base .liberal, P2 base .moderate)
      // P1 is now anchored on .liberal (own new base!), P2 on .moderate
      (.liberal, .moderate, .impossibleTransit, .liberal, .moderate, 4, 0),
      (.liberal, .moderate, .impossibleTransit, .liberal, .moderate, 4, 0),
      (.moderate, .conservative, .impossibleTransit, .liberal, .moderate, 2, 0),
      // Block 2 (turns 6, 7, 8): Public Spectacle (P1 base .moderate, P2 base .conservative)
      // P1 is now anchored on .moderate (own new base!), P2 on .conservative
      (.moderate, .conservative, .publicSpectacle, .moderate, .conservative, 4, 0),
      (.moderate, .conservative, .publicSpectacle, .moderate, .conservative, 4, 0),
      (.moderate, .conservative, .publicSpectacle, .moderate, .conservative, 4, 0),
    ]

    for (turn, step) in script.enumerated() {
      #expect(state.currentTurnIndex == turn)
      #expect(state.currentCategory == step.2)
      #expect(state.currentP1Base == step.3)
      #expect(state.currentP2Base == step.4)

      let (s1, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: step.0)
      )
      let (s2, res) = try MatchReducer.reduce(
        state: s1,
        event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: step.1)
      )
      let resolution = try #require(res)
      #expect(resolution.category == step.2)
      #expect(resolution.p1Base == step.3)
      #expect(resolution.p2Base == step.4)
      #expect(resolution.p1DeltaHalfPoints == step.5)
      #expect(resolution.p2DeltaHalfPoints == step.6)
      #expect(resolution.p1AnchorAfter == step.0)
      #expect(resolution.p2AnchorAfter == step.1)
      state = s2
    }

    #expect(state.isFinished)
    #expect(state.history.count == 9)
    #expect(state.p1HalfPoints == 32)
    #expect(state.p2HalfPoints == 0)
    #expect(state.phase == .finished(.winner(.playerOne)))
  }

  @Test("Duplicate submission and post-finish events throw typed MatchError")
  func errorHandling() throws {
    let rules = RuleSet(standardTurns: 5)
    let initial = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
    let (afterP1, _) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(
        seat: .playerOne, turnIndex: initial.currentTurnIndex ?? 0, ideology: .radical)
    )

    #expect(throws: MatchError.alreadySubmitted(.playerOne)) {
      try MatchReducer.reduce(
        state: afterP1,
        event: .submitMove(
          seat: .playerOne, turnIndex: afterP1.currentTurnIndex ?? 0, ideology: .liberal)
      )
    }

    var state = initial
    for _ in 0..<rules.standardTurns {
      let (s1, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(
          seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: .radical))
      let (s2, _) = try MatchReducer.reduce(
        state: s1,
        event: .submitMove(
          seat: .playerTwo, turnIndex: s1.currentTurnIndex ?? 0, ideology: .liberal))
      state = s2
    }
    #expect(state.isFinished)

    #expect(throws: MatchError.matchFinished) {
      try MatchReducer.reduce(
        state: state,
        event: .submitMove(
          seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: .radical))
    }
    #expect(throws: MatchError.matchFinished) {
      try MatchReducer.reduce(
        state: state, event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0))
    }
  }

  @Test("Sudden death resolves on SD turn 1, 2, 3, or draws after 3 tied SD turns")
  func suddenDeathAndDraws() throws {
    func playTiedStandardTurns(rules: RuleSet = RuleSet()) throws -> MatchState {
      var state = MatchState(p1Base: .radical, p2Base: .radical, rules: rules)
      for _ in 0..<rules.standardTurns {
        let (s1, _) = try MatchReducer.reduce(
          state: state,
          event: .submitMove(
            seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: .radical))
        let (s2, _) = try MatchReducer.reduce(
          state: s1,
          event: .submitMove(
            seat: .playerTwo, turnIndex: s1.currentTurnIndex ?? 0, ideology: .radical))
        state = s2
      }
      return state
    }

    // Win on SD turn 1 (turnIndex 9 under V2 default 9 standard turns)
    var sd1 = try playTiedStandardTurns()
    #expect(sd1.phase == .awaitingMoves(turnIndex: 9, isSuddenDeath: true))
    (sd1, _) = try MatchReducer.reduce(
      state: sd1,
      event: .submitMove(seat: .playerOne, turnIndex: sd1.currentTurnIndex ?? 0, ideology: .radical)
    )
    let (sd1Done, sd1Res) = try MatchReducer.reduce(
      state: sd1,
      event: .submitMove(seat: .playerTwo, turnIndex: sd1.currentTurnIndex ?? 0, ideology: .liberal)
    )
    #expect(sd1Res?.isSuddenDeath == true)
    #expect(sd1Done.phase == .finished(.winner(.playerOne)))

    // Win on SD turn 2 (turnIndex 10)
    var sd2 = try playTiedStandardTurns()
    (sd2, _) = try MatchReducer.reduce(
      state: sd2,
      event: .submitMove(seat: .playerOne, turnIndex: sd2.currentTurnIndex ?? 0, ideology: .radical)
    )
    (sd2, _) = try MatchReducer.reduce(
      state: sd2,
      event: .submitMove(seat: .playerTwo, turnIndex: sd2.currentTurnIndex ?? 0, ideology: .radical)
    )
    #expect(sd2.phase == .awaitingMoves(turnIndex: 10, isSuddenDeath: true))
    (sd2, _) = try MatchReducer.reduce(
      state: sd2,
      event: .submitMove(seat: .playerOne, turnIndex: sd2.currentTurnIndex ?? 0, ideology: .liberal)
    )
    (sd2, _) = try MatchReducer.reduce(
      state: sd2,
      event: .submitMove(seat: .playerTwo, turnIndex: sd2.currentTurnIndex ?? 0, ideology: .radical)
    )
    #expect(sd2.phase == .finished(.winner(.playerTwo)))

    // Win on SD turn 3 (turnIndex 11)
    var sd3 = try playTiedStandardTurns()
    for _ in 0..<2 {
      (sd3, _) = try MatchReducer.reduce(
        state: sd3,
        event: .submitMove(
          seat: .playerOne, turnIndex: sd3.currentTurnIndex ?? 0, ideology: .radical))
      (sd3, _) = try MatchReducer.reduce(
        state: sd3,
        event: .submitMove(
          seat: .playerTwo, turnIndex: sd3.currentTurnIndex ?? 0, ideology: .radical))
    }
    #expect(sd3.phase == .awaitingMoves(turnIndex: 11, isSuddenDeath: true))
    (sd3, _) = try MatchReducer.reduce(
      state: sd3,
      event: .submitMove(seat: .playerOne, turnIndex: sd3.currentTurnIndex ?? 0, ideology: .radical)
    )
    (sd3, _) = try MatchReducer.reduce(
      state: sd3,
      event: .submitMove(seat: .playerTwo, turnIndex: sd3.currentTurnIndex ?? 0, ideology: .liberal)
    )
    #expect(sd3.phase == .finished(.winner(.playerOne)))

    // Draw after 3 tied SD turns (12 total turns)
    var drawState = try playTiedStandardTurns()
    for _ in 0..<3 {
      (drawState, _) = try MatchReducer.reduce(
        state: drawState,
        event: .submitMove(
          seat: .playerOne, turnIndex: drawState.currentTurnIndex ?? 0, ideology: .radical))
      (drawState, _) = try MatchReducer.reduce(
        state: drawState,
        event: .submitMove(
          seat: .playerTwo, turnIndex: drawState.currentTurnIndex ?? 0, ideology: .radical))
    }
    #expect(drawState.phase == .finished(.draw))
    #expect(drawState.history.count == 12)

    // Immediate draw when maxSuddenDeathTurns == 0
    let noSDRules = RuleSet(maxSuddenDeathTurns: 0)
    let immediateDraw = try playTiedStandardTurns(rules: noSDRules)
    #expect(immediateDraw.phase == .finished(.draw))
  }

  @Test("Sudden death scores using suddenDeathCategory base rather than standard block base")
  func suddenDeathUsesSuddenDeathCategoryBase() throws {
    let rules = RuleSet(
      categoriesPerMatch: 1,
      questionsPerCategory: 1,
      standardTurns: 1,
      maxSuddenDeathTurns: 3,
      enforceDialWindow: true
    )
    let schedule = TopicSchedule(
      blocks: [
        TopicBlock(
          category: .monetarySurrealism,
          prompts: [DebatePrompts.prompts(for: .monetarySurrealism)[0]]
        )
      ],
      suddenDeathCategory: .celestialCustoms,
      suddenDeathPrompts: [DebatePrompts.prompts(for: .celestialCustoms)[0]]
    )
    // In monetarySurrealism p1Base = .radical (4 half-pts on .radical);
    // in celestialCustoms p1Base = .moderate (1 half-pt on .radical, distance 2!).
    let p1Bases = CategoryBaseProfile(
      bases: [.monetarySurrealism: .radical, .celestialCustoms: .moderate],
      defaultBase: .liberal
    )
    let p2Bases = CategoryBaseProfile(
      bases: [.monetarySurrealism: .radical, .celestialCustoms: .conservative],
      defaultBase: .liberal
    )

    var state = MatchState(p1Bases: p1Bases, p2Bases: p2Bases, rules: rules, schedule: schedule)
    // Turn 0 ties (.radical vs .radical -> 0-0), entering sudden death on celestialCustoms
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .radical)
    )

    #expect(state.phase == .awaitingMoves(turnIndex: 1, isSuddenDeath: true))
    #expect(state.currentCategory == .celestialCustoms)
    #expect(state.currentP1Base == .moderate)
    #expect(state.currentP2Base == .conservative)
    #expect(state.currentPrompt == schedule.suddenDeathPrompts[0])

    // P1 plays .radical vs P2 .liberal -> P1 wins, distance(.radical, .moderate) == 2 -> 1 half-point!
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    )
    let (done, sdRes) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .liberal)
    )
    let resolution = try #require(sdRes)
    #expect(resolution.isSuddenDeath == true)
    #expect(resolution.category == .celestialCustoms)
    #expect(resolution.p1Base == .moderate)
    #expect(resolution.p2Base == .conservative)
    #expect(resolution.p1DeltaHalfPoints == 1)
    #expect(done.p1HalfPoints == 1)
    #expect(done.phase == .finished(.winner(.playerOne)))
  }

  @Test(
    "DebatePrompts has >= 25 distinct prompts, draws deterministically, and does not affect scoring"
  )
  func promptsBehavior() throws {
    #expect(DebatePrompts.all.count >= 25)
    let ids = Set(DebatePrompts.all.map(\.id))
    #expect(ids.count == DebatePrompts.all.count)

    var rngA = SeededRandomNumberGenerator(seed: 12345)
    var rngB = SeededRandomNumberGenerator(seed: 12345)
    let drawA = DebatePrompts.draw(count: 8, using: &rngA)
    let drawB = DebatePrompts.draw(count: 8, using: &rngB)
    #expect(drawA == drawB)
    #expect(Set(drawA.map(\.id)).count == 8)

    // Cycling when count > pool.count
    let cycleCount = DebatePrompts.all.count + 3
    let cycled = DebatePrompts.draw(count: cycleCount, using: &rngA)
    #expect(cycled.count == cycleCount)

    // Flavor-only: different prompts produce identical deltas
    let sA = MatchState(p1Base: .radical, p2Base: .liberal, prompts: [DebatePrompts.all[0]])
    let sB = MatchState(p1Base: .radical, p2Base: .liberal, prompts: [DebatePrompts.all[1]])
    let (sA1, _) = try MatchReducer.reduce(
      state: sA,
      event: .submitMove(seat: .playerOne, turnIndex: sA.currentTurnIndex ?? 0, ideology: .radical))
    let (_, resA) = try MatchReducer.reduce(
      state: sA1,
      event: .submitMove(seat: .playerTwo, turnIndex: sA1.currentTurnIndex ?? 0, ideology: .liberal)
    )
    let (sB1, _) = try MatchReducer.reduce(
      state: sB,
      event: .submitMove(seat: .playerOne, turnIndex: sB.currentTurnIndex ?? 0, ideology: .radical))
    let (_, resB) = try MatchReducer.reduce(
      state: sB1,
      event: .submitMove(seat: .playerTwo, turnIndex: sB1.currentTurnIndex ?? 0, ideology: .liberal)
    )
    #expect(resA?.p1DeltaHalfPoints == resB?.p1DeltaHalfPoints)
    #expect(resA?.p2DeltaHalfPoints == resB?.p2DeltaHalfPoints)
  }

  private func resolveTurn(_ state: MatchState) throws -> MatchState {
    try MatchReducer.reduce(
      state: state,
      event: .turnTimedOut(turnIndex: state.currentTurnIndex ?? 0)
    ).state
  }

  @Test("A late timeout for a resolved turn is rejected as stale")
  func lateTimeoutIsStale() throws {
    let turnOne = try resolveTurn(MatchState(p1Base: .radical, p2Base: .liberal))

    #expect(throws: MatchError.staleTurn(expected: 1, actual: 0)) {
      try MatchReducer.reduce(state: turnOne, event: .turnTimedOut(turnIndex: 0))
    }
  }

  @Test("A late move from a prior turn is rejected as stale")
  func lateMoveIsStale() throws {
    let turnOne = try resolveTurn(MatchState(p1Base: .radical, p2Base: .liberal))

    #expect(throws: MatchError.staleTurn(expected: 1, actual: 0)) {
      try MatchReducer.reduce(
        state: turnOne,
        event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
      )
    }
  }

  @Test("A move for an upcoming turn is rejected as stale")
  func futureMoveIsStale() throws {
    let initial = MatchState(p1Base: .radical, p2Base: .liberal)

    #expect(throws: MatchError.staleTurn(expected: 0, actual: 1)) {
      try MatchReducer.reduce(
        state: initial,
        event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .radical)
      )
    }
  }

  @Test("A stale move reports staleTurn even when that seat already submitted")
  func staleTurnPrecedesDuplicate() throws {
    let turnOne = try resolveTurn(MatchState(p1Base: .radical, p2Base: .liberal))
    let (pending, _) = try MatchReducer.reduce(
      state: turnOne,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    )

    #expect(throws: MatchError.staleTurn(expected: 1, actual: 0)) {
      try MatchReducer.reduce(
        state: pending,
        event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal)
      )
    }
  }
}
