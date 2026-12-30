import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Logging
import Synchronization
import Testing
import VaporTesting

@testable import App

/// The season every finished match of a `League` moves into when it ends.
private let endedSeason = "2020-Q1"

private typealias Place = InMemoryMatchStore.HallOfFamePlace

/// A store whose matches a test can move into an ended season.
private struct League: Sendable {
  let store: any MatchStore
  let addUser: @Sendable (_ elo: Int) async throws -> UUID
  let setRating: @Sendable (_ user: UUID, _ current: Int, _ best: Int) async throws -> Void
  /// Makes a finished match look as if it was played before ratings existed.
  let unrate: @Sendable (_ matchId: UUID) async throws -> Void
  /// Ends the season of every match so far.
  let endSeason: @Sendable () async throws -> Void
  /// Marks a season that has not ended as already reset.
  let markReset: @Sendable (_ seasonId: String) async throws -> Void
  let hall: @Sendable () async throws -> [Place]
  let badge: @Sendable (_ user: UUID) async throws -> String?
  /// Separates the finish times of consecutive matches.
  let tick: @Sendable () -> Void

  /// A match still being played.
  func start(_ first: UUID, _ second: UUID, look: CandidateLook = .boarMagnate) async throws -> UUID
  {
    tick()
    var input = Fixtures.input(first, second)
    input.playerOne.look = look
    return try await store.createMatch(input).matchId
  }

  func win(_ matchId: UUID) async throws {
    try await store.recordQuitForfeit(
      QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: .playerTwo))
  }

  /// A finished, rated match that `winner` won.
  @discardableResult
  func play(_ winner: UUID, _ loser: UUID, look: CandidateLook = .boarMagnate) async throws -> UUID
  {
    let matchId = try await start(winner, loser, look: look)
    try await win(matchId)
    return matchId
  }

  func rating(_ user: UUID) async throws -> Int? {
    try await store.loadUserRating(userId: user)
  }
}

private func withLeague(
  _ backend: Backend, _ body: @Sendable (League) async throws -> Void
) async throws {
  switch backend {
  case .memory:
    let date = Mutex(Date(timeIntervalSince1970: 1_580_515_200))  // 1 February 2020
    let store = InMemoryMatchStore(now: { date.withLock(\.self) })
    try await body(
      League(
        store: store,
        addUser: { elo in
          let user = UUID()
          await store.addUser(user, rating: elo)
          return user
        },
        setRating: { await store.setRating($0, current: $1, best: $2) },
        unrate: { matchId in
          await store.edit(matchId) { match in
            for index in match.players.indices { match.players[index].eloAfter = nil }
          }
        },
        endSeason: { date.withLock { $0 = Date() } },
        markReset: {
          await store.addSeason($0, endsAt: .distantFuture, resetCompletedAt: Date())
        },
        hall: { await store.hallOfFame(seasonId: endedSeason) },
        badge: { await store.badges(for: $0)[endedSeason] },
        tick: { date.withLock { $0 += 1 } }))
  case .postgres:
    try await withPostgres { app, _ in
      let database: @Sendable () -> any Database = { app.db(.psql) }
      let sql: @Sendable () throws -> any SQLDatabase = {
        try #require(database() as? any SQLDatabase)
      }
      try await body(
        League(
          store: PostgresMatchStore(database: database),
          addUser: { try await insertUser(elo: $0, on: try sql()) },
          setRating: { user, current, best in
            try await sql().raw(
              """
              UPDATE users SET current_season_elo = \(bind: current), lifetime_best_elo = \(bind: best)
              WHERE id = \(bind: user)
              """
            ).run()
          },
          unrate: {
            try await sql().raw(
              "UPDATE match_players SET elo_after = NULL WHERE match_id = \(bind: $0)"
            ).run()
          },
          endSeason: { try await movePastSeason(try sql()) },
          markReset: {
            try await sql().raw(
              "UPDATE seasons SET reset_completed_at = now() WHERE id = \(bind: $0)"
            ).run()
          },
          hall: {
            try await sql().raw(
              """
              SELECT rank, user_id, final_elo, look::text AS look FROM seasonal_hall_of_fame
              WHERE season_id = \(bind: endedSeason) ORDER BY rank
              """
            ).all().map { row in
              Place(
                seasonId: endedSeason, rank: try row.decode(column: "rank", as: Int.self),
                userId: try row.decode(column: "user_id", as: UUID?.self),
                finalElo: try row.decode(column: "final_elo", as: Int?.self),
                look: try row.decode(column: "look", as: String?.self).map {
                  try StoredValues.decode(CandidateLook.self, from: $0)
                })
            }
          },
          badge: {
            try await sql().raw(
              """
              SELECT badge FROM user_badges
              WHERE user_id = \(bind: $0) AND season_id = \(bind: endedSeason)
              """
            ).first()?.decode(column: "badge", as: String.self)
          },
          tick: {}))
    }
  }
}

