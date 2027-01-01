import Foundation
import GameClient
import GameCore

/// Narrow networking abstraction for League standings, Hall of Fame, Meta Reports,
/// personal stats, rival profiles, and Apple 1.2 moderation actions.
public nonisolated protocol LeagueDataFetching: Sendable {
  func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard
  func fetchElectionStandings(seasonId: String?) async throws(ClientHTTPError)
    -> ClientElectionStandings
  func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame
  func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports
  func fetchYourStats() async throws(ClientHTTPError) -> ClientYourStats
  func fetchPlayerProfile(userId: UUID) async throws(ClientHTTPError) -> ClientPlayerProfile
  func reportPlayer(
    userId: UUID,
    reason: ClientReportReason,
    details: String?
  ) async throws(ClientHTTPError) -> UUID
  func blockPlayer(userId: UUID) async throws(ClientHTTPError)
  func unblockPlayer(userId: UUID) async throws(ClientHTTPError)
  func fetchBlockedPlayerProfiles() async throws(ClientHTTPError) -> [ClientBlockedPlayer]
}

extension LeagueDataFetching {
  public func fetchElectionStandings(seasonId: String?) async throws(ClientHTTPError)
    -> ClientElectionStandings
  {
    throw .missingSessionToken
  }
  public func fetchYourStats() async throws(ClientHTTPError) -> ClientYourStats {
    throw .missingSessionToken
  }
  public func fetchPlayerProfile(userId: UUID) async throws(ClientHTTPError) -> ClientPlayerProfile
  {
    throw .missingSessionToken
  }
  public func reportPlayer(
    userId: UUID,
    reason: ClientReportReason,
    details: String?
  ) async throws(ClientHTTPError) -> UUID {
    throw .missingSessionToken
  }
  public func blockPlayer(userId: UUID) async throws(ClientHTTPError) {
    throw .missingSessionToken
  }
  public func unblockPlayer(userId: UUID) async throws(ClientHTTPError) {
    throw .missingSessionToken
  }
  public func fetchBlockedPlayerProfiles() async throws(ClientHTTPError) -> [ClientBlockedPlayer] {
    throw .missingSessionToken
  }
}

extension AccountHTTPClient: LeagueDataFetching {}

