import Foundation
import GameCore

/// Shared JSON coder factory so server and client agree on ISO-8601 date formatting.
public enum WireJSON {
  public static func makeEncoder(sortedKeys: Bool = false) -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting =
      sortedKeys ? [.sortedKeys, .withoutEscapingSlashes] : [.withoutEscapingSlashes]
    return encoder
  }

  public static func makeDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}

/// Response from `POST /v1/auth/apple/challenge`.
public struct AuthChallengeResponse: Codable, Hashable, Sendable {
  public let nonce: String
  public let expiresAt: Date

  public init(nonce: String, expiresAt: Date) {
    self.nonce = nonce
    self.expiresAt = expiresAt
  }
}

/// Request body for `POST /v1/auth/apple`.
public struct AppleSignInRequest: Codable, Hashable, Sendable {
  public let nonce: String
  public let identityToken: String
  public let authorizationCode: String

  public init(nonce: String, identityToken: String, authorizationCode: String) {
    self.nonce = nonce
    self.identityToken = identityToken
    self.authorizationCode = authorizationCode
  }
}

/// Response from `POST /v1/auth/apple` and debug-only local test sign-in.
public struct AuthSessionResponse: Codable, Hashable, Sendable {
  public let sessionToken: String
  public let expiresAt: Date
  public let account: AccountProfile

  public init(sessionToken: String, expiresAt: Date, account: AccountProfile) {
    self.sessionToken = sessionToken
    self.expiresAt = expiresAt
    self.account = account
  }
}

/// Account state returned by `GET /v1/account` and embedded in `AuthSessionResponse`.
public struct AccountProfile: Codable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let usernameNextChangeAt: Date?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let consentVersion: Int?
  public let requiredConsentVersion: Int
  public let activeMatchId: UUID?
  public let lastMatch: LastMatchSummary?

  public init(
    userId: UUID,
    username: String? = nil,
    usernameNextChangeAt: Date? = nil,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    consentVersion: Int? = nil,
    requiredConsentVersion: Int = GameWire.currentConsentVersion,
    activeMatchId: UUID? = nil,
    lastMatch: LastMatchSummary? = nil
  ) {
    self.userId = userId
    self.username = username
    self.usernameNextChangeAt = usernameNextChangeAt
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.consentVersion = consentVersion
    self.requiredConsentVersion = requiredConsentVersion
    self.activeMatchId = activeMatchId
    self.lastMatch = lastMatch
  }
}

/// Summary of the most recently finished match, letting a returning client show the outcome.
public struct LastMatchSummary: Codable, Hashable, Sendable {
  public let matchId: UUID
  public let outcome: WireMatchOutcome
  public let reason: WireEndReason
  public let forfeitedBy: WireForfeitSide?
  public let opponentUsername: String?
  public let opponentLook: CandidateLook?
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let finishedAt: Date

  public init(
    matchId: UUID,
    outcome: WireMatchOutcome,
    reason: WireEndReason,
    forfeitedBy: WireForfeitSide? = nil,
    opponentUsername: String? = nil,
    opponentLook: CandidateLook? = nil,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    finishedAt: Date
  ) {
    self.matchId = matchId
    self.outcome = outcome
    self.reason = reason
    self.forfeitedBy = forfeitedBy
    self.opponentUsername = opponentUsername
    self.opponentLook = opponentLook
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.finishedAt = finishedAt
  }
}

/// Request body for `PUT /v1/account/username`.
public struct UpdateUsernameRequest: Codable, Hashable, Sendable {
  public let username: String

  public init(username: String) {
    self.username = username
  }
}

/// Request body for `PUT /v1/account/consent`.
public struct UpdateConsentRequest: Codable, Hashable, Sendable {
  public let version: Int

  public init(version: Int) {
    self.version = version
  }
}

/// Forward-compatible machine-readable error codes returned by HTTP endpoints.
public enum HTTPErrorCode: Codable, Hashable, Sendable {
  case invalidToken
  case expiredNonce
  case invalidUsername
  case usernameTaken
  case usernameCooldown
  case reservedUsername
  case invalidConsentVersion
  case unauthorized
  case accountNotFound
  case internalError
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .invalidToken: "invalidToken"
    case .expiredNonce: "expiredNonce"
    case .invalidUsername: "invalidUsername"
    case .usernameTaken: "usernameTaken"
    case .usernameCooldown: "usernameCooldown"
    case .reservedUsername: "reservedUsername"
    case .invalidConsentVersion: "invalidConsentVersion"
    case .unauthorized: "unauthorized"
    case .accountNotFound: "accountNotFound"
    case .internalError: "internalError"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "invalidToken": self = .invalidToken
    case "expiredNonce": self = .expiredNonce
    case "invalidUsername": self = .invalidUsername
    case "usernameTaken": self = .usernameTaken
    case "usernameCooldown": self = .usernameCooldown
    case "reservedUsername": self = .reservedUsername
    case "invalidConsentVersion": self = .invalidConsentVersion
    case "unauthorized": self = .unauthorized
    case "accountNotFound": self = .accountNotFound
    case "internalError": self = .internalError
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

/// Structured HTTP error response for 400, 401, 409, 429, and 500 responses.
public struct HTTPErrorResponse: Codable, Hashable, Sendable {
  public let code: HTTPErrorCode
  public let retryAfter: Date?
  public let message: String?

  public init(
    code: HTTPErrorCode,
    retryAfter: Date? = nil,
    message: String? = nil
  ) {
    self.code = code
    self.retryAfter = retryAfter
    self.message = message
  }
}
