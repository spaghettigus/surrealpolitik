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

  public static func chooseMove(
    strategy: ComputerStrategy,
    myBase: Ideology,
    opponentBase: Ideology,
    using rng: inout some RandomNumberGenerator
  ) -> Ideology {
    switch strategy {
    case .random:
      return Ideology.allCases.randomElement(using: &rng) ?? myBase
    case .loyal:
      return weightedPick(weights: loyalWeights(myBase: myBase), using: &rng) ?? myBase
    case .optimal:
      return weightedPick(
        weights: optimalWeights(myBase: myBase, opponentBase: opponentBase),
        using: &rng
      ) ?? myBase
    }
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
