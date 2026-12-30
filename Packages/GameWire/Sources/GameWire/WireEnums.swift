import Foundation
import GameCore

public enum QueueLeftReason: Codable, Hashable, Sendable {
  case requested
  case replaced
  case serverDraining
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .requested: "requested"
    case .replaced: "replaced"
    case .serverDraining: "serverDraining"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "requested": self = .requested
    case "replaced": self = .replaced
    case "serverDraining": self = .serverDraining
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Why a queued player is not being paired. A reason added later decodes as `unknown`.
public enum WireQueueHoldReason: String, Codable, Hashable, Sendable {
  case seasonRollingOver
  case unknown

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self = Self(rawValue: try container.decode(String.self)) ?? .unknown
  }
}

public enum MoveRejectionReason: Codable, Hashable, Sendable {
  case staleTurn
  case alreadySubmitted
  case outOfWindow
  case matchFinished
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .staleTurn: "staleTurn"
    case .alreadySubmitted: "alreadySubmitted"
    case .outOfWindow: "outOfWindow"
    case .matchFinished: "matchFinished"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "staleTurn": self = .staleTurn
    case "alreadySubmitted": self = .alreadySubmitted
    case "outOfWindow": self = .outOfWindow
    case "matchFinished": self = .matchFinished
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireErrorCode: Codable, Hashable, Sendable {
  case unknownMessageType
  case invalidPayload
  case incompleteBases
  case invalidLook
  case invalidParty
  case alreadyInMatch
  case notInMatch
  case serverBusy
  case unsupportedProtocol
  case usernameRequired
  case consentRequired
  case unownedItem
  case computerOfferNotReady
  case queueCooldown
  case rematchUnavailable
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .unknownMessageType: "unknownMessageType"
    case .invalidPayload: "invalidPayload"
    case .incompleteBases: "incompleteBases"
    case .invalidLook: "invalidLook"
    case .invalidParty: "invalidParty"
    case .alreadyInMatch: "alreadyInMatch"
    case .notInMatch: "notInMatch"
    case .serverBusy: "serverBusy"
    case .unsupportedProtocol: "unsupportedProtocol"
    case .usernameRequired: "usernameRequired"
    case .consentRequired: "consentRequired"
    case .unownedItem: "unownedItem"
    case .computerOfferNotReady: "computerOfferNotReady"
    case .queueCooldown: "queueCooldown"
    case .rematchUnavailable: "rematchUnavailable"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "unknownMessageType": self = .unknownMessageType
    case "invalidPayload": self = .invalidPayload
    case "incompleteBases": self = .incompleteBases
    case "invalidLook": self = .invalidLook
    case "invalidParty": self = .invalidParty
    case "alreadyInMatch": self = .alreadyInMatch
    case "notInMatch": self = .notInMatch
    case "serverBusy": self = .serverBusy
    case "unsupportedProtocol": self = .unsupportedProtocol
    case "usernameRequired": self = .usernameRequired
    case "consentRequired": self = .consentRequired
    case "unownedItem": self = .unownedItem
    case "computerOfferNotReady": self = .computerOfferNotReady
    case "queueCooldown": self = .queueCooldown
    case "rematchUnavailable": self = .rematchUnavailable
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireMatchOutcome: Codable, Hashable, Sendable {
  case youWon
  case opponentWon
  case draw
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .youWon: "youWon"
    case .opponentWon: "opponentWon"
    case .draw: "draw"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "youWon": self = .youWon
    case "opponentWon": self = .opponentWon
    case "draw": self = .draw
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireEndReason: Codable, Hashable, Sendable {
  case completed
  case forfeitQuit
  case forfeitMissedTurns
  case doubleForfeit
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .completed: "completed"
    case .forfeitQuit: "forfeitQuit"
    case .forfeitMissedTurns: "forfeitMissedTurns"
    case .doubleForfeit: "doubleForfeit"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "completed": self = .completed
    case "forfeitQuit": self = .forfeitQuit
    case "forfeitMissedTurns": self = .forfeitMissedTurns
    case "doubleForfeit": self = .doubleForfeit
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireForfeitSide: Codable, Hashable, Sendable {
  case you
  case opponent
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .you: "you"
    case .opponent: "opponent"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "you": self = .you
    case "opponent": self = .opponent
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireStageHost: Codable, Hashable, Sendable {
  case you
  case opponent
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .you: "you"
    case .opponent: "opponent"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "you": self = .you
    case "opponent": self = .opponent
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireRelativeWinner: Codable, Hashable, Sendable {
  case you
  case opponent
  case none
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .you: "you"
    case .opponent: "opponent"
    case .none: "none"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "you": self = .you
    case "opponent": self = .opponent
    case "none": self = .none
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WirePhase: Codable, Hashable, Sendable {
  case awaitingMoves(turnIndex: Int, isSuddenDeath: Bool)
  case finished(outcome: WireMatchOutcome, reason: WireEndReason)
  case unknown(kind: String)

  private enum CodingKeys: String, CodingKey {
    case kind
    case turnIndex
    case isSuddenDeath
    case outcome
    case reason
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try container.decode(String.self, forKey: .kind)
    switch kind {
    case "awaitingMoves":
      let turnIndex = try container.decode(Int.self, forKey: .turnIndex)
      let isSuddenDeath = try container.decode(Bool.self, forKey: .isSuddenDeath)
      self = .awaitingMoves(turnIndex: turnIndex, isSuddenDeath: isSuddenDeath)
    case "finished":
      let outcome = try container.decode(WireMatchOutcome.self, forKey: .outcome)
      let reason = try container.decode(WireEndReason.self, forKey: .reason)
      self = .finished(outcome: outcome, reason: reason)
    default:
      self = .unknown(kind: kind)
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      try container.encode("awaitingMoves", forKey: .kind)
      try container.encode(turnIndex, forKey: .turnIndex)
      try container.encode(isSuddenDeath, forKey: .isSuddenDeath)
    case .finished(let outcome, let reason):
      try container.encode("finished", forKey: .kind)
      try container.encode(outcome, forKey: .outcome)
      try container.encode(reason, forKey: .reason)
    case .unknown(let kind):
      try container.encode(kind, forKey: .kind)
    }
  }
}

public enum WireComputerDifficulty: Codable, Hashable, Sendable {
  case easy
  case medium
  case hard
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .easy: "easy"
    case .medium: "medium"
    case .hard: "hard"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "easy": self = .easy
    case "medium": self = .medium
    case "hard": self = .hard
    default: self = .unknown(rawValue)
    }
  }

  public init(core: ComputerMatchDifficulty) {
    switch core {
    case .easy: self = .easy
    case .medium: self = .medium
    case .hard: self = .hard
    }
  }

  public var coreDifficulty: ComputerMatchDifficulty? {
    switch self {
    case .easy: .easy
    case .medium: .medium
    case .hard: .hard
    case .unknown: nil
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireRematchStage: Codable, Hashable, Sendable {
  case opening
  case doubleDown
  case realpolitik
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .opening: "opening"
    case .doubleDown: "doubleDown"
    case .realpolitik: "realpolitik"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "opening": self = .opening
    case "doubleDown": self = .doubleDown
    case "realpolitik": self = .realpolitik
    default: self = .unknown(rawValue)
    }
  }

  public init(core: RematchStage) {
    switch core {
    case .opening: self = .opening
    case .doubleDown: self = .doubleDown
    case .realpolitik: self = .realpolitik
    }
  }

  public var coreStage: RematchStage? {
    switch self {
    case .opening: .opening
    case .doubleDown: .doubleDown
    case .realpolitik: .realpolitik
    case .unknown: nil
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireRematchUnavailableReason: Codable, Hashable, Sendable {
  case opponentLeft
  case opponentDeclined
  case expired
  case notEligible
  case rateLimited
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .opponentLeft: "opponentLeft"
    case .opponentDeclined: "opponentDeclined"
    case .expired: "expired"
    case .notEligible: "notEligible"
    case .rateLimited: "rateLimited"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "opponentLeft": self = .opponentLeft
    case "opponentDeclined": self = .opponentDeclined
    case "expired": self = .expired
    case "notEligible": self = .notEligible
    case "rateLimited": self = .rateLimited
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public enum WireReportReason: Codable, Hashable, Sendable {
  case inappropriateUsername
  case abusiveBehavior
  case cheating
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .inappropriateUsername: "inappropriateUsername"
    case .abusiveBehavior: "abusiveBehavior"
    case .cheating: "cheating"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "inappropriateUsername": self = .inappropriateUsername
    case "abusiveBehavior": self = .abusiveBehavior
    case "cheating": self = .cheating
    default: self = .unknown(rawValue)
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    self.init(rawValue: try container.decode(String.self))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}
