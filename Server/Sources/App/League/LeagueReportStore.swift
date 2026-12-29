import Foundation
import GameCore
import GameWire

public enum LeagueReportError: Error, Equatable, Sendable {
  case invalidSeasonId(String)
  case seasonNotFound(String)
  case accountNotFound
}

public enum SeasonIdValidator {
  /// Validates `YYYY-QN` format (`^[0-9]{4}-Q[1-4]$`).
  public static func isValid(_ seasonId: String) -> Bool {
    let bytes = Array(seasonId.utf8)
    guard bytes.count == 7 else { return false }
    for i in 0..<4 {
      guard bytes[i] >= UInt8(ascii: "0") && bytes[i] <= UInt8(ascii: "9") else { return false }
    }
    guard bytes[4] == UInt8(ascii: "-") else { return false }
    guard bytes[5] == UInt8(ascii: "Q") else { return false }
    return bytes[6] >= UInt8(ascii: "1") && bytes[6] <= UInt8(ascii: "4")
  }
}

public struct RankedLeaderboardRow: Equatable, Sendable {
  public let userId: UUID
  public let entry: SeasonStandingEntry

  public init(userId: UUID, entry: SeasonStandingEntry) {
    self.userId = userId
    self.entry = entry
  }
}

/// Full current-season ranking snapshot cached by `LeagueCache` so both top-100 entries and any
/// ranked caller's own standing are served from memory without extra queries.
public struct LeaderboardSnapshot: Equatable, Sendable {
  public let seasonId: String
  public let seasonEndsAt: Date
  public let minimumMatches: Int
  public let ranked: [RankedLeaderboardRow]

  public init(
    seasonId: String,
    seasonEndsAt: Date,
    minimumMatches: Int,
    ranked: [RankedLeaderboardRow]
  ) {
    self.seasonId = seasonId
    self.seasonEndsAt = seasonEndsAt
    self.minimumMatches = minimumMatches
    self.ranked = ranked
  }
}

/// Fallback standing details for a caller who has played fewer than `minimumMatches` rated matches
/// in the current season.
public struct UserStandingFallback: Equatable, Sendable {
  public let username: String?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let matchesPlayed: Int

  public init(
    username: String?,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    matchesPlayed: Int
  ) {
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.matchesPlayed = matchesPlayed
  }
}

public protocol LeagueReportStore: Sendable {
  func loadLeaderboardSnapshot(minimumMatches: Int) async throws -> LeaderboardSnapshot
  func loadUserStandingFallback(userId: UUID, seasonId: String) async throws
    -> UserStandingFallback?
  func loadHallOfFame(seasonId: String?) async throws -> HallOfFameResponse
  func loadMetaReports(seasonId: String?, minimumPlayers: Int) async throws -> MetaReportsResponse
}

/// Simple in-memory `LeagueReportStore` fake for unit tests that do not need Postgres.
public actor InMemoryLeagueReportStore: LeagueReportStore {
  public var leaderboardSnapshot: LeaderboardSnapshot
  public var userFallbacks: [UUID: UserStandingFallback]
  public var hallOfFameBySeason: [String: HallOfFameResponse]
  public var defaultHallOfFame: HallOfFameResponse
  public var metaReportsBySeason: [String: MetaReportsResponse]
  public var defaultMetaReports: MetaReportsResponse

  public private(set) var leaderboardCalls = 0
  public private(set) var fallbackCalls = 0
  public private(set) var hallOfFameCalls = 0
  public private(set) var metaReportsCalls = 0

  public var onLoadLeaderboard: (@Sendable () async -> Void)?
  public var onLoadHallOfFame: (@Sendable () async -> Void)?
  public var onLoadMetaReports: (@Sendable () async -> Void)?

  public init(
    seasonId: String = "2026-Q1",
    seasonEndsAt: Date = Date(timeIntervalSince1970: 1_775_001_600),
    minimumMatches: Int = 5,
    minimumPlayers: Int = 10
  ) {
    self.leaderboardSnapshot = LeaderboardSnapshot(
      seasonId: seasonId,
      seasonEndsAt: seasonEndsAt,
      minimumMatches: minimumMatches,
      ranked: []
    )
    self.userFallbacks = [:]
    self.hallOfFameBySeason = [:]
    self.defaultHallOfFame = HallOfFameResponse(
      seasonId: seasonId,
      status: .closing,
      availableSeasons: [],
      entries: []
    )
    self.metaReportsBySeason = [:]
    self.defaultMetaReports = MetaReportsResponse(
      seasonId: seasonId,
      availableSeasons: [seasonId],
      distinctPlayers: 0,
      minimumPlayers: minimumPlayers,
      isAvailable: false,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
  }

  public func setLeaderboardSnapshot(_ snapshot: LeaderboardSnapshot) {
    self.leaderboardSnapshot = snapshot
  }

  public func setUserFallback(_ userId: UUID, _ fallback: UserStandingFallback) {
    self.userFallbacks[userId] = fallback
  }

  public func setHallOfFame(_ response: HallOfFameResponse, asDefault: Bool = false) {
    self.hallOfFameBySeason[response.seasonId] = response
    if asDefault { self.defaultHallOfFame = response }
  }

  public func setMetaReports(_ response: MetaReportsResponse, asDefault: Bool = false) {
    self.metaReportsBySeason[response.seasonId] = response
    if asDefault { self.defaultMetaReports = response }
  }

  public func setHooks(
    onLoadLeaderboard: (@Sendable () async -> Void)? = nil,
    onLoadHallOfFame: (@Sendable () async -> Void)? = nil,
    onLoadMetaReports: (@Sendable () async -> Void)? = nil
  ) {
    self.onLoadLeaderboard = onLoadLeaderboard
    self.onLoadHallOfFame = onLoadHallOfFame
    self.onLoadMetaReports = onLoadMetaReports
  }

  public func loadLeaderboardSnapshot(minimumMatches: Int) async throws -> LeaderboardSnapshot {
    leaderboardCalls += 1
    let snapshot = leaderboardSnapshot
    let hook = onLoadLeaderboard
    await hook?()
    return snapshot
  }

  public func loadUserStandingFallback(userId: UUID, seasonId: String) async throws
    -> UserStandingFallback?
  {
    fallbackCalls += 1
    return userFallbacks[userId]
  }

  public func loadHallOfFame(seasonId: String?) async throws -> HallOfFameResponse {
    hallOfFameCalls += 1
    let hook = onLoadHallOfFame
    await hook?()
    if let seasonId {
      guard SeasonIdValidator.isValid(seasonId) else {
        throw LeagueReportError.invalidSeasonId(seasonId)
      }
      guard let response = hallOfFameBySeason[seasonId] else {
        throw LeagueReportError.seasonNotFound(seasonId)
      }
      return response
    }
    return defaultHallOfFame
  }

  public func loadMetaReports(seasonId: String?, minimumPlayers: Int) async throws
    -> MetaReportsResponse
  {
    metaReportsCalls += 1
    let hook = onLoadMetaReports
    await hook?()
    if let seasonId {
      guard SeasonIdValidator.isValid(seasonId) else {
        throw LeagueReportError.invalidSeasonId(seasonId)
      }
      if let response = metaReportsBySeason[seasonId] {
        return response
      }
      return MetaReportsResponse(
        seasonId: seasonId,
        availableSeasons: Array(metaReportsBySeason.keys).sorted(by: >),
        distinctPlayers: 0,
        minimumPlayers: minimumPlayers,
        isAvailable: false,
        matchupMatrix: [],
        baseLoyalty: [],
        pickSpeed: [],
        popularParts: []
      )
    }
    return defaultMetaReports
  }
}
