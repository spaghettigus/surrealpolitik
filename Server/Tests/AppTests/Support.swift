import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Synchronization
import Testing
import VaporTesting

@testable import App

/// Every suite that touches Postgres nests here, so tests never share the database concurrently.
@Suite("Postgres", .serialized)
enum PostgresSuite {}

private let schemaIsFresh = Mutex(false)

/// Migrates the test database, rebuilding it once per run so that every suite, not only the
/// migration one, runs against the migrations as they are written now.
func migrateTestSchema(_ app: Application) async throws {
  try await app.autoMigrate()
  guard
    schemaIsFresh.withLock({ isFresh in
      defer { isFresh = true }
      return !isFresh
    })
  else {
    return
  }
  // Earlier runs may have left Hall of Fame, purchase ledger, suspension, anonymized report, or
  // pass claim/mastery rows, which M7/M14/M20/M21 refuse to revert.
  let sql = try #require(app.db(.psql) as? any SQLDatabase)
  try await sql.raw(
    "TRUNCATE seasonal_hall_of_fame, purchase_transactions, user_suspensions, player_reports, pass_claimed_rewards, pass_daily_bonus_dates, pass_season_offers, user_item_mastery"
  ).run()
  try await app.autoRevert()
  try await app.autoMigrate()
}

/// Runs `body` against an empty, migrated test database.
func withPostgres(
  _ body: @Sendable (Application, any SQLDatabase) async throws -> Void
) async throws {
  let settings = try DatabaseSettings.fromEnvironment(
    for: .testing, defaultName: "surrealpolitik_test")
  // These tests drop and truncate tables.
  try #require(settings.name.hasSuffix("_test"), "refusing to wipe \(settings.name)")
  try await withApp(
    configure: { app in
      try settings.register(on: app)
      ServerMigrations.register(on: app)
    },
    { app in
      try await migrateTestSchema(app)
      let sql = try #require(app.db(.psql) as? any SQLDatabase)
      try await sql.raw(
        "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations, purchase_transactions, user_suspensions, pass_season_offers CASCADE"
      ).run()
      try await sql.raw("ALTER SEQUENCE server_deploy_generation RESTART").run()
      try await body(app, sql)
    })
}

enum Backend: CaseIterable, Sendable {
  case memory
  case postgres
}

/// A store plus the seeding that sits outside the `MatchStore` protocol.
struct Harness: Sendable {
  let store: any MatchStore
  let addUser: @Sendable (_ elo: Int) async throws -> UUID
  let addSession:
    @Sendable (_ token: String, _ user: UUID, _ lifetimeSeconds: Int, _ revoked: Bool)
      async throws -> Void
  let voidMatch: @Sendable (_ matchId: UUID, _ epoch: Int) async throws -> Void
}

