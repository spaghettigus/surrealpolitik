import GameCore
import Testing

@Suite("ComputerOpponent and Seeded Replay")
struct ComputerOpponentTests {
  @Test("Identical seeds replay identical matches across all strategies")
  func deterministicSeededReplay() throws {
    for strategy in ComputerStrategy.allCases {
      func runMatch(seed: UInt64) throws -> MatchState {
        var matchRng = SeededRandomNumberGenerator(seed: seed)
        var p1Rng = SeededRandomNumberGenerator(seed: seed &+ 1)
        var p2Rng = SeededRandomNumberGenerator(seed: seed &+ 2)
        var state = MatchState.start(p1Base: .radical, p2Base: .moderate, using: &matchRng)
        while !state.isFinished {
          let m1 = ComputerOpponent.chooseMove(
            strategy: strategy,
            myBase: state.p1Base,
            opponentBase: state.p2Base,
            using: &p1Rng
          )
          let m2 = ComputerOpponent.chooseMove(
            strategy: strategy,
            myBase: state.p2Base,
            opponentBase: state.p1Base,
            using: &p2Rng
          )
          let (s1, _) = try MatchReducer.reduce(
            state: state,
            event: .submitMove(
              seat: .playerOne, turnIndex: state.currentTurnIndex ?? 0, ideology: m1))
          let (s2, _) = try MatchReducer.reduce(
            state: s1,
            event: .submitMove(seat: .playerTwo, turnIndex: s1.currentTurnIndex ?? 0, ideology: m2))
          state = s2
        }
        return state
      }

      let run1 = try runMatch(seed: 987_654_321)
      let run2 = try runMatch(seed: 987_654_321)
      let run3 = try runMatch(seed: 123_456_789)
      #expect(run1 == run2)
      #expect(run1 != run3)
    }
  }

  @Test("Loyal strategy favors own base and optimal at gap 0 avoids zero-weight picks")
  func strategyDistributions() {
    var loyalRng = SeededRandomNumberGenerator(seed: 77)
    var baseCount = 0
    for _ in 0..<200 {
      let pick = ComputerOpponent.chooseMove(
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
      let pick = ComputerOpponent.chooseMove(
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
