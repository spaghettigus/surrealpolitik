public struct TurnScore: Codable, Hashable, Sendable {
  public let p1HalfPoints: Int
  public let p2HalfPoints: Int

  public init(p1HalfPoints: Int, p2HalfPoints: Int) {
    self.p1HalfPoints = p1HalfPoints
    self.p2HalfPoints = p2HalfPoints
  }
}

public enum Scoring {
  public static func halfPointsForWin(
    distance: Int,
    rules: RuleSet = RuleSet()
  ) -> Int {
    switch distance {
    case 0: rules.baseWinHalfPoints
    case 1: rules.adjacentWinHalfPoints
    default: rules.farWinHalfPoints
    }
  }

  public static func halfPointsForWin(
    pick: Ideology,
    base: Ideology,
    partyBase: Ideology? = nil,
    rules: RuleSet = RuleSet()
  ) -> Int {
    if rules.useDualPartyScoring {
      var total = rules.unalignedWinHalfPoints
      if pick == base {
        total += rules.personalMatchBonusHalfPoints
      }
      if let partyBase, pick == partyBase {
        total += rules.partyMatchBonusHalfPoints
      }
      return total
    }
    return halfPointsForWin(distance: pick.circularDistance(to: base), rules: rules)
  }

  public static func scoreTurn(
    p1Move: Ideology?,
    p2Move: Ideology?,
    p1Base: Ideology,
    p2Base: Ideology,
    p1PartyBase: Ideology? = nil,
    p2PartyBase: Ideology? = nil,
    rules: RuleSet = RuleSet()
  ) -> TurnScore {
    switch (p1Move, p2Move) {
    case (let m1?, let m2?):
      if m1 == m2 {
        return TurnScore(
          p1HalfPoints: rules.samePickHalfPoints,
          p2HalfPoints: rules.samePickHalfPoints
        )
      }
      if m1.defeats(m2) {
        return TurnScore(
          p1HalfPoints: halfPointsForWin(
            pick: m1, base: p1Base, partyBase: p1PartyBase, rules: rules),
          p2HalfPoints: 0
        )
      }
      return TurnScore(
        p1HalfPoints: 0,
        p2HalfPoints: halfPointsForWin(
          pick: m2, base: p2Base, partyBase: p2PartyBase, rules: rules)
      )
    case (.some, nil):
      return TurnScore(
        p1HalfPoints: rules.missedTurnOpponentHalfPoints,
        p2HalfPoints: 0
      )
    case (nil, .some):
      return TurnScore(
        p1HalfPoints: 0,
        p2HalfPoints: rules.missedTurnOpponentHalfPoints
      )
    case (nil, nil):
      return TurnScore(p1HalfPoints: 0, p2HalfPoints: 0)
    }
  }
}
