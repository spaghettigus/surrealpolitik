import FluentPostgresDriver
import Foundation
import GameCore

public struct PostgresMatchStore: MatchStore {
  public static let notificationChannel = "surrealpolitik_room"

  private let database: @Sendable () -> any Database

  /// `database` is asked for on every operation: pass `{ app.db(.psql) }`. One `Database` value is
  /// bound to one event loop and its pool, so holding on to it would queue every match behind one
  /// connection.
  public init(database: @escaping @Sendable () -> any Database) {
    self.database = database
  }

  // MARK: - W0

  public func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
    let plan = try MatchValidation.plan(input)
    let rules = try StoredValues.json(input.rules)
    let schedule = try StoredValues.json(input.schedule)
    let players = try [
      (1, input.playerOne, StoredValues.json(plan.p1Bases)),
      (2, input.playerTwo, StoredValues.json(plan.p2Bases)),
    ].map { seat, player, bases in
      (seat, player, bases, try player.look.map { try StoredValues.json($0) })
    }

    return try await transaction { sql in
      // Seasons are calendar quarters in UTC, decided by the database clock.
      let season = try await one(
        sql.raw(
          """
          SELECT to_char(q, 'YYYY"-Q"Q') AS id, q AT TIME ZONE 'UTC' AS starts_at,
                 (q + interval '3 months') AT TIME ZONE 'UTC' AS ends_at, now() AS txn_now
          FROM (SELECT date_trunc('quarter', now() AT TIME ZONE 'UTC') AS q) AS quarter
          """))
      let seasonId = try season.decode(column: "id", as: String.self)
      let txnNow = try season.decode(column: "txn_now", as: Date.self)
      try await sql.raw(
        """
        INSERT INTO seasons (id, starts_at, ends_at)
        VALUES (\(bind: seasonId), \(bind: try season.decode(column: "starts_at", as: Date.self)),
                \(bind: try season.decode(column: "ends_at", as: Date.self)))
        ON CONFLICT DO NOTHING
        """
      ).run()

      try await sql.raw(
        """
        INSERT INTO matches (id, season_id, status, owner_instance, rules_version, rules, schedule,
                             reveal_ms, grace_ms, started_at)
        VALUES (\(bind: input.matchId), \(bind: seasonId), 'in_progress',
                \(bind: input.ownerInstance), \(bind: input.rules.version), \(bind: rules)::jsonb,
                \(bind: schedule)::jsonb, \(bind: input.revealMs), \(bind: input.graceMs), now())
        """
      ).run()

      for (seat, player, bases, look) in players {
        do {
          try await sql.raw(
            """
            INSERT INTO match_players (match_id, seat, user_id, is_active, bases, look, elo_before)
            VALUES (\(bind: input.matchId), \(bind: seat), \(bind: player.userId), true,
                    \(bind: bases)::jsonb, \(bind: look)::jsonb, \(bind: player.eloBefore))
            """
          ).run()
        } catch let error as PSQLError where Self.isSeatTaken(error) {
          throw MatchStoreError.userAlreadyInActiveMatch(userId: player.userId)
        }
      }

      let times = try await insertTurn(plan.turn, matchId: input.matchId, epoch: 1, on: sql)
      return CreatedMatchRecord(
        matchId: input.matchId, seasonId: seasonId, roomEpoch: 1, txnNow: txnNow,
        openedAt: times.openedAt, deadlineAt: times.deadlineAt,
        p1Bases: plan.p1Bases, p2Bases: plan.p2Bases)
    }
  }

  private static func isSeatTaken(_ error: PSQLError) -> Bool {
    let constraint = error.serverInfo?[.constraintName]
    return error.serverInfo?[.sqlState] == "23505"
      && (constraint == "match_players_one_active_per_user"
        || constraint == "match_players_distinct_users")
  }

  // MARK: - W1

  public func recordFirstPick(_ write: FirstPickWrite) async throws {
    try await transaction { sql in
      try await fence(matchId: write.matchId, epoch: write.roomEpoch, on: sql)
      let move = write.seat == .playerOne ? "p1_move" : "p2_move"
      let latency = write.seat == .playerOne ? "p1_latency_ms" : "p2_latency_ms"
      let rows = try await sql.raw(
        """
        UPDATE match_turns
        SET \(ident: move) = \(bind: write.move.rawValue), \(ident: latency) = \(bind: write.latencyMs)
        WHERE match_id = \(bind: write.matchId) AND turn_index = \(bind: write.turnIndex)
          AND resolved_at IS NULL AND p1_move IS NULL AND p2_move IS NULL
        RETURNING turn_index
        """
      ).all()
      guard rows.count == 1 else {
        throw MatchStoreError.turnStateConflict(
          "turn \(write.turnIndex) is not open and waiting for its first pick")
      }
    }
  }

  // MARK: - W2

  public func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt {
    try MatchValidation.checkContinuation(write)
    return try await transaction { sql in
      try await fence(matchId: write.matchId, epoch: write.roomEpoch, on: sql)
      let turn = write.resolution
      let p1Move = turn.p1Move?.rawValue
      let p2Move = turn.p2Move?.rawValue
      // A pick already stored must be the one being scored.
      let rows = try await sql.raw(
        """
        UPDATE match_turns SET
          p1_move = \(bind: p1Move)::smallint, p2_move = \(bind: p2Move)::smallint,
          p1_latency_ms = COALESCE(\(bind: write.p1LatencyMs)::integer, p1_latency_ms),
          p2_latency_ms = COALESCE(\(bind: write.p2LatencyMs)::integer, p2_latency_ms),
          resolved_at = now(),
          p1_delta_half_points = \(bind: turn.p1DeltaHalfPoints),
          p2_delta_half_points = \(bind: turn.p2DeltaHalfPoints),
          p1_total_half_points = \(bind: turn.p1TotalHalfPoints),
          p2_total_half_points = \(bind: turn.p2TotalHalfPoints),
          p1_anchor_after = \(bind: turn.p1AnchorAfter.rawValue),
          p2_anchor_after = \(bind: turn.p2AnchorAfter.rawValue)
        WHERE match_id = \(bind: write.matchId) AND turn_index = \(bind: turn.turnIndex)
          AND resolved_at IS NULL
          AND (p1_move IS NULL OR p1_move = \(bind: p1Move)::smallint)
          AND (p2_move IS NULL OR p2_move = \(bind: p2Move)::smallint)
        RETURNING now() AS txn_now
        """
      ).all()
      guard rows.count == 1 else {
        throw MatchStoreError.turnStateConflict(
          "turn \(turn.turnIndex) is not open with these picks")
      }
      let txnNow = try rows[0].decode(column: "txn_now", as: Date.self)

      try await sql.raw(
        """
        UPDATE match_players
        SET half_points = CASE seat WHEN 1 THEN \(bind: turn.p1TotalHalfPoints)::integer
                                    ELSE \(bind: turn.p2TotalHalfPoints)::integer END
        WHERE match_id = \(bind: write.matchId)
        """
      ).run()

      switch write.continuation {
      case .nextTurn(let next):
        let times = try await insertTurn(
          next, matchId: write.matchId, epoch: write.roomEpoch, on: sql)
        return TurnResolutionReceipt(
          txnNow: txnNow, nextOpenedAt: times.openedAt, nextDeadlineAt: times.deadlineAt)
      case .finish(let finish):
        try await self.finish(matchId: write.matchId, finish, on: sql)
        return TurnResolutionReceipt(txnNow: txnNow, nextOpenedAt: nil, nextDeadlineAt: nil)
      }
    }
  }

  // MARK: - W3

  public func recordQuitForfeit(_ write: QuitForfeitWrite) async throws {
    try await transaction { sql in
      try await fence(matchId: write.matchId, epoch: write.roomEpoch, on: sql)
      try await deleteOpenTurn(matchId: write.matchId, on: sql)
      try await finish(
        matchId: write.matchId,
        MatchFinishInput(outcome: .winner(write.quitter.opponent), endReason: .forfeitQuit),
        on: sql)
    }
  }

  // MARK: - Takeover

  public func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult {
    let row = try await sql().raw(
      "SELECT status, room_epoch, rules_version FROM matches WHERE id = \(bind: matchId)"
    ).first()
    guard let row else { throw MatchStoreError.matchNotFound }
    guard try row.decode(column: "status", as: String.self) == "in_progress" else {
      throw MatchStoreError.matchNotInProgress
    }
    // Before anything is decoded: a newer server may store shapes this one cannot read.
    let rulesVersion = try row.decode(column: "rules_version", as: Int.self)
    guard rulesVersion <= RuleSet.currentVersion else {
      throw MatchStoreError.unsupportedRulesVersion(rulesVersion)
    }
    // Read before the attempt, so voiding is refused if another server takes over meanwhile.
    let epoch = try row.decode(column: "room_epoch", as: Int.self)
    do {
      return try await rebuildAsOwner(
        matchId: matchId, newOwnerInstance: newOwnerInstance, resumeWindowMs: resumeWindowMs)
    } catch  where MatchRebuilder.isUnrebuildable(error) {
      try await voidMatch(matchId: matchId, epoch: epoch)
      database().logger.error("Voided match \(matchId): \(String(reflecting: error))")
      throw MatchStoreError.matchVoided
    }
  }

  /// Ends a match that cannot be rebuilt, without a result, and frees both players.
  func voidMatch(matchId: UUID, epoch: Int) async throws {
    try await transaction { sql in
      try await fence(matchId: matchId, epoch: epoch, on: sql)
      try await deleteOpenTurn(matchId: matchId, on: sql)
      try await end(matchId: matchId, outcome: nil, reason: StoredValues.voided, on: sql)
    }
  }

  private func rebuildAsOwner(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult {
    try await transaction { sql in
      // Bumping first takes the row lock, so an in-flight write of the old owner lands before
      // the rows are read, and any later one is fenced out.
      let bumped = try await sql.raw(
        """
        UPDATE matches SET room_epoch = room_epoch + 1, owner_instance = \(bind: newOwnerInstance)
        WHERE id = \(bind: matchId) AND status = 'in_progress'
        RETURNING room_epoch, grace_ms, rules::text AS rules, now() AS txn_now
        """
      ).all()
      // It ended after the caller read it.
      guard let match = bumped.first else { throw MatchStoreError.matchNotInProgress }
      let epoch = try match.decode(column: "room_epoch", as: Int.self)
      let rules = try StoredValues.decode(
        RuleSet.self, from: match.decode(column: "rules", as: String.self))
      guard let limitMs = rules.turnTimeLimitMilliseconds else {
        throw MatchStoreError.invalidStoredData("an online match has no time limit")
      }
      let windowMs = try limitMs + match.decode(column: "grace_ms", as: Int.self)

      let reopened = try await sql.raw(
        """
        UPDATE match_turns SET opened_epoch = \(bind: epoch),
          opened_at = now() + \(bind: resumeWindowMs) * interval '1 millisecond',
          deadline_at = now() + \(bind: resumeWindowMs + windowMs) * interval '1 millisecond'
        WHERE match_id = \(bind: matchId) AND resolved_at IS NULL
        RETURNING opened_at, deadline_at
        """
      ).all()

      let bundle = try await load(matchId: matchId, on: sql)
      let state = try MatchRebuilder.rebuild(from: bundle)
      guard let turn = reopened.first else {
        throw MatchStoreError.invalidStoredData("an in-progress match has no open turn")
      }
      let payload =
        "\(matchId.uuidString.lowercased())|\(epoch)|\(newOwnerInstance.uuidString.lowercased())"
      try await sql.raw(
        "SELECT pg_notify(\(bind: Self.notificationChannel), \(bind: payload))"
      ).run()
      return TakeoverResult(
        bundle: bundle, newEpoch: epoch, rebuiltState: state,
        openTurnOpenedAt: try turn.decode(column: "opened_at", as: Date.self),
        openTurnDeadlineAt: try turn.decode(column: "deadline_at", as: Date.self),
        txnNow: try match.decode(column: "txn_now", as: Date.self))
    }
  }

  // MARK: - Reads

  /// Throws unless Postgres answers.
  public func ping() async throws {
    try await sql().raw("SELECT 1").run()
  }

  public func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
    // One snapshot across the three reads.
    try await transaction { sql in
      try await sql.raw("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ").run()
      return try await load(matchId: matchId, on: sql)
    }
  }

  public func findActiveMatch(for userId: UUID) async throws -> UUID? {
    try await sql().raw(
      "SELECT match_id FROM match_players WHERE user_id = \(bind: userId) AND is_active"
    ).first()?.decode(column: "match_id", as: UUID.self)
  }

  public func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID] {
    try await sql().raw(
      """
      SELECT m.id FROM matches m JOIN match_turns t ON t.match_id = m.id
      WHERE m.status = 'in_progress' AND t.resolved_at IS NULL
        AND t.deadline_at < now() - \(bind: slackSeconds) * interval '1 second'
      ORDER BY t.deadline_at LIMIT \(bind: limit)
      """
    ).all().map { try $0.decode(column: "id", as: UUID.self) }
  }

  public func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
    let row = try await sql().raw(
      """
      SELECT user_id FROM user_sessions
      WHERE token_hash = \(bind: SessionTokenHasher.hash(bearerToken))
        AND revoked_at IS NULL AND expires_at > now()
      """
    ).first()
    return try row.map {
      AuthenticatedUser(userId: try $0.decode(column: "user_id", as: UUID.self))
    }
  }

  public func loadUserRating(userId: UUID) async throws -> Int? {
    try await sql().raw("SELECT current_season_elo FROM users WHERE id = \(bind: userId)")
      .first()?.decode(column: "current_season_elo", as: Int.self)
  }

  // MARK: - Helpers

  private func sql() throws -> any SQLDatabase {
    guard let sql = database() as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
    return sql
  }

  private func transaction<Value: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> Value
  ) async throws -> Value {
    try await database().transaction { transaction in
      guard let sql = transaction as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
      return try await body(sql)
    }
  }

  private func one(_ query: SQLRawBuilder) async throws -> any SQLRow {
    guard let row = try await query.first() else {
      throw MatchStoreError.invalidStoredData("an expected row is missing")
    }
    return row
  }

  private func fence(matchId: UUID, epoch: Int, on sql: any SQLDatabase) async throws {
    let rows = try await sql.raw(
      """
      SELECT 1 FROM matches
      WHERE id = \(bind: matchId) AND room_epoch = \(bind: epoch) AND status = 'in_progress'
      FOR UPDATE
      """
    ).all()
    guard !rows.isEmpty else { throw MatchStoreError.fencedOut }
  }

  private func insertTurn(
    _ turn: NextTurnInput, matchId: UUID, epoch: Int, on sql: any SQLDatabase
  ) async throws -> (openedAt: Date, deadlineAt: Date) {
    let row = try await one(
      sql.raw(
        """
        INSERT INTO match_turns (match_id, turn_index, is_sudden_death, category, prompt_id,
                                 opened_epoch, opened_at, deadline_at)
        VALUES (\(bind: matchId), \(bind: turn.turnIndex), \(bind: turn.isSuddenDeath),
                \(bind: turn.category.rawValue), \(bind: turn.promptId), \(bind: epoch),
                now() + \(bind: turn.revealMs) * interval '1 millisecond',
                now() + \(bind: turn.revealMs + turn.windowMs) * interval '1 millisecond')
        RETURNING opened_at, deadline_at
        """))
    return (
      try row.decode(column: "opened_at", as: Date.self),
      try row.decode(column: "deadline_at", as: Date.self)
    )
  }

  private func deleteOpenTurn(matchId: UUID, on sql: any SQLDatabase) async throws {
    try await sql.raw(
      "DELETE FROM match_turns WHERE match_id = \(bind: matchId) AND resolved_at IS NULL"
    ).run()
  }

  private func finish(
    matchId: UUID, _ finish: MatchFinishInput, on sql: any SQLDatabase
  ) async throws {
    try await end(
      matchId: matchId, outcome: StoredValues.outcome(finish.outcome),
      reason: StoredValues.endReason(finish.endReason), on: sql)
  }

  private func end(
    matchId: UUID, outcome: String?, reason: String, on sql: any SQLDatabase
  ) async throws {
    try await sql.raw(
      """
      UPDATE matches SET status = 'finished', finished_at = now(),
        outcome = \(bind: outcome), end_reason = \(bind: reason)
      WHERE id = \(bind: matchId)
      """
    ).run()
    try await sql.raw(
      "UPDATE match_players SET is_active = false WHERE match_id = \(bind: matchId)"
    ).run()
  }

  private func load(
    matchId: UUID, on sql: any SQLDatabase
  ) async throws -> PersistedMatchBundle {
    let row = try await sql.raw(
      """
      SELECT season_id, status, room_epoch, owner_instance, rules::text AS rules,
             schedule::text AS schedule, reveal_ms, grace_ms, outcome, end_reason
      FROM matches WHERE id = \(bind: matchId)
      """
    ).first()
    guard let row else { throw MatchStoreError.matchNotFound }
    let endReason = try row.decode(column: "end_reason", as: String?.self)
    let status = try StoredValues.status(
      row.decode(column: "status", as: String.self), endReason: endReason)
    let players = try await sql.raw(
      """
      SELECT seat, user_id, is_active, bases::text AS bases, look::text AS look, half_points,
             elo_before
      FROM match_players WHERE match_id = \(bind: matchId) ORDER BY seat
      """
    ).all().map { try player($0, logger: sql.logger) }
    let turns = try await sql.raw(
      "SELECT * FROM match_turns WHERE match_id = \(bind: matchId) ORDER BY turn_index"
    ).all().map(turn)

    return PersistedMatchBundle(
      matchId: matchId,
      seasonId: try row.decode(column: "season_id", as: String.self),
      status: status,
      roomEpoch: try row.decode(column: "room_epoch", as: Int.self),
      ownerInstance: try row.decode(column: "owner_instance", as: UUID.self),
      rules: try StoredValues.decode(
        RuleSet.self, from: row.decode(column: "rules", as: String.self)),
      schedule: try StoredValues.decode(
        TopicSchedule.self, from: row.decode(column: "schedule", as: String.self)),
      revealMs: try row.decode(column: "reveal_ms", as: Int.self),
      graceMs: try row.decode(column: "grace_ms", as: Int.self),
      outcome: try row.decode(column: "outcome", as: String?.self).map {
        try StoredValues.outcome($0)
      },
      endReason: status == .voided ? nil : try endReason.map { try StoredValues.endReason($0) },
      players: players,
      turns: turns)
  }

  private func player(_ row: any SQLRow, logger: Logger) throws -> PersistedMatchPlayer {
    var look: CandidateLook?
    if let text = try row.decode(column: "look", as: String?.self) {
      do {
        look = try StoredValues.decode(CandidateLook.self, from: text)
      } catch {
        // A look is only drawn, so a bad one must not cost the players their match.
        logger.warning("Ignored a stored look: \(String(reflecting: error))")
      }
    }
    return PersistedMatchPlayer(
      seat: try StoredValues.seat(row.decode(column: "seat", as: Int.self)),
      userId: try row.decode(column: "user_id", as: UUID?.self),
      isActive: try row.decode(column: "is_active", as: Bool.self),
      bases: try row.decode(column: "bases", as: String?.self).map {
        try StoredValues.decode(CategoryBaseProfile.self, from: $0)
      },
      look: look,
      halfPoints: try row.decode(column: "half_points", as: Int.self),
      eloBefore: try row.decode(column: "elo_before", as: Int?.self))
  }

  private func turn(_ row: any SQLRow) throws -> PersistedMatchTurn {
    func ideology(_ column: String) throws -> Ideology? {
      try row.decode(column: column, as: Int?.self).map { raw in
        guard let ideology = Ideology(rawValue: raw) else {
          throw MatchStoreError.invalidStoredData("\(column) \(raw)")
        }
        return ideology
      }
    }
    let categoryText = try row.decode(column: "category", as: String.self)
    guard let category = TopicCategory(rawValue: categoryText) else {
      throw MatchStoreError.invalidStoredData("category \(categoryText)")
    }
    var result: PersistedTurnResult?
    if let resolvedAt = try row.decode(column: "resolved_at", as: Date?.self) {
      guard let p1Anchor = try ideology("p1_anchor_after"),
        let p2Anchor = try ideology("p2_anchor_after")
      else { throw MatchStoreError.invalidStoredData("a resolved turn has no anchors") }
      result = PersistedTurnResult(
        resolvedAt: resolvedAt,
        p1DeltaHalfPoints: try row.decode(column: "p1_delta_half_points", as: Int.self),
        p2DeltaHalfPoints: try row.decode(column: "p2_delta_half_points", as: Int.self),
        p1TotalHalfPoints: try row.decode(column: "p1_total_half_points", as: Int.self),
        p2TotalHalfPoints: try row.decode(column: "p2_total_half_points", as: Int.self),
        p1AnchorAfter: p1Anchor,
        p2AnchorAfter: p2Anchor)
    }
    return PersistedMatchTurn(
      turnIndex: try row.decode(column: "turn_index", as: Int.self),
      isSuddenDeath: try row.decode(column: "is_sudden_death", as: Bool.self),
      category: category,
      promptId: try row.decode(column: "prompt_id", as: String?.self),
      openedEpoch: try row.decode(column: "opened_epoch", as: Int.self),
      openedAt: try row.decode(column: "opened_at", as: Date.self),
      deadlineAt: try row.decode(column: "deadline_at", as: Date.self),
      p1Move: try ideology("p1_move"),
      p2Move: try ideology("p2_move"),
      p1LatencyMs: try row.decode(column: "p1_latency_ms", as: Int?.self),
      p2LatencyMs: try row.decode(column: "p2_latency_ms", as: Int?.self),
      result: result)
  }
}
