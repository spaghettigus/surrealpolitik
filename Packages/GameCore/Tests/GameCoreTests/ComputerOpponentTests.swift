import GameCore
import Testing

@Suite("ComputerOpponent and Seeded Replay")
struct ComputerOpponentTests {
  @Test("Identical seeds replay identical 5-choice matches across all strategies")
  func deterministicSeededReplay() throws {
    let rules = RuleSet(standardTurns: 5, enforceDialWindow: false)
    for strategy in ComputerStrategy.allCases {
      func runMatch(seed: UInt64) throws -> MatchState {
        var matchRng = SeededRandomNumberGenerator(seed: seed)
        var p1Rng = SeededRandomNumberGenerator(seed: seed &+ 1)
        var p2Rng = SeededRandomNumberGenerator(seed: seed &+ 2)
        var state = MatchState.start(
          p1Base: .radical, p2Base: .moderate, rules: rules, using: &matchRng)
        while let turn = state.currentTurnIndex {
          #expect(state.currentPrompt != nil)
          let m1 = ComputerOpponent.chooseUnconstrainedMove(
            strategy: strategy,
            myBase: state.p1Base,
            opponentBase: state.p2Base,
            using: &p1Rng
          )
          let m2 = ComputerOpponent.chooseUnconstrainedMove(
            strategy: strategy,
            myBase: state.p2Base,
            opponentBase: state.p1Base,
            using: &p2Rng
          )
          let (s1, _) = try MatchReducer.reduce(
            state: state,
            event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: m1))
          let (s2, res) = try MatchReducer.reduce(
            state: s1,
            event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: m2))
          #expect(res?.prompt != nil)
          state = s2
        }
        #expect(state.schedule.standardTurnCount == 5)
        return state
      }

