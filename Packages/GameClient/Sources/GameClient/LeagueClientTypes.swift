import Foundation
import GameCore
internal import GameWire

// MARK: - League & Reports Client Types

public enum ClientBadgeTier: Equatable, Hashable, Sendable {
  case seasonChampion
  case seasonPodium
  case seasonTopTen
  case unknown(String)
}

public struct ClientSeasonBadge: Equatable, Hashable, Sendable {
  public let seasonId: String
  public let badge: ClientBadgeTier
  public let awardedAt: Date

  public init(seasonId: String, badge: ClientBadgeTier, awardedAt: Date) {
    self.seasonId = seasonId
    self.badge = badge
    self.awardedAt = awardedAt
  }
}

public struct ClientSeasonStandingEntry: Equatable, Hashable, Sendable {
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

public struct ClientYourStanding: Equatable, Hashable, Sendable {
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

public struct ClientLeaderboard: Equatable, Hashable, Sendable {
  public let seasonId: String
  public let seasonEndsAt: Date
  public let minimumMatches: Int
  public let entries: [ClientSeasonStandingEntry]
  public let yourStanding: ClientYourStanding

  public init(
    seasonId: String,
    seasonEndsAt: Date,
    minimumMatches: Int,
    entries: [ClientSeasonStandingEntry],
    yourStanding: ClientYourStanding
  ) {
    self.seasonId = seasonId
    self.seasonEndsAt = seasonEndsAt
    self.minimumMatches = minimumMatches
    self.entries = entries
    self.yourStanding = yourStanding
  }
}

public enum ClientHallOfFameStatus: Equatable, Hashable, Sendable {
  case closing
  case final
  case unknown(String)
}

public struct ClientHallOfFameEntry: Equatable, Hashable, Sendable {
  public let rank: Int
  public let userId: UUID?
  public let displayName: String
  public let isFormerCandidate: Bool
  public let finalElo: Int?
  public let look: CandidateLook?
  public let stageLook: StageLook?
  public let badge: ClientBadgeTier?
  public let partyId: String?
  public let cabinetRole: ClientCabinetRole?
  public let cabinetScore: Int?

