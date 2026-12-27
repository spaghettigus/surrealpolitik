/// One customizable part of a candidate avatar.
public enum CandidatePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case head
  case eyes
  case appendage
  case hat
}

/// Value describing the four customizable parts of a candidate avatar.
/// Unknown part names are reported through `unknownParts`, never silently replaced.
public struct CandidateLook: Equatable, Hashable, Codable, Sendable {
  public static let heads: [String] = ["boar", "vulture", "octopus", "elephant"]
  public static let eyes: [String] = ["monocle", "clockwork", "staring"]
  public static let appendages: [String] = ["tentacles", "claws", "hooves", "mechanical"]
  public static let hats: [String] = ["top_hat", "bowler", "slicked_part"]

  public static let boarMagnate = CandidateLook(
    head: "boar",
    eyes: "monocle",
    appendage: "claws",
    hat: "top_hat"
  )

  public static let vultureSenator = CandidateLook(
    head: "vulture",
    eyes: "clockwork",
    appendage: "tentacles",
    hat: "bowler"
  )

  public var head: String
  public var eyes: String
  public var appendage: String
  public var hat: String

  public init(head: String, eyes: String, appendage: String, hat: String) {
    self.head = head
    self.eyes = eyes
    self.appendage = appendage
    self.hat = hat
  }

  public static func allowedValues(for slot: CandidatePartSlot) -> [String] {
    switch slot {
    case .head: heads
    case .eyes: eyes
    case .appendage: appendages
    case .hat: hats
    }
  }

  public func value(for slot: CandidatePartSlot) -> String {
    switch slot {
    case .head: head
    case .eyes: eyes
    case .appendage: appendage
    case .hat: hat
    }
  }

  /// Every slot whose current value is not in `allowedValues(for:)`.
  public var unknownParts: [CandidatePartSlot: String] {
    var unknown: [CandidatePartSlot: String] = [:]
    for slot in CandidatePartSlot.allCases
    where !Self.allowedValues(for: slot).contains(value(for: slot)) {
      unknown[slot] = value(for: slot)
    }
    return unknown
  }

  public var isValid: Bool {
    unknownParts.isEmpty
  }
}
