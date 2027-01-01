import Foundation
import GameCore

// MARK: - Unknown-preserving enums

/// Which kind of match the Party election sees.
public enum WireMatchElectionContext: Codable, Hashable, Sendable {
  case generalElection
  case partyPrimary
  case friendMatch
  case friendSalonExhibition
  case computerFallback
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .generalElection: "general_election"
    case .partyPrimary: "party_primary"
    case .friendMatch: "friend_match"
    case .friendSalonExhibition: "friend_salon_exhibition"
    case .computerFallback: "computer_fallback"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "general_election": self = .generalElection
    case "party_primary": self = .partyPrimary
    case "friend_match": self = .friendMatch
    case "friend_salon_exhibition": self = .friendSalonExhibition
    case "computer_fallback": self = .computerFallback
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

/// How much a friend match still counts this week.
public enum WireFriendEfficiencyTier: Codable, Hashable, Sendable {
  case full
  case reduced
  case salonExhibition
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .full: "full"
    case .reduced: "reduced"
    case .salonExhibition: "salon_exhibition"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "full": self = .full
    case "reduced": self = .reduced
    case "salon_exhibition": self = .salonExhibition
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

/// Lifecycle of a six-character friend challenge.
public enum WireFriendChallengeStatus: Codable, Hashable, Sendable {
  case open
  case accepted
  case cancelled
  case expired
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .open: "open"
    case .accepted: "accepted"
    case .cancelled: "cancelled"
    case .expired: "expired"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "open": self = .open
    case "accepted": self = .accepted
    case "cancelled": self = .cancelled
    case "expired": self = .expired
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

/// A seat in the winning party's Cabinet.
public enum WireCabinetRole: Codable, Hashable, Sendable {
  case president
  case vicePresident
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .president: "president"
    case .vicePresident: "vice_president"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "president": self = .president
    case "vice_president": self = .vicePresident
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

/// Why the server refuses a party switch.
public enum WirePartySwitchDenialReason: Codable, Hashable, Sendable {
  case sameParty
  case frontrunnerEmbargo
  case filingFreeze
  case alreadyUsedMidSeasonSwitch
  case invalidParty
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .sameParty: "same_party"
    case .frontrunnerEmbargo: "frontrunner_embargo"
    case .filingFreeze: "filing_freeze"
    case .alreadyUsedMidSeasonSwitch: "already_used_mid_season_switch"
    case .invalidParty: "invalid_party"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "same_party": self = .sameParty
    case "frontrunner_embargo": self = .frontrunnerEmbargo
    case "filing_freeze": self = .filingFreeze
    case "already_used_mid_season_switch": self = .alreadyUsedMidSeasonSwitch
    case "invalid_party": self = .invalidParty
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

// MARK: - Match election context and settlement

/// Election stakes shown before a match. Ranks are locked at match start.
public struct WireMatchElectionBanner: Codable, Hashable, Sendable {
  public let context: WireMatchElectionContext
  public let yourPartyRank: Int?
  public let opponentPartyRank: Int?
  public let winPartyVotes: Int
  public let lossPartyVotes: Int
  public let yourCaucusRank: Int?
  public let opponentCaucusRank: Int?
  public let friendEfficiencyBps: Int?
  public let friendEfficiencyTier: WireFriendEfficiencyTier?
  public let seriesVoteMultBps: Int?

  public init(
    context: WireMatchElectionContext,
    yourPartyRank: Int? = nil,
    opponentPartyRank: Int? = nil,
    winPartyVotes: Int,
    lossPartyVotes: Int,
    yourCaucusRank: Int? = nil,
    opponentCaucusRank: Int? = nil,
    friendEfficiencyBps: Int? = nil,
    friendEfficiencyTier: WireFriendEfficiencyTier? = nil,
    seriesVoteMultBps: Int? = nil
  ) {
    self.context = context
    self.yourPartyRank = yourPartyRank
    self.opponentPartyRank = opponentPartyRank
    self.winPartyVotes = winPartyVotes
    self.lossPartyVotes = lossPartyVotes
    self.yourCaucusRank = yourCaucusRank
    self.opponentCaucusRank = opponentCaucusRank
    self.friendEfficiencyBps = friendEfficiencyBps
    self.friendEfficiencyTier = friendEfficiencyTier
    self.seriesVoteMultBps = seriesVoteMultBps
  }
}

/// What a finished match did to your Party Votes.
public struct WireMatchElectionResult: Codable, Hashable, Sendable {
  public let context: WireMatchElectionContext
  public let yourPartyVotesDelta: Int
  public let yourPartyVotesTotal: Int
  public let yourEffectiveVotes: Int
  public let partyDisplayRankAfter: Int?
  public let friendEfficiencyBps: Int?

