import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import SQLKit
import Testing
import Vapor
import VaporTesting

@testable import App

private struct RuntimeTestKey: StorageKey {
  typealias Value = ServerRuntime<TestClock>
}

// MARK: - Deterministic PRNG for 500-Match Parity

private struct SplitMix64: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

/// Async gate used to pause an in-flight store call deterministically during coalescing and
/// invalidation tests.
private actor AsyncGate {
  private var enteredContinuations: [CheckedContinuation<Void, Never>] = []
  private var releaseContinuations: [CheckedContinuation<Void, Never>] = []
  private var enteredCount = 0
  private var isReleased = false

  func enterAndWait() async {
    enteredCount += 1
    let waiters = enteredContinuations
    enteredContinuations.removeAll()
    for waiter in waiters { waiter.resume() }
    guard !isReleased else { return }
    await withCheckedContinuation { continuation in
      releaseContinuations.append(continuation)
    }
  }

  func waitUntilEntered() async {
    if enteredCount > 0 { return }
    await withCheckedContinuation { continuation in
      enteredContinuations.append(continuation)
    }
  }

  func release() {
    isReleased = true
    let waiters = releaseContinuations
    releaseContinuations.removeAll()
    for waiter in waiters { waiter.resume() }
  }
}

// MARK: - Cache, Coalescing & Route Validation Tests (In-Memory)

@Suite("LeagueCache & Route Auth/Validation")
struct LeagueCacheAndRouteTests {
  private func configureInMemoryApp(
    _ app: Application,
    store: InMemoryMatchStore,
    reportStore: InMemoryLeagueReportStore,
    clock: TestClock
  ) throws {
    let cache = LeagueCache(store: reportStore, clock: clock)
    try configure(
      app,
      store: store,
      clock: clock,
      startsBackgroundWork: false,
      reportStore: reportStore,
      leagueCache: cache
    )
  }

  @Test("Unauthenticated requests to all league endpoints return 401")
  func unauthenticatedRequestsReturn401() async throws {
    let store = InMemoryMatchStore()
    let reportStore = InMemoryLeagueReportStore()
    let clock = TestClock()

    try await withApp(
      configure: { app in
        try configureInMemoryApp(app, store: store, reportStore: reportStore, clock: clock)
      },
      { app in
        for path in [
          "v1/leaderboard",
          "v1/hall-of-fame",
          "v1/seasons/2026-Q1/hall-of-fame",
          "v1/reports/meta",
        ] {
          try await app.testing().test(.GET, path) { response async in
            #expect(response.status == .unauthorized)
          }
        }
      }
    )
  }

  @Test("Invalid season IDs return 400 invalidSeasonId and unknown HoF season returns 404")
  func seasonIdValidationAndNotFound() async throws {
    let store = InMemoryMatchStore()
    let userId = UUID()
    await store.addUser(userId, rating: 1200)
    await store.addSession(
      token: "valid-token", userId: userId, expiresAt: Date().addingTimeInterval(3600))

    let reportStore = InMemoryLeagueReportStore()
    let clock = TestClock()

    try await withApp(
      configure: { app in
        try configureInMemoryApp(app, store: store, reportStore: reportStore, clock: clock)
      },
      { app in
        let headers = HTTPHeaders([("Authorization", "Bearer valid-token")])

        for bad in ["bad", "2026-Q0", "2026-Q5", "26-Q1"] {
          try await app.testing().test(
            .GET, "v1/seasons/\(bad)/hall-of-fame", headers: headers
          ) { response async throws in
            #expect(response.status == .badRequest)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: response.body))
            #expect(err.code == .invalidSeasonId)
          }
          try await app.testing().test(
            .GET, "v1/reports/meta?season=\(bad)", headers: headers
          ) { response async throws in
            #expect(response.status == .badRequest)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: response.body))
            #expect(err.code == .invalidSeasonId)
          }
        }

        try await app.testing().test(
          .GET, "v1/seasons/2020-Q1/hall-of-fame", headers: headers
        ) { response async throws in
          #expect(response.status == .notFound)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: response.body))
          #expect(err.code == .seasonNotFound)
        }
      }
    )
  }

  @Test("Concurrent leaderboard requests coalesce to 1 store call and respect TTL")
  func singleFlightCoalescingAndTTL() async throws {
    let reportStore = InMemoryLeagueReportStore()
    let userA = UUID()
    let userB = UUID()
    await reportStore.setLeaderboardSnapshot(
      LeaderboardSnapshot(
        seasonId: "2026-Q1",
        seasonEndsAt: Date(timeIntervalSince1970: 1_775_001_600),
        minimumMatches: 5,
        ranked: [
          RankedLeaderboardRow(
            userId: userA,
            entry: SeasonStandingEntry(
              rank: 1, username: "Alpha", currentSeasonElo: 1400, lifetimeBestElo: 1400,
              matchesPlayed: 8)),
          RankedLeaderboardRow(
            userId: userB,
            entry: SeasonStandingEntry(
              rank: 2, username: "Beta", currentSeasonElo: 1350, lifetimeBestElo: 1350,
              matchesPlayed: 6)),
        ]
      )
    )

    let gate = AsyncGate()
    await reportStore.setHooks(onLoadLeaderboard: { await gate.enterAndWait() })

    let clock = TestClock()
    let cache = LeagueCache(store: reportStore, clock: clock)

    let taskA = Task { try await cache.leaderboard(for: userA) }
    await gate.waitUntilEntered()

    let taskB = Task { try await cache.leaderboard(for: userB) }
    while await cache.coalescedHits < 1, await reportStore.leaderboardCalls < 2 {
      await Task.yield()
    }
    #expect(await reportStore.leaderboardCalls == 1)
    #expect(await cache.coalescedHits == 1)
    await gate.release()

    let boardA = try await taskA.value
    let boardB = try await taskB.value
    #expect(await reportStore.leaderboardCalls == 1)
    #expect(await reportStore.fallbackCalls == 0)
    #expect(boardA.yourStanding.rank == 1)
    #expect(boardB.yourStanding.rank == 2)

    // Still cached at 59s.
    clock.advance(by: .seconds(59))
    _ = try await cache.leaderboard(for: userA)
    #expect(await reportStore.leaderboardCalls == 1)

    // Expired at 60s.
    clock.advance(by: .seconds(1))
    _ = try await cache.leaderboard(for: userA)
    #expect(await reportStore.leaderboardCalls == 2)
  }

  @Test("invalidateAll prevents an in-flight pre-invalidation query from repopulating stale cache")
  func inFlightInvalidationGenerationGuard() async throws {
    let reportStore = InMemoryLeagueReportStore()
    let userId = UUID()
    let endsAt = Date(timeIntervalSince1970: 1_775_001_600)
    await reportStore.setLeaderboardSnapshot(
      LeaderboardSnapshot(
        seasonId: "2026-Q1",
        seasonEndsAt: endsAt,
        minimumMatches: 5,
        ranked: [
          RankedLeaderboardRow(
            userId: userId,
            entry: SeasonStandingEntry(
              rank: 1, username: "OldName", currentSeasonElo: 1300, lifetimeBestElo: 1300,
              matchesPlayed: 5))
        ]
      )
    )

    let gate = AsyncGate()
    await reportStore.setHooks(onLoadLeaderboard: { await gate.enterAndWait() })

    let clock = TestClock()
    let cache = LeagueCache(store: reportStore, clock: clock)

    // Start request 1 and pause it mid-flight.
    let firstTask = Task { try await cache.leaderboard(for: userId) }
    await gate.waitUntilEntered()

    // Invalidate while request 1 is in-flight, and update the underlying store.
    await cache.invalidateAll()
    await reportStore.setLeaderboardSnapshot(
      LeaderboardSnapshot(
        seasonId: "2026-Q1",
        seasonEndsAt: endsAt,
        minimumMatches: 5,
        ranked: [
          RankedLeaderboardRow(
            userId: userId,
            entry: SeasonStandingEntry(
              rank: 1, username: "NewName", currentSeasonElo: 1300, lifetimeBestElo: 1300,
              matchesPlayed: 5))
        ]
      )
    )
    await reportStore.setHooks(onLoadLeaderboard: nil)
    await gate.release()

    let firstResult = try await firstTask.value
    #expect(firstResult.entries.first?.username == "OldName")

    // Request 2 must NOT receive OldName from cache; it must fetch fresh NewName.
    let secondResult = try await cache.leaderboard(for: userId)
    #expect(secondResult.entries.first?.username == "NewName")
    #expect(await reportStore.leaderboardCalls == 2)
  }

