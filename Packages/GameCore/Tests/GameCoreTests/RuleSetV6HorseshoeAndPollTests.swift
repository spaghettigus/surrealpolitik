import Foundation
import GameCore
import Testing

@Suite("RuleSet v6 — 3-Tier Horseshoe, Conviction Clashes, Mirror-Nemesis, Flip-Flop & 50/50 Poll")
struct RuleSetV6HorseshoeAndPollTests {
  @Test(
    "Horseshoe matchup matrix satisfies Extremes > Mainstream > Moderate > Extremes with symmetric Clashes and Mirrors"
  )
  func horseshoeMatchupMatrix() {
    // Moderate defeats Extremes, loses to Mainstream
    #expect(Ideology.moderate.horseshoeMatchup(against: .radical) == .defeats)
    #expect(Ideology.moderate.horseshoeMatchup(against: .reactionary) == .defeats)
    #expect(Ideology.moderate.horseshoeMatchup(against: .liberal) == .losesTo)
    #expect(Ideology.moderate.horseshoeMatchup(against: .conservative) == .losesTo)
    #expect(Ideology.moderate.horseshoeMatchup(against: .moderate) == .mirror)

    // Extremes defeat Mainstream, clash with each other
    for extreme in [Ideology.radical, .reactionary] {
      #expect(extreme.horseshoeMatchup(against: .liberal) == .defeats)
      #expect(extreme.horseshoeMatchup(against: .conservative) == .defeats)
      #expect(extreme.horseshoeMatchup(against: .moderate) == .losesTo)
    }
    #expect(Ideology.radical.horseshoeMatchup(against: .reactionary) == .clash)
    #expect(Ideology.reactionary.horseshoeMatchup(against: .radical) == .clash)

    // Mainstream defeat Moderate, lose to Extremes, clash with each other
    for mainstream in [Ideology.liberal, .conservative] {
      #expect(mainstream.horseshoeMatchup(against: .moderate) == .defeats)
      #expect(mainstream.horseshoeMatchup(against: .radical) == .losesTo)
      #expect(mainstream.horseshoeMatchup(against: .reactionary) == .losesTo)
    }
    #expect(Ideology.liberal.horseshoeMatchup(against: .conservative) == .clash)
    #expect(Ideology.conservative.horseshoeMatchup(against: .liberal) == .clash)

    // Mirror opposites are involutive; Moderate has nil (centrist flexibility)
    #expect(Ideology.radical.mirrorOpposite == .reactionary)
    #expect(Ideology.reactionary.mirrorOpposite == .radical)
    #expect(Ideology.liberal.mirrorOpposite == .conservative)
    #expect(Ideology.conservative.mirrorOpposite == .liberal)
    #expect(Ideology.moderate.mirrorOpposite == nil)

    // Antisymmetry across all 25 pairs
    for a in Ideology.allCases {
      for b in Ideology.allCases {
        let ab = a.horseshoeMatchup(against: b)
        let ba = b.horseshoeMatchup(against: a)
        switch ab {
        case .defeats: #expect(ba == .losesTo)
        case .losesTo: #expect(ba == .defeats)
        case .clash: #expect(ba == .clash)
        case .mirror: #expect(ba == .mirror && a == b)
        }
      }
    }
  }