  public init(
    rank: Int,
    userId: UUID? = nil,
    displayName: String,
    isFormerCandidate: Bool,
    finalElo: Int? = nil,
    look: CandidateLook? = nil,
    stageLook: StageLook? = nil,
    badge: ClientBadgeTier? = nil,
    partyId: String? = nil,
    cabinetRole: ClientCabinetRole? = nil,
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

public struct ClientHallOfFame: Equatable, Hashable, Sendable {
  public let seasonId: String
  public let status: ClientHallOfFameStatus
  public let availableSeasons: [String]
  public let entries: [ClientHallOfFameEntry]
  public let winningPartyId: String?
  public let cabinet: [ClientCabinetLeader]

  public init(
    seasonId: String,
    status: ClientHallOfFameStatus,
    availableSeasons: [String],
    entries: [ClientHallOfFameEntry],
    winningPartyId: String? = nil,
    cabinet: [ClientCabinetLeader] = []
  ) {
    self.seasonId = seasonId
    self.status = status
    self.availableSeasons = availableSeasons
    self.entries = entries
    self.winningPartyId = winningPartyId
    self.cabinet = cabinet
  }
}

public struct ClientMatchupMatrixCell: Equatable, Hashable, Sendable {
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

public struct ClientBaseLoyaltyBucket: Equatable, Hashable, Sendable {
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

public struct ClientPickSpeedBucket: Equatable, Hashable, Sendable {
  public let secondBucket: Int
  public let picks: Int

  public init(secondBucket: Int, picks: Int) {
    self.secondBucket = secondBucket
    self.picks = picks
  }
}

public struct ClientPopularPartCount: Equatable, Hashable, Sendable {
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

public struct ClientMetaReports: Equatable, Hashable, Sendable {
  public let seasonId: String
  public let availableSeasons: [String]
  public let distinctPlayers: Int
  public let minimumPlayers: Int
  public let isAvailable: Bool
  public let matchupMatrix: [ClientMatchupMatrixCell]
  public let baseLoyalty: [ClientBaseLoyaltyBucket]
  public let pickSpeed: [ClientPickSpeedBucket]
  public let popularParts: [ClientPopularPartCount]

  public init(
    seasonId: String,
    availableSeasons: [String],
    distinctPlayers: Int,
    minimumPlayers: Int,
    isAvailable: Bool,
    matchupMatrix: [ClientMatchupMatrixCell],
    baseLoyalty: [ClientBaseLoyaltyBucket],
    pickSpeed: [ClientPickSpeedBucket],
    popularParts: [ClientPopularPartCount]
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

// MARK: - Internal Wire Mappings

extension ClientBadgeTier {
  internal init(wire: WireBadgeTier) {
    switch wire {
    case .seasonChampion: self = .seasonChampion
    case .seasonPodium: self = .seasonPodium
    case .seasonTopTen: self = .seasonTopTen
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientSeasonBadge {
  internal init(wire: WireSeasonBadge) {
    self.init(
      seasonId: wire.seasonId,
      badge: ClientBadgeTier(wire: wire.badge),
      awardedAt: wire.awardedAt
    )
  }
}

extension ClientSeasonStandingEntry {
  internal init(wire: SeasonStandingEntry) {
    self.init(
      rank: wire.rank,
      userId: wire.userId,
      username: wire.username,
      currentSeasonElo: wire.currentSeasonElo,
      lifetimeBestElo: wire.lifetimeBestElo,
      matchesPlayed: wire.matchesPlayed,
      look: wire.look,
      stageLook: wire.stageLook,
      partyId: wire.partyId
    )
  }
}

extension ClientYourStanding {
  internal init(wire: YourLeaderboardStanding) {
    self.init(
      rank: wire.rank,
      username: wire.username,
      currentSeasonElo: wire.currentSeasonElo,
      lifetimeBestElo: wire.lifetimeBestElo,
      matchesPlayed: wire.matchesPlayed,
      minimumMatches: wire.minimumMatches
    )
  }
}

extension ClientLeaderboard {
  internal init(wire: LeaderboardResponse) {
    self.init(
      seasonId: wire.seasonId,
      seasonEndsAt: wire.seasonEndsAt,
      minimumMatches: wire.minimumMatches,
      entries: wire.entries.map(ClientSeasonStandingEntry.init(wire:)),
      yourStanding: ClientYourStanding(wire: wire.yourStanding)
    )
  }
}

extension ClientHallOfFameStatus {
  internal init(wire: WireHallOfFameStatus) {
    switch wire {
    case .closing: self = .closing
    case .final: self = .final
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientHallOfFameEntry {
  internal init(wire: HallOfFameEntry) {
    self.init(
      rank: wire.rank,
      userId: wire.userId,
      displayName: wire.displayName,
      isFormerCandidate: wire.isFormerCandidate,
      finalElo: wire.finalElo,
      look: wire.look,
      stageLook: wire.stageLook,
      badge: wire.badge.map(ClientBadgeTier.init(wire:)),
      partyId: wire.partyId,
      cabinetRole: wire.cabinetRole.map(ClientCabinetRole.init(wire:)),
      cabinetScore: wire.cabinetScore
    )
  }
}

extension ClientHallOfFame {
  internal init(wire: HallOfFameResponse) {
    self.init(
      seasonId: wire.seasonId,
      status: ClientHallOfFameStatus(wire: wire.status),
      availableSeasons: wire.availableSeasons,
      entries: wire.entries.map(ClientHallOfFameEntry.init(wire:)),
      winningPartyId: wire.winningPartyId,
      cabinet: wire.cabinet?.map(ClientCabinetLeader.init(wire:)) ?? []
    )
  }
}

extension ClientMatchupMatrixCell {
  internal init(wire: MatchupMatrixCell) {
    self.init(
      pick: wire.pick,
      opponent: wire.opponent,
      picks: wire.picks,
      turnWins: wire.turnWins,
      halfPoints: wire.halfPoints,
      matchWins: wire.matchWins,
      matchDraws: wire.matchDraws
    )
  }
}

extension ClientBaseLoyaltyBucket {
  internal init(wire: BaseLoyaltyBucket) {
    self.init(
      distance: wire.distance,
      picks: wire.picks,
      turnWins: wire.turnWins,
      ties: wire.ties,
      halfPoints: wire.halfPoints,
      matchWins: wire.matchWins
    )
  }
}

extension ClientPickSpeedBucket {
  internal init(wire: WirePickSpeedBucket) {
    self.init(secondBucket: wire.secondBucket, picks: wire.picks)
  }
}

extension ClientPopularPartCount {
  internal init(wire: PopularPartCount) {
    self.init(slot: wire.slot, value: wire.value, players: wire.players, matches: wire.matches)
  }
}

extension ClientMetaReports {
  internal init(wire: MetaReportsResponse) {
    self.init(
      seasonId: wire.seasonId,
      availableSeasons: wire.availableSeasons,
      distinctPlayers: wire.distinctPlayers,
      minimumPlayers: wire.minimumPlayers,
      isAvailable: wire.isAvailable,
      matchupMatrix: wire.matchupMatrix.map(ClientMatchupMatrixCell.init(wire:)),
      baseLoyalty: wire.baseLoyalty.map(ClientBaseLoyaltyBucket.init(wire:)),
      pickSpeed: wire.pickSpeed.map(ClientPickSpeedBucket.init(wire:)),
      popularParts: wire.popularParts.map(ClientPopularPartCount.init(wire:))
    )
  }
}
