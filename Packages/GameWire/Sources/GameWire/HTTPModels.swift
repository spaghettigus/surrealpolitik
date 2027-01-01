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

  /// Normalizes a date to whole seconds toward the past so ISO-8601 round-trips identically.
  public static func truncateToWholeSecond(_ date: Date) -> Date {
    Date(timeIntervalSince1970: floor(date.timeIntervalSince1970))
  }

  /// Normalizes a cooldown or retry deadline to whole seconds toward the future so clients never retry early.
  public static func ceilingToWholeSecond(_ date: Date) -> Date {
    Date(timeIntervalSince1970: ceil(date.timeIntervalSince1970))
  }
}

/// Response from `POST /v1/auth/apple/challenge`.
public struct AuthChallengeResponse: Codable, Hashable, Sendable {
  public let nonce: String
  public let expiresAt: Date

  public init(nonce: String, expiresAt: Date) {
    self.nonce = nonce
    self.expiresAt = WireJSON.truncateToWholeSecond(expiresAt)
  }
}

/// Request body for `POST /v1/auth/apple`.
public struct AppleSignInRequest: Codable, Hashable, Sendable, CustomStringConvertible,
  CustomDebugStringConvertible
{
  public let nonce: String
  public let identityToken: String
  public let authorizationCode: String

  public init(nonce: String, identityToken: String, authorizationCode: String) {
    self.nonce = nonce
    self.identityToken = identityToken
    self.authorizationCode = authorizationCode
  }

  public var description: String {
    "AppleSignInRequest(nonce: <redacted>, identityToken: <redacted>, authorizationCode: <redacted>)"
  }

  public var debugDescription: String { description }
}

