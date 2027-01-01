import Foundation
import GameCore
internal import GameWire

// MARK: - Auth & Account Types

public struct ClientAuthChallenge: Equatable, Hashable, Sendable {
  public let nonce: String
  public let expiresAt: Date

  public init(nonce: String, expiresAt: Date) {
    self.nonce = nonce
    self.expiresAt = expiresAt
  }
}

public enum ClientMatchOutcome: Equatable, Hashable, Sendable {
  case youWon
  case opponentWon
  case draw
  case unknown(String)

  public var visibleOutcome: VisibleMatchOutcome? {
    switch self {
    case .youWon: .youWon
    case .opponentWon: .opponentWon
    case .draw: .draw
    case .unknown: nil
    }
  }
}

public enum ClientForfeitSide: Equatable, Hashable, Sendable {
  case you
  case opponent
  case unknown(String)
}

public enum ClientMatchEndReason: Equatable, Hashable, Sendable {
  case completed
  case forfeitQuit
  case forfeitMissedTurns
  case doubleForfeit
  case unknown(String)

  public var coreReason: MatchEndReason? {
    switch self {
    case .completed: .completed
    case .forfeitQuit: .forfeitQuit
    case .forfeitMissedTurns: .forfeitMissedTurns
    case .doubleForfeit: .doubleForfeit
    case .unknown: nil
    }
  }
}

public struct ClientLastMatch: Equatable, Hashable, Sendable {
  public let matchId: UUID
  public let outcome: ClientMatchOutcome
  public let reason: ClientMatchEndReason
  public let forfeitedBy: ClientForfeitSide?
  public let opponentUsername: String?
  public let opponentLook: CandidateLook?
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let finishedAt: Date
  public let electionResult: ClientMatchElectionResult?

  public init(
    matchId: UUID,
    outcome: ClientMatchOutcome,
    reason: ClientMatchEndReason,
    forfeitedBy: ClientForfeitSide? = nil,
    opponentUsername: String? = nil,
    opponentLook: CandidateLook? = nil,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    finishedAt: Date,
    electionResult: ClientMatchElectionResult? = nil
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
    self.electionResult = electionResult
  }
}

public struct ClientAccount: Equatable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let usernameNextChangeAt: Date?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let consentVersion: Int?
  public let requiredConsentVersion: Int
  public let activeMatchId: UUID?
  public let lastMatch: ClientLastMatch?
  public let badges: [ClientSeasonBadge]
  public let partyId: String?

  public init(
    userId: UUID,
    username: String? = nil,
    usernameNextChangeAt: Date? = nil,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    consentVersion: Int? = nil,
    requiredConsentVersion: Int = AccountHTTPClient.currentConsentVersion,
    activeMatchId: UUID? = nil,
    lastMatch: ClientLastMatch? = nil,
    badges: [ClientSeasonBadge] = [],
    partyId: String? = nil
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
    self.badges = badges
    self.partyId = partyId
  }
}

public struct ClientAuthSession: Equatable, Hashable, Sendable, CustomStringConvertible,
  CustomDebugStringConvertible, CustomReflectable
{
  public let sessionToken: String
  public let expiresAt: Date
  public let account: ClientAccount

  public init(sessionToken: String, expiresAt: Date, account: ClientAccount) {
    self.sessionToken = sessionToken
    self.expiresAt = expiresAt
    self.account = account
  }

  public var description: String {
    "ClientAuthSession(sessionToken: <redacted>, expiresAt: \(expiresAt), userId: \(account.userId))"
  }

  public var debugDescription: String { description }

  public var customMirror: Mirror {
    Mirror(
      self,
      children: [
        "sessionToken": "<redacted>",
        "expiresAt": expiresAt,
        "account": account,
      ],
      displayStyle: .struct
    )
  }
}

// MARK: - Match & Queue Types

/// Why the server is holding the queue instead of pairing.
public enum ClientQueueHoldReason: Equatable, Hashable, Sendable {
  case seasonRollingOver
  /// A reason this build does not know yet.
  case other
}

public struct ClientQueueProgress: Equatable, Hashable, Sendable {
  public let waitSeconds: Int
  public let waitedMs: Int
  public let ratingWindow: Int
  public let queueSize: Int?
  public let hold: ClientQueueHoldReason?
  public let computerOffer: ClientComputerOffer?

