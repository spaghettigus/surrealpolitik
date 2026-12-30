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

  /// Pure-integer CFR+ regret matching for v5 dual scoring and v6 Horseshoe/Flip-Flop scoring.
  /// Returns 5-element weights (normalized around 1_000 total) indexed by `Ideology.rawValue`.
  public static func optimalDualWeights(
    myBase: Ideology,
    opponentBase: Ideology,
    myPartyBase: Ideology?,
    opponentPartyBase: Ideology?,
    myAnchor: Ideology? = nil,
    opponentAnchor: Ideology? = nil,
    allowedMoves: [Ideology] = Ideology.allCases,
    opponentAllowedMoves: [Ideology] = Ideology.allCases,
    rules: RuleSet = .v5Offline
  ) -> [Int] {
    guard !allowedMoves.isEmpty, !opponentAllowedMoves.isEmpty else {
      return [0, 0, 0, 0, 0]
    }
    let m = allowedMoves.count
    let n = opponentAllowedMoves.count

    var payoff = Array(repeating: Array(repeating: 0, count: n), count: m)
    for i in 0..<m {
      for j in 0..<n {
        let score = Scoring.scoreTurn(
          p1Move: allowedMoves[i],
          p2Move: opponentAllowedMoves[j],
          p1Base: myBase,
          p2Base: opponentBase,
          p1PartyBase: myPartyBase,
          p2PartyBase: opponentPartyBase,
          p1Anchor: myAnchor,
          p2Anchor: opponentAnchor,
          rules: rules
        )
        payoff[i][j] = score.p1HalfPoints - score.p2HalfPoints
      }
    }

    let scale = 1_000
    let iterations = 64
    var p1Regret = Array(repeating: 0, count: m)
    var p2Regret = Array(repeating: 0, count: n)
    var p1StrategySum = Array(repeating: 0, count: m)
    var p1Prob = Array(repeating: 0, count: m)
    var p2Prob = Array(repeating: 0, count: n)
    var p1ActionValues = Array(repeating: 0, count: m)
    var p2ActionValues = Array(repeating: 0, count: n)

    for iter in 1...iterations {
      let p1Sum = fillNormalizedRegretStrategy(from: p1Regret, into: &p1Prob, scale: scale)
      let p2Sum = fillNormalizedRegretStrategy(from: p2Regret, into: &p2Prob, scale: scale)

      var p1Expected = 0
      for i in 0..<m {
        var val = 0
        for j in 0..<n {
          val += payoff[i][j] * p2Prob[j]
        }
        p1ActionValues[i] = val
        p1Expected += val * p1Prob[i]
      }
      p1Expected /= p1Sum

      for i in 0..<m {
        p1Regret[i] = max(0, p1Regret[i] + (p1ActionValues[i] - p1Expected))
        p1StrategySum[i] += p1Prob[i] * iter
      }

      // Alternating CFR+: recompute player 1's strategy from updated regrets before player 2 updates.
      _ = fillNormalizedRegretStrategy(from: p1Regret, into: &p1Prob, scale: scale)

      var p2Expected = 0
      for j in 0..<n {
        var val = 0
        for i in 0..<m {
          val -= payoff[i][j] * p1Prob[i]
        }
        p2ActionValues[j] = val
        p2Expected += val * p2Prob[j]
      }
      p2Expected /= p2Sum

      for j in 0..<n {
        p2Regret[j] = max(0, p2Regret[j] + (p2ActionValues[j] - p2Expected))
      }
    }

    let totalSum = max(1, p1StrategySum.reduce(0, +))
    var result = [0, 0, 0, 0, 0]
    for i in 0..<m {
      result[allowedMoves[i].rawValue] = (p1StrategySum[i] * scale + totalSum / 2) / totalSum
    }
    if result.reduce(0, +) == 0, let first = allowedMoves.first {
      result[first.rawValue] = scale
    }
    return result
  }

  private static func fillNormalizedRegretStrategy(
    from regrets: [Int],
    into target: inout [Int],
    scale: Int
  ) -> Int {
    let count = regrets.count
    guard count > 0 else { return 1 }
    var total = 0
    for r in regrets { total += r }
    if total <= 0 {
      let uniform = max(1, scale / count)
      for i in 0..<count { target[i] = uniform }
      return uniform * count
    }
    var sum = 0
    for i in 0..<count {
      let value = (regrets[i] * scale) / total
      target[i] = value
      sum += value
    }
    return max(1, sum)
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
    let allowedMoves: [Ideology] =
      if rules.allowFlipFlop || !enforceDialWindow {
        Ideology.allCases
      } else {
        myAnchor.availableDialOptions
      }
    let opponentAllowedMoves: [Ideology] =
      if rules.allowFlipFlop || !enforceDialWindow {
        Ideology.allCases
      } else if let opponentAnchor {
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
      if rules.useDualPartyScoring || rules.useHorseshoeRules {
        let weights = optimalDualWeights(
          myBase: myBase,
          opponentBase: opponentBase,
          myPartyBase: myPartyBase,
          opponentPartyBase: opponentPartyBase,
          myAnchor: enforceDialWindow ? myAnchor : nil,
          opponentAnchor: enforceDialWindow ? opponentAnchor : nil,
          allowedMoves: allowedMoves,
          opponentAllowedMoves: opponentAllowedMoves,
          rules: rules
        )
        return weightedPick(weights: weights, using: &rng) ?? allowedMoves.first ?? myAnchor
      }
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
          myAnchor: enforceDialWindow ? myAnchor : nil,
          opponentAnchor: enforceDialWindow ? opponentAnchor : nil,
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
      let closeGap = rules.useDualPartyScoring ? 14 : 4
      let mediumGap = rules.useDualPartyScoring ? 24 : 8
      var weights = [0, 0, 0, 0, 0]
      for entry in scoredMoves {
        let gapFromBest = maxScore - entry.score
        let weight: Int =
          if gapFromBest == 0 {
            10
          } else if gapFromBest <= closeGap {
            3
          } else if gapFromBest <= mediumGap {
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
    opponentAnchor: Ideology?,
    rules: RuleSet
  ) -> Int {
    if rules.useHorseshoeRules {
      var weight = 2
      if pick == base {
        weight += 3
      } else if base.mirrorOpposite == pick {
        weight = max(1, weight - 1)
      }
      if let partyBase {
        if pick == partyBase {
          weight += 3
        } else if partyBase.mirrorOpposite == pick {
          weight = max(1, weight - 1)
        }
      }
      if let opponentAnchor, rules.allowFlipFlop, !pick.isAvailable(from: opponentAnchor) {
        weight = max(1, weight - 1)
      }
      return weight
    }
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
    myAnchor: Ideology?,
    opponentAnchor: Ideology?,
    opponentMoves: [Ideology],
    rules: RuleSet
  ) -> Int {
    var total = 0
    for opponentMove in opponentMoves {
      let weight = opponentClosenessWeight(
        pick: opponentMove,
        base: opponentBase,
        partyBase: opponentPartyBase,
        opponentAnchor: opponentAnchor,
        rules: rules
      )
      let score = Scoring.scoreTurn(
        p1Move: candidate,
        p2Move: opponentMove,
        p1Base: myBase,
        p2Base: opponentBase,
        p1PartyBase: myPartyBase,
        p2PartyBase: opponentPartyBase,
        p1Anchor: myAnchor,
        p2Anchor: opponentAnchor,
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
