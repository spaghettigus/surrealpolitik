import GameCore
import Testing

@Suite("Ideology Rules")
struct IdeologyTests {
  @Test("Explicit 5x5 defeats matrix matches specification")
  func explicitDefeatsMatrix() {
    let expected: [Ideology: Set<Ideology>] = [
      .radical: [.liberal, .conservative],
      .liberal: [.moderate, .reactionary],
      .moderate: [.conservative, .radical],
      .conservative: [.reactionary, .liberal],
      .reactionary: [.radical, .moderate],
    ]

    for attacker in Ideology.allCases {
      let expectedWins = expected[attacker] ?? []
      for defender in Ideology.allCases {
        #expect(attacker.defeats(defender) == expectedWins.contains(defender))
      }
    }
  }

  @Test("Every ideology is irreflexive, asymmetric, wins 2, and loses 2")
  func structuralProperties() {
    for a in Ideology.allCases {
      #expect(!a.defeats(a))
      var wins = 0
      var losses = 0
      for b in Ideology.allCases where a != b {
        let aWins = a.defeats(b)
        let bWins = b.defeats(a)
        #expect(aWins != bWins)
        if aWins { wins += 1 }
        if bWins { losses += 1 }
      }
      #expect(wins == 2)
      #expect(losses == 2)
    }
  }

  @Test("Display names and circular distances are exact")
  func displayNamesAndDistances() {
    #expect(Ideology.radical.displayName == "Radical")
    #expect(Ideology.liberal.displayName == "Liberal")
    #expect(Ideology.moderate.displayName == "Moderate")
    #expect(Ideology.conservative.displayName == "Conservative")
    #expect(Ideology.reactionary.displayName == "Reactionary")

    #expect(Ideology.radical.circularDistance(to: .radical) == 0)
    #expect(Ideology.radical.circularDistance(to: .liberal) == 1)
    #expect(Ideology.radical.circularDistance(to: .reactionary) == 1)
    #expect(Ideology.radical.circularDistance(to: .moderate) == 2)
    #expect(Ideology.radical.circularDistance(to: .conservative) == 2)
  }
}