  public init(
    waitSeconds: Int,
    waitedMs: Int? = nil,
    ratingWindow: Int,
    queueSize: Int? = nil,
    hold: ClientQueueHoldReason? = nil,
    computerOffer: ClientComputerOffer? = nil
  ) {
    self.waitSeconds = waitSeconds
    self.waitedMs = waitedMs ?? (waitSeconds * 1_000)
    self.ratingWindow = ratingWindow
    self.queueSize = queueSize
    self.hold = hold
    self.computerOffer = computerOffer
  }
}

public struct ClientTurnDeadline: Equatable, Sendable {
  public let turnIndex: Int
  public let opensAt: ContinuousClock.Instant
  public let closesAt: ContinuousClock.Instant
  public let limitMs: Int

  public init(
    turnIndex: Int,
    opensAt: ContinuousClock.Instant,
    closesAt: ContinuousClock.Instant,
    limitMs: Int
  ) {
    self.turnIndex = turnIndex
    self.opensAt = opensAt
    self.closesAt = closesAt
    self.limitMs = limitMs
  }
}

public struct ClientMatchStage: Equatable, Hashable, Sendable {
  /// Always `.you` for active-player-owned stage presentation (`nil` on older servers omitting `stage`).
  public let host: RelativeStageHost?
  public let activeThemeId: String
  public let activeLightingId: String
  public let activeChromeId: String
  public let activePinwheelId: String
  public let yourPodiumId: String
  public let opponentPodiumId: String

  public init(
    host: RelativeStageHost? = .you,
    activeThemeId: String = StageCatalog.standardBroadsheetId,
    activeLightingId: String = StageCatalog.parlorDaylightId,
    activeChromeId: String = StageCatalog.fineCottonChromeId,
    activePinwheelId: String = StageCatalog.classicVellumPinwheelId,
    yourPodiumId: String = StageCatalog.broadsheetLecternId,
    opponentPodiumId: String = StageCatalog.broadsheetLecternId
  ) {
    self.host = host
    self.activeThemeId = activeThemeId
    self.activeLightingId = activeLightingId
    self.activeChromeId = activeChromeId
    self.activePinwheelId = activePinwheelId
    self.yourPodiumId = yourPodiumId
    self.opponentPodiumId = opponentPodiumId
  }

  /// Complete 5-slot active-player stage & UI/UX presentation.
  public var activeStageLook: StageLook {
    StageLook(
      themeId: activeThemeId,
      podiumId: yourPodiumId,
      lightingId: activeLightingId,
      chromeId: activeChromeId,
      pinwheelId: activePinwheelId
    )
  }

  /// Legacy alias returning the active player's stage presentation.
  public var hostStageLook: StageLook {
    activeStageLook
  }
}

public struct ClientMatchBoard: Equatable, Sendable {
  public let visibleState: PlayerVisibleMatchState
  public let rules: RuleSet
  public let opponentLook: CandidateLook
  public let yourUsername: String?
  public let opponentUsername: String?
  public let opponentUserId: UUID?
  public let deadline: ClientTurnDeadline?
  public let opponentConnected: Bool
  public let opponentHasLocked: Bool
  public let stage: ClientMatchStage
  public let opponentIsComputer: Bool
  public let opponentComputerDifficulty: ComputerMatchDifficulty?
  public let series: ClientRematchSeries?
  public let opponentReportCard: PlayerReportCard?
  public let opponentStageLook: StageLook?
  public let electionBanner: ClientMatchElectionBanner?

  public init(
    visibleState: PlayerVisibleMatchState,
    rules: RuleSet,
    opponentLook: CandidateLook,
    yourUsername: String? = nil,
    opponentUsername: String? = nil,
    opponentUserId: UUID? = nil,
    deadline: ClientTurnDeadline? = nil,
    opponentConnected: Bool = true,
    opponentHasLocked: Bool = false,
    stage: ClientMatchStage = ClientMatchStage(),
    opponentIsComputer: Bool = false,
    opponentComputerDifficulty: ComputerMatchDifficulty? = nil,
    series: ClientRematchSeries? = nil,
    opponentReportCard: PlayerReportCard? = nil,
    opponentStageLook: StageLook? = nil,
    electionBanner: ClientMatchElectionBanner? = nil
  ) {
    self.visibleState = visibleState
    self.rules = rules
    self.opponentLook = opponentLook
    self.yourUsername = yourUsername
    self.opponentUsername = opponentUsername
    self.opponentUserId = opponentUserId
    self.deadline = deadline
    self.opponentConnected = opponentConnected
    self.opponentHasLocked = opponentHasLocked
    self.stage = stage
    self.opponentIsComputer = opponentIsComputer
    self.opponentComputerDifficulty = opponentComputerDifficulty
    self.series = series
    self.opponentReportCard = opponentReportCard
    self.opponentStageLook = opponentStageLook
    self.electionBanner = electionBanner
  }
}

