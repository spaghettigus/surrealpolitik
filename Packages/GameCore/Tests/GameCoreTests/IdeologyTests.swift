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

  @Test("shifted(by:) wraps safely for positive, negative, and multi-cycle steps")
  func shiftedWraparound() {
    #expect(Ideology.radical.shifted(by: 0) == .radical)
    #expect(Ideology.radical.shifted(by: 1) == .liberal)
    #expect(Ideology.radical.shifted(by: -1) == .reactionary)
    #expect(Ideology.radical.shifted(by: -2) == .conservative)
    #expect(Ideology.radical.shifted(by: 5) == .radical)
    #expect(Ideology.radical.shifted(by: -5) == .radical)
    #expect(Ideology.reactionary.shifted(by: 1) == .radical)
    #expect(Ideology.reactionary.shifted(by: 2) == .liberal)
    #expect(Ideology.moderate.shifted(by: 12) == .reactionary)
    #expect(Ideology.moderate.shifted(by: -12) == .radical)
  }

  @Test("All 5 ideologies partition cleanly into 3 available and 2 locked dial options")
  func dialWindowAllFiveIdeologies() {
    for anchor in Ideology.allCases {
      let available = anchor.availableDialOptions
      let locked = anchor.lockedDialOptions
      #expect(available == [anchor.shifted(by: -1), anchor, anchor.shifted(by: 1)])
      #expect(locked == [anchor.shifted(by: 2), anchor.shifted(by: -2)])
      #expect(Set(available).isDisjoint(with: Set(locked)))
      #expect(Set(available).union(Set(locked)) == Set(Ideology.allCases))

      for candidate in Ideology.allCases {
        #expect(candidate.isAvailable(from: anchor) == available.contains(candidate))
      }
    }
  }

  @Test("dialTransition(for:) reports exact left, hold, right, and nil transitions for all anchors")
  func dialTransitions() {
    for anchor in Ideology.allCases {
      let leftPick = anchor.shifted(by: -1)
      #expect(
        anchor.dialTransition(for: leftPick)
          == DialTransition(
            direction: .left,
            nextAnchor: leftPick,
            unlocked: anchor.shifted(by: -2),
            locked: anchor.shifted(by: 1)
          )
      )

      #expect(
        anchor.dialTransition(for: anchor)
          == DialTransition(
            direction: .hold,
            nextAnchor: anchor,
            unlocked: nil,
            locked: nil
          )
      )

      let rightPick = anchor.shifted(by: 1)
      #expect(
        anchor.dialTransition(for: rightPick)
          == DialTransition(
            direction: .right,
            nextAnchor: rightPick,
            unlocked: anchor.shifted(by: 2),
            locked: anchor.shifted(by: -1)
          )
      )

      for lockedPick in anchor.lockedDialOptions {
        #expect(anchor.dialTransition(for: lockedPick) == nil)
      }
    }
  }
}