/// Response from `POST /v1/auth/apple` and debug-only local test sign-in.
public struct AuthSessionResponse: Codable, Hashable, Sendable, CustomStringConvertible,
  CustomDebugStringConvertible
{
  public let sessionToken: String
  public let expiresAt: Date
  public let account: AccountProfile

  public init(sessionToken: String, expiresAt: Date, account: AccountProfile) {
    self.sessionToken = sessionToken
    self.expiresAt = WireJSON.truncateToWholeSecond(expiresAt)
    self.account = account
  }

  public var description: String {
    "AuthSessionResponse(sessionToken: <redacted>, expiresAt: \(expiresAt), userId: \(account.userId))"
  }

  public var debugDescription: String { description }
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
  public let badges: [WireSeasonBadge]
  public let partyId: String?

  public init(
    userId: UUID,
    username: String? = nil,
    usernameNextChangeAt: Date? = nil,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    consentVersion: Int? = nil,
    requiredConsentVersion: Int = GameWire.currentConsentVersion,
    activeMatchId: UUID? = nil,
    lastMatch: LastMatchSummary? = nil,
    badges: [WireSeasonBadge] = [],
    partyId: String? = nil
  ) {
    self.userId = userId
    self.username = username
    self.usernameNextChangeAt = usernameNextChangeAt.map(WireJSON.ceilingToWholeSecond)
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.consentVersion = consentVersion
    self.requiredConsentVersion = requiredConsentVersion
    self.activeMatchId = activeMatchId
    self.lastMatch = lastMatch
    self.badges = badges
    self.partyId = partyId
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    userId = try container.decode(UUID.self, forKey: .userId)
    username = try container.decodeIfPresent(String.self, forKey: .username)
    usernameNextChangeAt = try container.decodeIfPresent(Date.self, forKey: .usernameNextChangeAt)
    currentSeasonElo = try container.decode(Int.self, forKey: .currentSeasonElo)
    lifetimeBestElo = try container.decode(Int.self, forKey: .lifetimeBestElo)
    consentVersion = try container.decodeIfPresent(Int.self, forKey: .consentVersion)
    requiredConsentVersion = try container.decode(Int.self, forKey: .requiredConsentVersion)
    activeMatchId = try container.decodeIfPresent(UUID.self, forKey: .activeMatchId)
    lastMatch = try container.decodeIfPresent(LastMatchSummary.self, forKey: .lastMatch)
    badges = try container.decodeIfPresent([WireSeasonBadge].self, forKey: .badges) ?? []
    partyId = try container.decodeIfPresent(String.self, forKey: .partyId)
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
  public let electionResult: WireMatchElectionResult?

  public init(
    matchId: UUID,
    outcome: WireMatchOutcome,
    reason: WireEndReason,
    forfeitedBy: WireForfeitSide? = nil,
    opponentUsername: String? = nil,
    opponentLook: CandidateLook? = nil,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    finishedAt: Date,
    electionResult: WireMatchElectionResult? = nil
  ) {
    self.matchId = matchId
    self.outcome = outcome
    self.reason = reason
    self.forfeitedBy = forfeitedBy
    self.opponentUsername = opponentUsername
    self.opponentLook = opponentLook
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.finishedAt = WireJSON.truncateToWholeSecond(finishedAt)
    self.electionResult = electionResult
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
  case activeMatchInProgress
  case invalidSeasonId
  case seasonNotFound
  case invalidPassSeason
  case passNotOwned
  case passAlreadyCompleted
  case purchasesDisabled
  case invalidPurchaseReceipt
  case purchaseBoundToAnotherAccount
  case purchaseRevoked
  case inappropriateUsername
  case playerNotFound
  case cannotReportSelf
  case reportAlreadySubmitted
  case userBlocked
  case internalError
  case challengeNotFound
  case challengeExpired
  case cannotChallengeSelf
  case partySwitchDenied
  case filingFreezeActive
  case frontrunnerEmbargo
  case accountSuspended
  case basesCooldown
  case passClaimNotEligible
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
    case .activeMatchInProgress: "activeMatchInProgress"
    case .invalidSeasonId: "invalidSeasonId"
    case .seasonNotFound: "seasonNotFound"
    case .invalidPassSeason: "invalidPassSeason"
    case .passNotOwned: "passNotOwned"
    case .passAlreadyCompleted: "passAlreadyCompleted"
    case .purchasesDisabled: "purchasesDisabled"
    case .invalidPurchaseReceipt: "invalidPurchaseReceipt"
    case .purchaseBoundToAnotherAccount: "purchaseBoundToAnotherAccount"
    case .purchaseRevoked: "purchaseRevoked"
    case .inappropriateUsername: "inappropriateUsername"
    case .playerNotFound: "playerNotFound"
    case .cannotReportSelf: "cannotReportSelf"
    case .reportAlreadySubmitted: "reportAlreadySubmitted"
    case .userBlocked: "userBlocked"
    case .internalError: "internalError"
    case .challengeNotFound: "challengeNotFound"
    case .challengeExpired: "challengeExpired"
    case .cannotChallengeSelf: "cannotChallengeSelf"
    case .partySwitchDenied: "partySwitchDenied"
    case .filingFreezeActive: "filingFreezeActive"
    case .frontrunnerEmbargo: "frontrunnerEmbargo"
    case .accountSuspended: "accountSuspended"
    case .basesCooldown: "basesCooldown"
    case .passClaimNotEligible: "passClaimNotEligible"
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
    case "activeMatchInProgress": self = .activeMatchInProgress
    case "invalidSeasonId": self = .invalidSeasonId
    case "seasonNotFound": self = .seasonNotFound
    case "invalidPassSeason": self = .invalidPassSeason
    case "passNotOwned": self = .passNotOwned
    case "passAlreadyCompleted": self = .passAlreadyCompleted
    case "purchasesDisabled": self = .purchasesDisabled
    case "invalidPurchaseReceipt": self = .invalidPurchaseReceipt
    case "purchaseBoundToAnotherAccount": self = .purchaseBoundToAnotherAccount
    case "purchaseRevoked": self = .purchaseRevoked
    case "inappropriateUsername": self = .inappropriateUsername
    case "playerNotFound": self = .playerNotFound
    case "cannotReportSelf": self = .cannotReportSelf
    case "reportAlreadySubmitted": self = .reportAlreadySubmitted
    case "userBlocked": self = .userBlocked
    case "internalError": self = .internalError
    case "challengeNotFound": self = .challengeNotFound
    case "challengeExpired": self = .challengeExpired
    case "cannotChallengeSelf": self = .cannotChallengeSelf
    case "partySwitchDenied": self = .partySwitchDenied
    case "filingFreezeActive": self = .filingFreezeActive
    case "frontrunnerEmbargo": self = .frontrunnerEmbargo
    case "accountSuspended": self = .accountSuspended
    case "basesCooldown": self = .basesCooldown
    case "passClaimNotEligible": self = .passClaimNotEligible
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
    self.retryAfter = retryAfter.map(WireJSON.ceilingToWholeSecond)
    self.message = message
  }
}
