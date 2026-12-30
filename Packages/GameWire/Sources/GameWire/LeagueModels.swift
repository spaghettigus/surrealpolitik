import Foundation
import GameCore

/// Forward-compatible seasonal badge tier awarded to top-10 finishers.
public enum WireBadgeTier: Codable, Hashable, Sendable {
  case seasonChampion
  case seasonPodium
  case seasonTopTen
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .seasonChampion: "season_champion"
    case .seasonPodium: "season_podium"
    case .seasonTopTen: "season_top_ten"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "season_champion": self = .seasonChampion
    case "season_podium": self = .seasonPodium
    case "season_top_ten": self = .seasonTopTen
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

/// Earned badge for a finished season, attached to `AccountProfile`.
public struct WireSeasonBadge: Codable, Hashable, Sendable {
  public let seasonId: String
  public let badge: WireBadgeTier
  public let awardedAt: Date

  public init(seasonId: String, badge: WireBadgeTier, awardedAt: Date) {
    self.seasonId = seasonId
    self.badge = badge
    self.awardedAt = WireJSON.truncateToWholeSecond(awardedAt)
  }
}

/// One ranked player row on `GET /v1/leaderboard`.
public struct SeasonStandingEntry: Codable, Hashable, Sendable {
  public let rank: Int
  public let userId: UUID?
  public let username: String
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let matchesPlayed: Int
  public let look: CandidateLook?
  public let stageLook: StageLook?
  public let partyId: String?

  public init(
    rank: Int,
    userId: UUID? = nil,
    username: String,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    matchesPlayed: Int,
    look: CandidateLook? = nil,
    stageLook: StageLook? = nil,
    partyId: String? = nil
  ) {
    self.rank = rank
    self.userId = userId
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.matchesPlayed = matchesPlayed
    self.look = look
    self.stageLook = stageLook
    self.partyId = partyId
  }
}

/// The authenticated caller's current-season standing on `GET /v1/leaderboard`.
public struct YourLeaderboardStanding: Codable, Hashable, Sendable {
  public let rank: Int?
  public let username: String?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let matchesPlayed: Int
  public let minimumMatches: Int

  public init(
    rank: Int?,
    username: String?,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    matchesPlayed: Int,
    minimumMatches: Int
  ) {
    self.rank = rank
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.matchesPlayed = matchesPlayed
    self.minimumMatches = minimumMatches
  }
}

/// Response from `GET /v1/leaderboard`.
public struct LeaderboardResponse: Codable, Hashable, Sendable {
  public let seasonId: String
  public let seasonEndsAt: Date
  public let minimumMatches: Int
  public let entries: [SeasonStandingEntry]
  public let yourStanding: YourLeaderboardStanding

  public init(
    seasonId: String,
    seasonEndsAt: Date,
    minimumMatches: Int,
    entries: [SeasonStandingEntry],
    yourStanding: YourLeaderboardStanding
  ) {
    self.seasonId = seasonId
    self.seasonEndsAt = WireJSON.truncateToWholeSecond(seasonEndsAt)
    self.minimumMatches = minimumMatches
    self.entries = entries
    self.yourStanding = yourStanding
  }
}

/// Whether a season's Hall of Fame snapshot is finalized or still closing.
public enum WireHallOfFameStatus: Codable, Hashable, Sendable {
  case closing
  case final
  case unknown(String)

  public var rawValue: String {
    switch self {
    case .closing: "closing"
    case .final: "final"
    case .unknown(let value): value
    }
  }

