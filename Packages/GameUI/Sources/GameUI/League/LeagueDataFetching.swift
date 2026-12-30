import Foundation
import GameClient
import GameCore

/// Narrow networking abstraction for League standings, Hall of Fame, and Meta Reports.
public nonisolated protocol LeagueDataFetching: Sendable {
  func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard
  func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame
  func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports
}

extension AccountHTTPClient: LeagueDataFetching {}

/// Deterministic in-memory stand-in for `LeagueViewModel` unit tests and SwiftUI previews.
public actor InMemoryLeagueDataFetcher: LeagueDataFetching {
  public var leaderboardResult: Result<ClientLeaderboard, ClientHTTPError>
  public var hallOfFameResults: [String?: Result<ClientHallOfFame, ClientHTTPError>]
  public var defaultHallOfFameResult: Result<ClientHallOfFame, ClientHTTPError>
  public var metaReportsResults: [String?: Result<ClientMetaReports, ClientHTTPError>]
  public var defaultMetaReportsResult: Result<ClientMetaReports, ClientHTTPError>

  public private(set) var leaderboardCallCount: Int = 0
  public private(set) var hallOfFameRequests: [String?] = []
  public private(set) var metaReportsRequests: [String?] = []

  public init(
    leaderboard: Result<ClientLeaderboard, ClientHTTPError> = .failure(.missingSessionToken),
    hallOfFame: Result<ClientHallOfFame, ClientHTTPError> = .failure(.missingSessionToken),
    hallOfFameBySeason: [String?: Result<ClientHallOfFame, ClientHTTPError>] = [:],
    metaReports: Result<ClientMetaReports, ClientHTTPError> = .failure(.missingSessionToken),
    metaReportsBySeason: [String?: Result<ClientMetaReports, ClientHTTPError>] = [:]
  ) {
    self.leaderboardResult = leaderboard
    self.defaultHallOfFameResult = hallOfFame
    self.hallOfFameResults = hallOfFameBySeason
    self.defaultMetaReportsResult = metaReports
    self.metaReportsResults = metaReportsBySeason
  }

  public func setLeaderboardResult(_ result: Result<ClientLeaderboard, ClientHTTPError>) {
    leaderboardResult = result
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

  public func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame {
    hallOfFameRequests.append(seasonId)
    let result = hallOfFameResults[seasonId] ?? defaultHallOfFameResult
    return try result.get()
  }

  public func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports
  {
    metaReportsRequests.append(seasonId)
    let result = metaReportsResults[seasonId] ?? defaultMetaReportsResult
    return try result.get()
  }
}

#if DEBUG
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
      ]
    )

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
  }
#endif
