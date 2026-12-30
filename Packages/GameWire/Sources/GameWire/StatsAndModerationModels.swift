import Foundation
import GameCore

/// Wire representation of a player's scouting report card.
/// Tendency fields are strictly `nil` (and omitted on encode) whenever `hasEnoughData == false`.
public struct WirePlayerReportCard: Codable, Hashable, Sendable {
  public let completedHumanMatches: Int
  public let minimumMatchesRequired: Int
  public let hasEnoughData: Bool
  public let wins: Int
  public let losses: Int
  public let draws: Int
  public let recentForm: [RelativeWinner]
  public let strongestCategory: TopicCategory?
  public let weakestCategory: TopicCategory?
  public let loyaltyRateBps: Int?
  public let holdRateBps: Int?
  public let averagePickMilliseconds: Int?
  public let postWinHoldRateBps: Int?
  public let postLossShiftRateBps: Int?
  public let comebackWins: Int

  public init(
    completedHumanMatches: Int,
    minimumMatchesRequired: Int = PlayerStatsConstants.minimumHumanMatchesForTendencies,
    hasEnoughData: Bool,
    wins: Int,
    losses: Int,
    draws: Int,
    recentForm: [RelativeWinner],
    strongestCategory: TopicCategory? = nil,
    weakestCategory: TopicCategory? = nil,
    loyaltyRateBps: Int? = nil,
    holdRateBps: Int? = nil,
    averagePickMilliseconds: Int? = nil,
    postWinHoldRateBps: Int? = nil,
    postLossShiftRateBps: Int? = nil,
    comebackWins: Int
  ) {
    let effectiveHasEnoughData =
      hasEnoughData && completedHumanMatches >= minimumMatchesRequired
    self.completedHumanMatches = completedHumanMatches
    self.minimumMatchesRequired = minimumMatchesRequired
    self.hasEnoughData = effectiveHasEnoughData
    if effectiveHasEnoughData {
      self.wins = wins
      self.losses = losses
      self.draws = draws
      self.recentForm = recentForm
      self.strongestCategory = strongestCategory
      self.weakestCategory = weakestCategory
      self.loyaltyRateBps = loyaltyRateBps
      self.holdRateBps = holdRateBps
      self.averagePickMilliseconds = averagePickMilliseconds
      self.postWinHoldRateBps = postWinHoldRateBps
      self.postLossShiftRateBps = postLossShiftRateBps
      self.comebackWins = comebackWins
    } else {
      self.wins = 0
      self.losses = 0
      self.draws = 0
      self.recentForm = []
      self.strongestCategory = nil
      self.weakestCategory = nil
      self.loyaltyRateBps = nil
      self.holdRateBps = nil
      self.averagePickMilliseconds = nil
      self.postWinHoldRateBps = nil
      self.postLossShiftRateBps = nil
      self.comebackWins = 0
    }
  }

  public init(from core: PlayerReportCard) {
    self.init(
      completedHumanMatches: core.completedHumanMatches,
      minimumMatchesRequired: core.minimumMatchesRequired,
      hasEnoughData: core.hasEnoughData,
      wins: core.wins,
      losses: core.losses,
      draws: core.draws,
      recentForm: core.recentForm,
      strongestCategory: core.strongestCategory,
      weakestCategory: core.weakestCategory,
      loyaltyRateBps: core.loyaltyRateBps,
      holdRateBps: core.holdRateBps,
      averagePickMilliseconds: core.averagePickMilliseconds,
      postWinHoldRateBps: core.postWinHoldRateBps,
      postLossShiftRateBps: core.postLossShiftRateBps,
      comebackWins: core.comebackWins
    )
  }

  public var coreReportCard: PlayerReportCard {
    PlayerReportCard(
      completedHumanMatches: completedHumanMatches,
      minimumMatchesRequired: minimumMatchesRequired,
      hasEnoughData: hasEnoughData,
      wins: wins,
      losses: losses,
      draws: draws,
      recentForm: recentForm,
      strongestCategory: hasEnoughData ? strongestCategory : nil,
      weakestCategory: hasEnoughData ? weakestCategory : nil,
      loyaltyRateBps: hasEnoughData ? loyaltyRateBps : nil,
      holdRateBps: hasEnoughData ? holdRateBps : nil,
      averagePickMilliseconds: hasEnoughData ? averagePickMilliseconds : nil,
      postWinHoldRateBps: hasEnoughData ? postWinHoldRateBps : nil,
      postLossShiftRateBps: hasEnoughData ? postLossShiftRateBps : nil,
      comebackWins: comebackWins
    )
  }

