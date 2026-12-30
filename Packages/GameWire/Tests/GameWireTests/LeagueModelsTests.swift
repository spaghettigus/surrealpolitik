import Foundation
import GameCore
import GameWire
import Testing

@Suite("League & Reports Wire Models & Golden Fixtures")
struct LeagueModelsTests {
  private static let fixedUserId = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
  // 2026-04-01T00:00:00Z
  private static let seasonEndsAt = Date(timeIntervalSince1970: 1_775_001_600)
  // 2026-04-01T00:01:00Z
  private static let awardedAt = Date(timeIntervalSince1970: 1_775_001_660)

  private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
    let data = try WireJSON.makeEncoder(sortedKeys: true).encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSON<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try WireJSON.makeDecoder().decode(type, from: Data(json.utf8))
  }

  @Test("AccountProfile with badges encodes and decodes exact sorted-key JSON")
  func accountProfileWithBadgesFixture() throws {
    let profile = AccountProfile(
      userId: Self.fixedUserId,
      username: "Duke_Surreal",
      currentSeasonElo: 1410,
      lifetimeBestElo: 1500,
      consentVersion: 1,
      badges: [
        WireSeasonBadge(seasonId: "2026-Q1", badge: .seasonChampion, awardedAt: Self.awardedAt),
        WireSeasonBadge(seasonId: "2025-Q4", badge: .seasonPodium, awardedAt: Self.awardedAt),
      ]
    )
    let expected =
      #"{"badges":[{"awardedAt":"2026-04-01T00:01:00Z","badge":"season_champion","seasonId":"2026-Q1"},{"awardedAt":"2026-04-01T00:01:00Z","badge":"season_podium","seasonId":"2025-Q4"}],"consentVersion":1,"currentSeasonElo":1410,"lifetimeBestElo":1500,"requiredConsentVersion":2,"userId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE","username":"Duke_Surreal"}"#
    #expect(try Self.encodeJSON(profile) == expected)
    #expect(try Self.decodeJSON(expected, as: AccountProfile.self) == profile)
  }

  @Test("WireBadgeTier and WireHallOfFameStatus pin known strings and decode unknown values")
  func forwardCompatibleLeagueEnums() throws {
    let badgeCases: [(WireBadgeTier, String)] = [
      (.seasonChampion, #""season_champion""#),
      (.seasonPodium, #""season_podium""#),
      (.seasonTopTen, #""season_top_ten""#),
    ]
    for (tier, literal) in badgeCases {
      #expect(try Self.encodeJSON(tier) == literal)
      #expect(try Self.decodeJSON(literal, as: WireBadgeTier.self) == tier)
    }
    let unknownBadge = try Self.decodeJSON(#""season_legend""#, as: WireBadgeTier.self)
    #expect(unknownBadge == .unknown("season_legend"))
    #expect(try Self.encodeJSON(unknownBadge) == #""season_legend""#)

    let statusCases: [(WireHallOfFameStatus, String)] = [
      (.closing, #""closing""#),
      (.final, #""final""#),
    ]
    for (status, literal) in statusCases {
      #expect(try Self.encodeJSON(status) == literal)
      #expect(try Self.decodeJSON(literal, as: WireHallOfFameStatus.self) == status)
    }
    let unknownStatus = try Self.decodeJSON(#""archived""#, as: WireHallOfFameStatus.self)
    #expect(unknownStatus == .unknown("archived"))
    #expect(try Self.encodeJSON(unknownStatus) == #""archived""#)
  }

  @Test("LeaderboardResponse exact sorted-key JSON fixture")
  func leaderboardResponseFixture() throws {
    let response = LeaderboardResponse(
      seasonId: "2026-Q1",
      seasonEndsAt: Self.seasonEndsAt,
      minimumMatches: 5,
      entries: [
        SeasonStandingEntry(
          rank: 1,
          username: "Duke_Surreal",
          currentSeasonElo: 1450,
          lifetimeBestElo: 1500,
          matchesPlayed: 12
        )
      ],
      yourStanding: YourLeaderboardStanding(
        rank: nil,
        username: "Newcomer",
        currentSeasonElo: 1210,
        lifetimeBestElo: 1210,
        matchesPlayed: 2,
        minimumMatches: 5
      )
    )
    let expected =
      #"{"entries":[{"currentSeasonElo":1450,"lifetimeBestElo":1500,"matchesPlayed":12,"rank":1,"username":"Duke_Surreal"}],"minimumMatches":5,"seasonEndsAt":"2026-04-01T00:00:00Z","seasonId":"2026-Q1","yourStanding":{"currentSeasonElo":1210,"lifetimeBestElo":1210,"matchesPlayed":2,"minimumMatches":5,"username":"Newcomer"}}"#
    #expect(try Self.encodeJSON(response) == expected)
    #expect(try Self.decodeJSON(expected, as: LeaderboardResponse.self) == response)
  }

  @Test("HallOfFameResponse exact sorted-key JSON fixtures for closing and final")
  func hallOfFameResponseFixtures() throws {
    let closing = HallOfFameResponse(
      seasonId: "2026-Q1",
      status: .closing,
      availableSeasons: ["2025-Q4"],
      entries: []
    )
    let expectedClosing =
      #"{"availableSeasons":["2025-Q4"],"entries":[],"seasonId":"2026-Q1","status":"closing"}"#
    #expect(try Self.encodeJSON(closing) == expectedClosing)
    #expect(try Self.decodeJSON(expectedClosing, as: HallOfFameResponse.self) == closing)

    let final = HallOfFameResponse(
      seasonId: "2025-Q4",
      status: .final,
      availableSeasons: ["2025-Q4"],
      entries: [
        HallOfFameEntry(
          rank: 1,
          displayName: "Duke_Surreal",
          isFormerCandidate: false,
          finalElo: 1510,
          look: .boarMagnate,
          badge: .seasonChampion
        ),
        HallOfFameEntry(
          rank: 2,
          displayName: "Former Candidate",
          isFormerCandidate: true,
          finalElo: nil,
          look: nil,
          badge: nil
        ),
      ]
    )
    let expectedFinal =
      #"{"availableSeasons":["2025-Q4"],"entries":[{"badge":"season_champion","displayName":"Duke_Surreal","finalElo":1510,"isFormerCandidate":false,"look":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"claws"},"body":{"item":"boar_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"top_hat"},"head":{"item":"boar"},"lapel":{"item":"none"},"legs":{"item":"spats"},"outfit":{"item":"morning_coat"}},"silkColor":"vermilion"},"rank":1},{"displayName":"Former Candidate","isFormerCandidate":true,"rank":2}],"seasonId":"2025-Q4","status":"final"}"#
    #expect(try Self.encodeJSON(final) == expectedFinal)
    #expect(try Self.decodeJSON(expectedFinal, as: HallOfFameResponse.self) == final)
  }

  @Test("MetaReportsResponse exact sorted-key JSON fixtures for available and unavailable")
  func metaReportsResponseFixtures() throws {
    let unavailable = MetaReportsResponse(
      seasonId: "2026-Q1",
      availableSeasons: ["2026-Q1"],
      distinctPlayers: 9,
      minimumPlayers: 10,
      isAvailable: false,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
    let expectedUnavailable =
      #"{"availableSeasons":["2026-Q1"],"baseLoyalty":[],"distinctPlayers":9,"isAvailable":false,"matchupMatrix":[],"minimumPlayers":10,"pickSpeed":[],"popularParts":[],"seasonId":"2026-Q1"}"#
    #expect(try Self.encodeJSON(unavailable) == expectedUnavailable)
    #expect(try Self.decodeJSON(expectedUnavailable, as: MetaReportsResponse.self) == unavailable)

    let available = MetaReportsResponse(
      seasonId: "2026-Q1",
      availableSeasons: ["2026-Q1", "2025-Q4"],
      distinctPlayers: 12,
      minimumPlayers: 10,
      isAvailable: true,
      matchupMatrix: [
        MatchupMatrixCell(
          pick: .radical,
          opponent: .liberal,
          picks: 10,
          turnWins: 10,
          halfPoints: 32,
          matchWins: 6,
          matchDraws: 1
        )
      ],
      baseLoyalty: [
        BaseLoyaltyBucket(
          distance: 0,
          picks: 20,
          turnWins: 9,
          ties: 4,
          halfPoints: 36,
          matchWins: 11
        )
      ],
      pickSpeed: [
        PickSpeedBucket(secondBucket: -1, picks: 3),
        PickSpeedBucket(secondBucket: 2, picks: 15),
      ],
      popularParts: [
        PopularPartCount(slot: "head", value: "boar", players: 7, matches: 24)
      ]
    )
    let expectedAvailable =
      #"{"availableSeasons":["2026-Q1","2025-Q4"],"baseLoyalty":[{"distance":0,"halfPoints":36,"matchWins":11,"picks":20,"ties":4,"turnWins":9}],"distinctPlayers":12,"isAvailable":true,"matchupMatrix":[{"halfPoints":32,"matchDraws":1,"matchWins":6,"opponent":1,"pick":0,"picks":10,"turnWins":10}],"minimumPlayers":10,"pickSpeed":[{"picks":3,"secondBucket":-1},{"picks":15,"secondBucket":2}],"popularParts":[{"matches":24,"players":7,"slot":"head","value":"boar"}],"seasonId":"2026-Q1"}"#
    #expect(try Self.encodeJSON(available) == expectedAvailable)
    #expect(try Self.decodeJSON(expectedAvailable, as: MetaReportsResponse.self) == available)
  }
}
