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

  /// Realistic sample fixtures matching approved Stage 8-A layouts and legal GameCore matchups.
  public nonisolated enum DebugLeagueFixtures {
    public static let seasonEndDate = Date(timeIntervalSince1970: 1_798_761_600)  // 2027-01-01 UTC

    public static let sampleEntries: [ClientSeasonStandingEntry] = [
      ClientSeasonStandingEntry(
        rank: 1, username: "MadameVelvet", currentSeasonElo: 1_492, lifetimeBestElo: 1_518,
        matchesPlayed: 38,
        look: CandidateLook(
          head: "octopus",
          arms: "tentacles",
          legs: "coils",
          body: "velvet_bow",
          outfit: "opera_tux",
          hat: "gilded_fez",
          glasses: "cat_eye",
          lapel: "campaign_rosette",
          silkColor: AccessoryPalette.gold.rawValue,
          slotColors: [.head: 0x3D6FE0, .outfit: 0x993440],
          celebration: "grand_encore",
          reaction: "dramatic_faint",
          dance: "charleston"
        ),
        stageLook: .midnightGrandOpera
      ),
      ClientSeasonStandingEntry(
        rank: 2, username: "LordOctavius", currentSeasonElo: 1_446, lifetimeBestElo: 1_460,
        matchesPlayed: 31,
        look: CandidateLook(
          head: "boar",
          arms: "mechanical",
          legs: "spats",
          body: "pleated_ascot",
          outfit: "morning_coat",
          hat: "top_hat",
          glasses: "aviator_goggles",
          lapel: "gilded_gavel",
          silkColor: AccessoryPalette.vermilion.rawValue
        ),
        stageLook: StageLook(
          themeId: StageCatalog.standardBroadsheetId,
          podiumId: StageCatalog.grandOperaPodiumId,
          lightingId: StageCatalog.gildedFootlightsId,
          chromeId: StageCatalog.parchmentGildedChromeId,
          pinwheelId: StageCatalog.brassFiligreePinwheelId
        )
      ),
      ClientSeasonStandingEntry(
        rank: 3, username: "CountessMire", currentSeasonElo: 1_418, lifetimeBestElo: 1_435,
        matchesPlayed: 29,
        look: .vultureSenator,
        stageLook: .standardBroadsheet
      ),
      ClientSeasonStandingEntry(
        rank: 4, username: "SirMonocle", currentSeasonElo: 1_384, lifetimeBestElo: 1_402,
        matchesPlayed: 24,
        look: .elephantPomp,
        stageLook: .standardBroadsheet
      ),
      ClientSeasonStandingEntry(
        rank: 5, username: "DrBrassfield", currentSeasonElo: 1_358, lifetimeBestElo: 1_370,
        matchesPlayed: 22,
        look: .boarMagnate,
        stageLook: .midnightGrandOpera
      ),
      ClientSeasonStandingEntry(
        rank: 6, username: "LadyVesper", currentSeasonElo: 1_336, lifetimeBestElo: 1_354,
        matchesPlayed: 19,
        look: .octopusDiva,
        stageLook: .standardBroadsheet
      ),
      ClientSeasonStandingEntry(
        rank: 7, username: "MayorTusk", currentSeasonElo: 1_318, lifetimeBestElo: 1_340,
        matchesPlayed: 18,
        look: .boarMagnate,
        stageLook: .standardBroadsheet
      ),
      ClientSeasonStandingEntry(
        rank: 8, username: "EnvoyCinder", currentSeasonElo: 1_305, lifetimeBestElo: 1_315,
        matchesPlayed: 15,
        look: .vultureSenator,
        stageLook: .standardBroadsheet
      ),
    ]

    public static let standingsQualified = ClientLeaderboard(
      seasonId: "2026-Q4",
      seasonEndsAt: seasonEndDate,
      minimumMatches: 5,
      entries: sampleEntries,
      yourStanding: ClientYourStanding(
        rank: 14,
        username: "BaronessVex",
        currentSeasonElo: 1_284,
        lifetimeBestElo: 1_512,
        matchesPlayed: 12,
        minimumMatches: 5
      )
    )

    public static let standingsUnranked = ClientLeaderboard(
      seasonId: "2026-Q4",
      seasonEndsAt: seasonEndDate,
      minimumMatches: 5,
      entries: sampleEntries,
      yourStanding: ClientYourStanding(
        rank: nil,
        username: "NovicePip",
        currentSeasonElo: 1_212,
        lifetimeBestElo: 1_212,
        matchesPlayed: 3,
        minimumMatches: 5
      )
    )

    public static let hallOfFameFinal = ClientHallOfFame(
      seasonId: "2026-Q3",
      status: .final,
      availableSeasons: ["2026-Q3", "2026-Q2", "2026-Q1"],
      entries: [
        ClientHallOfFameEntry(
          rank: 1,
          displayName: "BaronessVex",
          isFormerCandidate: false,
          finalElo: 1_512,
          look: .boarMagnate,
          stageLook: .midnightGrandOpera,
          badge: .seasonChampion
        ),
        ClientHallOfFameEntry(
          rank: 2,
          displayName: "LordOctavius",
          isFormerCandidate: false,
          finalElo: 1_474,
          look: .octopusDiva,
          badge: .seasonPodium
        ),
        ClientHallOfFameEntry(
          rank: 3,
          displayName: "LadyVesper",
          isFormerCandidate: false,
          finalElo: 1_441,
          look: .vultureSenator,
          badge: .seasonPodium
        ),
        ClientHallOfFameEntry(
          rank: 4,
          displayName: "SirMonocle",
          isFormerCandidate: false,
          finalElo: 1_398,
          look: .elephantPomp,
          badge: .seasonTopTen
        ),
        ClientHallOfFameEntry(
          rank: 5,
          displayName: "Former Candidate",
          isFormerCandidate: true,
          finalElo: nil,
          look: nil,
          badge: nil
        ),
        ClientHallOfFameEntry(
          rank: 6,
          displayName: "DrBrassfield",
          isFormerCandidate: false,
          finalElo: 1_364,
          look: .boarMagnate,
          badge: .seasonTopTen
        ),
        ClientHallOfFameEntry(
          rank: 7,
          displayName: "MayorTusk",
          isFormerCandidate: false,
          finalElo: 1_348,
          look: .vultureSenator,
          badge: .seasonTopTen
        ),
      ],
      winningPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      cabinet: [
        ClientCabinetLeader(
          role: .president,
          userId: UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF"),
          username: "BaronessVex",
          cabinetScore: 1_712,
          seasonalElo: 1_512,
          publicNetVotes: 5_400,
          publicGEMatches: 44,
          look: .boarMagnate,
          stageLook: .midnightGrandOpera
        ),
        ClientCabinetLeader(
          role: .vicePresident,
          userId: UUID(uuidString: "CCCCCCCC-DDDD-EEEE-FFFF-111111111111"),
          username: "LordOctavius",
          cabinetScore: 1_618,
          seasonalElo: 1_474,
          publicNetVotes: 3_600,
          publicGEMatches: 31,
          look: .octopusDiva,
          stageLook: .standardBroadsheet
        ),
      ]
    )

    public static let electionStandings = ClientElectionStandings(
      seasonId: "2026-Q4",
      seasonEndsAt: seasonEndDate,
      k2SlateSize: 28,
      k3SlateSize: 5,
      totalActiveVoters: 448,
      computedAt: Date(timeIntervalSince1970: 1_796_000_000),
      standings: [
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.taurineThicknecksID,
          displayRank: 1,
          multiplierRank: 1,
          activeMembers: 124,
          effectiveVotes: 148_200,
          tier1Bps: 560,
          tier2Bps: 690,
          tier3Bps: 425,
          totalBps: 1_675,
          meetsPrivacyThreshold: true,
          cabinetLeaders: [
            ClientCabinetLeader(
              role: .president,
              userId: UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF"),
              username: "MadameVelvet",
              cabinetScore: 1_692,
              seasonalElo: 1_492,
              publicNetVotes: 5_240,
              publicGEMatches: 38,
              look: sampleEntries[0].look,
              stageLook: .midnightGrandOpera
            ),
            ClientCabinetLeader(
              role: .vicePresident,
              userId: UUID(uuidString: "CCCCCCCC-DDDD-EEEE-FFFF-111111111111"),
              username: "LordOctavius",
              cabinetScore: 1_602,
              seasonalElo: 1_446,
              publicNetVotes: 3_910,
              publicGEMatches: 31,
              look: sampleEntries[1].look,
              stageLook: .standardBroadsheet
            ),
          ]
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.witchesAndStitchesID,
          displayRank: 2,
          multiplierRank: 2,
          activeMembers: 96,
          effectiveVotes: 126_400,
          tier1Bps: 540,
          tier2Bps: 615,
          tier3Bps: 385,
          totalBps: 1_540,
          meetsPrivacyThreshold: true,
          cabinetLeaders: [
            ClientCabinetLeader(
              role: .president,
              userId: nil,
              username: "CountessMire",
              cabinetScore: 1_586,
              seasonalElo: 1_418,
              publicNetVotes: 4_200,
              publicGEMatches: 29,
              look: .vultureSenator
            ),
            ClientCabinetLeader(
              role: .vicePresident,
              userId: nil,
              username: "LadyVesper",
              cabinetScore: 1_464,
              seasonalElo: 1_336,
              publicNetVotes: 3_210,
              publicGEMatches: 25,
              look: .octopusDiva
            ),
          ]
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.honestHairplugsID,
          displayRank: 3,
          multiplierRank: 3,
          activeMembers: 82,
          effectiveVotes: 109_800,
          tier1Bps: 510,
          tier2Bps: 560,
          tier3Bps: 345,
          totalBps: 1_415,
          meetsPrivacyThreshold: true,
          cabinetLeaders: [
            ClientCabinetLeader(
              role: .president,
              userId: nil,
              username: "SirMonocle",
              cabinetScore: 1_520,
              seasonalElo: 1_384,
              publicNetVotes: 3_410,
              publicGEMatches: 27,
              look: .elephantPomp
            )
          ]
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.bleachedBrassID,
          displayRank: 4,
          multiplierRank: 4,
          activeMembers: 54,
          effectiveVotes: 78_600,
          tier1Bps: 470,
          tier2Bps: 505,
          tier3Bps: 305,
          totalBps: 1_280,
          meetsPrivacyThreshold: true,
          cabinetLeaders: []
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.prairiePansiesID,
          displayRank: 5,
          multiplierRank: 5,
          activeMembers: 42,
          effectiveVotes: 61_200,
          tier1Bps: 445,
          tier2Bps: 465,
          tier3Bps: 275,
          totalBps: 1_185,
          meetsPrivacyThreshold: true,
          cabinetLeaders: []
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.hornedUpID,
          displayRank: 6,
          multiplierRank: 6,
          activeMembers: 34,
          effectiveVotes: 51_400,
          tier1Bps: 430,
          tier2Bps: 430,
          tier3Bps: 250,
          totalBps: 1_110,
          meetsPrivacyThreshold: true,
          cabinetLeaders: [
            ClientCabinetLeader(
              role: .president,
              userId: nil,
              username: "BaronessVex",
              cabinetScore: 1_380,
              seasonalElo: 1_284,
              publicNetVotes: 2_410,
              publicGEMatches: 19,
              look: .boarMagnate
            )
          ]
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.cryptoKeepersID,
          displayRank: 7,
          multiplierRank: 7,
          activeMembers: 0,
          effectiveVotes: 0,
          tier1Bps: 345,
          tier2Bps: 390,
          tier3Bps: 225,
          totalBps: 960,
          meetsPrivacyThreshold: false,
          cabinetLeaders: []
        ),
        ClientPartyElectionStanding(
          partyId: PoliticalPartyCatalog.eyesWideShutID,
          displayRank: 8,
          multiplierRank: 8,
          activeMembers: 0,
          effectiveVotes: 0,
          tier1Bps: 300,
          tier2Bps: 345,
          tier3Bps: 190,
          totalBps: 835,
          meetsPrivacyThreshold: false,
          cabinetLeaders: []
        ),
      ],
      winningPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      yourPartyId: PoliticalPartyCatalog.hornedUpID,
      yourPublicNetVotes: 2_410,
      yourFriendNetVotes: 340,
      yourEffectiveVotes: 2_750,
      yourPublicGEMatches: 19,
      yourCabinetScore: 1_380,
      yourCaucusRank: 1,
      yourBestArena: .monetarySurrealism,
      yourWorstArena: .publicSpectacle,
      yourSeasonUpsets: 5,
      yourLoyaltyRateBps: 7_200,
      partySwitchStatus: ClientPartySwitchStatus(
        canSwitch: true,
        denialReason: nil,
        graceSwitchUsed: false,
        midSeasonSwitchCount: 0,
        filingFreezeActive: false,
        daysUntilRollover: 38,
        frontrunnerPartyId: PoliticalPartyCatalog.taurineThicknecksID
      )
    )

    public static func electionStandings(forYourPartyId partyId: String) -> ClientElectionStandings
    {
      let base = electionStandings
      let isTrailing =
        partyId == PoliticalPartyCatalog.cryptoKeepersID
        || partyId == PoliticalPartyCatalog.eyesWideShutID
      return ClientElectionStandings(
        seasonId: base.seasonId,
        seasonEndsAt: base.seasonEndsAt,
        k2SlateSize: base.k2SlateSize,
        k3SlateSize: base.k3SlateSize,
        totalActiveVoters: base.totalActiveVoters,
        computedAt: base.computedAt,
        standings: base.standings,
        winningPartyId: base.winningPartyId,
        yourPartyId: partyId,
        yourPublicNetVotes: isTrailing ? 420 : base.yourPublicNetVotes,
        yourFriendNetVotes: isTrailing ? 80 : base.yourFriendNetVotes,
        yourEffectiveVotes: isTrailing ? 500 : base.yourEffectiveVotes,
        yourPublicGEMatches: isTrailing ? 8 : 26,
        yourCabinetScore: isTrailing ? 1_240 : base.yourCabinetScore,
        yourCaucusRank: isTrailing ? 4 : base.yourCaucusRank,
        yourBestArena: isTrailing ? .publicSpectacle : base.yourBestArena,
        yourWorstArena: isTrailing ? .impossibleTransit : base.yourWorstArena,
        yourSeasonUpsets: isTrailing ? 4 : base.yourSeasonUpsets,
        yourLoyaltyRateBps: isTrailing ? 3_900 : base.yourLoyaltyRateBps,
        partySwitchStatus: base.partySwitchStatus
      )
    }

    public static let hallOfFameClosing = ClientHallOfFame(
      seasonId: "2026-Q4",
      status: .closing,
      availableSeasons: ["2026-Q4", "2026-Q3", "2026-Q2"],
      entries: []
    )

    public static let metaReportsAvailable: ClientMetaReports = {
      let winAveragePoints: [Double] = [1.42, 1.18, 1.64, 0.88, 1.32, 1.56, 0.94, 1.24, 1.48, 1.06]
      var winIndex = 0
      var matrix: [ClientMatchupMatrixCell] = []
      for pick in Ideology.allCases {
        for opponent in Ideology.allCases {
          let seedOffset = (pick.rawValue * 7 + opponent.rawValue * 5) % 19
          let picks = 70 + seedOffset * 3
          if pick == opponent {
            let matchWins = picks / 2
            let matchDraws = 6
            matrix.append(
              ClientMatchupMatrixCell(
                pick: pick,
                opponent: opponent,
                picks: picks,
                turnWins: 0,
                halfPoints: 0,
                matchWins: matchWins,
                matchDraws: matchDraws
              )
            )
          } else if pick.defeats(opponent) {
            let winRate = 0.54 + Double(seedOffset % 9) * 0.012
            let matchWins = Int((Double(picks) * winRate).rounded())
            let matchDraws = 4
            let avgPts = winAveragePoints[winIndex % winAveragePoints.count]
            winIndex += 1
            let halfPoints = Int((Double(picks) * avgPts * 2.0).rounded())
            matrix.append(
              ClientMatchupMatrixCell(
                pick: pick,
                opponent: opponent,
                picks: picks,
                turnWins: picks,
                halfPoints: halfPoints,
                matchWins: matchWins,
                matchDraws: matchDraws
              )
            )
          } else {
            let winRate = 0.37 + Double(seedOffset % 8) * 0.011
            let matchWins = Int((Double(picks) * winRate).rounded())
            let matchDraws = 4
            matrix.append(
              ClientMatchupMatrixCell(
                pick: pick,
                opponent: opponent,
                picks: picks,
                turnWins: 0,
                halfPoints: 0,
                matchWins: matchWins,
                matchDraws: matchDraws
              )
            )
          }
        }
      }

      let loyalty: [ClientBaseLoyaltyBucket] = [
        ClientBaseLoyaltyBucket(
          distance: 0, picks: 920, turnWins: 412, ties: 184, halfPoints: 1_648, matchWins: 518
        ),
        ClientBaseLoyaltyBucket(
          distance: 1, picks: 780, turnWins: 326, ties: 156, halfPoints: 652, matchWins: 398
        ),
        ClientBaseLoyaltyBucket(
          distance: 2, picks: 410, turnWins: 162, ties: 82, halfPoints: 162, matchWins: 184
        ),
      ]

      let speedCounts = [
        (-1, 42), (0, 68), (1, 124), (2, 210), (3, 318), (4, 342), (5, 290),
        (6, 224), (7, 176), (8, 142), (9, 108), (10, 86), (11, 64), (12, 52),
        (13, 38), (14, 28), (15, 44),
      ]
      let pickSpeed = speedCounts.map { ClientPickSpeedBucket(secondBucket: $0.0, picks: $0.1) }

      let parts: [ClientPopularPartCount] = [
        ClientPopularPartCount(slot: "head", value: "boar", players: 22, matches: 148),
        ClientPopularPartCount(slot: "head", value: "octopus", players: 14, matches: 96),
        ClientPopularPartCount(slot: "head", value: "vulture", players: 8, matches: 52),
        ClientPopularPartCount(slot: "head", value: "elephant", players: 4, matches: 24),
        ClientPopularPartCount(slot: "arms", value: "claws", players: 18, matches: 124),
        ClientPopularPartCount(slot: "arms", value: "tentacles", players: 16, matches: 108),
        ClientPopularPartCount(slot: "arms", value: "mechanical", players: 9, matches: 58),
        ClientPopularPartCount(slot: "arms", value: "feathered_claws", players: 5, matches: 30),
        ClientPopularPartCount(slot: "legs", value: "spats", players: 21, matches: 140),
        ClientPopularPartCount(slot: "legs", value: "coils", players: 13, matches: 86),
        ClientPopularPartCount(slot: "legs", value: "talons", players: 9, matches: 60),
        ClientPopularPartCount(slot: "legs", value: "pistons", players: 5, matches: 34),
        ClientPopularPartCount(slot: "body", value: "boar_ruff", players: 19, matches: 130),
        ClientPopularPartCount(slot: "body", value: "octopus_ruff", players: 14, matches: 94),
        ClientPopularPartCount(slot: "body", value: "vulture_ruff", players: 9, matches: 60),
        ClientPopularPartCount(slot: "body", value: "elephant_ruff", players: 6, matches: 36),
        ClientPopularPartCount(slot: "outfit", value: "morning_coat", players: 19, matches: 130),
        ClientPopularPartCount(slot: "outfit", value: "opera_tux", players: 14, matches: 94),
        ClientPopularPartCount(slot: "outfit", value: "velvet_cape", players: 9, matches: 60),
        ClientPopularPartCount(slot: "outfit", value: "brass_vest", players: 6, matches: 36),
        ClientPopularPartCount(slot: "hair", value: "none", players: 34, matches: 220),
        ClientPopularPartCount(slot: "hair", value: "slicked_part", players: 14, matches: 100),
        ClientPopularPartCount(slot: "hat", value: "top_hat", players: 18, matches: 126),
        ClientPopularPartCount(slot: "hat", value: "opera_plume", players: 12, matches: 80),
        ClientPopularPartCount(slot: "hat", value: "bowler", players: 9, matches: 58),
        ClientPopularPartCount(slot: "hat", value: "homburg", players: 6, matches: 38),
        ClientPopularPartCount(slot: "hat", value: "none", players: 3, matches: 18),
        ClientPopularPartCount(slot: "glasses", value: "none", players: 48, matches: 320),
        ClientPopularPartCount(slot: "lapel", value: "none", players: 36, matches: 240),
        ClientPopularPartCount(slot: "lapel", value: "carnation", players: 12, matches: 80),
        ClientPopularPartCount(slot: "silkColor", value: "vermilion", players: 16, matches: 108),
        ClientPopularPartCount(slot: "silkColor", value: "gold", players: 12, matches: 82),
        ClientPopularPartCount(slot: "silkColor", value: "plum", players: 9, matches: 62),
        ClientPopularPartCount(slot: "silkColor", value: "emerald", players: 6, matches: 40),
        ClientPopularPartCount(slot: "silkColor", value: "cobalt", players: 3, matches: 18),
        ClientPopularPartCount(slot: "silkColor", value: "ivory", players: 2, matches: 10),
      ]

      return ClientMetaReports(
        seasonId: "2026-Q4",
        availableSeasons: ["2026-Q4", "2026-Q3"],
        distinctPlayers: 48,
        minimumPlayers: 10,
        isAvailable: true,
        matchupMatrix: matrix,
        baseLoyalty: loyalty,
        pickSpeed: pickSpeed,
        popularParts: parts
      )
    }()

    public static let metaReportsPrivacyGate = ClientMetaReports(
      seasonId: "2027-Q1",
      availableSeasons: ["2027-Q1", "2026-Q4"],
      distinctPlayers: 6,
      minimumPlayers: 10,
      isAvailable: false,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )

    public static let sampleReportCard = PlayerReportCard(
      completedHumanMatches: 24,
      minimumMatchesRequired: 10,
      hasEnoughData: true,
      wins: 15,
      losses: 7,
      draws: 2,
      recentForm: [.you, .you, .opponent, .you, .none],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .celestialCustoms,
      loyaltyRateBps: 6_400,
      holdRateBps: 3_800,
      averagePickMilliseconds: 4_800,
      postWinHoldRateBps: 5_200,
      postLossShiftRateBps: 7_400,
      comebackWins: 4
    )

    public static let yourStats: ClientYourStats = {
      let summary = YourStatsSummary(
        completedHumanMatches: 24,
        wins: 15,
        losses: 7,
        draws: 2,
        recentForm: [.you, .you, .opponent, .you, .none],
        totalManualTurns: 312,
        actualHalfPointsScored: 492,
        expectedHalfPointsScored: 454,
        halfPointsAboveExpected: 38,
        loyaltyRateBps: 6_400,
        holdRateBps: 3_800,
        shiftLeftRateBps: 3_300,
        shiftRightRateBps: 2_900,
        favoritePick: .liberal,
        postWinHoldRateBps: 5_200,
        postLossShiftRateBps: 7_400,
        averagePickMilliseconds: 4_800,
        closeMatches: 9,
        closeMatchWins: 6,
        comebackWins: 4,
        categoryStats: [
          CategoryStatLine(
            category: .monetarySurrealism, turnsPlayed: 68, turnsWon: 39, turnsLost: 20,
            turnsTied: 9, halfPointsScored: 118, halfPointsConceded: 62, winRateBps: 5_735),
          CategoryStatLine(
            category: .impossibleTransit, turnsPlayed: 64, turnsWon: 34, turnsLost: 22,
            turnsTied: 8, halfPointsScored: 102, halfPointsConceded: 70, winRateBps: 5_313),
          CategoryStatLine(
            category: .publicSpectacle, turnsPlayed: 60, turnsWon: 31, turnsLost: 21,
            turnsTied: 8, halfPointsScored: 96, halfPointsConceded: 68, winRateBps: 5_167),
          CategoryStatLine(
            category: .parlorBureaucracy, turnsPlayed: 62, turnsWon: 30, turnsLost: 24,
            turnsTied: 8, halfPointsScored: 92, halfPointsConceded: 74, winRateBps: 4_839),
          CategoryStatLine(
            category: .celestialCustoms, turnsPlayed: 58, turnsWon: 25, turnsLost: 26,
            turnsTied: 7, halfPointsScored: 84, halfPointsConceded: 82, winRateBps: 4_310),
        ],
        baseMatchupStats: [
          BaseMatchupStatLine(
            gap: 0, turnsPlayed: 58, turnsWon: 30, halfPointsScored: 96, halfPointsConceded: 88,
            winRateBps: 5_172),
          BaseMatchupStatLine(
            gap: 1, turnsPlayed: 132, turnsWon: 71, halfPointsScored: 214, halfPointsConceded: 178,
            winRateBps: 5_379),
          BaseMatchupStatLine(
            gap: 2, turnsPlayed: 122, turnsWon: 58, halfPointsScored: 182, halfPointsConceded: 168,
            winRateBps: 4_754),
        ],
        speedBucketStats: [
          SpeedBucketStatLine(
            bucket: .lightning, turnsPlayed: 112, turnsWon: 62, halfPointsScored: 188,
            winRateBps: 5_536),
          SpeedBucketStatLine(
            bucket: .measured, turnsPlayed: 148, turnsWon: 74, halfPointsScored: 224,
            winRateBps: 5_000),
          SpeedBucketStatLine(
            bucket: .deliberate, turnsPlayed: 52, turnsWon: 23, halfPointsScored: 80,
            winRateBps: 4_423),
        ],
        reportCard: sampleReportCard
      )

      let baseTime: TimeInterval = 1_795_000_000
      let ratings = [1_200, 1_218, 1_209, 1_232, 1_264, 1_252, 1_284, 1_316]
      let multipliers = [1, 1, 1, 1, 2, 1, 2, 3]
      let history: [ClientRatingHistoryPoint] = ratings.enumerated().map { idx, elo in
        let prev = idx > 0 ? ratings[idx - 1] : 1_200
        return ClientRatingHistoryPoint(
          recordedAt: Date(timeIntervalSince1970: baseTime + Double(idx) * 86_400),
          rating: elo,
          delta: elo - prev,
          stakesMultiplier: multipliers[idx]
        )
      }

      return ClientYourStats(
        summary: summary,
        ratingHistory: history,
        seasonComputerNetGain: 14,
        seasonComputerNetGainCap: 30,
        stageLook: .standardBroadsheet
      )
    }()

    public static let samplePlayerProfile = ClientPlayerProfile(
      userId: UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF")!,
      username: "MadameVelvet",
      currentSeasonElo: 1_492,
      lifetimeBestElo: 1_518,
      look: sampleEntries[0].look ?? .octopusDiva,
      stageLook: .midnightGrandOpera,
      badges: [
        ClientSeasonBadge(
          seasonId: "2026-Q3",
          badge: .seasonChampion,
          awardedAt: Date(timeIntervalSince1970: 1_790_812_800)
        )
      ],
      reportCard: sampleReportCard,
      isBlocked: false
    )
  }
#endif
