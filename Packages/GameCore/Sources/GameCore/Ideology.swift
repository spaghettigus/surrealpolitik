public enum DialShiftDirection: String, Codable, Hashable, Sendable {
  case left
  case hold
  case right
}

public struct DialTransition: Codable, Hashable, Sendable {
  public let direction: DialShiftDirection
  public let nextAnchor: Ideology
  public let unlocked: Ideology?
  public let locked: Ideology?

  public init(
    direction: DialShiftDirection,
    nextAnchor: Ideology,
    unlocked: Ideology?,
    locked: Ideology?
  ) {
    self.direction = direction
    self.nextAnchor = nextAnchor
    self.unlocked = unlocked
    self.locked = locked
  }
}

public enum HorseshoeTier: Int, Codable, Hashable, Sendable {
  case extreme = 0
  case mainstream = 1
  case moderate = 2
}

public enum HorseshoeMatchup: String, Codable, Hashable, Sendable {
  case defeats
  case losesTo
  case clash
  case mirror
}

public enum Ideology: Int, CaseIterable, Codable, Hashable, Sendable {
  case radical = 0
  case liberal = 1
  case moderate = 2
  case conservative = 3
  case reactionary = 4

  public var displayName: String {
    switch self {
    case .radical: "Radical"
    case .liberal: "Liberal"
    case .moderate: "Moderate"
    case .conservative: "Conservative"
    case .reactionary: "Reactionary"
    }
  }

  /// Legacy v3/v4/v5 5-cycle comparison: ideology `i` defeats `(i + 1) % 5` and `(i + 3) % 5`.
  public func defeats(_ other: Ideology) -> Bool {
    let diff = (other.rawValue - self.rawValue + 5) % 5
    return diff == 1 || diff == 3
  }

  /// v6 3-tier horseshoe classification:
  /// Extremes (`radical`, `reactionary`) > Mainstream (`liberal`, `conservative`) > `moderate` > Extremes.
  public var horseshoeTier: HorseshoeTier {
    switch self {
    case .radical, .reactionary: .extreme
    case .liberal, .conservative: .mainstream
    case .moderate: .moderate
    }
  }

  /// Mirror-opposite ideology across the left-right axis (`radical <-> reactionary`,
  /// `liberal <-> conservative`). `moderate` has `nil` (centrist flexibility, zero betrayal).
  public var mirrorOpposite: Ideology? {
    switch self {
    case .radical: .reactionary
    case .liberal: .conservative
    case .moderate: nil
    case .conservative: .liberal
    case .reactionary: .radical
    }
  }

  /// v6 3-tier horseshoe matchup between `self` and `other`:
  /// - Extremes defeat Mainstream; Mainstream defeats Moderate; Moderate defeats Extremes.
  /// - Same-tier distinct stances (`liberal` vs `conservative`, `radical` vs `reactionary`) are a `.clash`
  ///   decided by higher Conviction Score.
  /// - Identical stances are a `.mirror` decided by Authentic Voice (`+1%`) if one has higher Conviction.
  public func horseshoeMatchup(against other: Ideology) -> HorseshoeMatchup {
    if self == other { return .mirror }
    let myTier = horseshoeTier.rawValue
    let theirTier = other.horseshoeTier.rawValue
    if myTier == theirTier { return .clash }
    return (theirTier - myTier + 3) % 3 == 1 ? .defeats : .losesTo
  }

  public func circularDistance(to other: Ideology) -> Int {
    let diff = abs(self.rawValue - other.rawValue)
    return min(diff, 5 - diff)
  }

  /// Moves around the 5-ideology circle by `steps` (positive or negative).
  public func shifted(by steps: Int) -> Ideology {
    let delta = steps % 5
    let normalized = (rawValue + delta + 5) % 5
    return Ideology.allCases[normalized]
  }

  /// The 3 adjacent choices available when the dial is anchored on `self`.
  public var availableDialOptions: [Ideology] {
    [shifted(by: -1), self, shifted(by: 1)]
  }

  /// The 2 opposite choices locked out when the dial is anchored on `self`.
  public var lockedDialOptions: [Ideology] {
    [shifted(by: 2), shifted(by: -2)]
  }

  /// Whether `self` can be picked when the dial is anchored on `anchor`.
  public func isAvailable(from anchor: Ideology) -> Bool {
    circularDistance(to: anchor) <= 1
  }

  /// Describes how the 3-choice pinwheel shifts when picking `pick` from anchor `self`.
  public func dialTransition(for pick: Ideology) -> DialTransition? {
    if pick == shifted(by: -1) {
      return DialTransition(
        direction: .left,
        nextAnchor: pick,
        unlocked: shifted(by: -2),
        locked: shifted(by: 1)
      )
    }
    if pick == self {
      return DialTransition(
        direction: .hold,
        nextAnchor: self,
        unlocked: nil,
        locked: nil
      )
    }
    if pick == shifted(by: 1) {
      return DialTransition(
        direction: .right,
        nextAnchor: pick,
        unlocked: shifted(by: 2),
        locked: shifted(by: -1)
      )
    }
    return nil
  }
}