  public init(
    context: WireMatchElectionContext,
    yourPartyVotesDelta: Int,
    yourPartyVotesTotal: Int,
    yourEffectiveVotes: Int,
    partyDisplayRankAfter: Int? = nil,
    friendEfficiencyBps: Int? = nil
  ) {
    self.context = context
    self.yourPartyVotesDelta = yourPartyVotesDelta
    self.yourPartyVotesTotal = yourPartyVotesTotal
    self.yourEffectiveVotes = yourEffectiveVotes
    self.partyDisplayRankAfter = partyDisplayRankAfter
    self.friendEfficiencyBps = friendEfficiencyBps
  }
}

// MARK: - Election standings and party switching

/// One seated or leading Cabinet candidate of a party.
public struct WireCabinetLeader: Codable, Hashable, Sendable {
  public let role: WireCabinetRole
  public let userId: UUID?
  public let username: String
  public let cabinetScore: Int
  public let seasonalElo: Int
  public let publicNetVotes: Int
  public let publicGEMatches: Int
  public let look: CandidateLook?
  public let stageLook: StageLook?

  public init(
    role: WireCabinetRole,
    userId: UUID? = nil,
    username: String,
    cabinetScore: Int,
    seasonalElo: Int,
    publicNetVotes: Int,
    publicGEMatches: Int,
    look: CandidateLook? = nil,
    stageLook: StageLook? = nil
  ) {
    self.role = role
    self.userId = userId
    self.username = username
    self.cabinetScore = cabinetScore
    self.seasonalElo = seasonalElo
    self.publicNetVotes = publicNetVotes
    self.publicGEMatches = publicGEMatches
    self.look = look
    self.stageLook = stageLook
  }
}

/// One party's row of the Electoral College race.
public struct WirePartyElectionStanding: Codable, Hashable, Sendable {
  public let partyId: String
  public let displayRank: Int
  public let multiplierRank: Int
  public let activeMembers: Int
  public let effectiveVotes: Int
  public let tier1Bps: Int
  public let tier2Bps: Int
  public let tier3Bps: Int
  public let totalBps: Int
  public let meetsPrivacyThreshold: Bool
  public let cabinetLeaders: [WireCabinetLeader]

  public init(
    partyId: String,
    displayRank: Int,
    multiplierRank: Int,
    activeMembers: Int,
    effectiveVotes: Int,
    tier1Bps: Int,
    tier2Bps: Int,
    tier3Bps: Int,
    totalBps: Int,
    meetsPrivacyThreshold: Bool,
    cabinetLeaders: [WireCabinetLeader]
  ) {
    self.partyId = partyId
    self.displayRank = displayRank
    self.multiplierRank = multiplierRank
    self.activeMembers = activeMembers
    self.effectiveVotes = effectiveVotes
    self.tier1Bps = tier1Bps
    self.tier2Bps = tier2Bps
    self.tier3Bps = tier3Bps
    self.totalBps = totalBps
    self.meetsPrivacyThreshold = meetsPrivacyThreshold
    self.cabinetLeaders = cabinetLeaders
  }
}

/// Whether the caller may change party now, and why not.
public struct WirePartySwitchStatus: Codable, Hashable, Sendable {
  public let canSwitch: Bool
  public let denialReason: WirePartySwitchDenialReason?
  public let graceSwitchUsed: Bool
  public let midSeasonSwitchCount: Int
  public let filingFreezeActive: Bool
  public let daysUntilRollover: Int
  public let frontrunnerPartyId: String?