public struct ClientRatingChange: Equatable, Hashable, Sendable {
  public let before: Int
  public let after: Int
  public var delta: Int { after - before }

  public init(before: Int, after: Int) {
    self.before = before
    self.after = after
  }
}

public struct ClientMatchFinished: Equatable, Hashable, Sendable {
  public let outcome: ClientMatchOutcome
  public let reason: ClientMatchEndReason
  public let forfeitedBy: ClientForfeitSide?
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let yourRating: ClientRatingChange?
  public let series: ClientRematchSeries?
  public let rematchWindowMs: Int?
  public let opponentIsComputer: Bool
  public let electionResult: ClientMatchElectionResult?

  public init(
    outcome: ClientMatchOutcome,
    reason: ClientMatchEndReason,
    forfeitedBy: ClientForfeitSide? = nil,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    yourRating: ClientRatingChange? = nil,
    series: ClientRematchSeries? = nil,
    rematchWindowMs: Int? = nil,
    opponentIsComputer: Bool = false,
    electionResult: ClientMatchElectionResult? = nil
  ) {
    self.outcome = outcome
    self.reason = reason
    self.forfeitedBy = forfeitedBy
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.yourRating = yourRating
    self.series = series
    self.rematchWindowMs = rematchWindowMs
    self.opponentIsComputer = opponentIsComputer
    self.electionResult = electionResult
  }
}

public enum ClientMoveRejectionReason: Equatable, Hashable, Sendable {
  case staleTurn
  case alreadySubmitted
  case outOfWindow
  case matchFinished
  case unknown(String)
}

public struct ClientMoveRejection: Equatable, Hashable, Sendable {
  public let turnIndex: Int
  public let reason: ClientMoveRejectionReason
  public let allowed: [Ideology]?

  public init(
    turnIndex: Int,
    reason: ClientMoveRejectionReason,
    allowed: [Ideology]? = nil
  ) {
    self.turnIndex = turnIndex
    self.reason = reason
    self.allowed = allowed
  }
}

public enum ClientServerErrorCode: Equatable, Hashable, Sendable {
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
}

public struct ClientServerError: Equatable, Hashable, Sendable {
  public let code: ClientServerErrorCode
  public let unknownParts: [String: String]?
  public let retryAfterSeconds: Int?

  public init(
    code: ClientServerErrorCode,
    unknownParts: [String: String]? = nil,
    retryAfterSeconds: Int? = nil
  ) {
    self.code = code
    self.unknownParts = unknownParts
    self.retryAfterSeconds = retryAfterSeconds
  }
}

public enum ClientStopReason: Equatable, Hashable, Sendable {
  case sessionReplaced
  case unauthorized
  case protocolError
  case matchAbandoned
  case reconnectBudgetExhausted
  case tokenStorageFailed
  case resultFetchFailed
  case closedByUser
}

public enum ClientLinkState: Equatable, Hashable, Sendable {
  case idle
  case connecting
  case live
  case reconnecting
  case suspended
  case stopped(reason: ClientStopReason)
}

public enum ClientMatchEvent: Equatable, Sendable {
  case searching(ClientQueueProgress)
  case started(ClientMatchBoard)
  case synced(ClientMatchBoard)
  case moveLocked(turnIndex: Int)
  case opponentLocked(turnIndex: Int)
  case opponentPresence(isConnected: Bool)
  case resolved(VisibleTurnResolution, ClientMatchBoard)
  case finished(ClientMatchFinished)
  case rematchOffer(ClientRematchOffer)
  case rematchUnavailable(ClientRematchUnavailableReason)
  case rejected(ClientMoveRejection)
  case quitFailed(message: String)
  case linkChanged(ClientLinkState)
  case unacknowledgedPickMissed(turnIndex: Int)
  case serverError(ClientServerError)
}