private func insertPastSeason(_ id: String = endedSeason, on sql: any SQLDatabase) async throws {
  let year = String(id.prefix(4))
  try await sql.raw(
    """
    INSERT INTO seasons (id, starts_at, ends_at)
    VALUES (\(bind: id), \(bind: "\(year)-01-01Z")::timestamptz, \(bind: "\(year)-04-01Z")::timestamptz)
    ON CONFLICT DO NOTHING
    """
  ).run()
}

/// Moves every match into a season that ended long ago.
private func movePastSeason(_ sql: any SQLDatabase) async throws {
  try await insertPastSeason(on: sql)
  try await sql.raw("UPDATE matches SET season_id = \(bind: endedSeason)").run()
}

private func count(_ query: String, on sql: any SQLDatabase) async throws -> Int {
  let row = try await sql.raw("SELECT count(*) AS n FROM \(unsafeRaw: query)").first()
  return try #require(row).decode(column: "n", as: Int.self)
}

/// Every row the rollover may write, as text.
private func dump(_ sql: any SQLDatabase) async throws -> [String] {
  var rows: [String] = []
  for table in ["users", "seasons", "seasonal_hall_of_fame", "user_badges"] {
    rows += try await sql.raw(
      "SELECT row_to_json(t)::text AS row FROM \(ident: table) t ORDER BY 1"
    ).all().map { try "\(table) \($0.decode(column: "row", as: String.self))" }
  }
  return rows
}

private func rollOverTogether(
  _ store: any MatchStore, times: Int
) async throws -> [SeasonRolloverOutcome] {
  try await withThrowingTaskGroup { group in
    for _ in 0..<times {
      group.addTask { try await store.runSeasonRollover(minimumMatches: 1) }
    }
    var outcomes: [SeasonRolloverOutcome] = []
    for try await outcome in group { outcomes.append(outcome) }
    return outcomes
  }
}

/// Whether some statement queues behind a row lock within ten seconds. The answer is returned, not
/// asserted, because a database transaction runs outside the test's task and its time limit.
private func isLockAwaited(_ sql: any SQLDatabase) async throws -> Bool {
  let deadline = ContinuousClock.now.advanced(by: .seconds(10))
  while ContinuousClock.now < deadline {
    let waiting = try await count(
      "pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'", on: sql)
    if waiting > 0 { return true }
    try await Task.sleep(for: .milliseconds(5))
  }
  return false
}

extension PostgresSuite {
  @Suite("Season rollover", .timeLimit(.minutes(3)))
  struct SeasonRolloverTests {
    @Test("Swift and Postgres compress every rating alike")
    func compressionParity() async throws {
      try await withPostgres { _, sql in
        let rows = try await sql.raw(
          """
          SELECT elo, 1200 + (elo - 1200) / 2 AS compressed
          FROM generate_series(0, 4000) AS elo ORDER BY elo
          """
        ).all()
        #expect(rows.count == 4_001)
        let mismatched = try rows.filter {
          let elo = try $0.decode(column: "elo", as: Int.self)
          return try Elo.compress(elo) != $0.decode(column: "compressed", as: Int.self)
        }
        #expect(mismatched.isEmpty)
        // Toward zero on both sides of the start.
        #expect([1_199, 1_197, 1_203, 0].map(Elo.compress) == [1_200, 1_199, 1_201, 600])
      }
    }

