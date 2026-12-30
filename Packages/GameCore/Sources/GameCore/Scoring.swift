/// How a turn resolved under `RuleSet` v6 Horseshoe / Conviction rules (or legacy v3-v5 rules).
public enum TurnResolutionKind: String, Codable, Hashable, Sendable {
  case standardWin
  case convictionClash
  case authenticMirror
  case deadlock
  case timeout
}

public struct TurnScore: Codable, Hashable, Sendable {
  public let p1HalfPoints: Int
  public let p2HalfPoints: Int
  public let kind: TurnResolutionKind
  public let p1WasFlipFlop: Bool
  public let p2WasFlipFlop: Bool

  public init(
    p1HalfPoints: Int,
    p2HalfPoints: Int,
    kind: TurnResolutionKind = .standardWin,
    p1WasFlipFlop: Bool = false,
    p2WasFlipFlop: Bool = false
  ) {
    self.p1HalfPoints = p1HalfPoints
    self.p2HalfPoints = p2HalfPoints
    self.kind = kind
    self.p1WasFlipFlop = p1WasFlipFlop
    self.p2WasFlipFlop = p2WasFlipFlop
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

  /// Signed alignment modifier in half-points for `pick` relative to personal `base`, optional
  /// `partyBase`, and whether `pick` is a Flip-Flop leap outside the 3-slice open window.
  /// Under v6: `+2` (+1%) per match, `-2` (-1%) per mirror-opposite betrayal, `-2` (-1%) on Flip-Flop.
  public static func netModifierHalfPoints(
    pick: Ideology,
    base: Ideology,
    partyBase: Ideology? = nil,
    isFlipFlop: Bool = false,
    rules: RuleSet = .v6Offline
  ) -> Int {
    var delta = 0
    if pick == base {
      delta += rules.personalMatchBonusHalfPoints
    } else if rules.personalBetrayalPenaltyHalfPoints > 0, base.mirrorOpposite == pick {
      delta -= rules.personalBetrayalPenaltyHalfPoints
    }
    if let partyBase {
      if pick == partyBase {
        delta += rules.partyMatchBonusHalfPoints
      } else if rules.partyBetrayalPenaltyHalfPoints > 0, partyBase.mirrorOpposite == pick {
        delta -= rules.partyBetrayalPenaltyHalfPoints
      }
    }
    if isFlipFlop && rules.allowFlipFlop {
      delta -= rules.flipFlopPenaltyHalfPoints
    }
    return delta
  }

  public static func halfPointsForWin(
    pick: Ideology,
    base: Ideology,
    partyBase: Ideology? = nil,
    isFlipFlop: Bool = false,
    rules: RuleSet = RuleSet()
  ) -> Int {
    if rules.useHorseshoeRules {
      let raw =
        rules.unalignedWinHalfPoints
        + netModifierHalfPoints(
          pick: pick,
          base: base,
          partyBase: partyBase,
          isFlipFlop: isFlipFlop,
          rules: rules
        )
      return max(rules.minWinHalfPoints, raw)
    }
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
    p1Anchor: Ideology? = nil,
    p2Anchor: Ideology? = nil,
    rules: RuleSet = RuleSet()
  ) -> TurnScore {
    let p1Flip: Bool =
      if let m1 = p1Move, rules.allowFlipFlop, rules.enforceDialWindow, let a1 = p1Anchor {
        !m1.isAvailable(from: a1)
      } else {
        false
      }
    let p2Flip: Bool =
      if let m2 = p2Move, rules.allowFlipFlop, rules.enforceDialWindow, let a2 = p2Anchor {
        !m2.isAvailable(from: a2)
      } else {
        false
      }

    switch (p1Move, p2Move) {
    case (let m1?, let m2?):
      if rules.useHorseshoeRules {
        let c1 = halfPointsForWin(
          pick: m1, base: p1Base, partyBase: p1PartyBase, isFlipFlop: p1Flip, rules: rules)
        let c2 = halfPointsForWin(
          pick: m2, base: p2Base, partyBase: p2PartyBase, isFlipFlop: p2Flip, rules: rules)
        switch m1.horseshoeMatchup(against: m2) {
        case .defeats:
          return TurnScore(
            p1HalfPoints: c1,
            p2HalfPoints: 0,
            kind: .standardWin,
            p1WasFlipFlop: p1Flip,
            p2WasFlipFlop: p2Flip
          )
        case .losesTo:
          return TurnScore(
            p1HalfPoints: 0,
            p2HalfPoints: c2,
            kind: .standardWin,
            p1WasFlipFlop: p1Flip,
            p2WasFlipFlop: p2Flip
          )
        case .clash:
          if c1 > c2 {
            return TurnScore(
              p1HalfPoints: c1,
              p2HalfPoints: 0,
              kind: .convictionClash,
              p1WasFlipFlop: p1Flip,
              p2WasFlipFlop: p2Flip
            )
          } else if c2 > c1 {
            return TurnScore(
              p1HalfPoints: 0,
              p2HalfPoints: c2,
              kind: .convictionClash,
              p1WasFlipFlop: p1Flip,
              p2WasFlipFlop: p2Flip
            )
          } else {
            return TurnScore(
              p1HalfPoints: rules.samePickHalfPoints,
              p2HalfPoints: rules.samePickHalfPoints,
              kind: .deadlock,
              p1WasFlipFlop: p1Flip,
              p2WasFlipFlop: p2Flip
            )
          }
        case .mirror:
          if rules.mirrorAuthenticWinHalfPoints > 0 {
            if c1 > c2 {
              return TurnScore(
                p1HalfPoints: rules.mirrorAuthenticWinHalfPoints,
                p2HalfPoints: 0,
                kind: .authenticMirror,
                p1WasFlipFlop: p1Flip,
                p2WasFlipFlop: p2Flip
              )
            } else if c2 > c1 {
              return TurnScore(
                p1HalfPoints: 0,
                p2HalfPoints: rules.mirrorAuthenticWinHalfPoints,
                kind: .authenticMirror,
                p1WasFlipFlop: p1Flip,
                p2WasFlipFlop: p2Flip
              )
            }
          }
          return TurnScore(
            p1HalfPoints: rules.samePickHalfPoints,
            p2HalfPoints: rules.samePickHalfPoints,
            kind: .deadlock,
            p1WasFlipFlop: p1Flip,
            p2WasFlipFlop: p2Flip
          )
        }
      }

      if m1 == m2 {
        return TurnScore(
          p1HalfPoints: rules.samePickHalfPoints,
          p2HalfPoints: rules.samePickHalfPoints,
          kind: .deadlock
        )
      }
      if m1.defeats(m2) {
        return TurnScore(
          p1HalfPoints: halfPointsForWin(
            pick: m1, base: p1Base, partyBase: p1PartyBase, rules: rules),
          p2HalfPoints: 0,
          kind: .standardWin
        )
      }
      return TurnScore(
        p1HalfPoints: 0,
        p2HalfPoints: halfPointsForWin(
          pick: m2, base: p2Base, partyBase: p2PartyBase, rules: rules),
        kind: .standardWin
      )
    case (.some, nil):
      return TurnScore(
        p1HalfPoints: rules.missedTurnOpponentHalfPoints,
        p2HalfPoints: 0,
        kind: .timeout,
        p1WasFlipFlop: p1Flip,
        p2WasFlipFlop: false
      )
    case (nil, .some):
      return TurnScore(
        p1HalfPoints: 0,
        p2HalfPoints: rules.missedTurnOpponentHalfPoints,
        kind: .timeout,
        p1WasFlipFlop: false,
        p2WasFlipFlop: p2Flip
      )
    case (nil, nil):
      return TurnScore(
        p1HalfPoints: 0,
        p2HalfPoints: 0,
        kind: .timeout
      )
    }
  }
}
