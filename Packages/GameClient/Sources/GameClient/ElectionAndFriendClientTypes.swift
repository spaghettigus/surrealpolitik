import Foundation
import GameCore
internal import GameWire

// MARK: - Enums

/// Which kind of match the Party election sees.
public enum ClientMatchElectionContext: Equatable, Hashable, Sendable {
  case generalElection
  case partyPrimary
  case friendMatch
  case friendSalonExhibition
  case computerFallback
  case unknown(String)
}

extension ClientMatchElectionContext {
  internal init(wire: WireMatchElectionContext) {
    switch wire {
    case .generalElection: self = .generalElection
    case .partyPrimary: self = .partyPrimary
    case .friendMatch: self = .friendMatch
    case .friendSalonExhibition: self = .friendSalonExhibition
    case .computerFallback: self = .computerFallback
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

/// How much a friend match still counts this week.
public enum ClientFriendEfficiencyTier: Equatable, Hashable, Sendable {
  case full
  case reduced
  case salonExhibition
  case unknown(String)
}

extension ClientFriendEfficiencyTier {
  internal init(wire: WireFriendEfficiencyTier) {
    switch wire {
    case .full: self = .full
    case .reduced: self = .reduced
    case .salonExhibition: self = .salonExhibition
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

/// Lifecycle of a six-character friend challenge.
public enum ClientFriendChallengeStatus: Equatable, Hashable, Sendable {
  case open
  case accepted
  case cancelled
  case expired
  case unknown(String)
}

extension ClientFriendChallengeStatus {
  internal init(wire: WireFriendChallengeStatus) {
    switch wire {
    case .open: self = .open
    case .accepted: self = .accepted
    case .cancelled: self = .cancelled
    case .expired: self = .expired
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

/// A seat in the winning party's Cabinet.
public enum ClientCabinetRole: Equatable, Hashable, Sendable {
  case president
  case vicePresident
  case unknown(String)
}

extension ClientCabinetRole {
  internal init(wire: WireCabinetRole) {
    switch wire {
    case .president: self = .president
    case .vicePresident: self = .vicePresident
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

/// Why the server refuses a party switch.
public enum ClientPartySwitchDenialReason: Equatable, Hashable, Sendable {
  case sameParty
  case frontrunnerEmbargo
  case filingFreeze
  case alreadyUsedMidSeasonSwitch
  case invalidParty
  case unknown(String)
}

extension ClientPartySwitchDenialReason {
  internal init(wire: WirePartySwitchDenialReason) {
    switch wire {
    case .sameParty: self = .sameParty
    case .frontrunnerEmbargo: self = .frontrunnerEmbargo
    case .filingFreeze: self = .filingFreeze
    case .alreadyUsedMidSeasonSwitch: self = .alreadyUsedMidSeasonSwitch
    case .invalidParty: self = .invalidParty
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

// MARK: - Match election context and settlement

/// Election stakes shown before a match.
public struct ClientMatchElectionBanner: Equatable, Hashable, Sendable {
  public let context: ClientMatchElectionContext
  public let yourPartyRank: Int?
  public let opponentPartyRank: Int?
  public let winPartyVotes: Int
  public let lossPartyVotes: Int
  public let yourCaucusRank: Int?
  public let opponentCaucusRank: Int?
  public let friendEfficiencyBps: Int?
  public let friendEfficiencyTier: ClientFriendEfficiencyTier?
  public let seriesVoteMultBps: Int?

  public init(
    context: ClientMatchElectionContext,
    yourPartyRank: Int? = nil,
    opponentPartyRank: Int? = nil,
    winPartyVotes: Int,
    lossPartyVotes: Int,
    yourCaucusRank: Int? = nil,
    opponentCaucusRank: Int? = nil,
    friendEfficiencyBps: Int? = nil,
    friendEfficiencyTier: ClientFriendEfficiencyTier? = nil,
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

extension ClientMatchElectionBanner {
  internal init(wire: WireMatchElectionBanner) {
    self.init(
      context: ClientMatchElectionContext(wire: wire.context),
      yourPartyRank: wire.yourPartyRank,
      opponentPartyRank: wire.opponentPartyRank,
      winPartyVotes: wire.winPartyVotes,
      lossPartyVotes: wire.lossPartyVotes,
      yourCaucusRank: wire.yourCaucusRank,
      opponentCaucusRank: wire.opponentCaucusRank,
      friendEfficiencyBps: wire.friendEfficiencyBps,
      friendEfficiencyTier: wire.friendEfficiencyTier.map(ClientFriendEfficiencyTier.init(wire:)),
      seriesVoteMultBps: wire.seriesVoteMultBps
    )
  }
}

/// What a finished match did to your Party Votes.
public struct ClientMatchElectionResult: Equatable, Hashable, Sendable {
  public let context: ClientMatchElectionContext
  public let yourPartyVotesDelta: Int
  public let yourPartyVotesTotal: Int
  public let yourEffectiveVotes: Int
  public let partyDisplayRankAfter: Int?
  public let friendEfficiencyBps: Int?

  public init(
    context: ClientMatchElectionContext,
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

extension ClientMatchElectionResult {
  internal init(wire: WireMatchElectionResult) {
    self.init(
      context: ClientMatchElectionContext(wire: wire.context),
      yourPartyVotesDelta: wire.yourPartyVotesDelta,
      yourPartyVotesTotal: wire.yourPartyVotesTotal,
      yourEffectiveVotes: wire.yourEffectiveVotes,
      partyDisplayRankAfter: wire.partyDisplayRankAfter,
      friendEfficiencyBps: wire.friendEfficiencyBps
    )
  }
}

// MARK: - Election standings and party switching

/// One seated or leading Cabinet candidate of a party.
public struct ClientCabinetLeader: Equatable, Hashable, Sendable {
  public let role: ClientCabinetRole
  public let userId: UUID?
  public let username: String
  public let cabinetScore: Int
  public let seasonalElo: Int
  public let publicNetVotes: Int
  public let publicGEMatches: Int
  public let look: CandidateLook?
  public let stageLook: StageLook?

  public init(
    role: ClientCabinetRole,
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

extension ClientCabinetLeader {
  internal init(wire: WireCabinetLeader) {
    self.init(
      role: ClientCabinetRole(wire: wire.role),
      userId: wire.userId,
      username: wire.username,
      cabinetScore: wire.cabinetScore,
      seasonalElo: wire.seasonalElo,
      publicNetVotes: wire.publicNetVotes,
      publicGEMatches: wire.publicGEMatches,
      look: wire.look,
      stageLook: wire.stageLook
    )
  }
}

/// One party's row of the Electoral College race.
public struct ClientPartyElectionStanding: Equatable, Hashable, Sendable {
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
  public let cabinetLeaders: [ClientCabinetLeader]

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
    cabinetLeaders: [ClientCabinetLeader]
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

extension ClientPartyElectionStanding {
  internal init(wire: WirePartyElectionStanding) {
    self.init(
      partyId: wire.partyId,
      displayRank: wire.displayRank,
      multiplierRank: wire.multiplierRank,
      activeMembers: wire.activeMembers,
      effectiveVotes: wire.effectiveVotes,
      tier1Bps: wire.tier1Bps,
      tier2Bps: wire.tier2Bps,
      tier3Bps: wire.tier3Bps,
      totalBps: wire.totalBps,
      meetsPrivacyThreshold: wire.meetsPrivacyThreshold,
      cabinetLeaders: wire.cabinetLeaders.map(ClientCabinetLeader.init(wire:))
    )
  }
}

/// Whether the caller may change party now, and why not.
public struct ClientPartySwitchStatus: Equatable, Hashable, Sendable {
  public let canSwitch: Bool
  public let denialReason: ClientPartySwitchDenialReason?
  public let graceSwitchUsed: Bool
  public let midSeasonSwitchCount: Int
  public let filingFreezeActive: Bool
  public let daysUntilRollover: Int
  public let frontrunnerPartyId: String?

  public init(
    canSwitch: Bool,
    denialReason: ClientPartySwitchDenialReason? = nil,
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

extension ClientPartySwitchStatus {
  internal init(wire: WirePartySwitchStatus) {
    self.init(
      canSwitch: wire.canSwitch,
      denialReason: wire.denialReason.map(ClientPartySwitchDenialReason.init(wire:)),
      graceSwitchUsed: wire.graceSwitchUsed,
      midSeasonSwitchCount: wire.midSeasonSwitchCount,
      filingFreezeActive: wire.filingFreezeActive,
      daysUntilRollover: wire.daysUntilRollover,
      frontrunnerPartyId: wire.frontrunnerPartyId
    )
  }
}

/// The Party General Election race and the caller's place in it.
public struct ClientElectionStandings: Equatable, Hashable, Sendable {
  public let seasonId: String
  public let seasonEndsAt: Date
  public let k2SlateSize: Int
  public let k3SlateSize: Int
  public let totalActiveVoters: Int
  public let computedAt: Date
  public let standings: [ClientPartyElectionStanding]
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
  public let partySwitchStatus: ClientPartySwitchStatus

  public init(
    seasonId: String,
    seasonEndsAt: Date,
    k2SlateSize: Int,
    k3SlateSize: Int,
    totalActiveVoters: Int,
    computedAt: Date,
    standings: [ClientPartyElectionStanding],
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
    partySwitchStatus: ClientPartySwitchStatus
  ) {
    self.seasonId = seasonId
    self.seasonEndsAt = seasonEndsAt
    self.k2SlateSize = k2SlateSize
    self.k3SlateSize = k3SlateSize
    self.totalActiveVoters = totalActiveVoters
    self.computedAt = computedAt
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

extension ClientElectionStandings {
  internal init(wire: ElectionStandingsResponse) {
    self.init(
      seasonId: wire.seasonId,
      seasonEndsAt: wire.seasonEndsAt,
      k2SlateSize: wire.k2SlateSize,
      k3SlateSize: wire.k3SlateSize,
      totalActiveVoters: wire.totalActiveVoters,
      computedAt: wire.computedAt,
      standings: wire.standings.map(ClientPartyElectionStanding.init(wire:)),
      winningPartyId: wire.winningPartyId,
      yourPartyId: wire.yourPartyId,
      yourPublicNetVotes: wire.yourPublicNetVotes,
      yourFriendNetVotes: wire.yourFriendNetVotes,
      yourEffectiveVotes: wire.yourEffectiveVotes,
      yourPublicGEMatches: wire.yourPublicGEMatches,
      yourCabinetScore: wire.yourCabinetScore,
      yourCaucusRank: wire.yourCaucusRank,
      yourBestArena: wire.yourBestArena,
      yourWorstArena: wire.yourWorstArena,
      yourSeasonUpsets: wire.yourSeasonUpsets,
      yourLoyaltyRateBps: wire.yourLoyaltyRateBps,
      partySwitchStatus: ClientPartySwitchStatus(wire: wire.partySwitchStatus)
    )
  }
}

/// An accepted party switch. `switchKind` is `grace`, `mid_season` or `initial`.
public struct ClientSwitchPartyResult: Equatable, Hashable, Sendable {
  public let partyId: String
  public let switchKind: String
  public let partySwitchStatus: ClientPartySwitchStatus

  public init(
    partyId: String,
    switchKind: String,
    partySwitchStatus: ClientPartySwitchStatus
  ) {
    self.partyId = partyId
    self.switchKind = switchKind
    self.partySwitchStatus = partySwitchStatus
  }
}

extension ClientSwitchPartyResult {
  internal init(wire: SwitchPartyResponse) {
    self.init(
      partyId: wire.partyId,
      switchKind: wire.switchKind,
      partySwitchStatus: ClientPartySwitchStatus(wire: wire.partySwitchStatus)
    )
  }
}

// MARK: - Friend challenges

/// A freshly issued friend challenge.
public struct ClientCreatedFriendChallenge: Equatable, Hashable, Sendable {
  public let code: String
  public let shareUrl: String
  public let expiresAt: Date
  public let starterEfficiencyBps: Int
  public let starterEfficiencyTier: ClientFriendEfficiencyTier
  public let weeklyFriendMatchesUsed: Int
  public let weeklyFullCap: Int
  public let weeklyHardCap: Int

  public init(
    code: String,
    shareUrl: String,
    expiresAt: Date,
    starterEfficiencyBps: Int,
    starterEfficiencyTier: ClientFriendEfficiencyTier,
    weeklyFriendMatchesUsed: Int,
    weeklyFullCap: Int,
    weeklyHardCap: Int
  ) {
    self.code = code
    self.shareUrl = shareUrl
    self.expiresAt = expiresAt
    self.starterEfficiencyBps = starterEfficiencyBps
    self.starterEfficiencyTier = starterEfficiencyTier
    self.weeklyFriendMatchesUsed = weeklyFriendMatchesUsed
    self.weeklyFullCap = weeklyFullCap
    self.weeklyHardCap = weeklyHardCap
  }
}

extension ClientCreatedFriendChallenge {
  internal init(wire: CreateFriendChallengeResponse) {
    self.init(
      code: wire.code,
      shareUrl: wire.shareUrl,
      expiresAt: wire.expiresAt,
      starterEfficiencyBps: wire.starterEfficiencyBps,
      starterEfficiencyTier: ClientFriendEfficiencyTier(wire: wire.starterEfficiencyTier),
      weeklyFriendMatchesUsed: wire.weeklyFriendMatchesUsed,
      weeklyFullCap: wire.weeklyFullCap,
      weeklyHardCap: wire.weeklyHardCap
    )
  }
}

/// The state of a friend challenge at one poll.
public struct ClientFriendChallengeStatusSnapshot: Equatable, Hashable, Sendable {
  public let code: String
  public let status: ClientFriendChallengeStatus
  public let expiresAt: Date
  public let matchId: UUID?
  public let efficiencyBps: Int?
  public let efficiencyTier: ClientFriendEfficiencyTier?
  public let challengerUsername: String?
  public let challengerPartyId: String?

  public init(
    code: String,
    status: ClientFriendChallengeStatus,
    expiresAt: Date,
    matchId: UUID? = nil,
    efficiencyBps: Int? = nil,
    efficiencyTier: ClientFriendEfficiencyTier? = nil,
    challengerUsername: String? = nil,
    challengerPartyId: String? = nil
  ) {
    self.code = code
    self.status = status
    self.expiresAt = expiresAt
    self.matchId = matchId
    self.efficiencyBps = efficiencyBps
    self.efficiencyTier = efficiencyTier
    self.challengerUsername = challengerUsername
    self.challengerPartyId = challengerPartyId
  }
}

extension ClientFriendChallengeStatusSnapshot {
  internal init(wire: FriendChallengeStatusResponse) {
    self.init(
      code: wire.code,
      status: ClientFriendChallengeStatus(wire: wire.status),
      expiresAt: wire.expiresAt,
      matchId: wire.matchId,
      efficiencyBps: wire.efficiencyBps,
      efficiencyTier: wire.efficiencyTier.map(ClientFriendEfficiencyTier.init(wire:)),
      challengerUsername: wire.challengerUsername,
      challengerPartyId: wire.challengerPartyId
    )
  }
}

/// Outcome of a conditional challenge poll.
public enum ClientFriendChallengePollResult: Equatable, Hashable, Sendable {
  /// The server still holds what `ifNoneMatch` named.
  case notModified
  case updated(ClientFriendChallengeStatusSnapshot, etag: String?)
}

/// An accepted friend challenge and the match it opened.
public struct ClientAcceptedFriendChallenge: Equatable, Hashable, Sendable {
  public let matchId: UUID
  public let efficiencyBps: Int
  public let efficiencyTier: ClientFriendEfficiencyTier
  public let electionBanner: ClientMatchElectionBanner?

  public init(
    matchId: UUID,
    efficiencyBps: Int,
    efficiencyTier: ClientFriendEfficiencyTier,
    electionBanner: ClientMatchElectionBanner? = nil
  ) {
    self.matchId = matchId
    self.efficiencyBps = efficiencyBps
    self.efficiencyTier = efficiencyTier
    self.electionBanner = electionBanner
  }
}

extension ClientAcceptedFriendChallenge {
  internal init(wire: AcceptFriendChallengeResponse) {
    self.init(
      matchId: wire.matchId,
      efficiencyBps: wire.efficiencyBps,
      efficiencyTier: ClientFriendEfficiencyTier(wire: wire.efficiencyTier),
      electionBanner: wire.electionBanner.map(ClientMatchElectionBanner.init(wire:))
    )
  }
}

// MARK: - Election and challenge error codes

/// Named values rather than new cases, so screens that switch over every case still compile and
/// show the server's message for these until they handle them.
extension ClientHTTPErrorCode {
  public static let challengeNotFound = ClientHTTPErrorCode.unknown("challengeNotFound")
  public static let challengeExpired = ClientHTTPErrorCode.unknown("challengeExpired")
  public static let cannotChallengeSelf = ClientHTTPErrorCode.unknown("cannotChallengeSelf")
  public static let partySwitchDenied = ClientHTTPErrorCode.unknown("partySwitchDenied")
  public static let filingFreezeActive = ClientHTTPErrorCode.unknown("filingFreezeActive")
  public static let frontrunnerEmbargo = ClientHTTPErrorCode.unknown("frontrunnerEmbargo")
  public static let accountSuspended = ClientHTTPErrorCode.unknown("accountSuspended")
  public static let basesCooldown = ClientHTTPErrorCode.unknown("basesCooldown")
  public static let passClaimNotEligible = ClientHTTPErrorCode.unknown("passClaimNotEligible")
}