    @Test("Equal ratings rank by lifetime best, then by id", arguments: Backend.allCases)
    func tieBreaks(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        var users: [UUID] = []
        for _ in 0..<4 { users.append(try await league.addUser(1_200)) }
        try await league.play(users[0], users[1])
        try await league.play(users[2], users[3])
        try await league.setRating(users[0], 1_300, 1_300)
        try await league.setRating(users[1], 1_300, 1_400)
        try await league.setRating(users[2], 1_300, 1_400)
        try await league.setRating(users[3], 1_350, 1_350)
        try await league.endSeason()

        let outcome = try await league.store.runSeasonRollover(minimumMatches: 1)
        #expect(outcome == .completed(seasonId: endedSeason, rankedCount: 4))
        let tied = [users[1], users[2]].sorted { $0.uuidString < $1.uuidString }
        let hall = try await league.hall()
        #expect(hall.map(\.userId) == [users[3]] + tied + [users[0]])
        #expect(hall.map(\.rank) == [1, 2, 3, 4])
        // The Hall keeps the rating the season ended on; the player's own is compressed.
        #expect(hall.map(\.finalElo) == [1_350, 1_300, 1_300, 1_300])
        #expect(try await league.rating(users[3]) == 1_275)
        #expect(try await league.rating(users[0]) == 1_250)
      }
    }

