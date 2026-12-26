import GameCore
import Testing

@Suite("Exact Nash Balance")
struct NashBalanceTests {
  @Test("Explicit optimal weight ratios match section 5 table for Radical base")
  func explicitRadicalWeights() {
    // Gap 0: Radical vs Radical
    #expect(
      ComputerOpponent.optimalWeights(myBase: .radical, opponentBase: .radical) == [1, 1, 0, 0, 2])

    // Gap 1: Radical vs Liberal
    #expect(
      ComputerOpponent.optimalWeights(myBase: .radical, opponentBase: .liberal) == [10, 7, 0, 0, 9])
    #expect(
      ComputerOpponent.optimalWeights(myBase: .liberal, opponentBase: .radical) == [5, 2, 0, 0, 6])

    // Gap 2: Radical vs Moderate
    #expect(
      ComputerOpponent.optimalWeights(myBase: .radical, opponentBase: .moderate) == [
        7, 12, 8, 0, 4,
      ])
    #expect(
      ComputerOpponent.optimalWeights(myBase: .moderate, opponentBase: .radical) == [
        6, 9, 27, 20, 0,
      ])
  }

  @Test("Exact rational Nash minimax holds for all 25 (yourBase, theirBase) pairs")
  func exactRationalMinimaxAll25Pairs() {
    // Expected value in half-points: 2 * (standard value)
    // Gap 0: 0/1
    // Gap 1: 2/13 (1/13 standard)
    // Gap 2: 4/31 (2/31 standard)
    // Gap 3: -4/31 (-2/31 standard)
    // Gap 4: -2/13 (-1/13 standard)
    let expectedHalfPointValue: [(num: Int, den: Int)] = [
      (0, 1),
      (2, 13),
      (4, 31),
      (-4, 31),
      (-2, 13),
    ]

    for yourBase in Ideology.allCases {
      for theirBase in Ideology.allCases {
        let gap = (theirBase.rawValue - yourBase.rawValue + 5) % 5
        let (valNum, valDen) = expectedHalfPointValue[gap]

        let yourWeights = ComputerOpponent.optimalWeights(myBase: yourBase, opponentBase: theirBase)
        let yourSum = yourWeights.reduce(0, +)
        #expect(yourSum > 0)

        // Your optimal mix guarantees expected half-point diff >= valNum / valDen
        // against EVERY pure opponent ideology.
        for theirPick in Ideology.allCases {
          var weightedDiffSum = 0
          for yourPick in Ideology.allCases {
            let score = Scoring.scoreTurn(
              p1Move: yourPick,
              p2Move: theirPick,
              p1Base: yourBase,
              p2Base: theirBase
            )
            let diff = score.p1HalfPoints - score.p2HalfPoints
            weightedDiffSum += yourWeights[yourPick.rawValue] * diff
          }
          #expect(weightedDiffSum * valDen >= valNum * yourSum)
        }

        let theirWeights = ComputerOpponent.optimalWeights(
          myBase: theirBase, opponentBase: yourBase)
        let theirSum = theirWeights.reduce(0, +)
        #expect(theirSum > 0)

        // Opponent's optimal mix holds your expected half-point diff <= valNum / valDen
        // against EVERY pure pick of yours.
        for yourPick in Ideology.allCases {
          var weightedDiffSum = 0
          for theirPick in Ideology.allCases {
            let score = Scoring.scoreTurn(
              p1Move: yourPick,
              p2Move: theirPick,
              p1Base: yourBase,
              p2Base: theirBase
            )
            let diff = score.p1HalfPoints - score.p2HalfPoints
            weightedDiffSum += theirWeights[theirPick.rawValue] * diff
          }
          #expect(weightedDiffSum * valDen <= valNum * theirSum)
        }
      }
    }
  }
}