  public init(
    canSwitch: Bool,
    denialReason: WirePartySwitchDenialReason? = nil,
    graceSwitchUsed: Bool,
    midSeasonSwitchCount: Int,
    filingFreezeActive: Bool,
    daysUntilRollover: Int,
    frontrunnerPartyId: String? = nil
  ) {
    self.canSwitch = canSwitch
    self.denialReason = denialReason
    self.graceSwitchUsed = graceSwitchUsed
    self.midSeasonSwitchCount = midSeasonSwitchCount
    self.filingFreezeActive = filingFreezeActive
    self.daysUntilRollover = daysUntilRollover
    self.frontrunnerPartyId = frontrunnerPartyId
  }
}

/// Response from `GET /v1/elections/standings`.
public struct ElectionStandingsResponse: Codable, Hashable, Sendable {
  public let seasonId: String
  public let seasonEndsAt: Date
  public let k2SlateSize: Int
  public let k3SlateSize: Int
  public let totalActiveVoters: Int
  public let computedAt: Date
  public let standings: [WirePartyElectionStanding]
  public let winningPartyId: String?
  public let yourPartyId: String?
  public let yourPublicNetVotes: Int
  public let yourFriendNetVotes: Int
  public let yourEffectiveVotes: Int
  public let yourPublicGEMatches: Int
  public let yourCabinetScore: Int?
  public let yourCaucusRank: Int?
  public let yourBestArena: TopicCategory?
  public let yourWorstArena: TopicCategory?
  public let yourSeasonUpsets: Int?
  public let yourLoyaltyRateBps: Int?
  public let partySwitchStatus: WirePartySwitchStatus

  public init(
    seasonId: String,
    seasonEndsAt: Date,
    k2SlateSize: Int,
    k3SlateSize: Int,
    totalActiveVoters: Int,
    computedAt: Date,
    standings: [WirePartyElectionStanding],
    winningPartyId: String? = nil,
    yourPartyId: String? = nil,
    yourPublicNetVotes: Int,
    yourFriendNetVotes: Int,
    yourEffectiveVotes: Int,
    yourPublicGEMatches: Int,
    yourCabinetScore: Int? = nil,
    yourCaucusRank: Int? = nil,
    yourBestArena: TopicCategory? = nil,
    yourWorstArena: TopicCategory? = nil,
    yourSeasonUpsets: Int? = nil,
    yourLoyaltyRateBps: Int? = nil,
    partySwitchStatus: WirePartySwitchStatus
  ) {
    self.seasonId = seasonId
    self.seasonEndsAt = WireJSON.truncateToWholeSecond(seasonEndsAt)
    self.k2SlateSize = k2SlateSize
    self.k3SlateSize = k3SlateSize
    self.totalActiveVoters = totalActiveVoters
    self.computedAt = WireJSON.truncateToWholeSecond(computedAt)
    self.standings = standings
    self.winningPartyId = winningPartyId
    self.yourPartyId = yourPartyId
    self.yourPublicNetVotes = yourPublicNetVotes
    self.yourFriendNetVotes = yourFriendNetVotes
    self.yourEffectiveVotes = yourEffectiveVotes
    self.yourPublicGEMatches = yourPublicGEMatches
    self.yourCabinetScore = yourCabinetScore
    self.yourCaucusRank = yourCaucusRank
    self.yourBestArena = yourBestArena
    self.yourWorstArena = yourWorstArena
    self.yourSeasonUpsets = yourSeasonUpsets
    self.yourLoyaltyRateBps = yourLoyaltyRateBps
    self.partySwitchStatus = partySwitchStatus
  }
}

/// Request body for `PUT /v1/account/party`.
public struct SwitchPartyRequest: Codable, Hashable, Sendable {
  public let partyId: String
  public let bases: [TopicCategory: Ideology]

  public init(
    partyId: String,
    bases: [TopicCategory: Ideology]
  ) {
    self.partyId = partyId
    self.bases = bases
  }
}

/// Response from `PUT /v1/account/party`. `switchKind` is `grace`, `mid_season` or `initial`.
public struct SwitchPartyResponse: Codable, Hashable, Sendable {
  public let partyId: String
  public let switchKind: String
  public let partySwitchStatus: WirePartySwitchStatus