    @Test(
      "Ranking takes five rated matches, and shows the look from the latest",
      arguments: Backend.allCases)
    func threshold(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        let (a, b) = (try await league.addUser(1_200), try await league.addUser(1_200))
        // 4 distinct filler opponents (2 matches each -> unranked) plus 1 match a vs b = 5 rated each.
        for _ in 0..<4 {
          let filler = try await league.addUser(1_200)
          try await league.play(a, filler, look: .boarMagnate)
          try await league.play(b, filler, look: .boarMagnate)
        }
        try await league.play(a, b, look: .octopusDiva)
        // Four rated matches against distinct opponents, one nobody played and one from before ratings.
        let (c, d) = (try await league.addUser(1_200), try await league.addUser(1_200))
        for _ in 0..<4 {
          let filler = try await league.addUser(1_200)
          try await league.play(c, filler)
          try await league.play(d, filler)
        }
        try await league.unrate(try await league.play(c, d))
        var abandoned = try await Room(store: league.store, input: Fixtures.input(c, d))
        while abandoned.state.currentTurnIndex != nil { try await abandoned.turn(nil, nil) }
        #expect(abandoned.state.endReason == .doubleForfeit)
        // Uncounted, so its look is not the one that shows.
        var idle = Fixtures.input(a, b)
        idle.playerOne.look = .vultureSenator
        var unplayed = try await Room(store: league.store, input: idle)
        while unplayed.state.currentTurnIndex != nil { try await unplayed.turn(nil, nil) }
        try await league.endSeason()

        let outcome = try await league.store.runSeasonRollover()
        #expect(outcome == .completed(seasonId: endedSeason, rankedCount: 2))
        let hall = try await league.hall()
        #expect(hall.map(\.userId) == [a, b])
        #expect(hall.first?.look == .octopusDiva)
      }
    }

    @Test(
      "The Hall holds a hundred, and the top ten get one badge each", arguments: Backend.allCases)
    func badges(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        var users: [UUID] = []
        for _ in 0..<102 { users.append(try await league.addUser(1_200)) }
        for pair in stride(from: 0, to: users.count, by: 2) {
          try await league.play(users[pair], users[pair + 1])
        }
        for (place, user) in users.enumerated() {
          try await league.setRating(user, 2_000 - place, 2_000)
        }
        try await league.endSeason()

        let outcome = try await league.store.runSeasonRollover(minimumMatches: 1)
        #expect(outcome == .completed(seasonId: endedSeason, rankedCount: 100))
        #expect(try await league.hall().map(\.userId) == users.prefix(100).map(\.self))
        var badges: [String?] = []
        for user in users.prefix(12) { badges.append(try await league.badge(user)) }
        #expect(
          badges == ["season_champion", "season_podium", "season_podium"]
            + Array(repeating: "season_top_ten", count: 7) + [nil, nil])
        // Outside the Hall, a rating is still reset.
        #expect(try await league.rating(users[101]) == Elo.compress(1_899))
      }
    }

    @Test(
      "A match begun before the quarter ended counts in it, and the season waits for the match",
      arguments: Backend.allCases)
    func waitsForItsMatches(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        let (a, b) = (try await league.addUser(1_400), try await league.addUser(1_400))
        let running = try await league.start(a, b)
        try await league.endSeason()

        let waiting = try await league.store.runSeasonRollover(minimumMatches: 1)
        #expect(waiting == .waitingOnMatches(seasonId: endedSeason, remaining: 1))
        #expect(try await league.rating(a) == 1_400)
        #expect(try await league.hall().isEmpty)

        try await league.win(running)
        let outcome = try await league.store.runSeasonRollover(minimumMatches: 1)
        #expect(outcome == .completed(seasonId: endedSeason, rankedCount: 2))
        let again = try await league.store.runSeasonRollover(minimumMatches: 1)
        #expect(again == .nothingToDo)
        #expect(try await league.hall().first?.userId == a)
      }
    }

    @Test(
      "No match starts while a season waits to be reset, or in one that already is",
      arguments: Backend.allCases)
    func pairingGate(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        let (a, b) = (try await league.addUser(1_200), try await league.addUser(1_200))
        try await league.play(a, b)
        try await league.endSeason()
        await #expect(throws: MatchStoreError.seasonRollingOver) {
          _ = try await league.start(a, b)
        }
        #expect(try await league.store.findActiveMatch(for: a) == nil)

        _ = try await league.store.runSeasonRollover(minimumMatches: 1)
        let next = try await league.start(a, b)
        let season = try await league.store.loadMatch(matchId: next).seasonId
        #expect(season != endedSeason)

        try await league.win(next)
        try await league.markReset(season)
        await #expect(throws: MatchStoreError.seasonRollingOver) {
          _ = try await league.start(a, b)
        }
      }
    }

    @Test("Running the rollover again, or many at once, changes nothing")
    func idempotent() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        for _ in 0..<12 {
          let a = try await insertUser(elo: 1_500, on: sql)
          let b = try await insertUser(elo: 900, on: sql)
          let match = try await store.createMatch(Fixtures.input(a, b))
          try await store.recordQuitForfeit(
            QuitForfeitWrite(matchId: match.matchId, roomEpoch: 1, quitter: .playerTwo))
        }
        try await movePastSeason(sql)

        let first = try await rollOverTogether(store, times: 6)
        #expect(
          first.filter { $0 == .completed(seasonId: endedSeason, rankedCount: 24) }.count == 1)
        #expect(first.filter { $0 == .nothingToDo }.count == 5)
        let after = try await dump(sql)
        #expect(after.count > 24 + 24)

        #expect(try await store.runSeasonRollover(minimumMatches: 1) == .nothingToDo)
        #expect(try await rollOverTogether(store, times: 6).allSatisfy { $0 == .nothingToDo })
        #expect(try await dump(sql) == after)
      }
    }

    @Test("The rollover waits for a match still being created in the ended season")
    func claimWaitsForCreation() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        try await insertPastSeason(on: sql)
        let rollover = Mutex<Task<SeasonRolloverOutcome, any Error>?>(nil)
        let waited = Mutex(false)
        try await app.db(.psql).transaction { transaction in
          let held = try #require(transaction as? any SQLDatabase)
          // What creating a match takes first.
          try await held.raw(
            "SELECT 1 FROM seasons WHERE id = \(bind: endedSeason) FOR KEY SHARE"
          ).run()
          rollover.withLock {
            $0 = Task { try await store.runSeasonRollover(minimumMatches: 1) }
          }
          let blocked = try await isLockAwaited(sql)
          waited.withLock { $0 = blocked }
          try await held.raw(
            """
            INSERT INTO matches VALUES (\(bind: UUID()), \(bind: endedSeason), 'in_progress', 1,
              \(bind: UUID()), 3, '{"version":3}', '{}', 0, 0, NULL, NULL, now(), NULL)
            """
          ).run()
        }
        let claimWaited = waited.withLock { $0 }
        #expect(claimWaited, "the claim did not wait")
        let pending = rollover.withLock { $0 }
        let outcome = try await #require(pending).value
        #expect(outcome == .waitingOnMatches(seasonId: endedSeason, remaining: 1))
      }
    }

    @Test("A match waits for a rollover holding its season, then is refused")
    func creationWaitsForClaim() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        var users: [UUID] = []
        for _ in 0..<4 { users.append(try await insertUser(elo: 1_200, on: sql)) }
        // Creates the current season.
        let season = try await store.createMatch(Fixtures.input(users[0], users[1])).seasonId
        let creation = Mutex<Task<CreatedMatchRecord, any Error>?>(nil)
        let waited = Mutex(false)
        let input = Fixtures.input(users[2], users[3])
        try await app.db(.psql).transaction { transaction in
          let held = try #require(transaction as? any SQLDatabase)
          try await held.raw("SELECT 1 FROM seasons WHERE id = \(bind: season) FOR UPDATE").run()
          creation.withLock { $0 = Task { try await store.createMatch(input) } }
          let blocked = try await isLockAwaited(sql)
          waited.withLock { $0 = blocked }
          try await held.raw(
            "UPDATE seasons SET reset_completed_at = now() WHERE id = \(bind: season)"
          ).run()
        }
        let matchWaited = waited.withLock { $0 }
        #expect(matchWaited, "the new match did not wait")
        let pending = creation.withLock { $0 }
        let task = try #require(pending)
        await #expect(throws: MatchStoreError.seasonRollingOver) { _ = try await task.value }
        #expect(try await count("matches", on: sql) == 1)
      }
    }

    @Test("Deleting the champion leaves their place and nothing else", arguments: Backend.allCases)
    func deletion(_ backend: Backend) async throws {
      try await withLeague(backend) { league in
        let champion = try await league.addUser(1_600)
        let rival = try await league.addUser(1_200)
        for _ in 0..<4 {
          let filler = try await league.addUser(1_100)
          try await league.play(champion, filler)
          try await league.play(rival, filler)
        }
        try await league.play(champion, rival)
        try await league.endSeason()
        _ = try await league.store.runSeasonRollover()
        #expect(try await league.badge(champion) == "season_champion")
        let before = try await league.hall()
        #expect(before.map(\.userId) == [champion, rival])

        // A match of the new season with a resolved turn, so there is latency to scrub.
        var room = try await Room(store: league.store, input: Fixtures.input(rival, champion))
        try await room.turn(.moderate, .moderate)
        try await league.store.recordQuitForfeit(
          QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerOne))

        let outcome = try await league.store.deleteAccount(
          userId: champion, enqueueRevocation: false)
        #expect(outcome == .deleted(revocationId: nil))
        let hall = try await league.hall()
        #expect(
          hall.first
            == Place(seasonId: endedSeason, rank: 1, userId: nil, finalElo: nil, look: nil))
        #expect(hall.last == before.last)
        #expect(try await league.badge(champion) == nil)
        #expect(try await league.badge(rival) == "season_podium")

        let seats = try await league.store.loadMatch(matchId: room.matchId)
        let gone = try #require(seats.players.first { $0.seat == .playerTwo })
        #expect(gone.userId == nil && gone.bases == nil && gone.look == nil)
        #expect(gone.eloBefore == nil && gone.eloAfter == nil)
        #expect(seats.turns.map(\.p2LatencyMs) == [nil])
      }
    }

    @Test("After a deletion no row in any table names the player")
    func deletionLeavesNoRow() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let champion = try await insertUser(elo: 1_600, on: sql)
        let rival = try await insertUser(elo: 1_200, on: sql)
        try await sql.raw(
          """
          INSERT INTO user_sessions VALUES (\(bind: UUID()), \(bind: champion),
            decode(repeat('ab', 32), 'hex'), now(), now() + interval '1 day')
          """
        ).run()
        for i in 0..<5 {
          let opponent = i == 0 ? rival : try await insertUser(elo: 1_200, on: sql)
          var room = try await Room(store: store, input: Fixtures.input(opponent, champion))
          try await room.turn(.moderate, .moderate)
          try await store.recordQuitForfeit(
            QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerOne))
        }
        try await movePastSeason(sql)
        _ = try await store.runSeasonRollover()

        let tables = try await sql.raw(
          "SELECT tablename::text AS name FROM pg_tables WHERE schemaname = 'public'"
        ).all().map { try $0.decode(column: "name", as: String.self) }
        #expect(tables.contains("seasonal_hall_of_fame") && tables.contains("user_badges"))
        func naming() async throws -> [String] {
          var found: [String] = []
          for table in tables {
            let needle = "%\(champion.uuidString.lowercased())%"
            let row = try await sql.raw(
              """
              SELECT count(*) AS n FROM \(ident: table) t
              WHERE row_to_json(t)::text LIKE \(bind: needle)
              """
            ).first()
            if try #require(row).decode(column: "n", as: Int.self) > 0 { found.append(table) }
          }
          return found.sorted()
        }
        #expect(
          try await naming() == [
            "match_players", "pass_match_credits", "player_rating_history",
            "seasonal_hall_of_fame", "user_badges", "user_sessions", "users",
          ])

        _ = try await store.deleteAccount(userId: champion, enqueueRevocation: false)
        #expect(try await naming().isEmpty)
        #expect(
          try await count(
            """
            match_players WHERE user_id IS NULL AND (bases IS NOT NULL OR look IS NOT NULL
              OR elo_before IS NOT NULL OR elo_after IS NOT NULL)
            """, on: sql) == 0)
        #expect(try await count("match_turns WHERE p2_latency_ms IS NOT NULL", on: sql) == 0)
        #expect(
          try await count(
            """
            seasonal_hall_of_fame WHERE user_id IS NULL AND rank = 1 AND final_elo IS NULL
              AND look IS NULL
            """, on: sql) == 1)
      }
    }

    @Test("The job plays out an abandoned match and closes the season without claiming a deploy")
    func jobFinishesAbandonedMatch() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        var users: [UUID] = []
        for _ in 0..<4 { users.append(try await insertUser(elo: 1_400, on: sql)) }
        let played = try await store.createMatch(Fixtures.input(users[0], users[1]))
        try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: played.matchId, roomEpoch: 1, quitter: .playerTwo))
        let abandoned = try await store.createMatch(Fixtures.input(users[2], users[3])).matchId
        try await movePastSeason(sql)
        try await sql.raw(
          """
          UPDATE match_turns SET opened_at = now() - interval '2 minutes',
            deadline_at = now() - interval '1 minute' WHERE match_id = \(bind: abandoned)
          """
        ).run()

        let clock = TestClock()
        let service = SeasonRolloverService(store: store, logger: Logger(label: "job-tests"))
        let isDone = Mutex(false)
        let job = Task {
          defer { isDone.withLock { $0 = true } }
          try await service.runJob(
            clock: clock, config: ConnectionConfig(), minimumMatches: 1,
            maxDuration: .seconds(24 * 3_600))
        }
        while !isDone.withLock(\.self) {
          clock.advance(by: .seconds(5))
          try await Task.sleep(for: .milliseconds(20))
        }
        try await job.value

        let row = try await sql.raw(
          "SELECT status, end_reason FROM matches WHERE id = \(bind: abandoned)"
        ).first()
        #expect(try row?.decode(column: "status", as: String.self) == "finished")
        #expect(try row?.decode(column: "end_reason", as: String.self) == "double_forfeit")
        #expect(
          try await count(
            "seasons WHERE id = '2020-Q1' AND reset_completed_at IS NOT NULL", on: sql) == 1)
        // The two who only abandoned a match are not ranked.
        #expect(try await count("seasonal_hall_of_fame", on: sql) == 2)
        #expect(try await store.currentDeployGeneration() == 0)
      }
    }

    @Test("`season-rollover` runs in production with no Apple secrets and claims no deploy")
    func command() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let (a, b) = (
          try await insertUser(elo: 1_600, on: sql), try await insertUser(elo: 1_000, on: sql)
        )
        let match = try await store.createMatch(Fixtures.input(a, b))
        try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: match.matchId, roomEpoch: 1, quitter: .playerTwo))
        try await movePastSeason(sql)
        let before = try #require(try await store.loadUserRating(userId: a))

        let settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        var environment = Environment.production
        environment.arguments = ["Run", "season-rollover"]
        let job = try await Application.make(environment)
        do {
          try configure(job, database: settings, startsBackgroundWork: false)
          try await job.execute()
        } catch {
          try await job.asyncShutdown()
          throw error
        }
        try await job.asyncShutdown()

        #expect(try await store.loadUserRating(userId: a) == Elo.compress(before))
        #expect(try await count("seasons WHERE reset_completed_at IS NOT NULL", on: sql) == 1)
        #expect(try await store.currentDeployGeneration() == 0)
      }
    }

    @Test("Finishes, rollovers, new matches and paired deletions never deadlock")
    func noDeadlocks() async throws {
      try await withPostgres { _, sql in
        func deadlocks() async throws -> Int {
          let row = try await sql.raw(
            "SELECT deadlocks FROM pg_stat_database WHERE datname = current_database()"
          ).first()
          return try #require(row).decode(column: "deadlocks", as: Int.self)
        }
        let before = try await deadlocks()

        // Its own application, so that closing it flushes what its connections counted.
        let settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        try await withApp(
          configure: { load in try settings.register(on: load) },
          { load in
            let store = PostgresMatchStore(database: { load.db(.psql) })
            for round in 0..<6 {
              try await contendedRound(round, store: store, sql: sql)
            }
          })
        try await Task.sleep(for: .seconds(1))
        #expect(try await deadlocks() == before)
      }
    }
  }
}