      let run1 = try runMatch(seed: 987_654_321)
      let run2 = try runMatch(seed: 987_654_321)
      let run3 = try runMatch(seed: 123_456_789)
      #expect(run1 == run2)
      #expect(run1 != run3)
    }
  }

  @Test("V2 window-constrained match replay is deterministic across all strategies")
  func deterministicV2WindowReplay() throws {
    let p1Bases = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .moderate,
        .publicSpectacle: .reactionary,
      ],
      defaultBase: .liberal
    )
    let p2Bases = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .radical,
        .publicSpectacle: .liberal,
      ],
      defaultBase: .moderate
    )

    for strategy in ComputerStrategy.allCases {
      func runV2Match(seed: UInt64) throws -> MatchState {
        var matchRng = SeededRandomNumberGenerator(seed: seed)
        var p1Rng = SeededRandomNumberGenerator(seed: seed &+ 11)
        var p2Rng = SeededRandomNumberGenerator(seed: seed &+ 22)
        var state = MatchState.start(p1Bases: p1Bases, p2Bases: p2Bases, using: &matchRng)
        while let turn = state.currentTurnIndex {
          let upcoming = state.schedule.upcomingCategory(afterTurn: turn)
          let remaining = state.schedule.turnsRemainingInCurrentCategory(atTurn: turn)
          let m1 = ComputerOpponent.chooseMove(
            strategy: strategy,
            myAnchor: state.p1Anchor,
            myBase: state.currentP1Base,
            opponentBase: state.currentP2Base,
            opponentAnchor: state.p2Anchor,
            nextCategoryBase: upcoming.map { p1Bases.base(for: $0.category) },
            turnsRemainingInCategory: remaining,
            enforceDialWindow: true,
            using: &p1Rng
          )
          let m2 = ComputerOpponent.chooseMove(
            strategy: strategy,
            myAnchor: state.p2Anchor,
            myBase: state.currentP2Base,
            opponentBase: state.currentP1Base,
            opponentAnchor: state.p1Anchor,
            nextCategoryBase: upcoming.map { p2Bases.base(for: $0.category) },
            turnsRemainingInCategory: remaining,
            enforceDialWindow: true,
            using: &p2Rng
          )
          #expect(m1.isAvailable(from: state.p1Anchor))
          #expect(m2.isAvailable(from: state.p2Anchor))
          let (s1, _) = try MatchReducer.reduce(
            state: state,
            event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: m1)
          )
          let (s2, _) = try MatchReducer.reduce(
            state: s1,
            event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: m2)
          )
          state = s2
        }
        return state
      }

      let run1 = try runV2Match(seed: 555_123)
      let run2 = try runV2Match(seed: 555_123)
      #expect(run1 == run2)
      #expect(run1.isFinished)
    }
  }

  @Test("All strategies never return an out-of-window move across 1,000 seeded trials")
  func neverReturnsOutOfWindowMove() {
    var rng = SeededRandomNumberGenerator(seed: 4242)
    let ideologies = Ideology.allCases

    for strategy in ComputerStrategy.allCases {
      for trial in 0..<1_000 {
        let myAnchor = ideologies[trial % 5]
        let myBase = ideologies[(trial / 5) % 5]
        let opponentBase = ideologies[(trial / 25) % 5]
        let opponentAnchor = ideologies[(trial / 125) % 5]
        let nextBase = ideologies[(trial + 2) % 5]
        let remaining = (trial % 3) + 1

        let move = ComputerOpponent.chooseMove(
          strategy: strategy,
          myAnchor: myAnchor,
          myBase: myBase,
          opponentBase: opponentBase,
          opponentAnchor: opponentAnchor,
          nextCategoryBase: nextBase,
          turnsRemainingInCategory: remaining,
          enforceDialWindow: true,
          using: &rng
        )
        #expect(move.isAvailable(from: myAnchor))
      }
    }
  }

  @Test("Strategist steers toward nextCategoryBase on Q3")
  func strategistSteersTowardNextCategoryBase() {
    // Anchor = .liberal, myBase = .conservative, opponentBase = .moderate, opponentAnchor = .conservative.
    // Without lookahead, .moderate scores +3 vs .liberal +1; on Q3 with nextCategoryBase = .radical,
    // the lookahead steering penalty (-4 on .moderate) flips the choice to .liberal, closer to .radical.
    var rngNoLookahead = SeededRandomNumberGenerator(seed: 1)
    let withoutLookahead = ComputerOpponent.chooseMove(
      strategy: .strategist,
      myAnchor: .liberal,
      myBase: .conservative,
      opponentBase: .moderate,
      opponentAnchor: .conservative,
      nextCategoryBase: .radical,
      turnsRemainingInCategory: 3,
      enforceDialWindow: true,
      using: &rngNoLookahead
    )
    #expect(withoutLookahead == .moderate)

    var rngWithLookahead = SeededRandomNumberGenerator(seed: 1)
    let withLookahead = ComputerOpponent.chooseMove(
      strategy: .strategist,
      myAnchor: .liberal,
      myBase: .conservative,
      opponentBase: .moderate,
      opponentAnchor: .conservative,
      nextCategoryBase: .radical,
      turnsRemainingInCategory: 1,
      enforceDialWindow: true,
      using: &rngWithLookahead
    )
    #expect(withLookahead == .liberal)
    #expect(
      withLookahead.circularDistance(to: .radical) < withoutLookahead.circularDistance(to: .radical)
    )
  }

  @Test("Every 3-slice window has strictly positive Nash weight across all 125 base/anchor triples")
  func optimalAlwaysHasPositiveWeightInWindow() {
    var rng = SeededRandomNumberGenerator(seed: 99)
    for myBase in Ideology.allCases {
      for oppBase in Ideology.allCases {
        let weights = ComputerOpponent.optimalWeights(myBase: myBase, opponentBase: oppBase)
        for anchor in Ideology.allCases {
          let windowWeight = anchor.availableDialOptions.reduce(0) { $0 + weights[$1.rawValue] }
          #expect(windowWeight > 0)

          let move = ComputerOpponent.chooseMove(
            strategy: .optimal,
            myAnchor: anchor,
            myBase: myBase,
            opponentBase: oppBase,
            opponentAnchor: oppBase,
            enforceDialWindow: true,
            using: &rng
          )
          #expect(move.isAvailable(from: anchor))
          #expect(weights[move.rawValue] > 0)
        }
      }
    }
  }

  @Test("Loyal strategy favors own base and optimal at gap 0 avoids zero-weight picks")
  func strategyDistributions() {
    var loyalRng = SeededRandomNumberGenerator(seed: 77)
    var baseCount = 0
    for _ in 0..<200 {
      let pick = ComputerOpponent.chooseUnconstrainedMove(
        strategy: .loyal,
        myBase: .conservative,
        opponentBase: .radical,
        using: &loyalRng
      )
      if pick == .conservative { baseCount += 1 }
    }
    #expect(baseCount > 90)

    var optRng = SeededRandomNumberGenerator(seed: 88)
    for _ in 0..<200 {
      let pick = ComputerOpponent.chooseUnconstrainedMove(
        strategy: .optimal,
        myBase: .radical,
        opponentBase: .radical,
        using: &optRng
      )
      #expect(pick != .moderate)
      #expect(pick != .conservative)
    }
  }
}