  private enum CodingKeys: String, CodingKey {
    case completedHumanMatches
    case minimumMatchesRequired
    case hasEnoughData
    case wins
    case losses
    case draws
    case recentForm
    case strongestCategory
    case weakestCategory
    case loyaltyRateBps
    case holdRateBps
    case averagePickMilliseconds
    case postWinHoldRateBps
    case postLossShiftRateBps
    case comebackWins
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let completedHumanMatches = try container.decode(Int.self, forKey: .completedHumanMatches)
    let minimumMatchesRequired = try container.decode(Int.self, forKey: .minimumMatchesRequired)
    let hasEnoughData = try container.decode(Bool.self, forKey: .hasEnoughData)
    let wins = try container.decode(Int.self, forKey: .wins)
    let losses = try container.decode(Int.self, forKey: .losses)
    let draws = try container.decode(Int.self, forKey: .draws)
    let recentForm = try container.decode([RelativeWinner].self, forKey: .recentForm)
    let strongestCategory = try container.decodeIfPresent(
      TopicCategory.self, forKey: .strongestCategory)
    let weakestCategory = try container.decodeIfPresent(
      TopicCategory.self, forKey: .weakestCategory)
    let loyaltyRateBps = try container.decodeIfPresent(Int.self, forKey: .loyaltyRateBps)
    let holdRateBps = try container.decodeIfPresent(Int.self, forKey: .holdRateBps)
    let averagePickMilliseconds = try container.decodeIfPresent(
      Int.self, forKey: .averagePickMilliseconds)
    let postWinHoldRateBps = try container.decodeIfPresent(Int.self, forKey: .postWinHoldRateBps)
    let postLossShiftRateBps = try container.decodeIfPresent(
      Int.self, forKey: .postLossShiftRateBps)
    let comebackWins = try container.decode(Int.self, forKey: .comebackWins)
    self.init(
      completedHumanMatches: completedHumanMatches,
      minimumMatchesRequired: minimumMatchesRequired,
      hasEnoughData: hasEnoughData,
      wins: wins,
      losses: losses,
      draws: draws,
      recentForm: recentForm,
      strongestCategory: strongestCategory,
      weakestCategory: weakestCategory,
      loyaltyRateBps: loyaltyRateBps,
      holdRateBps: holdRateBps,
      averagePickMilliseconds: averagePickMilliseconds,
      postWinHoldRateBps: postWinHoldRateBps,
      postLossShiftRateBps: postLossShiftRateBps,
      comebackWins: comebackWins
    )
  }
}

/// One Elo progression point on `GET /v1/stats/me`.
public struct WireRatingHistoryPoint: Codable, Hashable, Sendable {
  public let recordedAt: Date
  public let rating: Int
  public let delta: Int
  public let stakesMultiplier: Int

  public init(recordedAt: Date, rating: Int, delta: Int, stakesMultiplier: Int) {
    self.recordedAt = WireJSON.truncateToWholeSecond(recordedAt)
    self.rating = rating
    self.delta = delta
    self.stakesMultiplier = stakesMultiplier
  }
}

/// Response from `GET /v1/stats/me`.
public struct WireYourStatsResponse: Codable, Hashable, Sendable {
  public let summary: YourStatsSummary
  public let ratingHistory: [WireRatingHistoryPoint]
  public let seasonComputerNetGain: Int
  public let seasonComputerNetGainCap: Int
  public let stageLook: StageLook

  public init(
    summary: YourStatsSummary,
    ratingHistory: [WireRatingHistoryPoint],
    seasonComputerNetGain: Int,
    seasonComputerNetGainCap: Int,
    stageLook: StageLook
  ) {
    self.summary = summary
    self.ratingHistory = ratingHistory
    self.seasonComputerNetGain = seasonComputerNetGain
    self.seasonComputerNetGainCap = seasonComputerNetGainCap
    self.stageLook = stageLook
  }
}

/// Response from `GET /v1/players/:userId/profile`.
public struct WirePlayerProfileResponse: Codable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let look: CandidateLook
  public let stageLook: StageLook
  public let badges: [WireSeasonBadge]
  public let reportCard: WirePlayerReportCard
  public let isBlocked: Bool
  public let partyId: String?

  public init(
    userId: UUID,
    username: String?,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    look: CandidateLook,
    stageLook: StageLook,
    badges: [WireSeasonBadge],
    reportCard: WirePlayerReportCard,
    isBlocked: Bool,
    partyId: String? = nil
  ) {
    self.userId = userId
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.look = look
    self.stageLook = stageLook
    self.badges = badges
    self.reportCard = reportCard
    self.isBlocked = isBlocked
    self.partyId = partyId
  }
}

/// Request body for `POST /v1/moderation/report`.
public struct ReportPlayerRequest: Codable, Hashable, Sendable {
  public let reportedUserId: UUID
  public let reason: WireReportReason
  public let details: String?

  public init(reportedUserId: UUID, reason: WireReportReason, details: String? = nil) {
    self.reportedUserId = reportedUserId
    self.reason = reason
    self.details = details
  }
}

/// Response from `POST /v1/moderation/report`.
public struct ReportPlayerResponse: Codable, Hashable, Sendable {
  public let reportId: UUID
  public let status: String

  public init(reportId: UUID, status: String) {
    self.reportId = reportId
    self.status = status
  }
}

/// Request body for `POST /v1/moderation/blocks`.
public struct BlockPlayerRequest: Codable, Hashable, Sendable {
  public let blockedUserId: UUID

  public init(blockedUserId: UUID) {
    self.blockedUserId = blockedUserId
  }
}

/// One blocked player entry returned by `GET /v1/moderation/blocks` for the Unblock UI.
public struct WireBlockedPlayer: Codable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let blockedAt: Date

  public init(userId: UUID, username: String?, blockedAt: Date) {
    self.userId = userId
    self.username = username
    self.blockedAt = WireJSON.truncateToWholeSecond(blockedAt)
  }
}

/// Response from `GET /v1/moderation/blocks`.
public struct BlockedPlayersResponse: Codable, Hashable, Sendable {
  public let blockedUserIds: [UUID]
  public let blockedPlayers: [WireBlockedPlayer]?

  public init(blockedUserIds: [UUID], blockedPlayers: [WireBlockedPlayer]? = nil) {
    self.blockedUserIds = blockedUserIds
    self.blockedPlayers = blockedPlayers
  }
}