// MARK: - HTTP Error Types

public enum ClientHTTPErrorCode: Equatable, Hashable, Sendable {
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
  case unknown(String)
}

/// Public client representation of a player's non-expiring Content Pass library and progress.
public struct ClientPassStatus: Equatable, Hashable, Sendable {
  public let activeSeasonId: String
  public let selectedActivePassId: String
  public let purchasesEnabled: Bool
  public let entitlements: [String: PassEntitlement]
  public let itemMastery: [String: Int]

  public init(
    activeSeasonId: String = PassCatalog.activeSeasonId,
    selectedActivePassId: String = PassCatalog.activeSeasonId,
    purchasesEnabled: Bool = false,
    entitlements: [String: PassEntitlement] = [:],
    itemMastery: [String: Int] = [:]
  ) {
    self.activeSeasonId = activeSeasonId
    self.selectedActivePassId = selectedActivePassId
    self.purchasesEnabled = purchasesEnabled
    self.entitlements = entitlements
    self.itemMastery = itemMastery
  }
}

public enum ClientHTTPError: Error, Equatable, Sendable {
  case server(
    statusCode: Int,
    code: ClientHTTPErrorCode,
    retryAfter: Date?,
    message: String?
  )
  case unexpectedStatus(statusCode: Int, message: String?)
  case invalidResponse
  case decodingFailed(String)
  case transportFailed(String)
  case tokenStorageFailed(String)
  case missingSessionToken
}

// MARK: - Internal Wire Mappings

extension ClientQueueHoldReason {
  internal init(wire: WireQueueHoldReason) {
    switch wire {
    case .seasonRollingOver: self = .seasonRollingOver
    case .unknown: self = .other
    }
  }
}

extension ClientRatingChange {
  internal init(wire: WireRatingChange) {
    self.init(before: wire.before, after: wire.after)
  }
}