  @Test(
    "v6 Scoring computes exact Base 5% +-1 Personal +-1 Party -1 Flip-Flop, Clashes, and +1 Authentic Mirrors"
  )
  func v6ScoringModifiersClashesAndMirrors() {
    let rules = RuleSet.v6Online
    #expect(rules.version == 6)
    #expect(rules.useHorseshoeRules == true)
    #expect(rules.usePollTugOfWar == true)
    #expect(rules.startingPollHalfPoints == 100)
    #expect(rules.maxSingleTurnSwingHalfPoints == 14)

    // Stacked jackpot on open slice: Base 5% (10) + Personal +1% (2) + Party +1% (2) = 7% (14 hp)
    #expect(
      Scoring.halfPointsForWin(
        pick: .liberal, base: .liberal, partyBase: .liberal, isFlipFlop: false, rules: rules) == 14
    )
    // Flip-Flop onto stacked slice pays -1% tax: 6% (12 hp)
    #expect(
      Scoring.halfPointsForWin(
        pick: .liberal, base: .liberal, partyBase: .liberal, isFlipFlop: true, rules: rules) == 12
    )
    // Double mirror-nemesis betrayal on open slice (Liberal+Liberal picking Conservative): 5 - 1 - 1 = 3% (6 hp)
    #expect(
      Scoring.halfPointsForWin(
        pick: .conservative, base: .liberal, partyBase: .liberal, isFlipFlop: false, rules: rules)
        == 6
    )
    // Double mirror-nemesis betrayal + Flip-Flop: 5 - 1 - 1 - 1 = 2% (4 hp)
    #expect(
      Scoring.halfPointsForWin(
        pick: .conservative, base: .liberal, partyBase: .liberal, isFlipFlop: true, rules: rules)
        == 4
    )
    // Moderate centrist flexibility: zero betrayal penalty on Radical or Reactionary
    #expect(
      Scoring.netModifierHalfPoints(
        pick: .radical, base: .moderate, partyBase: .moderate, isFlipFlop: false, rules: rules) == 0
    )

    // Horizontal Clash (Liberal vs Conservative): sincere Liberal (+7% = 14) crushes bluffing Conservative (+3% = 6)
    let clashWin = Scoring.scoreTurn(
      p1Move: .liberal,
      p2Move: .conservative,
      p1Base: .liberal,
      p2Base: .liberal,
      p1PartyBase: .liberal,
      p2PartyBase: .liberal,
      p1Anchor: .liberal,
      p2Anchor: .conservative,
      rules: rules
    )
    #expect(clashWin.kind == .convictionClash)
    #expect(clashWin.p1HalfPoints == 14)
    #expect(clashWin.p2HalfPoints == 0)

    // Equal-conviction Horizontal Clash deadlocks 0/0
    let clashTie = Scoring.scoreTurn(
      p1Move: .liberal,
      p2Move: .conservative,
      p1Base: .liberal,
      p2Base: .conservative,
      p1PartyBase: .liberal,
      p2PartyBase: .conservative,
      p1Anchor: .liberal,
      p2Anchor: .conservative,
      rules: rules
    )
    #expect(clashTie.kind == .deadlock)
    #expect(clashTie.p1HalfPoints == 0 && clashTie.p2HalfPoints == 0)

    // Same-slice Mirror: Authentic Moderate (+7%) beats Radical opportunist (+5%) for +1% (2 hp)!
    let mirrorAuthentic = Scoring.scoreTurn(
      p1Move: .moderate,
      p2Move: .moderate,
      p1Base: .moderate,
      p2Base: .radical,
      p1PartyBase: .moderate,
      p2PartyBase: .radical,
      p1Anchor: .moderate,
      p2Anchor: .liberal,
      rules: rules
    )
    #expect(mirrorAuthentic.kind == .authenticMirror)
    #expect(mirrorAuthentic.p1HalfPoints == 2)
    #expect(mirrorAuthentic.p2HalfPoints == 0)

    // Equal-conviction Mirror deadlocks 0/0
    let mirrorTie = Scoring.scoreTurn(
      p1Move: .moderate,
      p2Move: .moderate,
      p1Base: .moderate,
      p2Base: .moderate,
      p1PartyBase: .moderate,
      p2PartyBase: .moderate,
      p1Anchor: .moderate,
      p2Anchor: .moderate,
      rules: rules
    )
    #expect(mirrorTie.kind == .deadlock)
    #expect(mirrorTie.p1HalfPoints == 0 && mirrorTie.p2HalfPoints == 0)
  }

  @Test(
    "50/50 Poll Tug-of-War enforces sum=200 invariant, Flip-Flop teleport, Mathematical Knockout, and 100% Sweep"
  )
  func pollTugOfWarAndMathematicalKnockout() throws {
    let rules = RuleSet.v6Online
    var rng = SeededRandomNumberGenerator(seed: 1926)
    var state = MatchState.start(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.moderate),
      rules: rules,
      using: &rng,
      p1PartyId: PoliticalPartyCatalog.taurineThicknecksID,
      p2PartyId: PoliticalPartyCatalog.honestHairplugsID,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.moderate)
    )
    #expect(state.p1HalfPoints == 100)
    #expect(state.p2HalfPoints == 100)
    #expect(state.legalMoves(for: .playerOne) == Ideology.allCases)
    #expect(state.availableOptions(for: .playerOne) == Ideology.liberal.availableDialOptions)

    // Turn 0: P1 (anchor Liberal) plays Liberal (+7% open) vs P2 plays Moderate -> P1 wins +7% -> 57% vs 43% (114 vs 86)
    var step = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    step = try MatchReducer.reduce(
      state: step.state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate))
    state = step.state
    #expect(state.p1HalfPoints == 114)
    #expect(state.p2HalfPoints == 86)
    #expect(state.p1HalfPoints + state.p2HalfPoints == 200)
    #expect(step.resolution?.p1DeltaHalfPoints == 14)
    #expect(step.resolution?.p2DeltaHalfPoints == -14)
    #expect(step.resolution?.p1WasFlipFlop == false)

    // Turn 1: P1 (anchor Liberal) Flip-Flops to Conservative (distance 2 = legal under v6!), pays -1% tax,
    // and defeats Moderate -> score = 5 - 1(pers) - 1(party) - 1(flip) = 2% (4 hp) -> 118 vs 82, anchor teleports!
    step = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .conservative))
    step = try MatchReducer.reduce(
      state: step.state, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate))
    state = step.state
    #expect(step.resolution?.p1WasFlipFlop == true)
    #expect(state.p1Anchor == .conservative)
    #expect(state.p1HalfPoints == 118)
    #expect(state.p2HalfPoints == 82)

    // Isolated 100% Landslide Sweep test (proves landslide branch independently of knockout):
    // With unalignedWin=96 (+2 personal +2 party = 100 hp = 50% swing) and 15 turns, Turn 0 hits 200/0
    // while 14 remaining turns could theoretically swing 1400 hp >> 100 hp.
    let sweepRules = RuleSet(
      version: 6,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      standardTurns: 15,
      maxSuddenDeathTurns: 3,
      turnTimeLimitMilliseconds: nil,
      enforceDialWindow: true,
      targetHalfPoints: 200,
      autoPickOnTimeout: false,
      useDualPartyScoring: true,
      unalignedWinHalfPoints: 96,
      personalMatchBonusHalfPoints: 2,
      partyMatchBonusHalfPoints: 2,
      useHorseshoeRules: true,
      usePollTugOfWar: true,
      startingPollHalfPoints: 100,
      personalBetrayalPenaltyHalfPoints: 2,
      partyBetrayalPenaltyHalfPoints: 2,
      allowFlipFlop: true,
      flipFlopPenaltyHalfPoints: 2,
      minWinHalfPoints: 2,
      mirrorAuthenticWinHalfPoints: 2
    )
    var sweepState = MatchState.start(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.moderate),
      rules: sweepRules,
      using: &rng,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.moderate)
    )
    (sweepState, _) = try MatchReducer.reduce(
      state: sweepState, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    let sweepStep = try MatchReducer.reduce(
      state: sweepState, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate))
    sweepState = sweepStep.state
    #expect(sweepState.history.count == 1)
    #expect(sweepState.p1HalfPoints == 200 && sweepState.p2HalfPoints == 0)
    #expect(sweepState.phase == .finished(.winner(.playerOne)))

    // Poll clamping test: when swing (100 hp) exceeds remaining room (60 hp -> 160 + 100),
    // totals clamp cleanly to 200/0 with applied deltas (+40 / -40) preserving sum == 200.
    let clampRules = RuleSet(
      version: 6,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      standardTurns: 15,
      maxSuddenDeathTurns: 3,
      turnTimeLimitMilliseconds: nil,
      enforceDialWindow: true,
      targetHalfPoints: 200,
      autoPickOnTimeout: false,
      useDualPartyScoring: true,
      unalignedWinHalfPoints: 56,  // +2 +2 = 60 hp per win
      personalMatchBonusHalfPoints: 2,
      partyMatchBonusHalfPoints: 2,
      useHorseshoeRules: true,
      usePollTugOfWar: true,
      startingPollHalfPoints: 100,
      personalBetrayalPenaltyHalfPoints: 2,
      partyBetrayalPenaltyHalfPoints: 2,
      allowFlipFlop: true,
      flipFlopPenaltyHalfPoints: 2,
      minWinHalfPoints: 2,
      mirrorAuthenticWinHalfPoints: 2
    )
    var clampState = MatchState.start(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.moderate),
      rules: clampRules,
      using: &rng,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.moderate)
    )
    // Turn 0: 100 -> 160 / 40 (+60 / -60)
    (clampState, _) = try MatchReducer.reduce(
      state: clampState, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    (clampState, _) = try MatchReducer.reduce(
      state: clampState, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate))
    #expect(clampState.p1HalfPoints == 160 && clampState.p2HalfPoints == 40)
    // Turn 1: 160 + 60 clamps to 200 / 0 with applied delta +40 / -40!
    (clampState, _) = try MatchReducer.reduce(
      state: clampState, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .liberal))
    let clampRes1 = try MatchReducer.reduce(
      state: clampState, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate))
    clampState = clampRes1.state
    #expect(clampState.p1HalfPoints == 200 && clampState.p2HalfPoints == 0)
    #expect(clampRes1.resolution?.p1DeltaHalfPoints == 40)
    #expect(clampRes1.resolution?.p2DeltaHalfPoints == -40)
    #expect(clampState.phase == .finished(.winner(.playerOne)))

    // Exact Mathematical Knockout boundary test (lead == maxComeback stays LIVE; lead > maxComeback ends!):
    // Both players identical Liberal bases & Liberal party bases -> identical Mirror always deadlocks (0/0)!
    // Standard 3-turn match (maxSingleTurnSwing = 14 hp):
    // - Turn 0: P1 Liberal (+14) vs P2 Moderate -> 114 / 86 (lead 14, 2 turns left -> 14 <= 28 -> LIVE)
    // - Turn 1: Mirror deadlock (Liberal vs Liberal -> 0/0) -> 114 / 86 (lead 14, 1 turn left -> 14 == 14 -> STILL LIVE!)
    let koRules = RuleSet(
      version: 6,
      categoriesPerMatch: 1,
      questionsPerCategory: 3,
      standardTurns: 3,
      maxSuddenDeathTurns: 2,
      turnTimeLimitMilliseconds: 20_000,
      enforceDialWindow: true,
      targetHalfPoints: 200,
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2,
      useDualPartyScoring: true,
      unalignedWinHalfPoints: 10,
      personalMatchBonusHalfPoints: 2,
      partyMatchBonusHalfPoints: 2,
      useHorseshoeRules: true,
      usePollTugOfWar: true,
      startingPollHalfPoints: 100,
      personalBetrayalPenaltyHalfPoints: 2,
      partyBetrayalPenaltyHalfPoints: 2,
      allowFlipFlop: true,
      flipFlopPenaltyHalfPoints: 2,
      minWinHalfPoints: 2,
      mirrorAuthenticWinHalfPoints: 2
    )
    let prompts = DebatePrompts.prompts(for: .monetarySurrealism)
    let shortSchedule = TopicSchedule(
      blocks: [TopicBlock(category: .monetarySurrealism, prompts: Array(prompts.prefix(3)))],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: Array(prompts.dropFirst(3).prefix(2))
    )
    var tieBoundary = MatchState(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.liberal),
      rules: koRules,
      schedule: shortSchedule,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.liberal)
    )
    // Turn 0: P1 Liberal beats P2 Moderate (+14 -> 114 / 86)
    (tieBoundary, _) = try MatchReducer.reduce(
      state: tieBoundary, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    (tieBoundary, _) = try MatchReducer.reduce(
      state: tieBoundary, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate))
    #expect(tieBoundary.p1HalfPoints == 114 && !tieBoundary.isFinished)
    // Turn 1: Equal Mirror deadlock (Liberal vs Liberal -> 0/0). 1 turn left, lead 14 == 1 * 14 -> MUST stay live!
    (tieBoundary, _) = try MatchReducer.reduce(
      state: tieBoundary, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .liberal))
    (tieBoundary, _) = try MatchReducer.reduce(
      state: tieBoundary, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .liberal))
    #expect(tieBoundary.p1HalfPoints == 114)
    #expect(tieBoundary.phase == .awaitingMoves(turnIndex: 2, isSuddenDeath: false))

    // Now test strict > boundary: Turn 0 (+14 -> 114/86), Turn 1 (+14 -> 128/72):
    // 1 turn left, lead = 28 > 1 * 14 -> MUST finish immediately via Mathematical Knockout!
    var strictKO = MatchState(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.liberal),
      rules: koRules,
      schedule: shortSchedule,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.liberal)
    )
    for t in 0..<2 {
      (strictKO, _) = try MatchReducer.reduce(
        state: strictKO, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .liberal))
      (strictKO, _) = try MatchReducer.reduce(
        state: strictKO, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .moderate))
    }
    #expect(strictKO.history.count == 2)
    #expect(strictKO.p1HalfPoints == 128 && strictKO.p2HalfPoints == 72)
    #expect(strictKO.phase == .finished(.winner(.playerOne)))
    #expect(strictKO.endReason == .completed)

    // Sudden death + Auto-Pick under v6: 3 turns of deadlocks -> enters Sudden Death (turn 3),
    // timeout auto-pick plays anchor (never Flip-Flop!), and winning SD turn ends cleanly.
    var sdState = MatchState(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.liberal),
      rules: koRules,
      schedule: shortSchedule,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.liberal)
    )
    for t in 0..<3 {
      (sdState, _) = try MatchReducer.reduce(
        state: sdState, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .liberal))
      (sdState, _) = try MatchReducer.reduce(
        state: sdState, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .liberal))
    }
    #expect(sdState.phase == .awaitingMoves(turnIndex: 3, isSuddenDeath: true))
    // SD Turn 3: P1 submits Radical (beats Liberal auto-pick), P2 times out -> P2 auto-picks Liberal (NOT Flip-Flop!).
    (sdState, _) = try MatchReducer.reduce(
      state: sdState, event: .submitMove(seat: .playerOne, turnIndex: 3, ideology: .radical))
    let sdStep = try MatchReducer.reduce(state: sdState, event: .turnTimedOut(turnIndex: 3))
    sdState = sdStep.state
    #expect(sdStep.resolution?.p2IsAutoPick == true)
    #expect(sdStep.resolution?.p2WasFlipFlop == false)
    #expect(sdState.phase == .finished(.winner(.playerOne)))
  }

  @Test(
    "v6 ComputerOpponent CFR+ diverges from v5 cyclic payoffs, RatingSystem pins 32/72 poll margin boundaries, and PlayerStats calibrates v6 thresholds"
  )
  func v6ComputerOpponentRatingAndStats() throws {
    let rules = RuleSet.v6Online
    for strategy in ComputerStrategy.allCases {
      var rng1 = SeededRandomNumberGenerator(seed: 42)
      var rng2 = SeededRandomNumberGenerator(seed: 42)
      let m1 = ComputerOpponent.chooseMove(
        strategy: strategy,
        myAnchor: .moderate,
        myBase: .moderate,
        opponentBase: .liberal,
        opponentAnchor: .liberal,
        rules: rules,
        myPartyBase: .moderate,
        opponentPartyBase: .liberal,
        using: &rng1
      )
      let m2 = ComputerOpponent.chooseMove(
        strategy: strategy,
        myAnchor: .moderate,
        myBase: .moderate,
        opponentBase: .liberal,
        opponentAnchor: .liberal,
        rules: rules,
        myPartyBase: .moderate,
        opponentPartyBase: .liberal,
        using: &rng2
      )
      #expect(m1 == m2)
    }

    // Prove v6 CFR+ uses Horseshoe payoffs (not v5 cyclic):
    // For Liberal base/party vs Moderate base/party, Liberal defeats Moderate in BOTH v5 and v6,
    // whereas for Conservative base/party vs Moderate base/party:
    // v5 cyclic says Moderate defeats Conservative; v6 Horseshoe says Conservative defeats Moderate!
    let v5Weights = ComputerOpponent.optimalDualWeights(
      myBase: .conservative, opponentBase: .moderate,
      myPartyBase: .conservative, opponentPartyBase: .moderate,
      myAnchor: .conservative, opponentAnchor: .moderate,
      rules: .v5Online
    )
    let v6Weights = ComputerOpponent.optimalDualWeights(
      myBase: .conservative, opponentBase: .moderate,
      myPartyBase: .conservative, opponentPartyBase: .moderate,
      myAnchor: .conservative, opponentAnchor: .moderate,
      rules: .v6Online
    )
    #expect(v5Weights != v6Weights)

    // RuleSet v6 Codable round-trip preserves all Horseshoe/Poll fields
    let encoded = try JSONEncoder().encode(RuleSet.v6Online)
    let decoded = try JSONDecoder().decode(RuleSet.self, from: encoded)
    #expect(decoded == RuleSet.v6Online)

    // RatingSystem exact boundaries for 0..200 poll totals:
    // margin < 32 -> +0; margin == 32 (58%-42% = 116 vs 84) -> +1;
    // margin == 71 -> +1; margin == 72 (68%-32% = 136 vs 64) -> +3!
    let p1 = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 10, seasonHumanMatches: 10, seasonHumanWins: 5)
    let p2 = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 10, seasonHumanMatches: 10, seasonHumanWins: 5)
    func winDelta(p1HP: Int, p2HP: Int) -> Int {
      RatingSystem.resolveHumanMatch(
        p1: p1,
        p2: p2,
        outcome: .winner(.playerOne),
        endReason: .completed,
        p1HalfPoints: p1HP,
        p2HalfPoints: p2HP,
        p1Bases: .uniform(.radical),
        p2Bases: .uniform(.liberal),
        categories: [.monetarySurrealism],
        rules: rules
      ).playerOne.delta
    }
    #expect(winDelta(p1HP: 115, p2HP: 85) == 16)  // margin 30 (< 32) -> +0
    #expect(winDelta(p1HP: 116, p2HP: 84) == 17)  // margin 32 (58%-42%) -> +1
    #expect(winDelta(p1HP: 135, p2HP: 65) == 17)  // margin 70 (< 72) -> +1
    #expect(winDelta(p1HP: 136, p2HP: 64) == 19)  // margin 72 (68%-32%) -> +3

    // PlayerStatsAccumulator under v6: positive scored/conceded, 12 hp close match,
    // 16 hp comeback threshold (1-point mirror deficit does NOT count as comeback),
    // and hold + left + right == 10_000 bps even with Flip-Flop 2-step jumps!
    var acc = PlayerStatsAccumulator()
    acc.record(
      CompletedHumanMatchRecord(
        outcome: .youWon,
        endReason: .completed,
        yourTotalHalfPoints: 106,  // 53% - 47% (margin 12 <= v6 close cap 12)
        opponentTotalHalfPoints: 94,
        turns: [
          // Turn 0: lost Authentic Mirror (-2 / +2 -> deficit 4 < v6 comeback threshold 16!)
          MatchTurnTelemetry(
            category: .monetarySurrealism,
            yourBase: .liberal,
            opponentBase: .liberal,
            yourPartyBase: .moderate,
            opponentPartyBase: .liberal,
            useDualPartyScoring: true,
            useHorseshoeRules: true,
            yourMove: .liberal,
            opponentMove: .liberal,
            yourAnchorBefore: .liberal,
            yourDeltaHalfPoints: -2,
            opponentDeltaHalfPoints: 2
          ),
          // Turn 1: Flip-Flop 2-step jump (Liberal -> Conservative) wins +8 / -8
          MatchTurnTelemetry(
            category: .monetarySurrealism,
            yourBase: .liberal,
            opponentBase: .moderate,
            yourPartyBase: .conservative,
            opponentPartyBase: .moderate,
            useDualPartyScoring: true,
            useHorseshoeRules: true,
            yourMove: .conservative,
            opponentMove: .moderate,
            yourAnchorBefore: .liberal,
            yourDeltaHalfPoints: 8,
            opponentDeltaHalfPoints: -8
          ),
        ]
      ))
    let summary = acc.summary()
    #expect(summary.actualHalfPointsScored == 8)
    #expect(summary.closeMatches == 1 && summary.closeMatchWins == 1)
    #expect(summary.comebackWins == 0)
    let holdBps = summary.holdRateBps ?? 0
    let leftBps = summary.shiftLeftRateBps ?? 0
    let rightBps = summary.shiftRightRateBps ?? 0
    #expect(holdBps + leftBps + rightBps == 10_000)
  }
}