  @Test(
    "Hall of Fame and Meta Reports use 60s TTL for closing/latest/unavailable and 3600s for explicit final/available"
  )
  func hallOfFameAndMetaReportsTTLRules() async throws {
    let reportStore = InMemoryLeagueReportStore()
    let closingHoF = HallOfFameResponse(
      seasonId: "2026-Q2",
      status: .closing,
      availableSeasons: ["2026-Q1"],
      entries: []
    )
    let finalHoF = HallOfFameResponse(
      seasonId: "2026-Q1",
      status: .final,
      availableSeasons: ["2026-Q1"],
      entries: [
        HallOfFameEntry(
          rank: 1, displayName: "Alpha", isFormerCandidate: false, finalElo: 1400,
          look: .boarMagnate, badge: .seasonChampion)
      ]
    )
    await reportStore.setHallOfFame(closingHoF)
    await reportStore.setHallOfFame(finalHoF, asDefault: true)

    let unavailableMeta = MetaReportsResponse(
      seasonId: "2026-Q2",
      availableSeasons: ["2026-Q2", "2026-Q1"],
      distinctPlayers: 5,
      minimumPlayers: 10,
      isAvailable: false,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
    let availableMeta = MetaReportsResponse(
      seasonId: "2026-Q1",
      availableSeasons: ["2026-Q2", "2026-Q1"],
      distinctPlayers: 12,
      minimumPlayers: 10,
      isAvailable: true,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
    await reportStore.setMetaReports(unavailableMeta)
    await reportStore.setMetaReports(availableMeta, asDefault: true)

    let clock = TestClock()
    let cache = LeagueCache(store: reportStore, clock: clock)

    // Populate all 3 Hall of Fame variants at t = 0.
    _ = try await cache.hallOfFame(seasonId: "2026-Q2")  // closing -> 60s
    _ = try await cache.hallOfFame(seasonId: "2026-Q1")  // explicit final -> 3,600s
    _ = try await cache.hallOfFame(seasonId: nil)  // latest final -> 60s
    #expect(await reportStore.hallOfFameCalls == 3)

    // At t = 59s, all 3 are still cached.
    clock.advance(by: .seconds(59))
    _ = try await cache.hallOfFame(seasonId: "2026-Q2")
    _ = try await cache.hallOfFame(seasonId: "2026-Q1")
    _ = try await cache.hallOfFame(seasonId: nil)
    #expect(await reportStore.hallOfFameCalls == 3)

    // At t = 60s, closing and latest expire, while explicit final stays cached!
    clock.advance(by: .seconds(1))
    _ = try await cache.hallOfFame(seasonId: "2026-Q2")
    #expect(await reportStore.hallOfFameCalls == 4)
    _ = try await cache.hallOfFame(seasonId: nil)
    #expect(await reportStore.hallOfFameCalls == 5)
    _ = try await cache.hallOfFame(seasonId: "2026-Q1")
    #expect(await reportStore.hallOfFameCalls == 5)

    // Explicit final stays cached at t = 3,599s and expires at t = 3,600s.
    clock.advance(by: .seconds(3_539))
    _ = try await cache.hallOfFame(seasonId: "2026-Q1")
    #expect(await reportStore.hallOfFameCalls == 5)
    clock.advance(by: .seconds(1))
    _ = try await cache.hallOfFame(seasonId: "2026-Q1")
    #expect(await reportStore.hallOfFameCalls == 6)

    // Populate all 3 Meta Reports variants at current clock instant.
    _ = try await cache.metaReports(seasonId: "2026-Q2")  // unavailable -> 60s
    _ = try await cache.metaReports(seasonId: "2026-Q1")  // explicit available -> 3,600s
    _ = try await cache.metaReports(seasonId: nil)  // latest available -> 60s
    #expect(await reportStore.metaReportsCalls == 3)

    // At +59s, all 3 variants remain cached.
    clock.advance(by: .seconds(59))
    _ = try await cache.metaReports(seasonId: "2026-Q2")
    _ = try await cache.metaReports(seasonId: "2026-Q1")
    _ = try await cache.metaReports(seasonId: nil)
    #expect(await reportStore.metaReportsCalls == 3)

    // At +60s, unavailable and latest expire, while explicit available stays cached.
    clock.advance(by: .seconds(1))
    _ = try await cache.metaReports(seasonId: "2026-Q2")
    #expect(await reportStore.metaReportsCalls == 4)
    _ = try await cache.metaReports(seasonId: nil)
    #expect(await reportStore.metaReportsCalls == 5)
    _ = try await cache.metaReports(seasonId: "2026-Q1")
    #expect(await reportStore.metaReportsCalls == 5)

    // Explicit available expires at +3,600s.
    clock.advance(by: .seconds(3_540))
    _ = try await cache.metaReports(seasonId: "2026-Q1")
    #expect(await reportStore.metaReportsCalls == 6)
  }

  @Test(
    "Hall of Fame and Meta Reports coalesce concurrent callers and honor in-flight invalidation")
  func hallAndMetaCoalescingAndInvalidation() async throws {
    let reportStore = InMemoryLeagueReportStore()
    let oldHall = HallOfFameResponse(
      seasonId: "2026-Q1",
      status: .final,
      availableSeasons: ["2026-Q1"],
      entries: [
        HallOfFameEntry(
          rank: 1, displayName: "OldChamp", isFormerCandidate: false, finalElo: 1_400,
          look: .boarMagnate, badge: .seasonChampion)
      ]
    )
    let newHall = HallOfFameResponse(
      seasonId: "2026-Q1",
      status: .final,
      availableSeasons: ["2026-Q1"],
      entries: [
        HallOfFameEntry(
          rank: 1, displayName: "Former Candidate", isFormerCandidate: true, finalElo: nil,
          look: nil, badge: nil)
      ]
    )
    await reportStore.setHallOfFame(oldHall, asDefault: true)

    let oldMeta = MetaReportsResponse(
      seasonId: "2026-Q1",
      availableSeasons: ["2026-Q1"],
      distinctPlayers: 10,
      minimumPlayers: 10,
      isAvailable: true,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
    let newMeta = MetaReportsResponse(
      seasonId: "2026-Q1",
      availableSeasons: ["2026-Q1"],
      distinctPlayers: 11,
      minimumPlayers: 10,
      isAvailable: true,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )
    await reportStore.setMetaReports(oldMeta, asDefault: true)

    let clock = TestClock()
    let cache = LeagueCache(store: reportStore, clock: clock)

    // 1. Hall of Fame coalescing + in-flight invalidation.
    let hallGate = AsyncGate()
    await reportStore.setHooks(onLoadHallOfFame: { await hallGate.enterAndWait() })
    let h1 = Task { try await cache.hallOfFame(seasonId: "2026-Q1") }
    await hallGate.waitUntilEntered()
    let h2 = Task { try await cache.hallOfFame(seasonId: "2026-Q1") }
    while await cache.coalescedHits < 1, await reportStore.hallOfFameCalls < 2 {
      await Task.yield()
    }
    #expect(await reportStore.hallOfFameCalls == 1)
    #expect(await cache.coalescedHits == 1)
    await cache.invalidateAll()
    await reportStore.setHallOfFame(newHall, asDefault: true)
    await reportStore.setHooks(onLoadHallOfFame: nil)
    await hallGate.release()
    _ = try await h1.value
    _ = try await h2.value
    let freshHall = try await cache.hallOfFame(seasonId: "2026-Q1")
    #expect(freshHall.entries.first?.displayName == "Former Candidate")
    #expect(await reportStore.hallOfFameCalls == 2)

    // 2. Meta Reports coalescing + in-flight invalidation.
    let metaGate = AsyncGate()
    await reportStore.setHooks(onLoadMetaReports: { await metaGate.enterAndWait() })
    let m1 = Task { try await cache.metaReports(seasonId: "2026-Q1") }
    await metaGate.waitUntilEntered()
    let m2 = Task { try await cache.metaReports(seasonId: "2026-Q1") }
    while await cache.coalescedHits < 2, await reportStore.metaReportsCalls < 2 {
      await Task.yield()
    }
    #expect(await reportStore.metaReportsCalls == 1)
    #expect(await cache.coalescedHits == 2)
    await cache.invalidateAll()
    await reportStore.setMetaReports(newMeta, asDefault: true)
    await reportStore.setHooks(onLoadMetaReports: nil)
    await metaGate.release()
    _ = try await m1.value
    _ = try await m2.value
    let freshMeta = try await cache.metaReports(seasonId: "2026-Q1")
    #expect(freshMeta.distinctPlayers == 11)
    #expect(await reportStore.metaReportsCalls == 2)
  }
}

// MARK: - Postgres 17 League & Reports Tests

extension PostgresSuite {
  @Suite("League Reports & Caching on Postgres 17")
  struct LeagueReportPostgresTests {
    private static func insertNamedUser(
      username: String,
      elo: Int,
      bestElo: Int? = nil,
      look: CandidateLook = .boarMagnate,
      on sql: any SQLDatabase
    ) async throws -> UUID {
      let id = UUID()
      let lookJSON = try StoredValues.json(look)
      try await sql.raw(
        """
        INSERT INTO users (id, username, current_season_elo, lifetime_best_elo, look,
                           bases_consent_version, bases_consent_at, created_at, updated_at)
        VALUES (\(bind: id), \(bind: username), \(bind: elo), \(bind: bestElo ?? elo),
                \(bind: lookJSON)::jsonb, \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
        """
      ).run()
      return id
    }

    private static func insertSeason(
      id: String,
      startsAt: String,
      endsAt: String,
      resetCompleted: Bool = false,
      on sql: any SQLDatabase
    ) async throws {
      try await sql.raw(
        """
        INSERT INTO seasons (id, starts_at, ends_at, reset_completed_at)
        VALUES (\(bind: id), \(bind: startsAt)::timestamptz, \(bind: endsAt)::timestamptz,
                CASE WHEN \(bind: resetCompleted) THEN now() ELSE NULL END)
        ON CONFLICT (id) DO NOTHING
        """
      ).run()
    }

    private static func insertSession(
      token: String,
      userId: UUID,
      on sql: any SQLDatabase
    ) async throws {
      try await sql.raw(
        """
        INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
        VALUES (\(bind: UUID()), \(bind: userId), \(bind: SessionTokenHasher.hash(token)),
                now() - interval '1 hour', now() + interval '1 day')
        """
      ).run()
    }

    private struct SeedTurn {
      let turnIndex: Int
      let isSuddenDeath: Bool
      let category: TopicCategory
      let p1Move: Ideology?
      let p2Move: Ideology?
      let p1LatencyMs: Int?
      let p2LatencyMs: Int?
      let p1Delta: Int
      let p2Delta: Int
    }

    private struct SeedMatch {
      let id: UUID
      let seasonId: String
      let outcome: String?
      let endReason: String
      let p1Id: UUID?
      let p2Id: UUID?
      let p1Bases: CategoryBaseProfile?
      let p2Bases: CategoryBaseProfile?
      let p1Look: CandidateLook?
      let p2Look: CandidateLook?
      let p1EloAfter: Int?
      let p2EloAfter: Int?
      let turns: [SeedTurn]
    }

    private static func insertSeedMatch(_ match: SeedMatch, on sql: any SQLDatabase) async throws {
      let rulesJSON = try StoredValues.json(RuleSet.standardOnline)
      let scheduleJSON = try StoredValues.json(Fixtures.schedule)
      let p1Total = match.turns.reduce(0) { $0 + $1.p1Delta }
      let p2Total = match.turns.reduce(0) { $0 + $1.p2Delta }

      try await sql.raw(
        """
        INSERT INTO matches (id, season_id, status, room_epoch, owner_instance, rules_version,
                             rules, schedule, reveal_ms, grace_ms, outcome, end_reason,
                             started_at, finished_at)
        VALUES (\(bind: match.id), \(bind: match.seasonId), 'finished', 1, \(bind: UUID()),
                \(bind: RuleSet.standardOnline.version), \(bind: rulesJSON)::jsonb,
                \(bind: scheduleJSON)::jsonb, 6000, 750, \(bind: match.outcome),
                \(bind: match.endReason), now() - interval '10 minutes', now() - interval '1 minute')
        """
      ).run()

      let p1BasesJSON = try match.p1Bases.map { try StoredValues.json($0) }
      let p2BasesJSON = try match.p2Bases.map { try StoredValues.json($0) }
      let p1LookJSON = try match.p1Look.map { try StoredValues.json($0) }
      let p2LookJSON = try match.p2Look.map { try StoredValues.json($0) }

      try await sql.raw(
        """
        INSERT INTO match_players (match_id, seat, user_id, is_active, bases, look, half_points,
                                   elo_before, elo_after)
        VALUES (\(bind: match.id), 1, \(bind: match.p1Id), false, \(bind: p1BasesJSON)::jsonb,
                \(bind: p1LookJSON)::jsonb, \(bind: p1Total), 1200, \(bind: match.p1EloAfter)),
               (\(bind: match.id), 2, \(bind: match.p2Id), false, \(bind: p2BasesJSON)::jsonb,
                \(bind: p2LookJSON)::jsonb, \(bind: p2Total), 1200, \(bind: match.p2EloAfter))
        """
      ).run()

      var runningP1 = 0
      var runningP2 = 0
      for t in match.turns {
        runningP1 += t.p1Delta
        runningP2 += t.p2Delta
        try await sql.raw(
          """
          INSERT INTO match_turns (match_id, turn_index, is_sudden_death, category, prompt_id,
                                   opened_epoch, opened_at, deadline_at, p1_move, p2_move,
                                   p1_latency_ms, p2_latency_ms, resolved_at,
                                   p1_delta_half_points, p2_delta_half_points,
                                   p1_total_half_points, p2_total_half_points,
                                   p1_anchor_after, p2_anchor_after)
          VALUES (\(bind: match.id), \(bind: t.turnIndex), \(bind: t.isSuddenDeath),
                  \(bind: t.category.rawValue), 'p-0', 1,
                  now() - interval '9 minutes', now() - interval '8 minutes',
                  \(bind: t.p1Move?.rawValue), \(bind: t.p2Move?.rawValue),
                  \(bind: t.p1LatencyMs), \(bind: t.p2LatencyMs), now() - interval '8 minutes',
                  \(bind: t.p1Delta), \(bind: t.p2Delta), \(bind: runningP1), \(bind: runningP2),
                  2, 2)
          """
        ).run()
      }
    }

    @Test("Hand-counted fixture matches SQL reports, leaderboard, and Hall of Fame exactly")
    func handCountedFixtureMatchesExactly() async throws {
      try await withPostgres { app, sql in
        try await Self.insertSeason(
          id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
          resetCompleted: false, on: sql)
        try await Self.insertSeason(
          id: "2026-Q2", startsAt: "2026-04-01T00:00:00Z", endsAt: "2026-07-01T00:00:00Z",
          resetCompleted: false, on: sql)

        let alice = try await Self.insertNamedUser(
          username: "Alice", elo: 1320, bestElo: 1350, look: .boarMagnate, on: sql)
        let bob = try await Self.insertNamedUser(
          username: "Bob", elo: 1260, bestElo: 1260, look: .vultureSenator, on: sql)
        let carol = try await Self.insertNamedUser(
          username: "Carol", elo: 1210, bestElo: 1210, look: .octopusDiva, on: sql)

        // Match 1 (2026-Q1, p1_win, completed):
        //   Alice (p1): base monetarySurrealism = radical (0), publicSpectacle = moderate (2)
        //   Bob (p2):   base monetarySurrealism = liberal (1), publicSpectacle = conservative (3)
        //   Turn 0 (standard, monetarySurrealism): radical (0) vs liberal (1) -> p1 wins (+4),
        //     latencies: p1 = 0ms (bucket -1), p2 = 15400ms (bucket 15).
        //     Distances: p1 dist 0 (win), p2 dist 0 (loss).
        //   Turn 1 (standard, monetarySurrealism): moderate (2) vs moderate (2) -> mirror tie (+0/+0),
        //     latencies: p1 = 1500ms (bucket 1), p2 = 2999ms (bucket 2).
        //     Distances: p1 dist 2 (tie), p2 dist 1 (tie).
        //   Turn 2 (standard, monetarySurrealism): radical (0) vs nil (missed turn) -> excluded from
        //     matrix & loyalty; p1 latency 500ms (bucket 0) included in speed, p2 nil excluded.
        //   Turn 3 (sudden death, publicSpectacle): conservative (3) vs liberal (1) -> p2 wins
        //     (since (3-1+5)%5 = 2? wait: 1 defeats 2 and 4; 3 defeats 4 and 1! So 3 defeats 1 -> p1 wins!).
        //     p1 pick = conservative (3), base = moderate (2) -> dist 1, +2 half-points!
        //     p2 pick = liberal (1), base = conservative (3) -> dist 2, 0 half-points.
        //     latencies: p1 = 1000ms (bucket 1), p2 = 5000ms (bucket 5).
        let aliceBases = CategoryBaseProfile(
          bases: [.monetarySurrealism: .radical, .publicSpectacle: .moderate],
          defaultBase: .reactionary)
        let bobBases = CategoryBaseProfile(
          bases: [.monetarySurrealism: .liberal, .publicSpectacle: .conservative],
          defaultBase: .radical)

        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
            p1Id: alice, p2Id: bob, p1Bases: aliceBases, p2Bases: bobBases,
            p1Look: .boarMagnate, p2Look: .vultureSenator,
            p1EloAfter: 1320, p2EloAfter: 1260,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: .liberal, p1LatencyMs: 0, p2LatencyMs: 15_400,
                p1Delta: 4, p2Delta: 0),
              SeedTurn(
                turnIndex: 1, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .moderate, p2Move: .moderate, p1LatencyMs: 1_500, p2LatencyMs: 2_999,
                p1Delta: 0, p2Delta: 0),
              SeedTurn(
                turnIndex: 2, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: nil, p1LatencyMs: 500, p2LatencyMs: nil,
                p1Delta: 0, p2Delta: 0),
              SeedTurn(
                turnIndex: 3, isSuddenDeath: true, category: .publicSpectacle,
                p1Move: .conservative, p2Move: .liberal, p1LatencyMs: 1_000, p2LatencyMs: 5_000,
                p1Delta: 2, p2Delta: 0),
            ]),
          on: sql)

        // Match 2 (2026-Q1, draw, completed):
        //   p1 = deleted seat (user_id NULL, bases NULL, look NULL, latency NULL)
        //   p2 = Carol with withdrawn consent (bases NULL, look octopusDiva, latency 3200ms -> bucket 3)
        //   Turn 0 (standard, monetarySurrealism): radical (0) vs liberal (1) -> p1 wins (+4),
        //     both seats have NULL bases so NEITHER enters baseLoyalty (never falls back to defaultBase!).
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "draw", endReason: "completed",
            p1Id: nil, p2Id: carol, p1Bases: nil, p2Bases: nil,
            p1Look: nil, p2Look: .octopusDiva,
            p1EloAfter: nil, p2EloAfter: 1210,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: .liberal, p1LatencyMs: nil, p2LatencyMs: 3_200,
                p1Delta: 4, p2Delta: 0)
            ]),
          on: sql)

        // Match 3 (2026-Q1, draw, double_forfeit): excluded from leaderboard & Hall of Fame.
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "draw", endReason: "double_forfeit",
            p1Id: alice, p2Id: carol, p1Bases: aliceBases, p2Bases: nil,
            p1Look: .boarMagnate, p2Look: .octopusDiva,
            p1EloAfter: nil, p2EloAfter: nil,
            turns: []),
          on: sql)

        // Match 4 (2026-Q2): second season must stay strictly isolated from 2026-Q1.
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q2", outcome: "p2_win", endReason: "completed",
            p1Id: alice, p2Id: bob, p1Bases: aliceBases, p2Bases: bobBases,
            p1Look: .elephantPomp, p2Look: .elephantPomp,
            p1EloAfter: 1300, p2EloAfter: 1280,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .reactionary, p2Move: .reactionary, p1LatencyMs: 7_000,
                p2LatencyMs: 8_000, p1Delta: 0, p2Delta: 0)
            ]),
          on: sql)

        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let reports = try await reportStore.loadMetaReports(
          seasonId: "2026-Q1", minimumPlayers: 1)

        #expect(reports.seasonId == "2026-Q1")
        #expect(reports.distinctPlayers == 3)
        #expect(reports.isAvailable)
        #expect(reports.matchupMatrix.count == 25)

        func cell(_ pick: Ideology, _ opp: Ideology) -> MatchupMatrixCell? {
          reports.matchupMatrix.first { $0.pick == pick && $0.opponent == opp }
        }

        // (radical, liberal): Turn 0 of M1 (p1_win, +4) + Turn 0 of M2 (draw, +4) -> picks=2, turnWins=2, hp=8, matchWins=1, matchDraws=1
        #expect(
          cell(.radical, .liberal)
            == MatchupMatrixCell(
              pick: .radical, opponent: .liberal, picks: 2, turnWins: 2, halfPoints: 8,
              matchWins: 1, matchDraws: 1))
        // (liberal, radical): opponent side of those same 2 turns -> picks=2, turnWins=0, hp=0, matchWins=0, matchDraws=1
        #expect(
          cell(.liberal, .radical)
            == MatchupMatrixCell(
              pick: .liberal, opponent: .radical, picks: 2, turnWins: 0, halfPoints: 0,
              matchWins: 0, matchDraws: 1))
        // Mirror pick (moderate, moderate): Turn 1 of M1 counted from both sides -> picks=2, turnWins=0, hp=0, matchWins=1 (p1), matchDraws=0
        #expect(
          cell(.moderate, .moderate)
            == MatchupMatrixCell(
              pick: .moderate, opponent: .moderate, picks: 2, turnWins: 0, halfPoints: 0,
              matchWins: 1, matchDraws: 0))
        // Sudden death (conservative, liberal) & (liberal, conservative): Turn 3 of M1
        #expect(
          cell(.conservative, .liberal)
            == MatchupMatrixCell(
              pick: .conservative, opponent: .liberal, picks: 1, turnWins: 1, halfPoints: 2,
              matchWins: 1, matchDraws: 0))
        #expect(
          cell(.liberal, .conservative)
            == MatchupMatrixCell(
              pick: .liberal, opponent: .conservative, picks: 1, turnWins: 0, halfPoints: 0,
              matchWins: 0, matchDraws: 0))
        // 2026-Q2 mirror (reactionary, reactionary) must NOT leak into 2026-Q1!
        #expect(cell(.reactionary, .reactionary)?.picks == 0)

        // Base Loyalty (only Match 1 turns 0, 1, 3; Match 2 dropped because bases IS NULL; Turn 2 dropped because missed):
        //   dist 0: T0 p1 (win, +4, matchWin) + T0 p2 (loss, 0, no matchWin) -> picks=2, wins=1, ties=0, hp=4, matchWins=1
        //   dist 1: T1 p2 (tie, 0, no matchWin) + T3 p1 (win, +2, matchWin) -> picks=2, wins=1, ties=1, hp=2, matchWins=1
        //   dist 2: T1 p1 (tie, 0, matchWin) + T3 p2 (loss, 0, no matchWin) -> picks=2, wins=0, ties=1, hp=0, matchWins=1
        #expect(
          reports.baseLoyalty == [
            BaseLoyaltyBucket(
              distance: 0, picks: 2, turnWins: 1, ties: 0, halfPoints: 4, matchWins: 1),
            BaseLoyaltyBucket(
              distance: 1, picks: 2, turnWins: 1, ties: 1, halfPoints: 2, matchWins: 1),
            BaseLoyaltyBucket(
              distance: 2, picks: 2, turnWins: 0, ties: 1, halfPoints: 0, matchWins: 1),
          ])

        // Pick Speed (buckets -1, 0, 1, 2, 3, 5, 15; nil latencies excluded; 2026-Q2 excluded):
        #expect(
          reports.pickSpeed == [
            PickSpeedBucket(secondBucket: -1, picks: 1),
            PickSpeedBucket(secondBucket: 0, picks: 1),
            PickSpeedBucket(secondBucket: 1, picks: 2),
            PickSpeedBucket(secondBucket: 2, picks: 1),
            PickSpeedBucket(secondBucket: 3, picks: 1),
            PickSpeedBucket(secondBucket: 5, picks: 1),
            PickSpeedBucket(secondBucket: 15, picks: 1),
          ])

        // Popular Parts (2026-Q1 finished matches: M1 Alice boarMagnate & Bob vultureSenator; M2 deleted NULL & Carol octopusDiva; M3 Alice boarMagnate & Carol octopusDiva):
        //   face: boar (1 player, 2 matches), octopus (1 player, 2 matches), vulture (1 player, 1 match)
        //   Order: players DESC, value ASC -> boar, octopus, vulture.
        let heads = reports.popularParts.filter { $0.slot == "head" }
        #expect(
          heads == [
            PopularPartCount(slot: "head", value: "boar", players: 1, matches: 2),
            PopularPartCount(slot: "head", value: "octopus", players: 1, matches: 2),
            PopularPartCount(slot: "head", value: "vulture", players: 1, matches: 1),
          ])

        // Test rollover of 2026-Q1 (already ended relative to now()) -> Hall of Fame with a deleted champion.
        let matchStore = PostgresMatchStore(database: { app.db(.psql) })
        let outcome = try await matchStore.runSeasonRollover(minimumMatches: 1)
        #expect(outcome == .completed(seasonId: "2026-Q1", rankedCount: 3))

        // Verify Alice's badges on AccountProfile before deletion.
        let aliceProfile = try #require(try await matchStore.loadAccountProfile(userId: alice))
        #expect(aliceProfile.badges.count == 1)
        #expect(aliceProfile.badges[0].seasonId == "2026-Q1")
        #expect(aliceProfile.badges[0].badge == .seasonChampion)

        // Delete Alice -> Hall of Fame rank 1 becomes Former Candidate with nil elo/look/badge.
        let deleted = try await matchStore.deleteAccount(
          userId: alice, enqueueRevocation: false)
        #expect(deleted == .deleted(revocationId: nil))
        #expect(try await matchStore.loadAccountProfile(userId: alice) == nil)

        let hall = try await reportStore.loadHallOfFame(seasonId: "2026-Q1")
        #expect(hall.status == .final)
        #expect(hall.availableSeasons == ["2026-Q1"])
        #expect(hall.entries.count == 3)
        #expect(hall.entries[0].rank == 1)
        #expect(hall.entries[0].displayName == "Former Candidate")
        #expect(hall.entries[0].isFormerCandidate)
        #expect(hall.entries[0].finalElo == nil)
        #expect(hall.entries[0].look == nil)
        #expect(hall.entries[0].badge == nil)

        #expect(hall.entries[1].rank == 2)
        #expect(hall.entries[1].displayName == "Bob")
        #expect(!hall.entries[1].isFormerCandidate)
        #expect(hall.entries[1].badge == .seasonPodium)
      }
    }

    @Test("500 generated matches match plain Swift loop across all 4 reports and leaderboard")
    func fiveHundredMatchParityWithSwift() async throws {
      try await withPostgres { app, sql in
        try await Self.insertSeason(
          id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
          resetCompleted: false, on: sql)

        var rng = SplitMix64(seed: 0x500_DEAD_BEEF)
        let looks: [CandidateLook] = [.boarMagnate, .vultureSenator, .octopusDiva, .elephantPomp]
        let categories: [TopicCategory] = [
          .monetarySurrealism, .impossibleTransit, .publicSpectacle,
        ]
        let rules = RuleSet.standardOnline

        struct UserInfo {
          let id: UUID
          let username: String
          let elo: Int
          let bestElo: Int
          let look: CandidateLook
        }

        var users: [UserInfo] = []
        for i in 0..<15 {
          let elo = 1050 + Int(rng.next() % 450)
          let best = elo + Int(rng.next() % 80)
          let look = looks[i % looks.count]
          let name = "Cand_\(String(format: "%02d", i))"
          let id = try await Self.insertNamedUser(
            username: name, elo: elo, bestElo: best, look: look, on: sql)
          users.append(UserInfo(id: id, username: name, elo: elo, bestElo: best, look: look))
        }

        // Plain Swift accumulators.
        struct MatrixKey: Hashable {
          let pick: Ideology
          let opp: Ideology
        }
        struct MatrixAcc {
          var picks = 0
          var turnWins = 0
          var halfPoints = 0
          var matchWins = 0
          var matchDraws = 0
        }
        struct LoyaltyAcc {
          var picks = 0
          var turnWins = 0
          var ties = 0
          var halfPoints = 0
          var matchWins = 0
        }
        struct PartKey: Hashable {
          let slot: String
          let value: String
        }

        var matrixAcc: [MatrixKey: MatrixAcc] = [:]
        var loyaltyAcc: [Int: LoyaltyAcc] = [:]
        var speedAcc: [Int: Int] = [:]
        var partPlayers: [PartKey: Set<UUID>] = [:]
        var partMatches: [PartKey: Int] = [:]
        var ratedMatchesPerUser: [UUID: Int] = [:]
        var distinctPlayers: Set<UUID> = []

        var generatedMatches: [SeedMatch] = []
        generatedMatches.reserveCapacity(500)

        for m in 0..<500 {
          let i1 = Int(rng.next() % UInt64(users.count))
          var i2 = Int(rng.next() % UInt64(users.count))
          if i2 == i1 { i2 = (i1 + 1) % users.count }
          let u1 = users[i1]
          let u2 = users[i2]

          let isDoubleForfeit = (m % 25 == 0)
          let isVoided = !isDoubleForfeit && (m % 41 == 0)
          let p1Deleted = !isDoubleForfeit && !isVoided && (m % 37 == 0)
          let p2Withdrawn = !isDoubleForfeit && !isVoided && (m % 29 == 0)

          let p1Id: UUID? = p1Deleted ? nil : u1.id
          let p2Id: UUID? = u2.id
          let p1Look: CandidateLook? = p1Deleted ? nil : u1.look
          let p2Look: CandidateLook? = u2.look

          func randomBases(_ r: inout SplitMix64) -> CategoryBaseProfile {
            var dict: [TopicCategory: Ideology] = [:]
            for c in categories {
              dict[c] = Ideology(rawValue: Int(r.next() % 5))!
            }
            return CategoryBaseProfile(bases: dict, defaultBase: .moderate)
          }

          let p1Bases: CategoryBaseProfile? = p1Deleted ? nil : randomBases(&rng)
          let p2Bases: CategoryBaseProfile? = p2Withdrawn ? nil : randomBases(&rng)

          let turnCount = isDoubleForfeit ? 0 : (6 + Int(rng.next() % 5))
          var turns: [SeedTurn] = []
          var p1Total = 0
          var p2Total = 0

          for t in 0..<turnCount {
            let cat = categories[t % categories.count]
            let isSD = t >= 9
            let missRoll = Int(rng.next() % 20)
            let m1: Ideology? = missRoll == 0 ? nil : Ideology(rawValue: Int(rng.next() % 5))!
            let m2: Ideology? = missRoll == 1 ? nil : Ideology(rawValue: Int(rng.next() % 5))!

            let latRoll1 = Int(rng.next() % 18)
            let latRoll2 = Int(rng.next() % 18)
            let lat1: Int? =
              (p1Deleted || m1 == nil)
              ? nil : (latRoll1 == 0 ? 0 : (latRoll1 == 17 ? 15_500 : latRoll1 * 900))
            let lat2: Int? =
              m2 == nil ? nil : (latRoll2 == 0 ? 0 : (latRoll2 == 17 ? 15_500 : latRoll2 * 900))

            var d1 = 0
            var d2 = 0
            if let m1, let m2 {
              if m1.defeats(m2) {
                let b1 = p1Bases?.bases[cat] ?? .moderate
                d1 = Scoring.halfPointsForWin(pick: m1, base: b1, rules: rules)
              } else if m2.defeats(m1) {
                let b2 = p2Bases?.bases[cat] ?? .moderate
                d2 = Scoring.halfPointsForWin(pick: m2, base: b2, rules: rules)
              }
            }
            p1Total += d1
            p2Total += d2
            turns.append(
              SeedTurn(
                turnIndex: t, isSuddenDeath: isSD, category: cat,
                p1Move: m1, p2Move: m2, p1LatencyMs: lat1, p2LatencyMs: lat2,
                p1Delta: d1, p2Delta: d2))
          }

          let outcome: String?
          let endReason: String
          if isDoubleForfeit {
            outcome = "draw"
            endReason = "double_forfeit"
          } else if isVoided {
            outcome = nil
            endReason = "voided"
          } else {
            endReason = "completed"
            if p1Total > p2Total {
              outcome = "p1_win"
            } else if p2Total > p1Total {
              outcome = "p2_win"
            } else {
              outcome = "draw"
            }
          }

          let p1EloAfter: Int? = (isDoubleForfeit || isVoided || p1Id == nil) ? nil : u1.elo
          let p2EloAfter: Int? = (isDoubleForfeit || isVoided || p2Id == nil) ? nil : u2.elo

          generatedMatches.append(
            SeedMatch(
              id: UUID(), seasonId: "2026-Q1", outcome: outcome, endReason: endReason,
              p1Id: p1Id, p2Id: p2Id, p1Bases: p1Bases, p2Bases: p2Bases,
              p1Look: p1Look, p2Look: p2Look, p1EloAfter: p1EloAfter, p2EloAfter: p2EloAfter,
              turns: turns))

          // Update Swift reference accumulators (voided matches are excluded from all reports).
          guard !isVoided else { continue }
          if let p1Id { distinctPlayers.insert(p1Id) }
          if let p2Id { distinctPlayers.insert(p2Id) }
          if !isDoubleForfeit {
            if let p1Id, p1EloAfter != nil {
              ratedMatchesPerUser[p1Id] = (ratedMatchesPerUser[p1Id] ?? 0) + 1
            }
            if let p2Id, p2EloAfter != nil {
              ratedMatchesPerUser[p2Id] = (ratedMatchesPerUser[p2Id] ?? 0) + 1
            }
          }

          for (uid, look) in [(p1Id, p1Look), (p2Id, p2Look)] {
            guard let look else { continue }
            var keys: [PartKey] = look.parts.map {
              PartKey(slot: $0.key, value: $0.value.item)
            }
            keys.append(PartKey(slot: CandidatePartSlot.silkColor.rawValue, value: look.silkColor))
            keys.append(
              contentsOf: CandidateEmoteSlot.allCases.map {
                PartKey(slot: $0.rawValue, value: look.emoteValue(for: $0))
              })
            for key in keys {
              partMatches[key] = (partMatches[key] ?? 0) + 1
              if let uid {
                var set = partPlayers[key] ?? []
                set.insert(uid)
                partPlayers[key] = set
              }
            }
          }

          for t in turns {
            for ms in [t.p1LatencyMs, t.p2LatencyMs].compactMap({ $0 }) {
              let bucket = ms == 0 ? -1 : min(ms / 1000, 15)
              speedAcc[bucket, default: 0] += 1
            }
            guard let m1 = t.p1Move, let m2 = t.p2Move else { continue }
            let sides: [(Ideology, Ideology, Int, String, CategoryBaseProfile?)] = [
              (m1, m2, t.p1Delta, "p1_win", p1Bases),
              (m2, m1, t.p2Delta, "p2_win", p2Bases),
            ]
            for (pick, opp, delta, winTag, bases) in sides {
              let mk = MatrixKey(pick: pick, opp: opp)
              var cell = matrixAcc[mk, default: MatrixAcc()]
              cell.picks += 1
              if delta > 0 { cell.turnWins += 1 }
              cell.halfPoints += delta
              if outcome == winTag { cell.matchWins += 1 }
              if outcome == "draw" { cell.matchDraws += 1 }
              matrixAcc[mk] = cell

              if let base = bases?.bases[t.category] {
                let rawDiff = abs(pick.rawValue - base.rawValue)
                let dist = min(rawDiff, 5 - rawDiff)
                var b = loyaltyAcc[dist, default: LoyaltyAcc()]
                b.picks += 1
                if delta > 0 { b.turnWins += 1 }
                if pick == opp { b.ties += 1 }
                b.halfPoints += delta
                if outcome == winTag { b.matchWins += 1 }
                loyaltyAcc[dist] = b
              }
            }
          }
        }

        // Bulk insert all 500 matches inside a single transaction on .psql.
        let matchesToInsert = generatedMatches
        try await app.db(.psql).transaction { db in
          let txSQL = try #require(db as? any SQLDatabase)
          for match in matchesToInsert {
            try await Self.insertSeedMatch(match, on: txSQL)
          }
        }

        // Build expected Swift results.
        var expectedMatrix: [MatchupMatrixCell] = []
        for pick in Ideology.allCases {
          for opp in Ideology.allCases {
            let acc = matrixAcc[MatrixKey(pick: pick, opp: opp)] ?? MatrixAcc()
            expectedMatrix.append(
              MatchupMatrixCell(
                pick: pick, opponent: opp, picks: acc.picks, turnWins: acc.turnWins,
                halfPoints: acc.halfPoints, matchWins: acc.matchWins, matchDraws: acc.matchDraws))
          }
        }

        let expectedLoyalty = (0...2).map { dist in
          let acc = loyaltyAcc[dist] ?? LoyaltyAcc()
          return BaseLoyaltyBucket(
            distance: dist, picks: acc.picks, turnWins: acc.turnWins, ties: acc.ties,
            halfPoints: acc.halfPoints, matchWins: acc.matchWins)
        }

        let expectedSpeed = speedAcc.keys.sorted().map { bucket in
          PickSpeedBucket(secondBucket: bucket, picks: speedAcc[bucket] ?? 0)
        }

        let expectedParts = partMatches.keys.map { key in
          PopularPartCount(
            slot: key.slot, value: key.value,
            players: partPlayers[key]?.count ?? 0, matches: partMatches[key] ?? 0)
        }.sorted { a, b in
          if a.slot != b.slot { return a.slot < b.slot }
          if a.players != b.players { return a.players > b.players }
          return a.value < b.value
        }

        let expectedRanked = users.compactMap { u -> (UserInfo, Int)? in
          let played = ratedMatchesPerUser[u.id] ?? 0
          return played >= 5 ? (u, played) : nil
        }.sorted { a, b in
          if a.0.elo != b.0.elo { return a.0.elo > b.0.elo }
          if a.0.bestElo != b.0.bestElo { return a.0.bestElo > b.0.bestElo }
          return a.0.id.uuidString.lowercased() < b.0.id.uuidString.lowercased()
        }.enumerated().map { idx, pair in
          RankedLeaderboardRow(
            userId: pair.0.id,
            entry: SeasonStandingEntry(
              rank: idx + 1, userId: pair.0.id, username: pair.0.username,
              currentSeasonElo: pair.0.elo,
              lifetimeBestElo: pair.0.bestElo, matchesPlayed: pair.1,
              look: pair.0.look, stageLook: nil))
        }

        // Compare against PostgresLeagueReportStore over `.reports` pool!
        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let sqlReports = try await reportStore.loadMetaReports(
          seasonId: "2026-Q1", minimumPlayers: 10)
        let expectedDistinctPlayers = distinctPlayers.count
        #expect(sqlReports.isAvailable)
        #expect(sqlReports.distinctPlayers == expectedDistinctPlayers)
        #expect(sqlReports.matchupMatrix == expectedMatrix)
        #expect(sqlReports.baseLoyalty == expectedLoyalty)
        #expect(sqlReports.pickSpeed == expectedSpeed)
        #expect(sqlReports.popularParts == expectedParts)

        let sqlBoard = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 5)
        #expect(sqlBoard.ranked == expectedRanked)
      }
    }

    @Test(
      "EXPLAIN plans run cleanly on .reports pool with READ ONLY, REPEATABLE READ, and 0 parallel workers"
    )
    func explainPlansAndReportsPoolSettings() async throws {
      try await withPostgres { app, sql in
        try await Self.insertSeason(
          id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
          on: sql)
        let u1 = try await Self.insertNamedUser(username: "Ex1", elo: 1250, on: sql)
        let u2 = try await Self.insertNamedUser(username: "Ex2", elo: 1200, on: sql)
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
            p1Id: u1, p2Id: u2, p1Bases: Fixtures.profile(.radical),
            p2Bases: Fixtures.profile(.liberal), p1Look: .boarMagnate, p2Look: .vultureSenator,
            p1EloAfter: 1250, p2EloAfter: 1200,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: .liberal, p1LatencyMs: 500, p2LatencyMs: 1_200,
                p1Delta: 4, p2Delta: 0)
            ]),
          on: sql)

        try await sql.raw("ANALYZE matches, match_players, match_turns, users, seasons").run()

        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        try await reportStore.readOnlyTransaction { reportSQL in
          let isolation = try await reportSQL.raw("SHOW transaction_isolation").first()?
            .decode(column: "transaction_isolation", as: String.self)
          let readOnly = try await reportSQL.raw("SHOW transaction_read_only").first()?
            .decode(column: "transaction_read_only", as: String.self)
          let timeout = try await reportSQL.raw("SHOW statement_timeout").first()?
            .decode(column: "statement_timeout", as: String.self)
          let parallel = try await reportSQL.raw("SHOW max_parallel_workers_per_gather").first()?
            .decode(column: "max_parallel_workers_per_gather", as: String.self)

          #expect(isolation == "repeatable read")
          #expect(readOnly == "on")
          #expect(timeout == "5s")
          #expect(parallel == "0")

          let queries: [(String, SQLQueryString)] = [
            ("matchup_matrix", PostgresLeagueReportStore.matchupMatrixQuery(seasonId: "2026-Q1")),
            ("base_loyalty", PostgresLeagueReportStore.baseLoyaltyQuery(seasonId: "2026-Q1")),
            ("pick_speed", PostgresLeagueReportStore.pickSpeedQuery(seasonId: "2026-Q1")),
            ("popular_parts", PostgresLeagueReportStore.popularPartsQuery(seasonId: "2026-Q1")),
          ]

          for (name, query) in queries {
            var explain: SQLQueryString = "EXPLAIN "
            explain.appendInterpolation(query)
            let rows = try await reportSQL.raw(explain).all()
            let lines = try rows.map { try $0.decode(column: "QUERY PLAN", as: String.self) }
            #expect(!lines.isEmpty, "EXPLAIN returned no plan lines for \(name)")
            #expect(
              !lines.contains(where: { $0.contains("Gather") }),
              "Unexpected parallel Gather node in \(name)")
          }
        }
      }
    }

    @Test("Small-sample privacy gate: 9 distinct players unavailable, 10th unlocks reports")
    func smallSamplePrivacyGate() async throws {
      try await withPostgres { app, sql in
        try await Self.insertSeason(
          id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
          on: sql)

        var ids: [UUID] = []
        for i in 0..<10 {
          ids.append(try await Self.insertNamedUser(username: "Player_\(i)", elo: 1200, on: sql))
        }

        // Insert finished matches covering 9 distinct players (0..8).
        for pair in [(0, 1), (2, 3), (4, 5), (6, 7), (7, 8)] {
          try await Self.insertSeedMatch(
            SeedMatch(
              id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
              p1Id: ids[pair.0], p2Id: ids[pair.1],
              p1Bases: Fixtures.profile(.radical), p2Bases: Fixtures.profile(.liberal),
              p1Look: .boarMagnate, p2Look: .vultureSenator,
              p1EloAfter: 1210, p2EloAfter: 1190,
              turns: [
                SeedTurn(
                  turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                  p1Move: .radical, p2Move: .liberal, p1LatencyMs: 800, p2LatencyMs: 900,
                  p1Delta: 4, p2Delta: 0)
              ]),
            on: sql)
        }

        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let blocked = try await reportStore.loadMetaReports(
          seasonId: "2026-Q1", minimumPlayers: 10)
        #expect(blocked.distinctPlayers == 9)
        #expect(blocked.minimumPlayers == 10)
        #expect(!blocked.isAvailable)
        #expect(blocked.matchupMatrix.isEmpty)
        #expect(blocked.baseLoyalty.isEmpty)
        #expect(blocked.pickSpeed.isEmpty)
        #expect(blocked.popularParts.isEmpty)

        // Add 10th distinct player (ids[9]).
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
            p1Id: ids[8], p2Id: ids[9],
            p1Bases: Fixtures.profile(.radical), p2Bases: Fixtures.profile(.liberal),
            p1Look: .boarMagnate, p2Look: .vultureSenator,
            p1EloAfter: 1210, p2EloAfter: 1190,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: .liberal, p1LatencyMs: 800, p2LatencyMs: 900,
                p1Delta: 4, p2Delta: 0)
            ]),
          on: sql)

        let unlocked = try await reportStore.loadMetaReports(
          seasonId: "2026-Q1", minimumPlayers: 10)
        #expect(unlocked.distinctPlayers == 10)
        #expect(unlocked.isAvailable)
        #expect(unlocked.matchupMatrix.count == 25)
        #expect(unlocked.baseLoyalty.count == 3)
        #expect(!unlocked.pickSpeed.isEmpty)
        #expect(!unlocked.popularParts.isEmpty)
      }
    }

    @Test(
      "Voided matches with resolved turns are excluded from distinctPlayers and all 4 meta reports")
    func voidedMatchesExcludedFromMetaReports() async throws {
      try await withPostgres { app, sql in
        try await Self.insertSeason(
          id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
          on: sql)

        let u1 = try await Self.insertNamedUser(username: "Valid1", elo: 1220, on: sql)
        let u2 = try await Self.insertNamedUser(username: "Valid2", elo: 1180, on: sql)
        let v1 = try await Self.insertNamedUser(username: "Voided1", elo: 1200, on: sql)
        let v2 = try await Self.insertNamedUser(username: "Voided2", elo: 1200, on: sql)

        // One completed match between u1 and u2.
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
            p1Id: u1, p2Id: u2,
            p1Bases: Fixtures.profile(.radical), p2Bases: Fixtures.profile(.liberal),
            p1Look: .boarMagnate, p2Look: .vultureSenator,
            p1EloAfter: 1220, p2EloAfter: 1180,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .radical, p2Move: .liberal, p1LatencyMs: 500, p2LatencyMs: 1_500,
                p1Delta: 4, p2Delta: 0)
            ]),
          on: sql)

        // One voided match (outcome NULL, end_reason = 'voided') with resolved turns, bases,
        // latencies, and distinct looks that must be completely excluded from reports.
        try await Self.insertSeedMatch(
          SeedMatch(
            id: UUID(), seasonId: "2026-Q1", outcome: nil, endReason: "voided",
            p1Id: v1, p2Id: v2,
            p1Bases: Fixtures.profile(.moderate), p2Bases: Fixtures.profile(.conservative),
            p1Look: .elephantPomp, p2Look: .octopusDiva,
            p1EloAfter: nil, p2EloAfter: nil,
            turns: [
              SeedTurn(
                turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                p1Move: .moderate, p2Move: .conservative, p1LatencyMs: 4_000, p2LatencyMs: 5_000,
                p1Delta: 4, p2Delta: 0)
            ]),
          on: sql)

        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let reports = try await reportStore.loadMetaReports(
          seasonId: "2026-Q1", minimumPlayers: 1)

        #expect(reports.distinctPlayers == 2)
        #expect(reports.isAvailable)
        // Matrix: only (radical, liberal) and (liberal, radical) from the completed match.
        #expect(reports.matchupMatrix.reduce(0) { $0 + $1.picks } == 2)
        #expect(
          reports.matchupMatrix.first { $0.pick == .moderate && $0.opponent == .conservative }?
            .picks == 0)
        // Base loyalty: only 2 picks (distance 0 for u1 and u2).
        #expect(reports.baseLoyalty.reduce(0) { $0 + $1.picks } == 2)
        // Pick speed: only buckets 0 (500ms) and 1 (1500ms); buckets 4 and 5 absent.
        #expect(
          reports.pickSpeed == [
            PickSpeedBucket(secondBucket: 0, picks: 1),
            PickSpeedBucket(secondBucket: 1, picks: 1),
          ])
        // Popular parts: only boar and vulture heads; elephant and octopus absent.
        let heads = reports.popularParts.filter { $0.slot == "head" }.map(\.value)
        #expect(heads == ["boar", "vulture"])
      }
    }

    @Test("Consent withdrawal invalidates cached meta reports immediately")
    func consentWithdrawalInvalidatesMetaReportCache() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"), "refusing to wipe \(settings.name)")

      let clock = TestClock()
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
          _ = try configure(
            app,
            store: store,
            clock: clock,
            startsBackgroundWork: false,
            registerAuthRoutes: true,
            reportStore: reportStore
          )
        },
        { app in
          try await migrateTestSchema(app)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          try await Self.insertSeason(
            id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
            on: sql)

          var ids: [UUID] = []
          for i in 0..<10 {
            ids.append(try await Self.insertNamedUser(username: "Consent_\(i)", elo: 1200, on: sql))
          }
          try await Self.insertSession(token: "u0-tok", userId: ids[0], on: sql)
          try await Self.insertSession(token: "u1-tok", userId: ids[1], on: sql)

          // Seed 5 matches covering all 10 distinct players (10 total base-loyalty picks).
          for pair in [(0, 1), (2, 3), (4, 5), (6, 7), (8, 9)] {
            try await Self.insertSeedMatch(
              SeedMatch(
                id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
                p1Id: ids[pair.0], p2Id: ids[pair.1],
                p1Bases: Fixtures.profile(.radical), p2Bases: Fixtures.profile(.liberal),
                p1Look: .boarMagnate, p2Look: .vultureSenator,
                p1EloAfter: 1210, p2EloAfter: 1190,
                turns: [
                  SeedTurn(
                    turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                    p1Move: .radical, p2Move: .liberal, p1LatencyMs: 600, p2LatencyMs: 900,
                    p1Delta: 4, p2Delta: 0)
                ]),
              on: sql)
          }

          let u0Headers = HTTPHeaders([("Authorization", "Bearer u0-tok")])
          let u1Headers = HTTPHeaders([("Authorization", "Bearer u1-tok")])

          // Populate the 3,600s explicit-season meta-report cache.
          try await app.testing().test(
            .GET, "v1/reports/meta?season=2026-Q1", headers: u1Headers
          ) { res in
            #expect(res.status == .ok)
            let reports = try WireJSON.makeDecoder().decode(
              MetaReportsResponse.self, from: Data(buffer: res.body))
            #expect(reports.isAvailable)
            #expect(reports.baseLoyalty.reduce(0) { $0 + $1.picks } == 10)
          }

          // Withdraw consent for u0: must invalidate meta-report cache immediately!
          try await app.testing().test(.DELETE, "v1/account/consent", headers: u0Headers) { res in
            #expect(res.status == .ok)
          }

          // Without advancing the clock, u1 must immediately see 9 base-loyalty picks (u0 scrubbed).
          try await app.testing().test(
            .GET, "v1/reports/meta?season=2026-Q1", headers: u1Headers
          ) { res in
            #expect(res.status == .ok)
            let reports = try WireJSON.makeDecoder().decode(
              MetaReportsResponse.self, from: Data(buffer: res.body))
            #expect(reports.isAvailable)
            #expect(reports.baseLoyalty.reduce(0) { $0 + $1.picks } == 9)
          }
        }
      )
    }

    @Test(
      "End-to-end HTTP invalidation on rename, rollover, account deletion, plus badges and empty DB"
    )
    func endToEndHTTPInvalidationBadgesAndEmptyDB() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"), "refusing to wipe \(settings.name)")

      let clock = TestClock()
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
          let runtime = try configure(
            app,
            store: store,
            clock: clock,
            startsBackgroundWork: false,
            registerAuthRoutes: true,
            reportStore: reportStore
          )
          app.storage[RuntimeTestKey.self] = runtime
        },
        { app in
          try await migrateTestSchema(app)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          // 1. Fresh empty DB (no seasons yet): leaderboard, HoF, and meta reports never 500!
          let champ = try await Self.insertNamedUser(
            username: "ChampOld", elo: 1400, bestElo: 1450, look: .boarMagnate, on: sql)
          let rival = try await Self.insertNamedUser(
            username: "Rival", elo: 1250, bestElo: 1250, look: .vultureSenator, on: sql)
          try await Self.insertSession(token: "champ-tok", userId: champ, on: sql)
          try await Self.insertSession(token: "rival-tok", userId: rival, on: sql)

          let champHeaders = HTTPHeaders([("Authorization", "Bearer champ-tok")])
          let rivalHeaders = HTTPHeaders([("Authorization", "Bearer rival-tok")])

          try await app.testing().test(.GET, "v1/leaderboard", headers: champHeaders) { res in
            #expect(res.status == .ok)
            let board = try WireJSON.makeDecoder().decode(
              LeaderboardResponse.self, from: Data(buffer: res.body))
            #expect(SeasonIdValidator.isValid(board.seasonId))
            #expect(board.entries.isEmpty)
            #expect(board.yourStanding.rank == nil)
            #expect(board.yourStanding.matchesPlayed == 0)
          }

          try await app.testing().test(.GET, "v1/hall-of-fame", headers: champHeaders) { res in
            #expect(res.status == .ok)
            let hall = try WireJSON.makeDecoder().decode(
              HallOfFameResponse.self, from: Data(buffer: res.body))
            #expect(hall.status == .closing)
            #expect(hall.entries.isEmpty)
          }

          // 2. Seed an ended season with 5 rated matches so ChampOld ranks #1.
          try await Self.insertSeason(
            id: "2026-Q1", startsAt: "2026-01-01T00:00:00Z", endsAt: "2026-04-01T00:00:00Z",
            on: sql)
          for _ in 0..<5 {
            try await Self.insertSeedMatch(
              SeedMatch(
                id: UUID(), seasonId: "2026-Q1", outcome: "p1_win", endReason: "completed",
                p1Id: champ, p2Id: rival,
                p1Bases: Fixtures.profile(.radical), p2Bases: Fixtures.profile(.liberal),
                p1Look: .boarMagnate, p2Look: .vultureSenator,
                p1EloAfter: 1400, p2EloAfter: 1250,
                turns: [
                  SeedTurn(
                    turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism,
                    p1Move: .radical, p2Move: .liberal, p1LatencyMs: 600, p2LatencyMs: 900,
                    p1Delta: 4, p2Delta: 0)
                ]),
              on: sql)
          }

          // Advance clock past initial empty-DB cache TTL (60s) so leaderboard populates 2026-Q1.
          clock.advance(by: .seconds(61))

          try await app.testing().test(.GET, "v1/leaderboard", headers: champHeaders) { res in
            #expect(res.status == .ok)
            let board = try WireJSON.makeDecoder().decode(
              LeaderboardResponse.self, from: Data(buffer: res.body))
            #expect(board.entries.first?.username == "ChampOld")
            #expect(board.yourStanding.rank == 1)
          }

          // 3. Rename ChampOld -> ChampNew via PUT /v1/account/username: must invalidate cache immediately!
          let renameBody = try WireJSON.makeEncoder().encode(
            UpdateUsernameRequest(username: "ChampNew"))
          try await app.testing().test(
            .PUT, "v1/account/username", headers: champHeaders,
            body: .init(data: renameBody)
          ) { res in
            #expect(res.status == .ok)
          }

          try await app.testing().test(.GET, "v1/leaderboard", headers: champHeaders) { res in
            #expect(res.status == .ok)
            let board = try WireJSON.makeDecoder().decode(
              LeaderboardResponse.self, from: Data(buffer: res.body))
            #expect(board.entries.first?.username == "ChampNew")
          }

          // 4. Populate Hall of Fame cache as `.closing` for 2026-Q1, then run rollover -> cache invalidated!
          try await app.testing().test(
            .GET, "v1/seasons/2026-Q1/hall-of-fame", headers: champHeaders
          ) { res in
            #expect(res.status == .ok)
            let hall = try WireJSON.makeDecoder().decode(
              HallOfFameResponse.self, from: Data(buffer: res.body))
            #expect(hall.status == .closing)
          }

          // Close 2026-Q1 via rollover (using same onLeagueDataChanged invalidation path).
          try await sql.raw(
            "UPDATE seasons SET ends_at = now() - interval '1 hour' WHERE id = '2026-Q1'"
          )
          .run()
          // Also add a second older badge directly to verify descending season order on GET /v1/account.
          try await Self.insertSeason(
            id: "2025-Q4", startsAt: "2025-10-01T00:00:00Z", endsAt: "2026-01-01T00:00:00Z",
            resetCompleted: true, on: sql)
          try await sql.raw(
            """
            INSERT INTO user_badges (user_id, season_id, badge, awarded_at)
            VALUES (\(bind: champ), '2025-Q4', 'season_podium', now() - interval '90 days')
            """
          ).run()

          let runtime = try #require(app.storage[RuntimeTestKey.self])
          let rollover = SeasonRolloverService(
            store: PostgresMatchStore(database: { app.db(.psql) }),
            logger: app.logger,
            onLeagueDataChanged: runtime.onLeagueDataChanged
          )
          _ = try await rollover.attempt(minimumMatches: 5)

          // Verify GET /v1/account returns badges ordered by season_id DESC (2026-Q1 before 2025-Q4).
          try await app.testing().test(.GET, "v1/account", headers: champHeaders) { res in
            #expect(res.status == .ok)
            let profile = try WireJSON.makeDecoder().decode(
              AccountProfile.self, from: Data(buffer: res.body))
            #expect(profile.badges.map(\.seasonId) == ["2026-Q1", "2025-Q4"])
            #expect(profile.badges.map(\.badge) == [.seasonChampion, .seasonPodium])
          }

          // Immediately (without advancing the 1-hour archive TTL!) 2026-Q1 HoF is now `.final` with ChampNew!
          try await app.testing().test(
            .GET, "v1/seasons/2026-Q1/hall-of-fame", headers: rivalHeaders
          ) { res in
            #expect(res.status == .ok)
            let hall = try WireJSON.makeDecoder().decode(
              HallOfFameResponse.self, from: Data(buffer: res.body))
            #expect(hall.status == .final)
            #expect(hall.entries.first?.displayName == "ChampNew")
            #expect(hall.entries.first?.badge == .seasonChampion)
          }

          // 5. Delete ChampNew via DELETE /v1/account: must immediately invalidate HoF cache!
          try await app.testing().test(.DELETE, "v1/account", headers: champHeaders) { res in
            #expect(res.status == .noContent)
          }

          // Immediately (without advancing clock!) Rival sees Former Candidate on rank 1.
          try await app.testing().test(
            .GET, "v1/seasons/2026-Q1/hall-of-fame", headers: rivalHeaders
          ) { res in
            #expect(res.status == .ok)
            let hall = try WireJSON.makeDecoder().decode(
              HallOfFameResponse.self, from: Data(buffer: res.body))
            #expect(hall.status == .final)
            #expect(hall.entries.first?.rank == 1)
            #expect(hall.entries.first?.displayName == "Former Candidate")
            #expect(hall.entries.first?.isFormerCandidate == true)
            #expect(hall.entries.first?.finalElo == nil)
            #expect(hall.entries.first?.look == nil)
            #expect(hall.entries.first?.badge == nil)
          }
        }
      )
    }
  }
}