  public init(
    partyId: String,
    switchKind: String,
    partySwitchStatus: WirePartySwitchStatus
  ) {
    self.partyId = partyId
    self.switchKind = switchKind
    self.partySwitchStatus = partySwitchStatus
  }
}

// MARK: - Friend challenges

/// Request body for `POST /v1/challenges`.
public struct CreateFriendChallengeRequest: Codable, Hashable, Sendable {
  public let bases: [TopicCategory: Ideology]
  public let partyId: String
  public let look: CandidateLook
  public let stageLook: StageLook?

  public init(
    bases: [TopicCategory: Ideology],
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook? = nil
  ) {
    self.bases = bases
    self.partyId = partyId
    self.look = look
    self.stageLook = stageLook
  }
}

/// Response from `POST /v1/challenges`.
public struct CreateFriendChallengeResponse: Codable, Hashable, Sendable {
  public let code: String
  public let shareUrl: String
  public let expiresAt: Date
  public let starterEfficiencyBps: Int
  public let starterEfficiencyTier: WireFriendEfficiencyTier
  public let weeklyFriendMatchesUsed: Int
  public let weeklyFullCap: Int
  public let weeklyHardCap: Int

  public init(
    code: String,
    shareUrl: String,
    expiresAt: Date,
    starterEfficiencyBps: Int,
    starterEfficiencyTier: WireFriendEfficiencyTier,
    weeklyFriendMatchesUsed: Int,
    weeklyFullCap: Int,
    weeklyHardCap: Int
  ) {
    self.code = code
    self.shareUrl = shareUrl
    self.expiresAt = WireJSON.truncateToWholeSecond(expiresAt)
    self.starterEfficiencyBps = starterEfficiencyBps
    self.starterEfficiencyTier = starterEfficiencyTier
    self.weeklyFriendMatchesUsed = weeklyFriendMatchesUsed
    self.weeklyFullCap = weeklyFullCap
    self.weeklyHardCap = weeklyHardCap
  }
}

/// Response from `GET /v1/challenges/:code`.
public struct FriendChallengeStatusResponse: Codable, Hashable, Sendable {
  public let code: String
  public let status: WireFriendChallengeStatus
  public let expiresAt: Date
  public let matchId: UUID?
  public let efficiencyBps: Int?
  public let efficiencyTier: WireFriendEfficiencyTier?
  public let challengerUsername: String?
  public let challengerPartyId: String?

  public init(
    code: String,
    status: WireFriendChallengeStatus,
    expiresAt: Date,
    matchId: UUID? = nil,
    efficiencyBps: Int? = nil,
    efficiencyTier: WireFriendEfficiencyTier? = nil,
    challengerUsername: String? = nil,
    challengerPartyId: String? = nil
  ) {
    self.code = code
    self.status = status
    self.expiresAt = WireJSON.truncateToWholeSecond(expiresAt)
    self.matchId = matchId
    self.efficiencyBps = efficiencyBps
    self.efficiencyTier = efficiencyTier
    self.challengerUsername = challengerUsername
    self.challengerPartyId = challengerPartyId
  }
}

/// Request body for `POST /v1/challenges/:code/accept`.
public struct AcceptFriendChallengeRequest: Codable, Hashable, Sendable {
  public let bases: [TopicCategory: Ideology]
  public let partyId: String
  public let look: CandidateLook
  public let stageLook: StageLook?

  public init(
    bases: [TopicCategory: Ideology],
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook? = nil
  ) {
    self.bases = bases
    self.partyId = partyId
    self.look = look
    self.stageLook = stageLook
  }
}

/// Response from `POST /v1/challenges/:code/accept`.
public struct AcceptFriendChallengeResponse: Codable, Hashable, Sendable {
  public let matchId: UUID
  public let efficiencyBps: Int
  public let efficiencyTier: WireFriendEfficiencyTier
  public let electionBanner: WireMatchElectionBanner?

  public init(
    matchId: UUID,
    efficiencyBps: Int,
    efficiencyTier: WireFriendEfficiencyTier,
    electionBanner: WireMatchElectionBanner? = nil
  ) {
    self.matchId = matchId
    self.efficiencyBps = efficiencyBps
    self.efficiencyTier = efficiencyTier
    self.electionBanner = electionBanner
  }
}