extension ClientMatchOutcome {
  internal init(wire: WireMatchOutcome) {
    switch wire {
    case .youWon: self = .youWon
    case .opponentWon: self = .opponentWon
    case .draw: self = .draw
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientForfeitSide {
  internal init(wire: WireForfeitSide) {
    switch wire {
    case .you: self = .you
    case .opponent: self = .opponent
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientMatchEndReason {
  internal init(wire: WireEndReason) {
    switch wire {
    case .completed: self = .completed
    case .forfeitQuit: self = .forfeitQuit
    case .forfeitMissedTurns: self = .forfeitMissedTurns
    case .doubleForfeit: self = .doubleForfeit
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension MatchEndReason {
  internal init?(wire: WireEndReason) {
    switch wire {
    case .completed: self = .completed
    case .forfeitQuit: self = .forfeitQuit
    case .forfeitMissedTurns: self = .forfeitMissedTurns
    case .doubleForfeit: self = .doubleForfeit
    case .unknown: return nil
    }
  }
}

extension ClientLastMatch {
  internal init(wire: LastMatchSummary) {
    self.init(
      matchId: wire.matchId,
      outcome: ClientMatchOutcome(wire: wire.outcome),
      reason: ClientMatchEndReason(wire: wire.reason),
      forfeitedBy: wire.forfeitedBy.map(ClientForfeitSide.init(wire:)),
      opponentUsername: wire.opponentUsername,
      opponentLook: wire.opponentLook,
      yourTotalHalfPoints: wire.yourTotalHalfPoints,
      opponentTotalHalfPoints: wire.opponentTotalHalfPoints,
      finishedAt: wire.finishedAt,
      electionResult: wire.electionResult.map(ClientMatchElectionResult.init(wire:))
    )
  }
}

extension ClientAccount {
  internal init(wire: AccountProfile) {
    self.init(
      userId: wire.userId,
      username: wire.username,
      usernameNextChangeAt: wire.usernameNextChangeAt,
      currentSeasonElo: wire.currentSeasonElo,
      lifetimeBestElo: wire.lifetimeBestElo,
      consentVersion: wire.consentVersion,
      requiredConsentVersion: wire.requiredConsentVersion,
      activeMatchId: wire.activeMatchId,
      lastMatch: wire.lastMatch.map(ClientLastMatch.init(wire:)),
      badges: wire.badges.map(ClientSeasonBadge.init(wire:)),
      partyId: wire.partyId
    )
  }
}

extension ClientAuthSession {
  internal init(wire: AuthSessionResponse) {
    self.init(
      sessionToken: wire.sessionToken,
      expiresAt: wire.expiresAt,
      account: ClientAccount(wire: wire.account)
    )
  }
}

extension ClientAuthChallenge {
  internal init(wire: AuthChallengeResponse) {
    self.init(nonce: wire.nonce, expiresAt: wire.expiresAt)
  }
}

extension ClientMoveRejectionReason {
  internal init(wire: MoveRejectionReason) {
    switch wire {
    case .staleTurn: self = .staleTurn
    case .alreadySubmitted: self = .alreadySubmitted
    case .outOfWindow: self = .outOfWindow
    case .matchFinished: self = .matchFinished
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientServerErrorCode {
  internal init(wire: WireErrorCode) {
    switch wire {
    case .unknownMessageType: self = .unknownMessageType
    case .invalidPayload: self = .invalidPayload
    case .incompleteBases: self = .incompleteBases
    case .invalidLook: self = .invalidLook
    case .invalidParty: self = .invalidParty
    case .alreadyInMatch: self = .alreadyInMatch
    case .notInMatch: self = .notInMatch
    case .serverBusy: self = .serverBusy
    case .unsupportedProtocol: self = .unsupportedProtocol
    case .usernameRequired: self = .usernameRequired
    case .consentRequired: self = .consentRequired
    case .unownedItem: self = .unownedItem
    case .computerOfferNotReady: self = .computerOfferNotReady
    case .queueCooldown: self = .queueCooldown
    case .rematchUnavailable: self = .rematchUnavailable
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientHTTPErrorCode {
  internal init(wire: HTTPErrorCode) {
    switch wire {
    case .invalidToken: self = .invalidToken
    case .expiredNonce: self = .expiredNonce
    case .invalidUsername: self = .invalidUsername
    case .usernameTaken: self = .usernameTaken
    case .usernameCooldown: self = .usernameCooldown
    case .reservedUsername: self = .reservedUsername
    case .invalidConsentVersion: self = .invalidConsentVersion
    case .unauthorized: self = .unauthorized
    case .accountNotFound: self = .accountNotFound
    case .activeMatchInProgress: self = .activeMatchInProgress
    case .invalidSeasonId: self = .invalidSeasonId
    case .seasonNotFound: self = .seasonNotFound
    case .invalidPassSeason: self = .invalidPassSeason
    case .passNotOwned: self = .passNotOwned
    case .passAlreadyCompleted: self = .passAlreadyCompleted
    case .purchasesDisabled: self = .purchasesDisabled
    case .invalidPurchaseReceipt: self = .invalidPurchaseReceipt
    case .purchaseBoundToAnotherAccount: self = .purchaseBoundToAnotherAccount
    case .purchaseRevoked: self = .purchaseRevoked
    case .inappropriateUsername: self = .inappropriateUsername
    case .playerNotFound: self = .playerNotFound
    case .cannotReportSelf: self = .cannotReportSelf
    case .reportAlreadySubmitted: self = .reportAlreadySubmitted
    case .userBlocked: self = .userBlocked
    case .internalError: self = .internalError
    case .challengeNotFound: self = .challengeNotFound
    case .challengeExpired: self = .challengeExpired
    case .cannotChallengeSelf: self = .cannotChallengeSelf
    case .partySwitchDenied: self = .partySwitchDenied
    case .filingFreezeActive: self = .filingFreezeActive
    case .frontrunnerEmbargo: self = .frontrunnerEmbargo
    case .accountSuspended: self = .accountSuspended
    case .basesCooldown: self = .basesCooldown
    case .passClaimNotEligible: self = .passClaimNotEligible
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientPassStatus {
  internal init(wire: PassStatusResponse) {
    var map: [String: PassEntitlement] = [:]
    for entry in wire.entitlements {
      map[entry.seasonId] = entry.coreEntitlement
    }
    self.init(
      activeSeasonId: wire.activeSeasonId,
      selectedActivePassId: wire.selectedActivePassId,
      purchasesEnabled: wire.purchasesEnabled,
      entitlements: map,
      itemMastery: wire.itemMastery ?? [:]
    )
  }
}
