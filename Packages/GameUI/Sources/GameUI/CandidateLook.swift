/// Value describing the four customizable parts of a candidate avatar.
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
}