func withStore(_ backend: Backend, _ body: @Sendable (Harness) async throws -> Void) async throws {
  switch backend {
  case .memory:
    let store = InMemoryMatchStore()
    try await body(
      Harness(
        store: store,
        addUser: { elo in
          let user = UUID()
          await store.addUser(user, rating: elo)
          return user
        },
        addSession: { token, user, lifetime, revoked in
          await store.addSession(
            token: token, userId: user, expiresAt: Date().addingTimeInterval(Double(lifetime)),
            revoked: revoked)
        },
        voidMatch: { try await store.voidMatch(matchId: $0, epoch: $1) }))
  case .postgres:
    try await withPostgres { app, _ in
      let database: @Sendable () -> any Database = { app.db(.psql) }
      let store = PostgresMatchStore(database: database)
      try await body(
        Harness(
          store: store,
          addUser: { elo in
            try await insertUser(elo: elo, on: try #require(database() as? any SQLDatabase))
          },
          addSession: { token, user, lifetime, revoked in
            let sql = try #require(database() as? any SQLDatabase)
            // Created well in the past so an expired session still satisfies the schema.
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at, revoked_at)
              VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)),
                      now() - interval '1 day',
                      now() + \(bind: lifetime) * interval '1 second',
                      CASE WHEN \(bind: revoked) THEN now() END)
              """
            ).run()
          },
          voidMatch: { try await store.voidMatch(matchId: $0, epoch: $1) }))
    }
  }
}

/// A named, consenting player at `elo`.
func insertUser(elo: Int, on sql: any SQLDatabase) async throws -> UUID {
  let id = UUID()
  let username = "P\(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
  let look = String(decoding: try JSONEncoder().encode(CandidateLook.boarMagnate), as: UTF8.self)
  try await sql.raw(
    """
    INSERT INTO users (id, username, current_season_elo, lifetime_best_elo, look,
                       bases_consent_version, bases_consent_at, created_at, updated_at)
    VALUES (\(bind: id), \(bind: username), \(bind: elo), \(bind: elo), \(bind: look)::jsonb,
            \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
    """
  ).run()
  return id
}

enum Fixtures {
  static let categories: [TopicCategory] = [
    .monetarySurrealism, .impossibleTransit, .publicSpectacle,
  ]

  static let schedule: TopicSchedule = {
    func prompts(_ category: TopicCategory, _ prefix: String) -> [DebatePrompt] {
      (0..<3).map {
        DebatePrompt(id: "\(prefix)-\($0)", category: category, headline: "H", detail: "D")
      }
    }
    return TopicSchedule(
      blocks: categories.map { TopicBlock(category: $0, prompts: prompts($0, $0.rawValue)) },
      suddenDeathCategory: .publicSpectacle,
      suddenDeathPrompts: prompts(.publicSpectacle, "sudden"))
  }()

  /// All five categories, as matchmaking sends them.
  static func profile(_ base: Ideology) -> CategoryBaseProfile {
    CategoryBaseProfile.uniform(base)
  }

  static func input(
    _ first: UUID, _ second: UUID, rules: RuleSet = .standardOnline,
    firstBase: Ideology = .moderate, secondBase: Ideology = .moderate,
    introMs: Int = 6_000, graceMs: Int = 750
  ) -> NewMatchInput {
    NewMatchInput(
      matchId: UUID(), ownerInstance: UUID(), rules: rules, schedule: schedule,
      playerOne: NewMatchPlayer(
        userId: first, bases: profile(firstBase), look: .boarMagnate, eloBefore: 1200),
      playerTwo: NewMatchPlayer(
        userId: second, bases: profile(secondBase), look: nil, eloBefore: nil),
      introMs: introMs, graceMs: graceMs)
  }
}

/// Plays the part of the room: reduce first, then write.
struct Room {
  let store: any MatchStore
  let matchId: UUID
  var epoch = 1
  var state: MatchState
  let revealMs: Int
  let graceMs: Int

  init(store: any MatchStore, input: NewMatchInput) async throws {
    let record = try await store.createMatch(input)
    self.store = store
    matchId = record.matchId
    revealMs = input.revealMs
    graceMs = input.graceMs
    state = MatchState(
      p1Bases: record.p1Bases, p2Bases: record.p2Bases, rules: input.rules,
      schedule: input.schedule)
  }

  /// Submits one pick without resolving the turn.
  mutating func pick(_ seat: PlayerSeat, _ move: Ideology, latencyMs: Int = 900) async throws {
    let turnIndex = try #require(state.currentTurnIndex)
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: seat, turnIndex: turnIndex, ideology: move)
    ).state
    try await store.recordFirstPick(
      FirstPickWrite(
        matchId: matchId, roomEpoch: epoch, turnIndex: turnIndex, seat: seat, move: move,
        latencyMs: latencyMs))
  }

  /// Plays a whole turn; `nil` is a miss, resolved by the timer.
  @discardableResult
  mutating func turn(_ p1: Ideology?, _ p2: Ideology?) async throws -> TurnResolutionReceipt {
    let turnIndex = try #require(state.currentTurnIndex)
    var resolution: TurnResolution?
    if let p1 {
      if p2 == nil {
        try await pick(.playerOne, p1)
      } else {
        state = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: p1)
        ).state
      }
    }
    if let p2 {
      if p1 == nil {
        try await pick(.playerTwo, p2)
      } else {
        let step = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: p2))
        state = step.state
        resolution = step.resolution
      }
    }
    if p1 == nil || p2 == nil {
      let step = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: turnIndex))
      state = step.state
      resolution = step.resolution
    }
    return try await store.resolveTurn(write(try #require(resolution)))
  }

  func write(_ resolution: TurnResolution) throws -> TurnResolutionWrite {
    let continuation: TurnResolutionWrite.Continuation
    if case .finished(let outcome) = state.phase {
      continuation = .finish(
        MatchFinishInput(outcome: outcome, endReason: try #require(state.endReason)))
    } else {
      let limitMs = try #require(state.rules.turnTimeLimitMilliseconds)
      continuation = .nextTurn(
        try #require(
          NextTurnInput(
            state: state, revealMs: revealMs, graceMs: graceMs, turnTimeLimitMs: limitMs)))
    }
    return TurnResolutionWrite(
      matchId: matchId, roomEpoch: epoch, resolution: resolution, p1LatencyMs: nil,
      p2LatencyMs: 1_200, continuation: continuation)
  }

  /// Nine standard turns across three topics with one miss each way, leaving the match tied in
  /// sudden death on turn 9 with player two's pick saved.
  mutating func playIntoSuddenDeath() async throws {
    try await turn(.moderate, .moderate)
    try await turn(.liberal, .liberal)
    try await turn(.liberal, .liberal)
    try await turn(.moderate, .moderate)
    try await turn(.moderate, nil)
    try await turn(.moderate, .moderate)
    try await turn(nil, .moderate)
    try await turn(.conservative, .conservative)
    try await turn(.conservative, .conservative)
    try await pick(.playerTwo, .reactionary)
  }
}

/// Seconds between two stored instants; Postgres keeps microseconds, `Date` is a `Double`.
func seconds(from start: Date, to end: Date, isAbout expected: Double) -> Bool {
  abs(end.timeIntervalSince(start) - expected) < 0.01
}
