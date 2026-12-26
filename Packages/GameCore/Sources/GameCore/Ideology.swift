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

  /// Ideology `i` defeats `(i + 1) % 5` and `(i + 3) % 5`.
  public func defeats(_ other: Ideology) -> Bool {
    let diff = (other.rawValue - self.rawValue + 5) % 5
    return diff == 1 || diff == 3
  }

  public func circularDistance(to other: Ideology) -> Int {
    let diff = abs(self.rawValue - other.rawValue)
    return min(diff, 5 - diff)
  }
}