  public init(rawValue: String) {
    switch rawValue {
    case "closing": self = .closing
    case "final": self = .final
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

/// One placed candidate in a finalized season's Hall of Fame.
public struct HallOfFameEntry: Codable, Hashable, Sendable {
  public let rank: Int
  public let userId: UUID?
  public let displayName: String
  public let isFormerCandidate: Bool
  public let finalElo: Int?
  public let look: CandidateLook?
  public let stageLook: StageLook?
  public let badge: WireBadgeTier?
  public let partyId: String?
  public let cabinetRole: WireCabinetRole?
  public let cabinetScore: Int?

  public init(
    rank: Int,
    userId: UUID? = nil,
    displayName: String,
    isFormerCandidate: Bool,
    finalElo: Int? = nil,
    look: CandidateLook? = nil,
    stageLook: StageLook? = nil,
    badge: WireBadgeTier? = nil,
    partyId: String? = nil,
    cabinetRole: WireCabinetRole? = nil,
    cabinetScore: Int? = nil
  ) {
    self.rank = rank
    self.userId = userId
    self.displayName = displayName
    self.isFormerCandidate = isFormerCandidate
    self.finalElo = finalElo
    self.look = look
    self.stageLook = stageLook
    self.badge = badge
    self.partyId = partyId
    self.cabinetRole = cabinetRole
    self.cabinetScore = cabinetScore
  }
}

/// Response from `GET /v1/hall-of-fame` and `GET /v1/seasons/:seasonId/hall-of-fame`.
public struct HallOfFameResponse: Codable, Hashable, Sendable {
  public let seasonId: String
  public let status: WireHallOfFameStatus
  public let availableSeasons: [String]
  public let entries: [HallOfFameEntry]
  public let winningPartyId: String?
  public let cabinet: [WireCabinetLeader]?

  public init(
    seasonId: String,
    status: WireHallOfFameStatus,
    availableSeasons: [String],
    entries: [HallOfFameEntry],
    winningPartyId: String? = nil,
    cabinet: [WireCabinetLeader]? = nil
  ) {
    self.seasonId = seasonId
    self.status = status
    self.availableSeasons = availableSeasons
    self.entries = entries
    self.winningPartyId = winningPartyId
    self.cabinet = cabinet
  }
}

/// Whole-count cell in the 5x5 ideology matchup matrix.
public struct MatchupMatrixCell: Codable, Hashable, Sendable {
  public let pick: Ideology
  public let opponent: Ideology
  public let picks: Int
  public let turnWins: Int
  public let halfPoints: Int
  public let matchWins: Int
  public let matchDraws: Int

  public init(
    pick: Ideology,
    opponent: Ideology,
    picks: Int,
    turnWins: Int,
    halfPoints: Int,
    matchWins: Int,
    matchDraws: Int
  ) {
    self.pick = pick
    self.opponent = opponent
    self.picks = picks
    self.turnWins = turnWins
    self.halfPoints = halfPoints
    self.matchWins = matchWins
    self.matchDraws = matchDraws
  }
}

/// Whole-count bucket for circular distance (0, 1, or 2) from the player's category base.
public struct BaseLoyaltyBucket: Codable, Hashable, Sendable {
  public let distance: Int
  public let picks: Int
  public let turnWins: Int
  public let ties: Int
  public let halfPoints: Int
  public let matchWins: Int

  public init(
    distance: Int,
    picks: Int,
    turnWins: Int,
    ties: Int,
    halfPoints: Int,
    matchWins: Int
  ) {
    self.distance = distance
    self.picks = picks
    self.turnWins = turnWins
    self.ties = ties
    self.halfPoints = halfPoints
    self.matchWins = matchWins
  }
}

/// Whole-count histogram bucket for pick latency (`-1` for 0 ms pre-open, `0...15` seconds).
public struct PickSpeedBucket: Codable, Hashable, Sendable {
  public let secondBucket: Int
  public let picks: Int

  public init(secondBucket: Int, picks: Int) {
    self.secondBucket = secondBucket
    self.picks = picks
  }
}

/// Disambiguated alias for `PickSpeedBucket` when both `GameCore` and `GameWire` are imported.
public typealias WirePickSpeedBucket = PickSpeedBucket

/// Whole-count popularity row for one avatar part slot and value.
public struct PopularPartCount: Codable, Hashable, Sendable {
  public let slot: String
  public let value: String
  public let players: Int
  public let matches: Int

  public init(slot: String, value: String, players: Int, matches: Int) {
    self.slot = slot
    self.value = value
    self.players = players
    self.matches = matches
  }
}

/// Response from `GET /v1/reports/meta`.
public struct MetaReportsResponse: Codable, Hashable, Sendable {
  public let seasonId: String
  public let availableSeasons: [String]
  public let distinctPlayers: Int
  public let minimumPlayers: Int
  public let isAvailable: Bool
  public let matchupMatrix: [MatchupMatrixCell]
  public let baseLoyalty: [BaseLoyaltyBucket]
  public let pickSpeed: [PickSpeedBucket]
  public let popularParts: [PopularPartCount]

  public init(
    seasonId: String,
    availableSeasons: [String],
    distinctPlayers: Int,
    minimumPlayers: Int,
    isAvailable: Bool,
    matchupMatrix: [MatchupMatrixCell],
    baseLoyalty: [BaseLoyaltyBucket],
    pickSpeed: [PickSpeedBucket],
    popularParts: [PopularPartCount]
  ) {
    self.seasonId = seasonId
    self.availableSeasons = availableSeasons
    self.distinctPlayers = distinctPlayers
    self.minimumPlayers = minimumPlayers
    self.isAvailable = isAvailable
    self.matchupMatrix = matchupMatrix
    self.baseLoyalty = baseLoyalty
    self.pickSpeed = pickSpeed
    self.popularParts = popularParts
  }
}