#if DEBUG
  /// Deterministic in-memory stand-in for `LeagueViewModel` unit tests and SwiftUI previews.
  public actor InMemoryLeagueDataFetcher: LeagueDataFetching {
    public var leaderboardResult: Result<ClientLeaderboard, ClientHTTPError>
    public var electionStandingsResult: Result<ClientElectionStandings, ClientHTTPError>
    public var hallOfFameResults: [String?: Result<ClientHallOfFame, ClientHTTPError>]
    public var defaultHallOfFameResult: Result<ClientHallOfFame, ClientHTTPError>
    public var metaReportsResults: [String?: Result<ClientMetaReports, ClientHTTPError>]
    public var defaultMetaReportsResult: Result<ClientMetaReports, ClientHTTPError>
    public var yourStatsResult: Result<ClientYourStats, ClientHTTPError>
    public var playerProfileResults: [UUID: Result<ClientPlayerProfile, ClientHTTPError>]
    public var defaultPlayerProfileResult: Result<ClientPlayerProfile, ClientHTTPError>
    public var blockedPlayersResult: Result<[ClientBlockedPlayer], ClientHTTPError>

    public private(set) var leaderboardCallCount: Int = 0
    public private(set) var electionStandingsRequests: [String?] = []
    public private(set) var hallOfFameRequests: [String?] = []
    public private(set) var metaReportsRequests: [String?] = []
    public private(set) var yourStatsCallCount: Int = 0
    public private(set) var playerProfileRequests: [UUID] = []
    public private(set) var reportedPlayers: [(UUID, ClientReportReason, String?)] = []
    public private(set) var blockedUserIds: [UUID] = []
    public private(set) var unblockedUserIds: [UUID] = []

    public init(
      leaderboard: Result<ClientLeaderboard, ClientHTTPError> = .failure(.missingSessionToken),
      electionStandings: Result<ClientElectionStandings, ClientHTTPError> = .failure(
        .missingSessionToken),
      hallOfFame: Result<ClientHallOfFame, ClientHTTPError> = .failure(.missingSessionToken),
      hallOfFameBySeason: [String?: Result<ClientHallOfFame, ClientHTTPError>] = [:],
      metaReports: Result<ClientMetaReports, ClientHTTPError> = .failure(.missingSessionToken),
      metaReportsBySeason: [String?: Result<ClientMetaReports, ClientHTTPError>] = [:],
      yourStats: Result<ClientYourStats, ClientHTTPError> = .failure(.missingSessionToken),
      playerProfile: Result<ClientPlayerProfile, ClientHTTPError> = .failure(.missingSessionToken),
      playerProfilesById: [UUID: Result<ClientPlayerProfile, ClientHTTPError>] = [:],
      blockedPlayers: Result<[ClientBlockedPlayer], ClientHTTPError> = .success([])
    ) {
      self.leaderboardResult = leaderboard
      self.electionStandingsResult = electionStandings
      self.defaultHallOfFameResult = hallOfFame
      self.hallOfFameResults = hallOfFameBySeason
      self.defaultMetaReportsResult = metaReports
      self.metaReportsResults = metaReportsBySeason
      self.yourStatsResult = yourStats
      self.defaultPlayerProfileResult = playerProfile
      self.playerProfileResults = playerProfilesById
      self.blockedPlayersResult = blockedPlayers
    }

    public func setYourStatsResult(_ result: Result<ClientYourStats, ClientHTTPError>) {
      yourStatsResult = result
    }

    public func setPlayerProfileResult(
      _ result: Result<ClientPlayerProfile, ClientHTTPError>,
      for userId: UUID? = nil
    ) {
      if let userId {
        playerProfileResults[userId] = result
      } else {
        defaultPlayerProfileResult = result
      }
    }

    public func setLeaderboardResult(_ result: Result<ClientLeaderboard, ClientHTTPError>) {
      leaderboardResult = result
    }

    public func setElectionStandingsResult(
      _ result: Result<ClientElectionStandings, ClientHTTPError>
    ) {
      electionStandingsResult = result
    }

    public func setHallOfFameResult(
      _ result: Result<ClientHallOfFame, ClientHTTPError>,
      for seasonId: String? = nil
    ) {
      if let seasonId {
        hallOfFameResults[seasonId] = result
      } else {
        defaultHallOfFameResult = result
      }
    }

    public func setMetaReportsResult(
      _ result: Result<ClientMetaReports, ClientHTTPError>,
      for seasonId: String? = nil
    ) {
      if let seasonId {
        metaReportsResults[seasonId] = result
      } else {
        defaultMetaReportsResult = result
      }
    }

    public func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard {
      leaderboardCallCount += 1
      return try leaderboardResult.get()
    }

    public func fetchElectionStandings(seasonId: String?) async throws(ClientHTTPError)
      -> ClientElectionStandings
    {
      electionStandingsRequests.append(seasonId)
      return try electionStandingsResult.get()
    }

    public func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame
    {
      hallOfFameRequests.append(seasonId)
      let result = hallOfFameResults[seasonId] ?? defaultHallOfFameResult
      return try result.get()
    }

    public func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError)
      -> ClientMetaReports
    {
      metaReportsRequests.append(seasonId)
      let result = metaReportsResults[seasonId] ?? defaultMetaReportsResult
      return try result.get()
    }

    public func fetchYourStats() async throws(ClientHTTPError) -> ClientYourStats {
      yourStatsCallCount += 1
      return try yourStatsResult.get()
    }

    public func fetchPlayerProfile(userId: UUID) async throws(ClientHTTPError)
      -> ClientPlayerProfile
    {
      playerProfileRequests.append(userId)
      let result = playerProfileResults[userId] ?? defaultPlayerProfileResult
      return try result.get()
    }

    public func reportPlayer(
      userId: UUID,
      reason: ClientReportReason,
      details: String?
    ) async throws(ClientHTTPError) -> UUID {
      reportedPlayers.append((userId, reason, details))
      return UUID()
    }

    public func blockPlayer(userId: UUID) async throws(ClientHTTPError) {
      blockedUserIds.append(userId)
    }

    public func unblockPlayer(userId: UUID) async throws(ClientHTTPError) {
      unblockedUserIds.append(userId)
    }

    public func fetchBlockedPlayerProfiles() async throws(ClientHTTPError) -> [ClientBlockedPlayer]
    {
      try blockedPlayersResult.get()
    }
  }
#endif