/// One ended season rolled over while other writers hold the same users, matches and turns.
private func contendedRound(
  _ round: Int, store: PostgresMatchStore, sql: any SQLDatabase
) async throws {
  let season = "\(2000 + round)-Q1"
  var users: [UUID] = []
  for _ in 0..<48 { users.append(try await insertUser(elo: 1_200 + round, on: sql)) }
  func finished(_ first: UUID, _ second: UUID) async throws -> UUID {
    var room = try await Room(store: store, input: Fixtures.input(first, second))
    try await room.turn(.moderate, .moderate)
    try await store.recordQuitForfeit(
      QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerTwo))
    return room.matchId
  }
  // Players 0..<16 share past matches and then delete together; 16..<40 are still playing.
  var past: [UUID] = []
  for pair in stride(from: 0, to: 16, by: 2) {
    past.append(try await finished(users[pair], users[pair + 1]))
    past.append(try await finished(users[pair + 1], users[pair]))
  }
  for pair in stride(from: 16, to: 40, by: 2) {
    past.append(try await finished(users[pair], users[pair + 1]))
  }
  // Highest ids first in seat one, so a match's own order never matches the lock order by chance.
  var running: [UUID] = []
  let players = users[16..<40].sorted { $0.uuidString > $1.uuidString }
  for pair in stride(from: 0, to: players.count, by: 2) {
    running.append(
      try await store.createMatch(Fixtures.input(players[pair], players[players.count - 1 - pair]))
        .matchId)
  }
  try await insertPastSeason(season, on: sql)
  for match in past {
    try await sql.raw(
      "UPDATE matches SET season_id = \(bind: season) WHERE id = \(bind: match)"
    ).run()
  }

  let (matches, everyone) = (running, users)
  try await withThrowingTaskGroup { group in
    for match in matches {
      group.addTask {
        _ = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: match, roomEpoch: 1, quitter: .playerOne))
      }
    }
    group.addTask { _ = try await store.runSeasonRollover(minimumMatches: 1) }
    group.addTask { _ = try await store.runSeasonRollover(minimumMatches: 1) }
    for pair in stride(from: 40, to: 48, by: 2) {
      group.addTask {
        // Refused until the rollover commits.
        while true {
          do {
            _ = try await store.createMatch(Fixtures.input(everyone[pair], everyone[pair + 1]))
            return
          } catch MatchStoreError.seasonRollingOver {
            try await Task.sleep(for: .milliseconds(5))
          }
        }
      }
    }
    for user in everyone[0..<16] {
      group.addTask { _ = try await store.deleteAccount(userId: user, enqueueRevocation: false) }
    }
    try await group.waitForAll()
  }
  // The new season's matches would block the next round's creations only by their players.
  try await sql.raw("UPDATE match_players SET is_active = false").run()
  try await sql.raw(
    """
    UPDATE matches SET status = 'finished', outcome = 'draw', end_reason = 'completed',
      finished_at = now() WHERE status = 'in_progress'
    """
  ).run()
}
