public struct SeededRandomNumberGenerator: RandomNumberGenerator, Codable, Hashable, Sendable {
  private var state: UInt64

  public init(seed: UInt64) {
    self.state = seed
  }

  public mutating func next() -> UInt64 {
    state &+= 0x9e37_79b9_7f4a_7c15
    var z = state
    z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
    z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
    return z ^ (z >> 31)
  }
}

public enum ComputerStrategy: String, CaseIterable, Codable, Hashable, Sendable {
  case random
  case loyal
  case optimal
  case strategist
}

public enum ComputerOpponent {
  public static func optimalWeights(myBase: Ideology, opponentBase: Ideology) -> [Int] {
    let gap = (opponentBase.rawValue - myBase.rawValue + 5) % 5
    let offsetWeights: [Int]
    switch gap {
    case 0: offsetWeights = [1, 1, 0, 0, 2]
    case 1: offsetWeights = [10, 7, 0, 0, 9]
    case 2: offsetWeights = [7, 12, 8, 0, 4]
    case 3: offsetWeights = [27, 20, 0, 6, 9]
    default: offsetWeights = [2, 0, 0, 6, 5]
    }
    return rotateWeights(offsetWeights, base: myBase)
  }

  public static func loyalWeights(myBase: Ideology) -> [Int] {
    rotateWeights([12, 3, 1, 1, 3], base: myBase)
  }

  /// Explicitly unconstrained 5-choice move selection (for legacy/Nash callers where `enforceDialWindow` is false).
  public static func chooseUnconstrainedMove(
    strategy: ComputerStrategy,
    myBase: Ideology,
    opponentBase: Ideology,
    using rng: inout some RandomNumberGenerator
  ) -> Ideology {
    chooseMove(
      strategy: strategy,
      myAnchor: myBase,
      myBase: myBase,
      opponentBase: opponentBase,
      opponentAnchor: nil,
      nextCategoryBase: nil,
      turnsRemainingInCategory: 3,
      enforceDialWindow: false,
      using: &rng
    )
  }

  public static func chooseMove(
    strategy: ComputerStrategy,
    myAnchor: Ideology,
    myBase: Ideology,
    opponentBase: Ideology,
    opponentAnchor: Ideology? = nil,
    nextCategoryBase: Ideology? = nil,
    turnsRemainingInCategory: Int = 3,
    enforceDialWindow: Bool = true,
    rules: RuleSet = .standardOffline,
    myPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    using rng: inout some RandomNumberGenerator
  ) -> Ideology {
    let allowedMoves = enforceDialWindow ? myAnchor.availableDialOptions : Ideology.allCases
    let opponentAllowedMoves: [Ideology] =
      if enforceDialWindow, let opponentAnchor {
        opponentAnchor.availableDialOptions
      } else {
        Ideology.allCases
      }

    switch strategy {
    case .random:
      return allowedMoves.randomElement(using: &rng) ?? myAnchor

    case .loyal:
      var weights = loyalWeights(myBase: myBase)
      if rules.useDualPartyScoring, let myPartyBase {
        weights[myPartyBase.rawValue] += 8
      }
      let restricted = restrictWeights(weights, to: allowedMoves)
      return weightedPick(weights: restricted, using: &rng) ?? allowedMoves.first ?? myAnchor

    case .optimal:
      let weights = restrictWeights(
        optimalWeights(myBase: myBase, opponentBase: opponentBase),
        to: allowedMoves
      )
      return weightedPick(weights: weights, using: &rng) ?? allowedMoves.first ?? myAnchor

    case .strategist:
      var scoredMoves: [(ideology: Ideology, score: Int)] = []

      for candidate in allowedMoves {
        var totalScore = immediatePayoffScore(
          candidate: candidate,
          myBase: myBase,
          opponentBase: opponentBase,
          myPartyBase: myPartyBase,
          opponentPartyBase: opponentPartyBase,
          opponentMoves: opponentAllowedMoves,
          rules: rules
        )

        if let nextBase = nextCategoryBase, turnsRemainingInCategory <= 2 {
          let stepWeight = turnsRemainingInCategory <= 1 ? 6 : 2
          let stepsCloser =
            myAnchor.circularDistance(to: nextBase) - candidate.circularDistance(to: nextBase)
          totalScore += stepsCloser * stepWeight
        }

        scoredMoves.append((candidate, totalScore))
      }

      guard let maxScore = scoredMoves.map(\.score).max() else { return myAnchor }
      // Weighted pick strongly favors the top-scoring move while mixing close runners-up so
      // players cannot deterministically exploit the AI on every turn.
      var weights = [0, 0, 0, 0, 0]
      for entry in scoredMoves {
        let gapFromBest = maxScore - entry.score
        let weight: Int =
          if gapFromBest == 0 {
            10
          } else if gapFromBest <= 4 {
            3
          } else if gapFromBest <= 8 {
            1
          } else {
            0
          }
        weights[entry.ideology.rawValue] = weight
      }
      return weightedPick(weights: weights, using: &rng) ?? myAnchor
    }
  }

  private static func opponentClosenessWeight(
    pick: Ideology,
    base: Ideology,
    partyBase: Ideology?,
    rules: RuleSet
  ) -> Int {
    if rules.useDualPartyScoring {
      var weight = 1
      if pick == base { weight += 3 }
      if let partyBase, pick == partyBase { weight += 3 }
      return weight
    }
    switch pick.circularDistance(to: base) {
    case 0: return 4
    case 1: return 2
    default: return 1
    }
  }

  private static func immediatePayoffScore(
    candidate: Ideology,
    myBase: Ideology,
    opponentBase: Ideology,
    myPartyBase: Ideology?,
    opponentPartyBase: Ideology?,
    opponentMoves: [Ideology],
    rules: RuleSet
  ) -> Int {
    var total = 0
    for opponentMove in opponentMoves {
      let weight = opponentClosenessWeight(
        pick: opponentMove,
        base: opponentBase,
        partyBase: opponentPartyBase,
        rules: rules
      )
      let score = Scoring.scoreTurn(
        p1Move: candidate,
        p2Move: opponentMove,
        p1Base: myBase,
        p2Base: opponentBase,
        p1PartyBase: myPartyBase,
        p2PartyBase: opponentPartyBase,
        rules: rules
      )
      total += weight * (score.p1HalfPoints - score.p2HalfPoints)
    }
    return total
  }

  private static func restrictWeights(_ weights: [Int], to allowed: [Ideology]) -> [Int] {
    var restricted = [0, 0, 0, 0, 0]
    for ideology in allowed {
      restricted[ideology.rawValue] = weights[ideology.rawValue]
    }
    return restricted
  }

  private static func rotateWeights(_ offsetWeights: [Int], base: Ideology) -> [Int] {
    var result = [0, 0, 0, 0, 0]
    for offset in 0..<5 {
      result[(base.rawValue + offset) % 5] = offsetWeights[offset]
    }
    return result
  }

  private static func weightedPick(
    weights: [Int],
    using rng: inout some RandomNumberGenerator
  ) -> Ideology? {
    let total = weights.reduce(0, +)
    guard total > 0 else { return nil }
    let target = Int.random(in: 0..<total, using: &rng)
    var running = 0
    for (index, weight) in weights.enumerated() where weight > 0 {
      running += weight
      if target < running {
        return Ideology(rawValue: index)
      }
    }
    return nil
  }
}
