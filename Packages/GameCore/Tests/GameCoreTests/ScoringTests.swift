import Foundation
import GameCore
import Testing

@Suite("Scoring and RuleSet")
struct ScoringTests {
  @Test("RuleSet V2 defaults, presets, and explicit overrides")
  func ruleSetDefaults() {
    let rules = RuleSet()
    #expect(rules.categoriesPerMatch == 3)
    #expect(rules.questionsPerCategory == 3)
    #expect(rules.standardTurns == 9)
    #expect(rules.maxSuddenDeathTurns == 3)
    #expect(rules.maxTotalTurns == 12)
    #expect(rules.baseWinHalfPoints == 4)
    #expect(rules.adjacentWinHalfPoints == 2)
    #expect(rules.farWinHalfPoints == 1)
    #expect(rules.missedTurnOpponentHalfPoints == 2)
    #expect(rules.samePickHalfPoints == 0)
    #expect(rules.turnTimeLimit == nil)
    #expect(rules.enforceDialWindow)
    #expect(RuleSet.standardOffline.turnTimeLimit == nil)
    #expect(RuleSet.standardOnline.turnTimeLimit == .seconds(15))

    let custom = RuleSet(standardTurns: 5, enforceDialWindow: false)
    #expect(custom.standardTurns == 5)
    #expect(custom.maxTotalTurns == 8)
    #expect(!custom.enforceDialWindow)
  }

  @Test("All (p1Base, p2Base, p1Pick, p2Pick) combinations score exact half-points")
  func all125Combinations() {
    let rules = RuleSet()
    func expectedPoints(pick: Ideology, base: Ideology) -> Int {
      switch pick.circularDistance(to: base) {
      case 0: 4
      case 1: 2
      default: 1
      }
    }

    for p1Base in Ideology.allCases {
      for p1Pick in Ideology.allCases {
        let expectedP1Win = expectedPoints(pick: p1Pick, base: p1Base)
        #expect(
          Scoring.halfPointsForWin(pick: p1Pick, base: p1Base, rules: rules) == expectedP1Win)

        for p2Base in Ideology.allCases {
          for p2Pick in Ideology.allCases {
            let expectedP2Win = expectedPoints(pick: p2Pick, base: p2Base)
            let score = Scoring.scoreTurn(
              p1Move: p1Pick,
              p2Move: p2Pick,
              p1Base: p1Base,
              p2Base: p2Base,
              rules: rules
            )
            if p1Pick == p2Pick {
              #expect(score.p1HalfPoints == 0)
              #expect(score.p2HalfPoints == 0)
            } else if p1Pick.defeats(p2Pick) {
              #expect(score.p1HalfPoints == expectedP1Win)
              #expect(score.p2HalfPoints == 0)
            } else {
              #expect(score.p1HalfPoints == 0)
              #expect(score.p2HalfPoints == expectedP2Win)
            }
          }
        }
      }
    }
  }

  @Test("Core value types round-trip through JSON Codable")
  func codableRoundTrip() throws {
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    var rng = SeededRandomNumberGenerator(seed: 42)
    let state = MatchState.start(p1Base: .radical, p2Base: .conservative, using: &rng)
    let encoded = try encoder.encode(state)
    let decoded = try decoder.decode(MatchState.self, from: encoded)
    #expect(decoded == state)

    let event = MatchEvent.submitMove(seat: .playerOne, turnIndex: 3, ideology: .liberal)
    let decodedEvent = try decoder.decode(MatchEvent.self, from: try encoder.encode(event))
    #expect(decodedEvent == event)

    let visible = state.visibleState(for: .playerOne)
    let decodedVisible = try decoder.decode(
      PlayerVisibleMatchState.self, from: try encoder.encode(visible))
    #expect(decodedVisible == visible)
  }
}
