import Foundation
import GameCore
import GameWire
import Testing

@testable import GameClient

private struct LeagueMockHTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

@Suite("AccountHTTPClient League & Reports")
struct LeagueHTTPClientTests {
  private static let seasonEndsAt = Date(timeIntervalSince1970: 1_775_001_600)
  private static let awardedAt = Date(timeIntervalSince1970: 1_775_001_660)

  @Test("fetchLeaderboard sends GET /v1/leaderboard with bearer token and maps DTO")
  func fetchLeaderboard() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "league-token")
    let transport = LeagueMockHTTPTransport { request in
      #expect(request.httpMethod == "GET")
      #expect(request.url?.path == "/v1/leaderboard")
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer league-token")
      let wire = LeaderboardResponse(
        seasonId: "2026-Q1",
        seasonEndsAt: Self.seasonEndsAt,
        minimumMatches: 5,
        entries: [
          SeasonStandingEntry(
            rank: 1,
            username: "Duke_Surreal",
            currentSeasonElo: 1450,
            lifetimeBestElo: 1500,
            matchesPlayed: 11
          )
        ],
        yourStanding: YourLeaderboardStanding(
          rank: 1,
          username: "Duke_Surreal",
          currentSeasonElo: 1450,
          lifetimeBestElo: 1500,
          matchesPlayed: 11,
          minimumMatches: 5
        )
      )
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let board = try await client.fetchLeaderboard()
    #expect(board.seasonId == "2026-Q1")
    #expect(board.seasonEndsAt == Self.seasonEndsAt)
    #expect(board.minimumMatches == 5)
    #expect(board.entries.count == 1)
    #expect(board.entries[0].username == "Duke_Surreal")
    #expect(board.yourStanding.rank == 1)
  }

  @Test("fetchHallOfFame supports default and explicit season paths")
  func fetchHallOfFamePathsAndMapping() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "league-token")
    let transport = LeagueMockHTTPTransport { request in
      #expect(request.httpMethod == "GET")
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer league-token")
      switch request.url?.path {
      case "/v1/hall-of-fame":
        let wire = HallOfFameResponse(
          seasonId: "2026-Q1",
          status: .closing,
          availableSeasons: ["2025-Q4"],
          entries: []
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      case "/v1/seasons/2025-Q4/hall-of-fame":
        let wire = HallOfFameResponse(
          seasonId: "2025-Q4",
          status: .final,
          availableSeasons: ["2025-Q4"],
          entries: [
            HallOfFameEntry(
              rank: 1,
              displayName: "Duke_Surreal",
              isFormerCandidate: false,
              finalElo: 1520,
              look: .boarMagnate,
              badge: .seasonChampion
            ),
            HallOfFameEntry(
              rank: 2,
              displayName: "Former Candidate",
              isFormerCandidate: true
            ),
          ]
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      default:
        Issue.record("Unexpected path: \(request.url?.path ?? "")")
        return HTTPResponse(statusCode: 404, body: Data())
      }
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let latest = try await client.fetchHallOfFame()
    #expect(latest.seasonId == "2026-Q1")
    #expect(latest.status == .closing)
    #expect(latest.entries.isEmpty)

    let archived = try await client.fetchHallOfFame(seasonId: "2025-Q4")
    #expect(archived.seasonId == "2025-Q4")
    #expect(archived.status == .final)
    #expect(archived.entries.count == 2)
    #expect(archived.entries[0].badge == .seasonChampion)
    #expect(archived.entries[0].look == .boarMagnate)
    #expect(archived.entries[1].isFormerCandidate)
    #expect(archived.entries[1].displayName == "Former Candidate")
  }

  @Test("fetchMetaReports sends optional season query param and maps all 4 report arrays")
  func fetchMetaReportsPathsAndMapping() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "league-token")
    let transport = LeagueMockHTTPTransport { request in
      #expect(request.httpMethod == "GET")
      #expect(request.url?.path == "/v1/reports/meta")
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer league-token")

      let seasonQuery = URLComponents(
        url: try #require(request.url), resolvingAgainstBaseURL: false)?
        .queryItems?.first(where: { $0.name == "season" })?.value
      let wire = MetaReportsResponse(
        seasonId: seasonQuery ?? "2026-Q1",
        availableSeasons: ["2026-Q1", "2025-Q4"],
        distinctPlayers: 14,
        minimumPlayers: 10,
        isAvailable: true,
        matchupMatrix: [
          MatchupMatrixCell(
            pick: .radical,
            opponent: .liberal,
            picks: 8,
            turnWins: 8,
            halfPoints: 24,
            matchWins: 5,
            matchDraws: 1
          )
        ],
        baseLoyalty: [
          BaseLoyaltyBucket(
            distance: 0,
            picks: 12,
            turnWins: 7,
            ties: 2,
            halfPoints: 28,
            matchWins: 6
          )
        ],
        pickSpeed: [PickSpeedBucket(secondBucket: -1, picks: 4)],
        popularParts: [PopularPartCount(slot: "head", value: "boar", players: 6, matches: 19)]
      )
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let current = try await client.fetchMetaReports()
    #expect(current.seasonId == "2026-Q1")
    #expect(current.isAvailable)
    #expect(current.matchupMatrix.count == 1)
    #expect(current.baseLoyalty.count == 1)
    #expect(current.pickSpeed == [ClientPickSpeedBucket(secondBucket: -1, picks: 4)])
    #expect(current.popularParts.first?.slot == "head")

    let specific = try await client.fetchMetaReports(seasonId: "2025-Q4")
    #expect(specific.seasonId == "2025-Q4")
  }

  @Test("League endpoints wipe stored token on 401 and map invalidSeasonId / seasonNotFound")
  func leagueEndpointsAuthWipeAndErrors() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "expired-token")
    let transport = LeagueMockHTTPTransport { request in
      switch request.url?.path {
      case "/v1/leaderboard":
        return HTTPResponse(
          statusCode: 401,
          body: try WireJSON.makeEncoder().encode(HTTPErrorResponse(code: .unauthorized))
        )
      case "/v1/seasons/bad/hall-of-fame":
        return HTTPResponse(
          statusCode: 400,
          body: try WireJSON.makeEncoder().encode(HTTPErrorResponse(code: .invalidSeasonId))
        )
      case "/v1/seasons/2020-Q1/hall-of-fame":
        return HTTPResponse(
          statusCode: 404,
          body: try WireJSON.makeEncoder().encode(HTTPErrorResponse(code: .seasonNotFound))
        )
      default:
        return HTTPResponse(statusCode: 404, body: Data())
      }
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    await #expect(
      throws: ClientHTTPError.server(
        statusCode: 401, code: .unauthorized, retryAfter: nil, message: nil)
    ) {
      _ = try await client.fetchLeaderboard()
    }
    #expect(await tokenStore.loadToken() == nil)

    await tokenStore.saveToken("valid-token")
    await #expect(
      throws: ClientHTTPError.server(
        statusCode: 400, code: .invalidSeasonId, retryAfter: nil, message: nil)
    ) {
      _ = try await client.fetchHallOfFame(seasonId: "bad")
    }
    await #expect(
      throws: ClientHTTPError.server(
        statusCode: 404, code: .seasonNotFound, retryAfter: nil, message: nil)
    ) {
      _ = try await client.fetchHallOfFame(seasonId: "2020-Q1")
    }
    #expect(await tokenStore.loadToken() == "valid-token")
  }

  @Test("fetchAccount maps badges onto ClientAccount")
  func fetchAccountMapsBadges() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "live-token")
    let userId = UUID()
    let transport = LeagueMockHTTPTransport { _ in
      let profile = AccountProfile(
        userId: userId,
        username: "Champion",
        currentSeasonElo: 1400,
        lifetimeBestElo: 1500,
        consentVersion: 1,
        badges: [
          WireSeasonBadge(seasonId: "2026-Q1", badge: .seasonChampion, awardedAt: Self.awardedAt)
        ]
      )
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let account = try await client.fetchAccount()
    #expect(
      account.badges == [
        ClientSeasonBadge(seasonId: "2026-Q1", badge: .seasonChampion, awardedAt: Self.awardedAt)
      ])
  }
}
