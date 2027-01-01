import FluentPostgresDriver
import Foundation
import GameCore
import GameWire

public struct PostgresMatchStore: MatchStore {
  public static let notificationChannel = "surrealpolitik_room"

  public static let maxActiveSessionsPerUser = 5
  public static let absoluteSessionLifetimeDays = 180
  public static let basesRetakeCooldownHours = 24

  private let database: @Sendable () -> any Database
  private let reportsDatabase: @Sendable () -> any Database
  let shareBaseURL: String
  private let subjectHMAC: (@Sendable (String) -> Data)?
  private let allowSandboxReceipts: Bool

  /// `database` is asked for on every operation: pass `{ app.db(.psql) }`. One `Database` value is
  /// bound to one event loop and its pool, so holding on to it would queue every match behind one
  /// connection. `reportsDatabase` routes analytics & election standings to `.reports`.
  public init(
    database: @escaping @Sendable () -> any Database,
    reportsDatabase: (@Sendable () -> any Database)? = nil,
    shareBaseURL: String = ServerPublicConfig.fromEnvironment().shareBaseURL,
    subjectHMAC: (@Sendable (String) -> Data)? = nil,
    allowSandboxReceipts: Bool = PassFeatureConfig.allowSandboxFromEnvironment()
  ) {
    self.database = database
    self.reportsDatabase = reportsDatabase ?? database
    self.shareBaseURL = ServerPublicConfig(shareBaseURL: shareBaseURL).shareBaseURL
    self.subjectHMAC = subjectHMAC
    self.allowSandboxReceipts = allowSandboxReceipts
  }

  // MARK: - W0

  public func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
    return try await transaction { sql in
      let season = try await resolveOrCreateCurrentSeason(on: sql)
      try await checkPairingGate(seasonId: season.id, on: sql)

      // Lock human user rows in deterministic order and re-verify username, consent, suspension & fresh Elo.
      let humanIds = [input.playerOne.userId, input.playerTwo.userId].compactMap(\.self)
      var lockedUsers: [UUID: (username: String?, consentVersion: Int?, elo: Int)] = [:]
      var suspendedIds: Set<UUID> = []
      if !humanIds.isEmpty {
        let userRows = try await sql.raw(
          """
          SELECT u.id, u.username, u.bases_consent_version, u.current_season_elo,
                 (us.subject_hmac IS NOT NULL) AS is_suspended
          FROM users u
          LEFT JOIN user_suspensions us
            ON us.subject_hmac = u.apple_sub_hmac
           AND us.lifted_at IS NULL
           AND (us.expires_at IS NULL OR us.expires_at > now())
          WHERE u.id = ANY(\(bind: humanIds)::uuid[])
          ORDER BY u.id
          FOR NO KEY UPDATE OF u
          """
        ).all()
        for row in userRows {
          let id = try row.decode(column: "id", as: UUID.self)
          let username = try row.decode(column: "username", as: String?.self)
          let consentVersion = try row.decode(column: "bases_consent_version", as: Int?.self)
          let elo = try row.decode(column: "current_season_elo", as: Int.self)
          if try row.decode(column: "is_suspended", as: Bool.self) {
            suspendedIds.insert(id)
          }
          lockedUsers[id] = (username, consentVersion, elo)
        }
      }
      for player in [input.playerOne, input.playerTwo] {
        if let userId = player.userId {
          guard player.computerDifficulty == nil else {
            throw MatchStoreError.invalidRules("seat cannot be both human and computer")
          }
          guard let info = lockedUsers[userId] else {
            throw MatchStoreError.accountNotFound
          }
          if suspendedIds.contains(userId) {
            throw MatchStoreError.accountSuspended
          }
          guard let username = info.username, !username.isEmpty else {
            throw MatchStoreError.usernameRequired(userId: userId)
          }
          guard info.consentVersion == GameWire.currentConsentVersion else {
            throw MatchStoreError.consentRequired(userId: userId)
          }
        } else {
          guard player.computerDifficulty != nil else {
            throw MatchStoreError.invalidRules("active seat must have userId or computerDifficulty")
          }
        }
      }

      return try await insertMatchInTransaction(
        input, seasonId: season.id, txnNow: season.txnNow, lockedUsers: lockedUsers, on: sql)
    }
  }

  func insertMatchInTransaction(
    _ input: NewMatchInput,
    seasonId: String,
    txnNow: Date,
    lockedUsers: [UUID: (username: String?, consentVersion: Int?, elo: Int)],
    on sql: any SQLDatabase
  ) async throws -> CreatedMatchRecord {
    let plan = try MatchValidation.plan(input)
    let rules = try StoredValues.json(input.rules)
    let schedule = try StoredValues.json(input.schedule)
    let players = try [
      (1, input.playerOne, StoredValues.json(plan.p1Bases), plan.p1PartyId, plan.p1PartyBases),
      (2, input.playerTwo, StoredValues.json(plan.p2Bases), plan.p2PartyId, plan.p2PartyBases),
    ].map { seat, player, bases, partyId, partyBases in
      (
        seat,
        player,
        bases,
        partyId,
        try partyBases.map { try StoredValues.json($0) },
        try player.look.map { try StoredValues.json($0) },
        try player.stageLook.map { try StoredValues.json($0) }
      )
    }
    let stageHostSeatNumber = input.stageHostSeat.map { StoredValues.number($0) }

    let resolvedOrigin: MatchOrigin =
      input.isComputerMatch ? .computerFallback : input.matchOrigin
    let resolvedContext: PersistedElectionContext =
      input.isComputerMatch ? .computerFallback : input.electionContext
    let resolvedFriendBps =
      resolvedOrigin == .friendMatch ? max(0, min(10_000, input.friendEfficiencyBps)) : 10_000
    let seriesVoteMult = Self.seriesVoteMultBps(
      origin: resolvedOrigin, context: resolvedContext, seriesGame: input.seriesGame)

    var snapshotId = input.standingsSnapshotId
    var p1MultRank = input.p1PartyMultRank
    var p2MultRank = input.p2PartyMultRank
    if !input.isComputerMatch && (p1MultRank == nil || p2MultRank == nil) {
      let latest = try await loadLatestMultiplierRanks(seasonId: seasonId, on: sql)
      if snapshotId == nil { snapshotId = latest.snapshotId }
      if p1MultRank == nil, let p1Party = plan.p1PartyId {
        p1MultRank = latest.ranks[p1Party] ?? 1
      }
      if p2MultRank == nil, let p2Party = plan.p2PartyId {
        p2MultRank = latest.ranks[p2Party] ?? 1
      }
    }

    let orderedMatchPlayers = players.sorted { lhs, rhs in
      (lhs.1.userId?.uuidString ?? "") < (rhs.1.userId?.uuidString ?? "")
    }
    var eligibleByUser: [UUID: Bool] = [:]
    if resolvedOrigin != .friendMatch {
      for (_, player, _, partyId, _, _, _) in orderedMatchPlayers {
        if let userId = player.userId, let partyId {
          let elo = lockedUsers[userId]?.elo ?? Elo.start
          eligibleByUser[userId] = try await enforceAndBindMatchPartyAffiliation(
            seasonId: seasonId, userId: userId, partyId: partyId, elo: elo, on: sql)
        }
      }
    }

    try await sql.raw(
      """
      INSERT INTO matches (id, season_id, status, owner_instance, rules_version, rules, schedule,
                           reveal_ms, grace_ms, stage_host_seat, series_id, series_game,
                           stakes_multiplier, is_computer_match, match_origin, election_context,
                           series_vote_mult_bps, friend_efficiency_bps, standings_snapshot_id,
                           started_at)
      VALUES (\(bind: input.matchId), \(bind: seasonId), 'in_progress',
              \(bind: input.ownerInstance), \(bind: input.rules.version), \(bind: rules)::jsonb,
              \(bind: schedule)::jsonb, \(bind: input.revealMs), \(bind: input.graceMs),
              \(bind: stageHostSeatNumber), \(bind: input.seriesId), \(bind: Int16(input.seriesGame)),
              \(bind: Int16(input.stakesMultiplier)), \(bind: input.isComputerMatch),
              \(bind: Int16(resolvedOrigin.rawValue)), \(bind: Int16(resolvedContext.rawValue)),
              \(bind: seriesVoteMult), \(bind: resolvedFriendBps), \(bind: snapshotId),
              now())
      """
    ).run()

    let initialHalfPoints =
      input.rules.usePollTugOfWar ? input.rules.startingPollHalfPoints : 0

    for (seat, player, bases, partyId, partyBases, look, stageLook) in players {
      let eloBefore = player.userId.flatMap { lockedUsers[$0]?.elo }
      let difficultyRaw = player.computerDifficulty?.rawValue
      let seatMultRank: Int16? =
        if input.isComputerMatch {
          nil
        } else {
          (seat == 1 ? p1MultRank : p2MultRank).map { Int16(max(1, min(8, $0))) }
        }
      do {
        try await sql.raw(
          """
          INSERT INTO match_players (
            match_id, seat, user_id, computer_difficulty, is_active, bases, party_id, party_bases,
            look, stage_look, half_points, elo_before, party_mult_rank_at_match
          )
          VALUES (
            \(bind: input.matchId), \(bind: seat), \(bind: player.userId), \(bind: difficultyRaw), true,
            \(bind: bases)::jsonb, \(bind: partyId), \(bind: partyBases)::jsonb,
            \(bind: look)::jsonb, \(bind: stageLook)::jsonb, \(bind: initialHalfPoints),
            \(bind: eloBefore), \(bind: seatMultRank)
          )
          """
        ).run()
      } catch let error as PSQLError where Self.isSeatTaken(error) {
        if let userId = player.userId {
          throw MatchStoreError.userAlreadyInActiveMatch(userId: userId)
        }
        throw error
      }
    }

    var p1CaucusRank: Int?
    var p2CaucusRank: Int?
    if resolvedContext == .partyPrimary, let sharedParty = plan.p1PartyId {
      if let p1Id = input.playerOne.userId {
        p1CaucusRank = try await loadCaucusRank(
          seasonId: seasonId, partyId: sharedParty, userId: p1Id, on: sql)
      }
      if let p2Id = input.playerTwo.userId {
        p2CaucusRank = try await loadCaucusRank(
          seasonId: seasonId, partyId: sharedParty, userId: p2Id, on: sql)
      }
    }

    let p1PriorSeriesNet: Int
    let p2PriorSeriesNet: Int
    if let seriesId = input.seriesId, resolvedOrigin == .publicQueue, input.seriesGame > 1 {
      p1PriorSeriesNet =
        if let p1Id = input.playerOne.userId {
          try await loadPriorSeriesNetVotes(seriesId: seriesId, userId: p1Id, on: sql)
        } else { 0 }
      p2PriorSeriesNet =
        if let p2Id = input.playerTwo.userId {
          try await loadPriorSeriesNetVotes(seriesId: seriesId, userId: p2Id, on: sql)
        } else { 0 }
    } else {
      p1PriorSeriesNet = 0
      p2PriorSeriesNet = 0
    }

    let isRatedForBanner: Bool
    if resolvedOrigin == .publicQueue,
      let p1Id = input.playerOne.userId,
      let p2Id = input.playerTwo.userId
    {
      let priorSeries = try await countPriorRatedSeriesLast24h(
        between: p1Id, and: p2Id, excludingSeriesId: input.seriesId,
        excludingMatchId: input.matchId, on: sql)
      isRatedForBanner = (priorSeries == 0)
    } else {
      isRatedForBanner = true
    }
    let p1ElectorallyEligible = input.playerOne.userId.flatMap { eligibleByUser[$0] } ?? true
    let p2ElectorallyEligible = input.playerTwo.userId.flatMap { eligibleByUser[$0] } ?? true

    let p1Banner = Self.buildElectionBanner(
      yourPartyId: plan.p1PartyId,
      opponentPartyId: plan.p2PartyId,
      yourPartyRank: p1MultRank ?? 1,
      opponentPartyRank: p2MultRank ?? 1,
      yourCaucusRank: p1CaucusRank,
      opponentCaucusRank: p2CaucusRank,
      origin: resolvedOrigin,
      context: resolvedContext,
      seriesGame: input.seriesGame,
      friendEfficiencyBps: resolvedFriendBps,
      priorSeriesNetVotes: p1PriorSeriesNet,
      isRated: isRatedForBanner && p1ElectorallyEligible
    )
    let p2Banner = Self.buildElectionBanner(
      yourPartyId: plan.p2PartyId,
      opponentPartyId: plan.p1PartyId,
      yourPartyRank: p2MultRank ?? 1,
      opponentPartyRank: p1MultRank ?? 1,
      yourCaucusRank: p2CaucusRank,
      opponentCaucusRank: p1CaucusRank,
      origin: resolvedOrigin,
      context: resolvedContext,
      seriesGame: input.seriesGame,
      friendEfficiencyBps: resolvedFriendBps,
      priorSeriesNetVotes: p2PriorSeriesNet,
      isRated: isRatedForBanner && p2ElectorallyEligible
    )

    let times = try await insertTurn(plan.turn, matchId: input.matchId, epoch: 1, on: sql)
    return CreatedMatchRecord(
      matchId: input.matchId, seasonId: seasonId, roomEpoch: 1, txnNow: txnNow,
      openedAt: times.openedAt, deadlineAt: times.deadlineAt,
      p1Bases: plan.p1Bases, p2Bases: plan.p2Bases,
      p1PartyId: plan.p1PartyId, p2PartyId: plan.p2PartyId,
      p1PartyBases: plan.p1PartyBases, p2PartyBases: plan.p2PartyBases,
      p1ElectionBanner: p1Banner, p2ElectionBanner: p2Banner)
  }

  /// Holds the current season against the rollover until this match is committed, and refuses the
  /// match while an ended season is unreset or this one already is.
  func checkPairingGate(seasonId: String, on sql: any SQLDatabase) async throws {
    try await sql.raw("SELECT 1 FROM seasons WHERE id = \(bind: seasonId) FOR KEY SHARE").run()
    let gate = try await one(
      sql.raw(
        """
        SELECT EXISTS (
          SELECT 1 FROM seasons
          WHERE (id = \(bind: seasonId) AND reset_completed_at IS NOT NULL)
             OR (ends_at <= now() AND reset_completed_at IS NULL)
        ) AS is_rolling_over
        """))
    guard try !gate.decode(column: "is_rolling_over", as: Bool.self) else {
      throw MatchStoreError.seasonRollingOver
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
          p1_is_auto_pick = \(bind: turn.p1IsAutoPick),
          p2_is_auto_pick = \(bind: turn.p2IsAutoPick),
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
        let changes = try await self.finish(matchId: write.matchId, finish, on: sql)
        return TurnResolutionReceipt(
          txnNow: txnNow, nextOpenedAt: nil, nextDeadlineAt: nil, ratingChanges: changes)
      }
    }
  }

  // MARK: - W3

  @discardableResult
  public func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges? {
    try await transaction { sql in
      try await fence(matchId: write.matchId, epoch: write.roomEpoch, on: sql)
      try await deleteOpenTurn(matchId: write.matchId, on: sql)
      return try await finish(
        matchId: write.matchId,
        MatchFinishInput(outcome: .winner(write.quitter.opponent), endReason: .forfeitQuit),
        on: sql)
    }
  }

  // MARK: - Season rollover

  public func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome {
    try await transaction { sql in
      // Waits for any match being created in this season, and for a rollover already running.
      let claimed = try await sql.raw(
        """
        SELECT id FROM seasons
        WHERE ends_at <= now() AND reset_completed_at IS NULL
        ORDER BY ends_at
        LIMIT 1
        FOR UPDATE
        """
      ).first()
      guard let claimed else { return .nothingToDo }
      let seasonId = try claimed.decode(column: "id", as: String.self)

      let active = try await one(
        sql.raw(
          """
          SELECT count(*) AS remaining FROM matches
          WHERE season_id = \(bind: seasonId) AND status = 'in_progress'
          """))
      let remaining = try active.decode(column: "remaining", as: Int.self)
      guard remaining == 0 else {
        return .waitingOnMatches(seasonId: seasonId, remaining: remaining)
      }

      // Holds off deletions and profile edits, in the order match finishes lock users.
      try await sql.raw(
        """
        WITH locked AS (SELECT id FROM users ORDER BY id FOR NO KEY UPDATE)
        SELECT count(*) AS locked_count FROM locked
        """
      ).run()

      let ranked = try await sql.raw(
        """
        WITH played AS (
          SELECT mp.user_id,
                 (array_agg(mp.look ORDER BY m.finished_at DESC, m.id))[1] AS look,
                 (array_agg(mp.stage_look ORDER BY m.finished_at DESC, m.id))[1] AS stage_look,
                 (array_agg(mp.party_id ORDER BY m.finished_at DESC, m.id)
                    FILTER (WHERE m.match_origin <> 1))[1] AS party_id
          FROM matches m
          JOIN match_players mp ON mp.match_id = m.id
          WHERE m.season_id = \(bind: seasonId)
            AND m.status = 'finished'
            AND m.is_computer_match = false
            AND m.end_reason <> 'double_forfeit'
            AND mp.user_id IS NOT NULL
            AND mp.computer_difficulty IS NULL
            AND mp.elo_after IS NOT NULL
          GROUP BY mp.user_id
          HAVING (
            count(*) FILTER (WHERE m.match_origin = 0)
            + LEAST(count(*) FILTER (WHERE m.match_origin = 1 AND m.friend_efficiency_bps > 0), 2)
          ) >= \(bind: minimumMatches)
            AND (
              \(bind: minimumMatches) < 5
              OR count(*) FILTER (WHERE m.match_origin = 0) >= 3
            )
        ), ranked AS (
          SELECT u.id, u.current_season_elo, p.look, p.stage_look,
                 CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion))
                   THEN COALESCE(u.party_id, p.party_id)
                 END AS party_id,
                 row_number() OVER (
                   ORDER BY u.current_season_elo DESC, u.lifetime_best_elo DESC, u.id
                 ) AS rank
          FROM users u
          JOIN played p ON p.user_id = u.id
        )
        INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look, party_id)
        SELECT \(bind: seasonId), rank, id, current_season_elo, look, stage_look, party_id
        FROM ranked
        WHERE rank <= 100
        RETURNING rank
        """
      ).all()

      try await sql.raw(
        """
        INSERT INTO user_badges (user_id, season_id, badge, awarded_at)
        SELECT user_id, season_id,
               CASE WHEN rank = 1 THEN 'season_champion'
                    WHEN rank <= 3 THEN 'season_podium'
                    ELSE 'season_top_ten' END,
               now()
        FROM seasonal_hall_of_fame
        WHERE season_id = \(bind: seasonId) AND rank <= 10
        """
      ).run()

      try await coronateSeasonElection(seasonId: seasonId, on: sql)

      try await sql.raw(
        """
        UPDATE users
        SET current_season_elo = 1200 + (current_season_elo - 1200) / 2,
            season_computer_net_gain = 0,
            season_human_matches = 0,
            season_human_wins = 0,
            updated_at = now()
        WHERE current_season_elo <> 1200
           OR season_computer_net_gain <> 0
           OR season_human_matches <> 0
           OR season_human_wins <> 0
        """
      ).run()
      try await sql.raw(
        "UPDATE seasons SET reset_completed_at = now() WHERE id = \(bind: seasonId)"
      ).run()
      return .completed(seasonId: seasonId, rankedCount: ranked.count)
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

  // MARK: - Deploys

  public func claimDeployGeneration() async throws -> Int64 {
    try await transaction { sql in
      let row = try await one(
        sql.raw("SELECT nextval('server_deploy_generation') AS generation"))
      let generation = try row.decode(column: "generation", as: Int64.self)
      try await sql.raw(
        "SELECT pg_notify(\(bind: Self.notificationChannel), \(bind: "deploy|\(generation)"))"
      ).run()
      return generation
    }
  }

  public func currentDeployGeneration() async throws -> Int64 {
    let row = try await one(
      sql().raw(
        """
        SELECT CASE WHEN is_called THEN last_value ELSE 0 END AS generation
        FROM server_deploy_generation
        """))
    return try row.decode(column: "generation", as: Int64.self)
  }

  // MARK: - Reads

  /// Throws unless Postgres answers.
  public func ping() async throws {
    try await sql().raw("SELECT 1").run()
  }

  public func verifySchemaReady() async throws {
    let row = try await one(
      sql().raw(
        """
        SELECT
          (to_regclass('public.user_suspensions') IS NOT NULL) AS has_suspensions,
          (to_regclass('public.pass_claimed_rewards') IS NOT NULL) AS has_pass_claims,
          (to_regclass('public.user_item_mastery') IS NOT NULL) AS has_item_mastery,
          EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name = 'apple_revocations'
              AND column_name = 'dead_lettered_at'
          ) AS has_dead_letter,
          EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name = 'users'
              AND column_name = 'bases_json'
          ) AS has_user_bases
        """
      ))
    let hasSuspensions = try row.decode(column: "has_suspensions", as: Bool.self)
    let hasPassClaims = try row.decode(column: "has_pass_claims", as: Bool.self)
    let hasItemMastery = try row.decode(column: "has_item_mastery", as: Bool.self)
    let hasDeadLetter = try row.decode(column: "has_dead_letter", as: Bool.self)
    let hasUserBases = try row.decode(column: "has_user_bases", as: Bool.self)
    guard hasSuspensions && hasDeadLetter && hasUserBases else {
      throw MatchStoreError.schemaNotReady("M20PreStoreSecurityAndHardening has not been applied")
    }
    guard hasPassClaims && hasItemMastery else {
      throw MatchStoreError.schemaNotReady("M21PassClaimsAndMastery has not been applied")
    }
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
    let tokenHash = SessionTokenHasher.hash(bearerToken)
    let row = try await sql().raw(
      """
      SELECT s.id, s.user_id,
             (s.expires_at < LEAST(
               now() + interval '89 days',
               COALESCE(s.absolute_expires_at, s.created_at + interval '180 days')
             )) AS should_slide,
             (us.subject_hmac IS NOT NULL) AS is_suspended
      FROM user_sessions s
      JOIN users u ON u.id = s.user_id
      LEFT JOIN user_suspensions us
        ON us.subject_hmac = u.apple_sub_hmac
       AND us.lifted_at IS NULL
       AND (us.expires_at IS NULL OR us.expires_at > now())
      WHERE s.token_hash = \(bind: tokenHash)
        AND s.revoked_at IS NULL
        AND s.expires_at > now()
        AND COALESCE(s.absolute_expires_at, s.created_at + interval '180 days') > now()
      """
    ).first()
    guard let row else { return nil }
    if try row.decode(column: "is_suspended", as: Bool.self) {
      throw MatchStoreError.accountSuspended
    }
    let sessionId = try row.decode(column: "id", as: UUID.self)
    let userId = try row.decode(column: "user_id", as: UUID.self)
    if try row.decode(column: "should_slide", as: Bool.self) {
      try await sql().raw(
        """
        UPDATE user_sessions
        SET expires_at = LEAST(
          now() + interval '90 days',
          COALESCE(absolute_expires_at, created_at + interval '180 days')
        )
        WHERE id = \(bind: sessionId)
          AND revoked_at IS NULL
          AND expires_at < LEAST(
            now() + interval '89 days',
            COALESCE(absolute_expires_at, created_at + interval '180 days')
          )
        """
      ).run()
    }
    return AuthenticatedUser(userId: userId, sessionTokenHash: tokenHash)
  }

  public func isSessionActive(tokenHash: Data) async throws -> Bool {
    let row = try await sql().raw(
      """
      SELECT (us.subject_hmac IS NOT NULL) AS is_suspended
      FROM user_sessions s
      JOIN users u ON u.id = s.user_id
      LEFT JOIN user_suspensions us
        ON us.subject_hmac = u.apple_sub_hmac
       AND us.lifted_at IS NULL
       AND (us.expires_at IS NULL OR us.expires_at > now())
      WHERE s.token_hash = \(bind: tokenHash)
        AND s.revoked_at IS NULL
        AND s.expires_at > now()
        AND COALESCE(s.absolute_expires_at, s.created_at + interval '180 days') > now()
      """
    ).first()
    guard let row else { return false }
    let suspended = try row.decode(column: "is_suspended", as: Bool.self)
    return !suspended
  }

  public func loadUserRating(userId: UUID) async throws -> Int? {
    try await sql().raw("SELECT current_season_elo FROM users WHERE id = \(bind: userId)")
      .first()?.decode(column: "current_season_elo", as: Int.self)
  }

  public func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo? {
    let db = try sql()
    guard
      let row = try await db.raw(
        """
        SELECT username, bases_consent_version, bases_consent_at, current_season_elo,
               season_computer_net_gain,
               CASE
                 WHEN queue_cooldown_until > now()
                 THEN GREATEST(1, CEIL(EXTRACT(EPOCH FROM (queue_cooldown_until - now()))))::integer
                 ELSE NULL
               END AS cooldown_remaining_seconds
        FROM users WHERE id = \(bind: userId)
        """
      ).first()
    else { return nil }
    let blockRows = try await db.raw(
      """
      SELECT blocked_user_id AS other_id FROM player_blocks WHERE blocker_user_id = \(bind: userId)
      UNION
      SELECT blocker_user_id AS other_id FROM player_blocks WHERE blocked_user_id = \(bind: userId)
      """
    ).all()
    let blockedIds = Set(try blockRows.map { try $0.decode(column: "other_id", as: UUID.self) })
    let seasonRow = try await db.raw(
      """
      SELECT to_char(date_trunc('quarter', now() AT TIME ZONE 'UTC'), 'YYYY"-Q"Q') AS season_id
      """
    ).first()
    let currentSeasonId = try seasonRow?.decode(column: "season_id", as: String.self)
    var activeSeasonPartyId: String?
    var requiresExplicitPartySelection = false
    if let currentSeasonId {
      let affRow = try await db.raw(
        """
        SELECT spa.current_party_id,
               COALESCE(spsl.had_prior_affiliation, false) AS had_prior_affiliation
        FROM (SELECT 1) AS dummy
        LEFT JOIN season_party_affiliations spa
          ON spa.season_id = \(bind: currentSeasonId) AND spa.user_id = \(bind: userId)
        LEFT JOIN season_party_switch_ledger spsl
          ON spsl.season_id = \(bind: currentSeasonId) AND spsl.user_id = \(bind: userId)
        """
      ).first()
      activeSeasonPartyId = try affRow?.decode(column: "current_party_id", as: String?.self)
      let hadPrior = try affRow?.decode(column: "had_prior_affiliation", as: Bool?.self) ?? false
      requiresExplicitPartySelection = (activeSeasonPartyId == nil && hadPrior)
    }
    return UserQueueInfo(
      username: try row.decode(column: "username", as: String?.self),
      consentVersion: try row.decode(column: "bases_consent_version", as: Int?.self),
      consentAt: try row.decode(column: "bases_consent_at", as: Date?.self),
      rating: try row.decode(column: "current_season_elo", as: Int.self),
      seasonComputerNetGain: try row.decode(column: "season_computer_net_gain", as: Int.self),
      cooldownRemainingSeconds: try row.decode(
        column: "cooldown_remaining_seconds", as: Int?.self),
      blockedUserIds: blockedIds,
      activeSeasonPartyId: activeSeasonPartyId,
      requiresExplicitPartySelection: requiresExplicitPartySelection)
  }

  // MARK: - Auth & Account

  public func storeAuthNonce(hash: Data, ttlSeconds: Int) async throws -> Date {
    let row = try await one(
      sql().raw(
        """
        INSERT INTO auth_nonces (nonce_hash, expires_at, created_at)
        VALUES (\(bind: hash), now() + \(bind: ttlSeconds) * interval '1 second', now())
        RETURNING expires_at
        """))
    return try row.decode(column: "expires_at", as: Date.self)
  }

  public func consumeAuthNonce(hash: Data) async throws -> Bool {
    let rows = try await sql().raw(
      """
      DELETE FROM auth_nonces
      WHERE nonce_hash = \(bind: hash) AND expires_at > now()
      RETURNING 1 AS consumed
      """
    ).all()
    return !rows.isEmpty
  }

  @discardableResult
  public func purgeExpiredAuthNonces() async throws -> Int {
    let rows = try await sql().raw(
      """
      DELETE FROM auth_nonces
      WHERE expires_at <= now()
      RETURNING 1 AS deleted
      """
    ).all()
    return rows.count
  }

  public func signInWithApple(
    appleSub: String,
    appleSubHMAC: Data?,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    sessionTokenHash: Data,
    sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult {
    try await transaction { sql in
      if let appleSubHMAC {
        let suspended =
          try await sql.raw(
            """
            SELECT 1 FROM user_suspensions
            WHERE subject_hmac = \(bind: appleSubHMAC)
              AND lifted_at IS NULL
              AND (expires_at IS NULL OR expires_at > now())
            """
          ).first() != nil
        if suspended {
          throw MatchStoreError.accountSuspended
        }
      }

      let userRow = try await one(
        sql.raw(
          """
          INSERT INTO users (id, apple_sub, apple_sub_hmac, apple_refresh_token_enc,
                             apple_token_key_version, created_at, updated_at)
          VALUES (\(bind: UUID()), \(bind: appleSub), \(bind: appleSubHMAC),
                  \(bind: encryptedRefreshToken), \(bind: tokenKeyVersion), now(), now())
          ON CONFLICT (apple_sub) WHERE apple_sub IS NOT NULL
          DO UPDATE SET
            apple_sub_hmac = COALESCE(EXCLUDED.apple_sub_hmac, users.apple_sub_hmac),
            apple_refresh_token_enc = EXCLUDED.apple_refresh_token_enc,
            apple_token_key_version = EXCLUDED.apple_token_key_version,
            updated_at = now()
          RETURNING id, apple_sub_hmac
          """))
      let userId = try userRow.decode(column: "id", as: UUID.self)
      let storedHMAC = try userRow.decode(column: "apple_sub_hmac", as: Data?.self)
      if let hmacToCheck = appleSubHMAC ?? storedHMAC {
        let suspended =
          try await sql.raw(
            """
            SELECT 1 FROM user_suspensions
            WHERE subject_hmac = \(bind: hmacToCheck)
              AND lifted_at IS NULL
              AND (expires_at IS NULL OR expires_at > now())
            """
          ).first() != nil
        if suspended {
          throw MatchStoreError.accountSuspended
        }
      }

      // Opportunistically clean expired sessions for this user and enforce active session cap.
      try await sql.raw(
        """
        DELETE FROM user_sessions
        WHERE user_id = \(bind: userId)
          AND (expires_at <= now()
               OR COALESCE(absolute_expires_at, created_at + interval '180 days') <= now()
               OR (revoked_at IS NOT NULL AND revoked_at < now() - interval '7 days'))
        """
      ).run()

      let sessionId = UUID()
      let sessionRow = try await one(
        sql.raw(
          """
          INSERT INTO user_sessions (
            id, user_id, token_hash, created_at, expires_at, absolute_expires_at
          )
          VALUES (
            \(bind: sessionId), \(bind: userId), \(bind: sessionTokenHash), now(),
            now() + \(bind: sessionLifetimeDays) * interval '1 day',
            now() + \(bind: Self.absoluteSessionLifetimeDays) * interval '1 day'
          )
          RETURNING expires_at
          """))
      let expiresAt = try sessionRow.decode(column: "expires_at", as: Date.self)

      // Cap active sessions per user to the 5 newest.
      try await sql.raw(
        """
        UPDATE user_sessions
        SET revoked_at = now()
        WHERE id IN (
          SELECT id FROM user_sessions
          WHERE user_id = \(bind: userId)
            AND revoked_at IS NULL
            AND expires_at > now()
          ORDER BY created_at DESC, id DESC
          OFFSET \(bind: Self.maxActiveSessionsPerUser)
        )
        """
      ).run()

      return AppleSignInResult(userId: userId, expiresAt: expiresAt)
    }
  }

  public func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool {
    try await sql().raw(
      """
      SELECT 1 FROM user_suspensions
      WHERE subject_hmac = \(bind: subjectHMAC)
        AND lifted_at IS NULL
        AND (expires_at IS NULL OR expires_at > now())
      """
    ).first() != nil
  }

  public func isUserSuspended(userId: UUID) async throws -> Bool {
    try await sql().raw(
      """
      SELECT 1
      FROM users u
      JOIN user_suspensions us ON us.subject_hmac = u.apple_sub_hmac
      WHERE u.id = \(bind: userId)
        AND us.lifted_at IS NULL
        AND (us.expires_at IS NULL OR us.expires_at > now())
      """
    ).first() != nil
  }

  @discardableResult
  public func backfillMissingAppleSubHMACs(
    computeHMAC: @escaping @Sendable (String) -> Data
  ) async throws -> Int {
    let rows = try await sql().raw(
      """
      SELECT id, apple_sub
      FROM users
      WHERE apple_sub IS NOT NULL AND apple_sub_hmac IS NULL
      """
    ).all()
    guard !rows.isEmpty else { return 0 }
    var updated = 0
    for row in rows {
      let id = try row.decode(column: "id", as: UUID.self)
      let sub = try row.decode(column: "apple_sub", as: String.self)
      let hmac = computeHMAC(sub)
      try await sql().raw(
        """
        UPDATE users
        SET apple_sub_hmac = \(bind: hmac), updated_at = now()
        WHERE id = \(bind: id) AND apple_sub_hmac IS NULL
        """
      ).run()
      updated += 1
    }
    return updated
  }

  public func findSubjectHMAC(forUserId userId: UUID) async throws -> Data? {
    guard
      let row = try await sql().raw(
        "SELECT apple_sub, apple_sub_hmac FROM users WHERE id = \(bind: userId)"
      ).first()
    else { return nil }
    if let existing = try row.decode(column: "apple_sub_hmac", as: Data?.self) {
      return existing
    }
    if let appleSub = try row.decode(column: "apple_sub", as: String?.self),
      let compute = subjectHMAC
    {
      let computed = compute(appleSub)
      try await sql().raw(
        """
        UPDATE users
        SET apple_sub_hmac = \(bind: computed), updated_at = now()
        WHERE id = \(bind: userId) AND apple_sub_hmac IS NULL
        """
      ).run()
      return computed
    }
    return nil
  }

  public func suspendSubject(subjectHMAC: Data, reason: String, expiresAt: Date?) async throws {
    try await transaction { sql in
      try await sql.raw(
        """
        INSERT INTO user_suspensions (subject_hmac, reason, suspended_at, expires_at, lifted_at)
        VALUES (\(bind: subjectHMAC), \(bind: reason), now(), \(bind: expiresAt), NULL)
        ON CONFLICT (subject_hmac) DO UPDATE
        SET reason = EXCLUDED.reason,
            suspended_at = now(),
            expires_at = EXCLUDED.expires_at,
            lifted_at = NULL
        """
      ).run()

      // Revoke all active sessions for any user carrying this subject HMAC and broadcast
      // immediate eviction (`suspend|<userId>`) to all listening server instances.
      let affectedUsers = try await sql.raw(
        """
        SELECT id FROM users WHERE apple_sub_hmac = \(bind: subjectHMAC)
        """
      ).all().map { try $0.decode(column: "id", as: UUID.self) }

      for uid in affectedUsers {
        try await sql.raw(
          """
          UPDATE user_sessions
          SET revoked_at = now()
          WHERE user_id = \(bind: uid) AND revoked_at IS NULL
          """
        ).run()
        try await sql.raw(
          "SELECT pg_notify(\(bind: Self.notificationChannel), \(bind: "suspend|\(uid.uuidString)"))"
        ).run()
      }
    }
  }

  @discardableResult
  public func unsuspendSubject(subjectHMAC: Data) async throws -> Bool {
    let rows = try await sql().raw(
      """
      UPDATE user_suspensions
      SET lifted_at = now()
      WHERE subject_hmac = \(bind: subjectHMAC) AND lifted_at IS NULL
      RETURNING 1 AS lifted
      """
    ).all()
    return !rows.isEmpty
  }

  public func listPlayerReports(limit: Int) async throws -> [ModerationReportRecord] {
    let safeLimit = min(max(1, limit), 500)
    let rows = try await sql().raw(
      """
      SELECT r.id, r.reporter_user_id, r.reported_user_id,
             COALESCE(r.reported_username_snapshot, u.username) AS username_snap,
             COALESCE(r.reported_subject_hmac, u.apple_sub_hmac) AS subject_hmac,
             r.reason, r.details, r.created_at, r.anonymized_at
      FROM player_reports r
      LEFT JOIN users u ON u.id = r.reported_user_id
      ORDER BY r.created_at DESC
      LIMIT \(bind: safeLimit)
      """
    ).all()
    return try rows.map { row in
      let hmacData = try row.decode(column: "subject_hmac", as: Data?.self)
      let hmacHex = hmacData?.map { String(format: "%02x", $0) }.joined()
      return ModerationReportRecord(
        id: try row.decode(column: "id", as: UUID.self),
        reporterUserId: try row.decode(column: "reporter_user_id", as: UUID?.self),
        reportedUserId: try row.decode(column: "reported_user_id", as: UUID?.self),
        reportedUsernameSnapshot: try row.decode(column: "username_snap", as: String?.self),
        reportedSubjectHMACHex: hmacHex,
        reason: try row.decode(column: "reason", as: String.self),
        details: try row.decode(column: "details", as: String?.self),
        createdAt: try row.decode(column: "created_at", as: Date.self),
        anonymizedAt: try row.decode(column: "anonymized_at", as: Date?.self)
      )
    }
  }

  @discardableResult
  public func purgeExpiredSessions() async throws -> Int {
    let rows = try await sql().raw(
      """
      DELETE FROM user_sessions
      WHERE expires_at <= now()
         OR COALESCE(absolute_expires_at, created_at + interval '180 days') <= now()
         OR (revoked_at IS NOT NULL AND revoked_at < now() - interval '7 days')
      RETURNING 1 AS deleted
      """
    ).all()
    // Enforce 90-day retention cap on anonymized post-deletion player reports.
    try await sql().raw(
      """
      DELETE FROM player_reports
      WHERE anonymized_at IS NOT NULL
        AND anonymized_at < now() - interval '90 days'
      """
    ).run()
    return rows.count
  }

  public func updateAccountBases(
    userId: UUID, bases: CategoryBaseProfile
  ) async throws -> AccountProfile {
    let basesJSON = try StoredValues.json(bases)
    return try await transaction { sql in
      guard
        let row = try await sql.raw(
          """
          SELECT bases_consent_version, bases_json::text AS bases_json, bases_updated_at,
                 (bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour') AS next_update_at,
                 (bases_updated_at IS NOT NULL
                   AND bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour' > now()) AS in_cooldown
          FROM users
          WHERE id = \(bind: userId)
          FOR UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      let consent = try row.decode(column: "bases_consent_version", as: Int?.self)
      guard consent == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: userId)
      }
      // Idempotent no-op when submitted bases match stored bases (no cooldown penalty).
      if let existingText = try row.decode(column: "bases_json", as: String?.self),
        let existing = try? StoredValues.decode(CategoryBaseProfile.self, from: existingText),
        existing == bases
      {
        guard let profile = try await loadAccountProfile(userId: userId, on: sql) else {
          throw MatchStoreError.accountNotFound
        }
        return profile
      }
      let inCooldown = try row.decode(column: "in_cooldown", as: Bool.self)
      if inCooldown, let retryAfter = try row.decode(column: "next_update_at", as: Date?.self) {
        throw MatchStoreError.basesCooldown(retryAfter: retryAfter)
      }
      try await sql.raw(
        """
        UPDATE users
        SET bases_json = \(bind: basesJSON)::jsonb,
            bases_updated_at = now(),
            updated_at = now()
        WHERE id = \(bind: userId)
        """
      ).run()
      guard let profile = try await loadAccountProfile(userId: userId, on: sql) else {
        throw MatchStoreError.accountNotFound
      }
      return profile
    }
  }

  public func loadOrBindUserBases(
    userId: UUID, candidateBases: CategoryBaseProfile
  ) async throws -> CategoryBaseProfile {
    let candidateJSON = try StoredValues.json(candidateBases)
    return try await transaction { sql in
      guard
        let row = try await sql.raw(
          """
          SELECT bases_consent_version, bases_json::text AS bases_json,
                 (bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour') AS next_update_at,
                 (bases_updated_at IS NOT NULL
                   AND bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour' > now()) AS in_cooldown
          FROM users
          WHERE id = \(bind: userId)
          FOR NO KEY UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      let consent = try row.decode(column: "bases_consent_version", as: Int?.self)
      guard consent == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: userId)
      }
      if let existingText = try row.decode(column: "bases_json", as: String?.self),
        let decoded = try? StoredValues.decode(CategoryBaseProfile.self, from: existingText),
        TopicCategory.allCases.allSatisfy({ decoded.bases[$0] != nil })
      {
        return decoded
      }
      // Enforce the 24h retake cooldown even when `bases_json` was cleared via consent withdrawal,
      // so withdraw -> re-consent cannot bypass the retake cooldown.
      let inCooldown = try row.decode(column: "in_cooldown", as: Bool.self)
      if inCooldown, let retryAfter = try row.decode(column: "next_update_at", as: Date?.self) {
        throw MatchStoreError.basesCooldown(retryAfter: retryAfter)
      }
      try await sql.raw(
        """
        UPDATE users
        SET bases_json = \(bind: candidateJSON)::jsonb,
            bases_updated_at = now(),
            updated_at = now()
        WHERE id = \(bind: userId)
        """
      ).run()
      return candidateBases
    }
  }

  public func revokeSession(bearerToken: String) async throws {
    try await sql().raw(
      """
      UPDATE user_sessions
      SET revoked_at = now()
      WHERE token_hash = \(bind: SessionTokenHasher.hash(bearerToken)) AND revoked_at IS NULL
      """
    ).run()
  }

  @discardableResult
  public func revokeAllSessions(for userId: UUID, createdBefore: Date? = nil) async throws -> Int {
    try await transaction { sql in
      let rows: [any SQLRow]
      if let createdBefore {
        rows = try await sql.raw(
          """
          UPDATE user_sessions
          SET revoked_at = now()
          WHERE user_id = \(bind: userId)
            AND revoked_at IS NULL
            AND created_at <= \(bind: createdBefore)
          RETURNING 1 AS revoked
          """
        ).all()
      } else {
        rows = try await sql.raw(
          """
          UPDATE user_sessions
          SET revoked_at = now()
          WHERE user_id = \(bind: userId) AND revoked_at IS NULL
          RETURNING 1 AS revoked
          """
        ).all()
      }
      if !rows.isEmpty {
        try await sql.raw(
          "SELECT pg_notify(\(bind: Self.notificationChannel), \(bind: "revoke|\(userId.uuidString)"))"
        ).run()
      }
      return rows.count
    }
  }

  public func loadAccountProfile(userId: UUID) async throws -> AccountProfile? {
    try await loadAccountProfile(userId: userId, on: try sql())
  }

  public func updateUsername(userId: UUID, username: String) async throws -> AccountProfile {
    try await transaction { sql in
      let row = try await sql.raw(
        """
        SELECT username, username_changed_at,
               (username_changed_at + interval '30 days') AS next_change_at,
               (username_changed_at IS NOT NULL
                 AND username_changed_at + interval '30 days' > now()) AS in_cooldown
        FROM users WHERE id = \(bind: userId)
        FOR UPDATE
        """
      ).first()
      guard let row else { throw MatchStoreError.accountNotFound }
      let existingUsername = try row.decode(column: "username", as: String?.self)
      let changedAt = try row.decode(column: "username_changed_at", as: Date?.self)
      let inCooldown = try row.decode(column: "in_cooldown", as: Bool.self)
      let isFirstClaim = existingUsername == nil && changedAt == nil
      if !isFirstClaim, inCooldown,
        let nextChangeAt = try row.decode(column: "next_change_at", as: Date?.self)
      {
        throw MatchStoreError.usernameCooldown(retryAfter: nextChangeAt)
      }

      do {
        try await sql.raw(
          """
          UPDATE users
          SET username = \(bind: username), username_changed_at = now(), updated_at = now()
          WHERE id = \(bind: userId)
          """
        ).run()
      } catch let error as PSQLError
        where error.serverInfo?[.sqlState] == "23505"
        && error.serverInfo?[.constraintName] == "users_username_lower_key"
      {
        throw MatchStoreError.usernameTaken
      }

      guard let profile = try await loadAccountProfile(userId: userId, on: sql) else {
        throw MatchStoreError.accountNotFound
      }
      return profile
    }
  }

  public func updateConsent(userId: UUID, version: Int) async throws -> AccountProfile {
    guard version == GameWire.currentConsentVersion else {
      throw MatchStoreError.invalidConsentVersion
    }
    return try await transaction { sql in
      guard
        let existing = try await sql.raw(
          """
          SELECT bases_consent_version
          FROM users
          WHERE id = \(bind: userId)
          FOR UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      let priorVersion = try existing.decode(column: "bases_consent_version", as: Int?.self)
      let hadWithdrawnOrOlderConsent = priorVersion == nil || (priorVersion ?? 0) < version
      if hadWithdrawnOrOlderConsent {
        try await sql.raw(
          """
          UPDATE users
          SET bases_consent_version = \(bind: Int16(version)), bases_consent_at = now(),
              party_id = NULL, updated_at = now()
          WHERE id = \(bind: userId)
          """
        ).run()
        try await sql.raw(
          """
          UPDATE match_players mp
          SET party_id = NULL, party_bases = NULL
          FROM matches m
          WHERE mp.match_id = m.id
            AND mp.user_id = \(bind: userId)
            AND mp.is_active = false
            AND m.status = 'finished'
            AND (mp.party_id IS NOT NULL OR mp.party_bases IS NOT NULL)
          """
        ).run()
        try await sql.raw(
          """
          UPDATE seasonal_hall_of_fame
          SET party_id = NULL
          WHERE user_id = \(bind: userId) AND party_id IS NOT NULL
          """
        ).run()
      } else {
        try await sql.raw(
          """
          UPDATE users
          SET bases_consent_version = \(bind: Int16(version)), bases_consent_at = now(), updated_at = now()
          WHERE id = \(bind: userId)
          """
        ).run()
      }
      guard let profile = try await loadAccountProfile(userId: userId, on: sql) else {
        throw MatchStoreError.accountNotFound
      }
      return profile
    }
  }

  public func withdrawConsent(userId: UUID) async throws -> AccountProfile {
    try await transaction { sql in
      // Preserve `bases_updated_at` so withdrawing and re-granting consent cannot reset the 24h
      // quiz bases retake cooldown, while immediately clearing the stored bases payload (`bases_json`).
      let updated = try await sql.raw(
        """
        UPDATE users
        SET bases_consent_version = NULL, bases_consent_at = NULL, party_id = NULL,
            bases_json = NULL, updated_at = now()
        WHERE id = \(bind: userId)
        RETURNING id
        """
      ).first()
      guard updated != nil else { throw MatchStoreError.accountNotFound }
      // Fold active party votes & voter units into anonymous rollups before deleting user party state.
      try await foldActivePartyTotalsForUser(seasonId: nil, userId: userId, partyId: nil, on: sql)
      // Scrub user_id, match_id, and seat-linked idempotency_key so joining `match_players`
      // can never recover the withdrawn player's party affiliation.
      try await sql.raw(
        """
        UPDATE party_vote_events
        SET user_id = NULL,
            match_id = NULL,
            idempotency_key = 'anon:' || event_id::text,
            anonymized_at = now()
        WHERE user_id = \(bind: userId)
        """
      ).run()
      try await sql.raw(
        """
        UPDATE party_vote_events pve
        SET opponent_party_id = NULL
        FROM match_players mp
        WHERE pve.match_id = mp.match_id
          AND mp.user_id = \(bind: userId)
          AND (pve.user_id IS NULL OR pve.user_id <> \(bind: userId))
          AND pve.opponent_party_id IS NOT NULL
        """
      ).run()
      try await sql.raw(
        "DELETE FROM season_party_affiliations WHERE user_id = \(bind: userId)"
      ).run()
      try await sql.raw(
        "DELETE FROM player_season_party_totals WHERE user_id = \(bind: userId)"
      ).run()
      try await sql.raw(
        "DELETE FROM friend_challenges WHERE challenger_id = \(bind: userId)"
      ).run()
      try await sql.raw(
        """
        UPDATE match_players mp
        SET bases = NULL, party_id = NULL, party_bases = NULL,
            party_mult_rank_at_match = NULL, party_votes_delta = NULL
        FROM matches m
        WHERE mp.match_id = m.id
          AND mp.user_id = \(bind: userId)
          AND mp.is_active = false
          AND m.status = 'finished'
        """
      ).run()
      try await sql.raw(
        """
        UPDATE seasonal_hall_of_fame
        SET party_id = NULL, cabinet_role = NULL, cabinet_score = NULL
        WHERE user_id = \(bind: userId)
          AND (party_id IS NOT NULL OR cabinet_role IS NOT NULL OR cabinet_score IS NOT NULL)
        """
      ).run()
      try await sql.raw(
        """
        UPDATE seasonal_cabinet
        SET party_id = NULL, cabinet_score = NULL
        WHERE user_id = \(bind: userId)
          AND (party_id IS NOT NULL OR cabinet_score IS NOT NULL)
        """
      ).run()
      try await sql.raw("DELETE FROM player_report_cards WHERE user_id = \(bind: userId)").run()
      guard let profile = try await loadAccountProfile(userId: userId, on: sql) else {
        throw MatchStoreError.accountNotFound
      }
      return profile
    }
  }

  public func findUserId(byAppleSub appleSub: String) async throws -> UUID? {
    try await sql().raw("SELECT id FROM users WHERE apple_sub = \(bind: appleSub)")
      .first()?.decode(column: "id", as: UUID.self)
  }

  public func deleteAccount(userId: UUID, enqueueRevocation: Bool) async throws
    -> UserDeletionOutcome
  {
    try await transaction { sql in
      // Global lock order: matches, then turns, then the user. Two past opponents share matches
      // and turns, so both are locked in ID order; `NO KEY` leaves concurrent reads unblocked.
      _ = try await sql.raw(
        """
        SELECT id FROM matches
        WHERE id IN (SELECT match_id FROM match_players WHERE user_id = \(bind: userId))
        ORDER BY id
        FOR NO KEY UPDATE
        """
      ).all()
      _ = try await sql.raw(
        """
        SELECT 1 FROM match_turns t
        JOIN match_players mp ON mp.match_id = t.match_id
        WHERE mp.user_id = \(bind: userId)
        ORDER BY t.match_id, t.turn_index
        FOR NO KEY UPDATE OF t
        """
      ).all()

      guard
        let userRow = try await sql.raw(
          """
          SELECT apple_sub, apple_sub_hmac, apple_refresh_token_enc, apple_token_key_version
          FROM users
          WHERE id = \(bind: userId)
          FOR UPDATE
          """
        ).first()
      else {
        return .notFound
      }
      let deletedAppleSub = try userRow.decode(column: "apple_sub", as: String?.self)
      let storedSubjectHMAC = try userRow.decode(column: "apple_sub_hmac", as: Data?.self)
      let deletedSubjectHMAC: Data? =
        storedSubjectHMAC ?? deletedAppleSub.flatMap { subjectHMAC?($0) }

      let hasActiveMatch =
        try await sql.raw(
          """
          SELECT 1 FROM match_players
          WHERE user_id = \(bind: userId) AND is_active = true
          LIMIT 1
          """
        ).first() != nil
      if hasActiveMatch {
        throw MatchStoreError.activeMatchInProgress
      }

      var revocationId: UUID?
      if enqueueRevocation,
        let encryptedToken = try userRow.decode(
          column: "apple_refresh_token_enc", as: Data?.self),
        let keyVersion = try userRow.decode(
          column: "apple_token_key_version", as: Int16?.self)
      {
        let inserted = try await one(
          sql.raw(
            """
            INSERT INTO apple_revocations (refresh_token_enc, token_key_version, attempts, next_attempt_at)
            VALUES (\(bind: encryptedToken), \(bind: keyVersion), 0, now())
            RETURNING id
            """))
        revocationId = try inserted.decode(column: "id", as: UUID.self)
      }

      try await sql.raw(
        """
        UPDATE match_turns mt
        SET p1_latency_ms = CASE WHEN mp.seat = 1 THEN NULL ELSE mt.p1_latency_ms END,
            p2_latency_ms = CASE WHEN mp.seat = 2 THEN NULL ELSE mt.p2_latency_ms END
        FROM match_players mp
        WHERE mt.match_id = mp.match_id
          AND mp.user_id = \(bind: userId)
        """
      ).run()

      // Fold active party votes & voter units into anonymous rollups (0 bps Tier 1 drift).
      try await foldActivePartyTotalsForUser(seasonId: nil, userId: userId, partyId: nil, on: sql)
      try await sql.raw(
        """
        UPDATE party_vote_events
        SET user_id = NULL,
            match_id = NULL,
            idempotency_key = 'anon:' || event_id::text,
            anonymized_at = now()
        WHERE user_id = \(bind: userId)
        """
      ).run()
      try await sql.raw(
        """
        UPDATE party_vote_events pve
        SET opponent_party_id = NULL
        FROM match_players mp
        WHERE pve.match_id = mp.match_id
          AND mp.user_id = \(bind: userId)
          AND (pve.user_id IS NULL OR pve.user_id <> \(bind: userId))
          AND pve.opponent_party_id IS NOT NULL
        """
      ).run()

      try await sql.raw(
        """
        UPDATE match_players
        SET bases = NULL, party_id = NULL, party_bases = NULL,
            party_mult_rank_at_match = NULL, party_votes_delta = NULL,
            look = NULL, stage_look = NULL, elo_before = NULL, elo_after = NULL
        WHERE user_id = \(bind: userId)
        """
      ).run()

      // Idempotent rollback hygiene: scrub any anonymized human seat whose deletion ran on an older revision.
      try await sql.raw(
        """
        UPDATE match_players
        SET stage_look = NULL, party_id = NULL, party_bases = NULL,
            party_mult_rank_at_match = NULL, party_votes_delta = NULL
        WHERE user_id IS NULL
          AND computer_difficulty IS NULL
          AND is_active = false
          AND (stage_look IS NOT NULL OR party_id IS NOT NULL OR party_bases IS NOT NULL
               OR party_mult_rank_at_match IS NOT NULL OR party_votes_delta IS NOT NULL)
        """
      ).run()

      // Their place stays in the Hall of Fame, without anything that says whose it was.
      try await sql.raw(
        """
        UPDATE seasonal_hall_of_fame
        SET user_id = NULL, final_elo = NULL, look = NULL, stage_look = NULL,
            party_id = NULL, cabinet_role = NULL, cabinet_score = NULL
        WHERE user_id = \(bind: userId)
        """
      ).run()

      try await sql.raw(
        """
        UPDATE seasonal_hall_of_fame
        SET stage_look = NULL, party_id = NULL, cabinet_role = NULL, cabinet_score = NULL
        WHERE user_id IS NULL
          AND (stage_look IS NOT NULL OR party_id IS NOT NULL
               OR cabinet_role IS NOT NULL OR cabinet_score IS NOT NULL)
        """
      ).run()

      try await sql.raw(
        """
        UPDATE seasonal_cabinet
        SET user_id = NULL, final_elo = NULL, look = NULL, stage_look = NULL,
            party_id = NULL, cabinet_score = NULL
        WHERE user_id = \(bind: userId)
        """
      ).run()

      try await sql.raw(
        """
        UPDATE seasonal_cabinet
        SET final_elo = NULL, look = NULL, stage_look = NULL, party_id = NULL, cabinet_score = NULL
        WHERE user_id IS NULL
          AND (final_elo IS NOT NULL OR look IS NOT NULL OR stage_look IS NOT NULL
               OR party_id IS NOT NULL OR cabinet_score IS NOT NULL)
        """
      ).run()

      // Explicitly scrub election & friend tables, report cards, rating history, blocks, and reports
      // inside the transaction in canonical lock order (after `users`).
      try await sql.raw("DELETE FROM season_party_affiliations WHERE user_id = \(bind: userId)")
        .run()
      try await sql.raw("DELETE FROM season_party_switch_ledger WHERE user_id = \(bind: userId)")
        .run()
      try await sql.raw("DELETE FROM player_season_party_totals WHERE user_id = \(bind: userId)")
        .run()
      try await sql.raw("DELETE FROM friend_challenges WHERE challenger_id = \(bind: userId)")
        .run()
      try await sql.raw(
        "DELETE FROM friend_pair_weekly_usage WHERE user_low_id = \(bind: userId) OR user_high_id = \(bind: userId)"
      ).run()
      try await sql.raw("DELETE FROM friend_user_weekly_usage WHERE user_id = \(bind: userId)")
        .run()
      try await sql.raw("DELETE FROM player_report_cards WHERE user_id = \(bind: userId)").run()
      try await sql.raw("DELETE FROM player_rating_history WHERE user_id = \(bind: userId)").run()
      try await sql.raw(
        "DELETE FROM player_blocks WHERE blocker_user_id = \(bind: userId) OR blocked_user_id = \(bind: userId)"
      ).run()
      // Retain player reports against the deleted user in anonymized form for up to 90 days for
      // abuse prevention (App Store Guideline 1.2 & 5.1.1(v)), scrubbing user_id and username PII
      // while preserving only the non-reversible subject HMAC, reason, and timestamp.
      try await sql.raw(
        """
        UPDATE player_reports
        SET reported_user_id = NULL,
            reported_subject_hmac = COALESCE(reported_subject_hmac, \(bind: deletedSubjectHMAC)),
            reported_username_snapshot = NULL,
            details = NULL,
            anonymized_at = COALESCE(anonymized_at, now())
        WHERE reported_user_id = \(bind: userId)
        """
      ).run()
      try await sql.raw(
        "UPDATE player_reports SET reporter_user_id = NULL WHERE reporter_user_id = \(bind: userId)"
      ).run()

      // Detach purchase transactions cleanly (removing PII) while keeping transaction status so
      // Restore Purchases can rebind active purchases if the user creates a new account later.
      try await sql.raw(
        """
        UPDATE purchase_transactions
        SET user_id = NULL, app_account_token = NULL, updated_at = now()
        WHERE user_id = \(bind: userId)
        """
      ).run()

      // Sessions, badges, and pass progress cascade.
      try await sql.raw("DELETE FROM users WHERE id = \(bind: userId)").run()

      return .deleted(revocationId: revocationId)
    }
  }

  public func claimDueAppleRevocations(limit: Int, leaseSeconds: Int) async throws
    -> [AppleRevocationRecord]
  {
    try await sql().raw(
      """
      UPDATE apple_revocations
      SET next_attempt_at = now() + \(bind: leaseSeconds) * interval '1 second'
      WHERE id IN (
        SELECT id FROM apple_revocations
        WHERE dead_lettered_at IS NULL
          AND next_attempt_at <= now()
        ORDER BY next_attempt_at ASC
        LIMIT \(bind: limit)
        FOR UPDATE SKIP LOCKED
      )
      RETURNING id, refresh_token_enc, token_key_version, attempts, next_attempt_at
      """
    ).all().map { row in
      AppleRevocationRecord(
        id: try row.decode(column: "id", as: UUID.self),
        encryptedRefreshToken: try row.decode(column: "refresh_token_enc", as: Data.self),
        tokenKeyVersion: try row.decode(column: "token_key_version", as: Int16.self),
        attempts: try row.decode(column: "attempts", as: Int.self),
        nextAttemptAt: try row.decode(column: "next_attempt_at", as: Date.self))
    }
  }

  public func claimAppleRevocation(id: UUID, leaseSeconds: Int) async throws
    -> AppleRevocationRecord?
  {
    guard
      let row = try await sql().raw(
        """
        UPDATE apple_revocations
        SET next_attempt_at = now() + \(bind: leaseSeconds) * interval '1 second'
        WHERE id = \(bind: id)
          AND dead_lettered_at IS NULL
          AND next_attempt_at <= now()
        RETURNING id, refresh_token_enc, token_key_version, attempts, next_attempt_at
        """
      ).first()
    else {
      return nil
    }
    return AppleRevocationRecord(
      id: try row.decode(column: "id", as: UUID.self),
      encryptedRefreshToken: try row.decode(column: "refresh_token_enc", as: Data.self),
      tokenKeyVersion: try row.decode(column: "token_key_version", as: Int16.self),
      attempts: try row.decode(column: "attempts", as: Int.self),
      nextAttemptAt: try row.decode(column: "next_attempt_at", as: Date.self))
  }

  public func deleteAppleRevocation(id: UUID) async throws {
    try await sql().raw("DELETE FROM apple_revocations WHERE id = \(bind: id)").run()
  }

  public func recordAppleRevocationFailure(
    id: UUID, nextAttemptDelaySeconds: Int, incrementAttempts: Bool
  ) async throws {
    let delta = incrementAttempts ? 1 : 0
    try await sql().raw(
      """
      UPDATE apple_revocations
      SET attempts = attempts + \(bind: delta),
          next_attempt_at = now() + \(bind: nextAttemptDelaySeconds) * interval '1 second'
      WHERE id = \(bind: id)
      """
    ).run()
  }

  public func deadLetterAppleRevocation(id: UUID, reason: String) async throws {
    let truncated = String(reason.prefix(500))
    try await sql().raw(
      """
      UPDATE apple_revocations
      SET attempts = GREATEST(attempts, \(bind: AppleRevocationOutbox<ContinuousClock>.maxAttempts)),
          dead_lettered_at = now(),
          dead_letter_reason = \(bind: truncated)
      WHERE id = \(bind: id)
      """
    ).run()
  }

  public func listDeadLetterAppleRevocations(limit: Int) async throws
    -> [DeadLetterRevocationRecord]
  {
    let safeLimit = min(max(1, limit), 500)
    return try await sql().raw(
      """
      SELECT id, attempts, dead_lettered_at, dead_letter_reason, created_at
      FROM apple_revocations
      WHERE dead_lettered_at IS NOT NULL
      ORDER BY dead_lettered_at DESC
      LIMIT \(bind: safeLimit)
      """
    ).all().map { row in
      DeadLetterRevocationRecord(
        id: try row.decode(column: "id", as: UUID.self),
        attempts: try row.decode(column: "attempts", as: Int.self),
        deadLetteredAt: try row.decode(column: "dead_lettered_at", as: Date.self),
        reason: try row.decode(column: "dead_letter_reason", as: String?.self),
        createdAt: try row.decode(column: "created_at", as: Date.self)
      )
    }
  }

  @discardableResult
  public func replayDeadLetterAppleRevocations(id: UUID?) async throws -> Int {
    let rows: [any SQLRow]
    if let id {
      rows = try await sql().raw(
        """
        UPDATE apple_revocations
        SET dead_lettered_at = NULL,
            dead_letter_reason = NULL,
            attempts = 0,
            next_attempt_at = now()
        WHERE id = \(bind: id) AND dead_lettered_at IS NOT NULL
        RETURNING 1 AS replayed
        """
      ).all()
    } else {
      rows = try await sql().raw(
        """
        UPDATE apple_revocations
        SET dead_lettered_at = NULL,
            dead_letter_reason = NULL,
            attempts = 0,
            next_attempt_at = now()
        WHERE dead_lettered_at IS NOT NULL
        RETURNING 1 AS replayed
        """
      ).all()
    }
    return rows.count
  }

  #if DEBUG
    public func createDebugTestSession(
      handle: String,
      withConsent: Bool,
      sessionTokenHash: Data,
      sessionLifetimeDays: Int
    ) async throws -> AppleSignInResult {
      try await transaction { sql in
        let sub = "debug-local:\(handle.lowercased())"
        let consentVersion: Int16? = withConsent ? Int16(GameWire.currentConsentVersion) : nil
        let userRow = try await one(
          sql.raw(
            """
            INSERT INTO users (id, username, apple_sub, bases_consent_version, bases_consent_at,
                               created_at, updated_at)
            VALUES (\(bind: UUID()), \(bind: handle), \(bind: sub), \(bind: consentVersion),
                    CASE WHEN \(bind: withConsent) THEN now() ELSE NULL END, now(), now())
            ON CONFLICT (apple_sub) WHERE apple_sub IS NOT NULL
            DO UPDATE SET
              username = COALESCE(users.username, EXCLUDED.username),
              bases_consent_version = CASE
                WHEN \(bind: withConsent) THEN EXCLUDED.bases_consent_version
                ELSE users.bases_consent_version
              END,
              bases_consent_at = CASE
                WHEN \(bind: withConsent) THEN COALESCE(users.bases_consent_at, now())
                ELSE users.bases_consent_at
              END,
              updated_at = now()
            RETURNING id
            """))
        let userId = try userRow.decode(column: "id", as: UUID.self)
        let sessionRow = try await one(
          sql.raw(
            """
            INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
            VALUES (\(bind: UUID()), \(bind: userId), \(bind: sessionTokenHash), now(),
                    now() + \(bind: sessionLifetimeDays) * interval '1 day')
            RETURNING expires_at
            """))
        return AppleSignInResult(
          userId: userId,
          expiresAt: try sessionRow.decode(column: "expires_at", as: Date.self))
      }
    }
  #endif

  private func loadAccountProfile(
    userId: UUID, on sql: any SQLDatabase
  ) async throws -> AccountProfile? {
    let row = try await sql.raw(
      """
      SELECT id, username,
             (username_changed_at + interval '30 days') AS next_change_at,
             (username_changed_at IS NOT NULL
               AND username_changed_at + interval '30 days' > now()) AS in_cooldown,
             current_season_elo, lifetime_best_elo, bases_consent_version, party_id
      FROM users WHERE id = \(bind: userId)
      """
    ).first()
    guard let row else { return nil }
    let inCooldown = try row.decode(column: "in_cooldown", as: Bool.self)
    let nextChangeAt: Date? =
      inCooldown ? try row.decode(column: "next_change_at", as: Date?.self) : nil
    let activeMatchId = try await sql.raw(
      "SELECT match_id FROM match_players WHERE user_id = \(bind: userId) AND is_active"
    ).first()?.decode(column: "match_id", as: UUID.self)
    let lastMatch = try await loadLastMatchSummary(userId: userId, on: sql)
    let badgeRows = try await sql.raw(
      """
      SELECT season_id, badge, awarded_at
      FROM user_badges
      WHERE user_id = \(bind: userId)
      ORDER BY season_id DESC
      """
    ).all()
    let badges = try badgeRows.map { badgeRow in
      WireSeasonBadge(
        seasonId: try badgeRow.decode(column: "season_id", as: String.self),
        badge: WireBadgeTier(rawValue: try badgeRow.decode(column: "badge", as: String.self)),
        awardedAt: try badgeRow.decode(column: "awarded_at", as: Date.self))
    }

    let consentVersion = try row.decode(column: "bases_consent_version", as: Int?.self)
    return AccountProfile(
      userId: try row.decode(column: "id", as: UUID.self),
      username: try row.decode(column: "username", as: String?.self),
      usernameNextChangeAt: nextChangeAt,
      currentSeasonElo: try row.decode(column: "current_season_elo", as: Int.self),
      lifetimeBestElo: try row.decode(column: "lifetime_best_elo", as: Int.self),
      consentVersion: consentVersion,
      requiredConsentVersion: GameWire.currentConsentVersion,
      activeMatchId: activeMatchId,
      lastMatch: lastMatch,
      badges: badges,
      partyId: (consentVersion ?? 0) >= GameWire.currentConsentVersion
        ? try row.decode(column: "party_id", as: String?.self) : nil)
  }

  private func loadLastMatchSummary(
    userId: UUID, on sql: any SQLDatabase
  ) async throws -> LastMatchSummary? {
    let row = try await sql.raw(
      """
      SELECT m.id, m.season_id, m.outcome, m.end_reason, m.finished_at,
             m.match_origin, m.election_context, m.friend_efficiency_bps,
             me.seat AS my_seat, me.half_points AS my_points,
             me.party_id AS my_party_id, me.party_votes_delta AS my_party_votes_delta,
             opp.half_points AS opp_points, opp.look::text AS opp_look,
             opp.user_id AS opp_user_id,
             opp.computer_difficulty AS opp_computer_difficulty,
             opp_user.username AS opp_username
      FROM match_players me
      JOIN matches m ON m.id = me.match_id
      JOIN match_players opp ON opp.match_id = m.id AND opp.seat != me.seat
      LEFT JOIN users opp_user ON opp_user.id = opp.user_id
      WHERE me.user_id = \(bind: userId)
        AND m.status = 'finished'
        AND m.end_reason IS NOT NULL
        AND m.end_reason <> 'voided'
        AND m.outcome IS NOT NULL
        AND m.finished_at IS NOT NULL
      ORDER BY m.finished_at DESC
      LIMIT 1
      """
    ).first()
    guard let row else { return nil }
    let mySeat = try StoredValues.seat(row.decode(column: "my_seat", as: Int.self))
    let rawOutcome = try StoredValues.outcome(row.decode(column: "outcome", as: String.self))
    let rawReason = try StoredValues.endReason(row.decode(column: "end_reason", as: String.self))
    let wireOutcome: WireMatchOutcome =
      switch rawOutcome {
      case .winner(let winner): winner == mySeat ? .youWon : .opponentWon
      case .draw: .draw
      }
    let wireReason: WireEndReason =
      switch rawReason {
      case .completed: .completed
      case .forfeitQuit: .forfeitQuit
      case .forfeitMissedTurns: .forfeitMissedTurns
      case .doubleForfeit: .doubleForfeit
      }
    let forfeitedBy: WireForfeitSide? =
      switch rawReason {
      case .forfeitQuit, .forfeitMissedTurns:
        switch wireOutcome {
        case .youWon: .opponent
        case .opponentWon: .you
        default: nil
        }
      case .completed, .doubleForfeit:
        nil
      }
    var opponentLook: CandidateLook?
    if let text = try row.decode(column: "opp_look", as: String?.self) {
      opponentLook = try? StoredValues.decode(CandidateLook.self, from: text)
    }
    let oppUserId = try row.decode(column: "opp_user_id", as: UUID?.self)
    let oppComputerDifficulty = try row.decode(column: "opp_computer_difficulty", as: String?.self)
      .flatMap(ComputerMatchDifficulty.init(rawValue:))
    let opponentUsername: String? =
      if let oppComputerDifficulty {
        MatchStatsHelper.computerStageName(for: oppComputerDifficulty)
      } else if oppUserId == nil {
        "Former Candidate"
      } else {
        try row.decode(column: "opp_username", as: String?.self)
      }

    var electionResult: WireMatchElectionResult?
    if let votesDelta = try row.decode(column: "my_party_votes_delta", as: Int?.self) {
      let origin =
        MatchOrigin(rawValue: try row.decode(column: "match_origin", as: Int.self)) ?? .publicQueue
      let context =
        PersistedElectionContext(
          rawValue: try row.decode(column: "election_context", as: Int.self)) ?? .generalElection
      let friendBps = try row.decode(column: "friend_efficiency_bps", as: Int.self)
      let matchSeasonId = try row.decode(column: "season_id", as: String.self)
      let myPartyId = try row.decode(column: "my_party_id", as: String?.self)
      var totalVotes = 0
      var effVotes = 0
      let totRow: (any SQLRow)?
      if origin == .friendMatch {
        // Custom friend matches may use a guest party for that round; recap shows the caller's
        // real active seasonal campaign totals rather than looking up the guest party.
        totRow = try await sql.raw(
          """
          SELECT public_net_votes, friend_net_votes, effective_votes
          FROM player_season_party_totals
          WHERE season_id = \(bind: matchSeasonId)
            AND user_id = \(bind: userId)
            AND is_active_affiliation = true
          LIMIT 1
          """
        ).first()
      } else if let myPartyId {
        totRow = try await sql.raw(
          """
          SELECT public_net_votes, friend_net_votes, effective_votes
          FROM player_season_party_totals
          WHERE season_id = \(bind: matchSeasonId)
            AND user_id = \(bind: userId)
            AND party_id = \(bind: myPartyId)
          """
        ).first()
      } else {
        totRow = nil
      }
      if let totRow {
        totalVotes =
          (try totRow.decode(column: "public_net_votes", as: Int.self))
          + (try totRow.decode(column: "friend_net_votes", as: Int.self))
        effVotes = try totRow.decode(column: "effective_votes", as: Int.self)
      }
      electionResult = WireMatchElectionResult(
        context: context.wireContext(origin: origin),
        yourPartyVotesDelta: votesDelta,
        yourPartyVotesTotal: totalVotes,
        yourEffectiveVotes: effVotes,
        partyDisplayRankAfter: nil,
        friendEfficiencyBps: origin == .friendMatch ? friendBps : nil
      )
    }

    return LastMatchSummary(
      matchId: try row.decode(column: "id", as: UUID.self),
      outcome: wireOutcome,
      reason: wireReason,
      forfeitedBy: forfeitedBy,
      opponentUsername: opponentUsername,
      opponentLook: opponentLook,
      yourTotalHalfPoints: try row.decode(column: "my_points", as: Int.self),
      opponentTotalHalfPoints: try row.decode(column: "opp_points", as: Int.self),
      finishedAt: try row.decode(column: "finished_at", as: Date.self),
      electionResult: electionResult)
  }

  // MARK: - Helpers

  private func sql() throws -> any SQLDatabase {
    guard let sql = database() as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
    return sql
  }

  func transaction<Value: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> Value
  ) async throws -> Value {
    try await database().transaction { transaction in
      guard let sql = transaction as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
      return try await body(sql)
    }
  }

  func reportsTransaction<Value: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> Value
  ) async throws -> Value {
    try await reportsDatabase().transaction { transaction in
      guard let sql = transaction as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
      return try await body(sql)
    }
  }

  func one(_ query: SQLRawBuilder) async throws -> any SQLRow {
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

  func insertTurn(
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
  ) async throws -> MatchRatingChanges? {
    let matchRow = try await one(
      sql.raw(
        """
        UPDATE matches SET status = 'finished', finished_at = now(),
          outcome = \(bind: StoredValues.outcome(finish.outcome)),
          end_reason = \(bind: StoredValues.endReason(finish.endReason))
        WHERE id = \(bind: matchId)
        RETURNING season_id, rules::text AS rules, schedule::text AS schedule, series_id,
                  series_game, stakes_multiplier, is_computer_match,
                  match_origin, election_context, friend_efficiency_bps,
                  p1_joined_at, p2_joined_at
        """))
    let seasonId = try matchRow.decode(column: "season_id", as: String.self)
    let rules = try StoredValues.decode(
      RuleSet.self, from: matchRow.decode(column: "rules", as: String.self))
    let schedule = try StoredValues.decode(
      TopicSchedule.self, from: matchRow.decode(column: "schedule", as: String.self))
    let seriesId = try matchRow.decode(column: "series_id", as: UUID?.self)
    let seriesGame = try matchRow.decode(column: "series_game", as: Int.self)
    let stakesMultiplier = try matchRow.decode(column: "stakes_multiplier", as: Int.self)
    let isComputerMatch = try matchRow.decode(column: "is_computer_match", as: Bool.self)
    let matchOrigin =
      MatchOrigin(rawValue: try matchRow.decode(column: "match_origin", as: Int.self))
      ?? (isComputerMatch ? .computerFallback : .publicQueue)
    let electionContext =
      PersistedElectionContext(
        rawValue: try matchRow.decode(column: "election_context", as: Int.self))
      ?? (isComputerMatch ? .computerFallback : .generalElection)
    let storedFriendEfficiencyBps = try matchRow.decode(
      column: "friend_efficiency_bps", as: Int.self)
    let p1JoinedAt = try matchRow.decode(column: "p1_joined_at", as: Date?.self)
    let p2JoinedAt = try matchRow.decode(column: "p2_joined_at", as: Date?.self)

    let seatRows = try await sql.raw(
      """
      SELECT seat, user_id, computer_difficulty, bases::text AS bases,
             party_id, party_bases::text AS party_bases, party_mult_rank_at_match, half_points,
             look::text AS look, stage_look::text AS stage_look
      FROM match_players
      WHERE match_id = \(bind: matchId)
      ORDER BY seat
      """
    ).all()

    struct SeatSnapshot {
      let userId: UUID?
      let computerDifficulty: ComputerMatchDifficulty?
      let bases: CategoryBaseProfile?
      let partyId: String?
      let partyBases: CategoryBaseProfile?
      let partyMultRank: Int?
      let halfPoints: Int
      let look: CandidateLook?
      let stageLook: StageLook?
    }

    var seats: [PlayerSeat: SeatSnapshot] = [:]
    for row in seatRows {
      let seat = try StoredValues.seat(row.decode(column: "seat", as: Int.self))
      let userId = try row.decode(column: "user_id", as: UUID?.self)
      let difficulty = try row.decode(column: "computer_difficulty", as: String?.self)
        .flatMap(ComputerMatchDifficulty.init(rawValue:))
      let bases = try row.decode(column: "bases", as: String?.self).map {
        try StoredValues.decode(CategoryBaseProfile.self, from: $0)
      }
      let partyId = try row.decode(column: "party_id", as: String?.self)
      let partyBases = try row.decode(column: "party_bases", as: String?.self).map {
        try StoredValues.decode(CategoryBaseProfile.self, from: $0)
      }
      let partyMultRank = try row.decode(column: "party_mult_rank_at_match", as: Int?.self)
      let halfPoints = try row.decode(column: "half_points", as: Int.self)
      let look: CandidateLook?
      if let lookText = try row.decode(column: "look", as: String?.self) {
        do {
          look = try StoredValues.decode(CandidateLook.self, from: lookText)
        } catch {
          sql.logger.warning(
            "Skipping malformed look JSON during finish for match \(matchId): \(error)")
          look = nil
        }
      } else {
        look = nil
      }
      let stageLook: StageLook?
      if let stageText = try row.decode(column: "stage_look", as: String?.self) {
        do {
          stageLook = try StoredValues.decode(StageLook.self, from: stageText)
        } catch {
          sql.logger.warning(
            "Skipping malformed stage_look JSON during finish for match \(matchId): \(error)")
          stageLook = nil
        }
      } else {
        stageLook = nil
      }
      seats[seat] = SeatSnapshot(
        userId: userId, computerDifficulty: difficulty, bases: bases, partyId: partyId,
        partyBases: partyBases, partyMultRank: partyMultRank, halfPoints: halfPoints,
        look: look, stageLook: stageLook)
    }

    // MARK: Computer Match Finish (§4.5 Invariant #4: strictly no human stats, lifetime best, or pass)
    if isComputerMatch {
      let humanSeat: PlayerSeat
      let humanId: UUID
      let difficulty: ComputerMatchDifficulty
      if let p1 = seats[.playerOne], let uid = p1.userId,
        let diff = seats[.playerTwo]?.computerDifficulty
      {
        humanSeat = .playerOne
        humanId = uid
        difficulty = diff
      } else if let p2 = seats[.playerTwo], let uid = p2.userId,
        let diff = seats[.playerOne]?.computerDifficulty
      {
        humanSeat = .playerTwo
        humanId = uid
        difficulty = diff
      } else {
        try await deactivateSeatsRespectingConsent(matchId: matchId, on: sql)
        return nil
      }

      let userRow = try await one(
        sql.raw(
          """
          SELECT current_season_elo, season_computer_net_gain
          FROM users
          WHERE id = \(bind: humanId)
          FOR NO KEY UPDATE
          """))
      let snapshot = RatingPlayerSnapshot(
        rating: try userRow.decode(column: "current_season_elo", as: Int.self),
        seasonComputerNetGain: try userRow.decode(column: "season_computer_net_gain", as: Int.self))
      let visibleOutcome = MatchStatsHelper.visibleOutcome(finish.outcome, for: humanSeat)
      let resolved = RatingSystem.resolveComputerMatch(
        human: snapshot,
        difficulty: difficulty,
        isQueueFallback: true,
        outcome: visibleOutcome,
        endReason: finish.endReason
      )

      try await sql.raw(
        """
        UPDATE users
        SET current_season_elo = \(bind: resolved.change.after),
            season_computer_net_gain = \(bind: resolved.seasonComputerNetGainAfter),
            updated_at = now()
        WHERE id = \(bind: humanId)
        """
      ).run()

      let humanSeatNumber = StoredValues.number(humanSeat)
      try await sql.raw(
        """
        UPDATE match_players mp
        SET is_active = false,
            elo_after = CASE WHEN mp.seat = \(bind: humanSeatNumber) THEN \(bind: resolved.change.after)::integer
                             ELSE NULL END,
            bases = CASE
              WHEN mp.user_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM users u
                WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
              ) THEN NULL
              ELSE mp.bases
            END,
            party_id = CASE
              WHEN mp.user_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM users u
                WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
              ) THEN NULL
              ELSE mp.party_id
            END,
            party_bases = CASE
              WHEN mp.user_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM users u
                WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
              ) THEN NULL
              ELSE mp.party_bases
            END
        WHERE mp.match_id = \(bind: matchId)
        """
      ).run()

      if resolved.change.delta != 0 {
        try await sql.raw(
          """
          INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at)
          VALUES (\(bind: UUID()), \(bind: humanId), \(bind: seasonId), \(bind: matchId),
                  \(bind: resolved.change.after), \(bind: resolved.change.delta), 1, now())
          """
        ).run()
      }

      let humanWire = WireRatingChange(before: resolved.change.before, after: resolved.change.after)
      let zeroWire = WireRatingChange(before: 0, after: 0)
      return humanSeat == .playerOne
        ? MatchRatingChanges(playerOne: humanWire, playerTwo: zeroWire)
        : MatchRatingChanges(playerOne: zeroWire, playerTwo: humanWire)
    }

    // MARK: Human Match Finish
    guard let p1Seat = seats[.playerOne], let p2Seat = seats[.playerTwo],
      let p1Id = p1Seat.userId, let p2Id = p2Seat.userId
    else {
      // Defensive guard for an already-anonymized seat: free seats without touching Elo.
      try await deactivateSeatsRespectingConsent(matchId: matchId, on: sql)
      return nil
    }

    // Lock both user rows in deterministic ID order so concurrent matches or consent withdrawals
    // serialize without deadlocking.
    let userRows = try await sql.raw(
      """
      SELECT id, current_season_elo, lifetime_human_matches, season_human_matches,
             season_human_wins, season_computer_net_gain, abandon_streak, bases_consent_version
      FROM users
      WHERE id IN (\(bind: p1Id), \(bind: p2Id))
      ORDER BY id
      FOR NO KEY UPDATE
      """
    ).all()
    struct UserRowState {
      let snapshot: RatingPlayerSnapshot
      let abandonStreak: Int
      let consentVersion: Int?
    }
    var userStates: [UUID: UserRowState] = [:]
    for row in userRows {
      let id = try row.decode(column: "id", as: UUID.self)
      userStates[id] = UserRowState(
        snapshot: RatingPlayerSnapshot(
          rating: try row.decode(column: "current_season_elo", as: Int.self),
          completedHumanMatches: try row.decode(column: "lifetime_human_matches", as: Int.self),
          seasonHumanMatches: try row.decode(column: "season_human_matches", as: Int.self),
          seasonHumanWins: try row.decode(column: "season_human_wins", as: Int.self),
          seasonComputerNetGain: try row.decode(column: "season_computer_net_gain", as: Int.self)
        ),
        abandonStreak: try row.decode(column: "abandon_streak", as: Int.self),
        consentVersion: try row.decode(column: "bases_consent_version", as: Int?.self)
      )
    }
    guard let p1User = userStates[p1Id], let p2User = userStates[p2Id] else {
      throw MatchStoreError.invalidStoredData("match seats reference missing users")
    }

    let priorSeries = try await countPriorRatedSeriesLast24h(
      between: p1Id, and: p2Id, excludingSeriesId: seriesId, excludingMatchId: matchId, on: sql)

    let categories = schedule.blocks.map(\.category)
    let isFriendMatch = (matchOrigin == .friendMatch)
    var effectiveFriendBps = isFriendMatch ? storedFriendEfficiencyBps : 10_000
    var effectiveElectionContext = electionContext

    let resolvedP1: RatingChange
    let resolvedP2: RatingChange
    let isRatedHumanMatch: Bool
    let isUnstartedFriendNoShow =
      isFriendMatch && (p1JoinedAt == nil || p2JoinedAt == nil) && finish.endReason != .completed

    if isFriendMatch {
      let usage = try await loadWeeklyFriendUsage(userA: p1Id, userB: p2Id, on: sql)
      let winnerPriorElo: Int?
      let loserPriorElo: Int?
      switch finish.outcome {
      case .winner(.playerOne):
        winnerPriorElo = p1User.snapshot.rating
        loserPriorElo = p2User.snapshot.rating
      case .winner(.playerTwo):
        winnerPriorElo = p2User.snapshot.rating
        loserPriorElo = p1User.snapshot.rating
      case .draw:
        winnerPriorElo = nil
        loserPriorElo = nil
      }
      let friendEval = FriendMatchPolicy.evaluate(
        priorGlobalMatchesPlayerA: usage.globalA,
        priorGlobalMatchesPlayerB: usage.globalB,
        priorPairMatchesThisWeek: usage.pair,
        winnerPriorElo: winnerPriorElo,
        loserPriorElo: loserPriorElo
      )
      effectiveFriendBps =
        isUnstartedFriendNoShow ? 0 : min(storedFriendEfficiencyBps, friendEval.efficiencyBps)
      if effectiveFriendBps <= 0 {
        effectiveElectionContext = .friendSalonExhibition
      }

      // Friend matches NEVER trigger Bo3 2x/3x escalation or the v5 active-winner climb cushion.
      let p1NoClimb = RatingPlayerSnapshot(
        rating: p1User.snapshot.rating,
        completedHumanMatches: p1User.snapshot.completedHumanMatches,
        seasonHumanMatches: 0,
        seasonHumanWins: 0,
        seasonComputerNetGain: p1User.snapshot.seasonComputerNetGain
      )
      let p2NoClimb = RatingPlayerSnapshot(
        rating: p2User.snapshot.rating,
        completedHumanMatches: p2User.snapshot.completedHumanMatches,
        seasonHumanMatches: 0,
        seasonHumanWins: 0,
        seasonComputerNetGain: p2User.snapshot.seasonComputerNetGain
      )
      let baseResolved = RatingSystem.resolveHumanMatch(
        p1: p1NoClimb,
        p2: p2NoClimb,
        outcome: finish.outcome,
        endReason: finish.endReason,
        p1HalfPoints: p1Seat.halfPoints,
        p2HalfPoints: p2Seat.halfPoints,
        p1Bases: p1Seat.bases,
        p2Bases: p2Seat.bases,
        categories: categories,
        stakesMultiplier: 1,
        priorRatedSeriesWithOpponentLast24h: 0,
        rules: rules
      )
      if effectiveFriendBps <= 0 || finish.endReason == .doubleForfeit {
        resolvedP1 = RatingChange(before: p1User.snapshot.rating, after: p1User.snapshot.rating)
        resolvedP2 = RatingChange(before: p2User.snapshot.rating, after: p2User.snapshot.rating)
        isRatedHumanMatch = false
      } else {
        let scaledP1 = FriendMatchPolicy.applyEfficiency(
          delta: baseResolved.playerOne.delta, efficiencyBps: effectiveFriendBps)
        let scaledP2 = FriendMatchPolicy.applyEfficiency(
          delta: baseResolved.playerTwo.delta, efficiencyBps: effectiveFriendBps)
        resolvedP1 = RatingChange(
          before: p1User.snapshot.rating,
          after: RatingSystem.apply(scaledP1, to: p1User.snapshot.rating))
        resolvedP2 = RatingChange(
          before: p2User.snapshot.rating,
          after: RatingSystem.apply(scaledP2, to: p2User.snapshot.rating))
        isRatedHumanMatch = true
      }

      try await sql.raw(
        """
        UPDATE matches
        SET friend_efficiency_bps = \(bind: effectiveFriendBps),
            election_context = \(bind: Int16(effectiveElectionContext.rawValue))
        WHERE id = \(bind: matchId)
        """
      ).run()

      if isRatedHumanMatch && effectiveFriendBps > 0 && finish.endReason != .doubleForfeit {
        try await incrementWeeklyFriendUsage(userA: p1Id, userB: p2Id, on: sql)
      }
    } else {
      let resolved = RatingSystem.resolveHumanMatch(
        p1: p1User.snapshot,
        p2: p2User.snapshot,
        outcome: finish.outcome,
        endReason: finish.endReason,
        p1HalfPoints: p1Seat.halfPoints,
        p2HalfPoints: p2Seat.halfPoints,
        p1Bases: p1Seat.bases,
        p2Bases: p2Seat.bases,
        categories: categories,
        stakesMultiplier: stakesMultiplier,
        priorRatedSeriesWithOpponentLast24h: priorSeries,
        rules: rules
      )
      resolvedP1 = resolved.playerOne
      resolvedP2 = resolved.playerTwo
      isRatedHumanMatch = (finish.endReason != .doubleForfeit && priorSeries == 0)
    }

    let p1Won = finish.outcome == .winner(.playerOne)
    let p2Won = finish.outcome == .winner(.playerTwo)

    func nextAbandonState(for seat: PlayerSeat, currentStreak: Int) -> (
      streak: Int, cooldownSec: Int?
    ) {
      if isUnstartedFriendNoShow {
        return (currentStreak, nil)
      }
      switch finish.endReason {
      case .completed:
        return (0, nil)
      case .forfeitQuit, .forfeitMissedTurns:
        let isOffender: Bool =
          switch finish.outcome {
          case .winner(let winner): winner != seat
          case .draw: true
          }
        if isOffender {
          let next = currentStreak + 1
          return (next, MatchStatsHelper.cooldownSeconds(forAbandonStreak: next))
        }
        return (0, nil)
      case .doubleForfeit:
        let next = currentStreak + 1
        return (next, MatchStatsHelper.cooldownSeconds(forAbandonStreak: next))
      }
    }

    let p1Abandon = nextAbandonState(for: .playerOne, currentStreak: p1User.abandonStreak)
    let p2Abandon = nextAbandonState(for: .playerTwo, currentStreak: p2User.abandonStreak)

    let countsTowardSeasonClimb = isRatedHumanMatch && !isFriendMatch
    let seatUpdates: [(UUID, Int, Int, Int, Int, Int, Int?)] = [
      (
        p1Id, resolvedP1.after,
        countsTowardSeasonClimb ? 1 : 0,
        (countsTowardSeasonClimb && p1Won) ? 1 : 0,
        isRatedHumanMatch ? 1 : 0,
        p1Abandon.streak,
        p1Abandon.cooldownSec
      ),
      (
        p2Id, resolvedP2.after,
        countsTowardSeasonClimb ? 1 : 0,
        (countsTowardSeasonClimb && p2Won) ? 1 : 0,
        isRatedHumanMatch ? 1 : 0,
        p2Abandon.streak,
        p2Abandon.cooldownSec
      ),
    ].sorted { $0.0.uuidString < $1.0.uuidString }

    for (uid, eloAfter, seasonMatchInc, seasonWinInc, lifeMatchInc, streak, cooldownSec)
      in seatUpdates
    {
      if let cooldownSec {
        try await sql.raw(
          """
          UPDATE users
          SET current_season_elo = \(bind: eloAfter),
              lifetime_best_elo = CASE
                WHEN \(bind: isRatedHumanMatch) THEN
                  GREATEST(lifetime_best_elo, GREATEST(0, \(bind: eloAfter) - GREATEST(0, season_computer_net_gain)))
                ELSE lifetime_best_elo
              END,
              season_human_matches = season_human_matches + \(bind: seasonMatchInc),
              season_human_wins = season_human_wins + \(bind: seasonWinInc),
              lifetime_human_matches = lifetime_human_matches + \(bind: lifeMatchInc),
              abandon_streak = \(bind: Int16(streak)),
              queue_cooldown_until = now() + \(bind: cooldownSec) * interval '1 second',
              updated_at = now()
          WHERE id = \(bind: uid)
          """
        ).run()
      } else {
        try await sql.raw(
          """
          UPDATE users
          SET current_season_elo = \(bind: eloAfter),
              lifetime_best_elo = CASE
                WHEN \(bind: isRatedHumanMatch) THEN
                  GREATEST(lifetime_best_elo, GREATEST(0, \(bind: eloAfter) - GREATEST(0, season_computer_net_gain)))
                ELSE lifetime_best_elo
              END,
              season_human_matches = season_human_matches + \(bind: seasonMatchInc),
              season_human_wins = season_human_wins + \(bind: seasonWinInc),
              lifetime_human_matches = lifetime_human_matches + \(bind: lifeMatchInc),
              abandon_streak = \(bind: Int16(streak)),
              queue_cooldown_until = CASE WHEN \(bind: streak) = 0 THEN NULL ELSE queue_cooldown_until END,
              updated_at = now()
          WHERE id = \(bind: uid)
          """
        ).run()
      }
    }

    try await sql.raw(
      """
      UPDATE match_players mp
      SET is_active = false,
          elo_after = CASE
            WHEN \(bind: isRatedHumanMatch) THEN
              CASE mp.seat WHEN 1 THEN \(bind: resolvedP1.after)::integer
                           ELSE \(bind: resolvedP2.after)::integer END
            ELSE NULL
          END,
          bases = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.bases
          END,
          party_id = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_id
          END,
          party_bases = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_bases
          END,
          party_mult_rank_at_match = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_mult_rank_at_match
          END,
          party_votes_delta = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_votes_delta
          END
      WHERE mp.match_id = \(bind: matchId)
      """
    ).run()

    // Lock order: users -> player_report_cards -> player_rating_history
    // Friend Salon Exhibitions still record 100% Rival Report Cards.
    if isRatedHumanMatch || isFriendMatch, finish.endReason == .completed,
      let p1Bases = p1Seat.bases, let p2Bases = p2Seat.bases
    {
      let persistedTurns = try await sql.raw(
        "SELECT * FROM match_turns WHERE match_id = \(bind: matchId) ORDER BY turn_index"
      ).all().map(turn)

      let reportPairs: [(PlayerSeat, UUID)] = [(.playerOne, p1Id), (.playerTwo, p2Id)]
        .sorted { $0.1.uuidString < $1.1.uuidString }
      for (seat, uid) in reportPairs {
        guard userStates[uid]?.consentVersion == GameWire.currentConsentVersion else { continue }
        let record = MatchStatsHelper.buildCompletedHumanMatchRecord(
          seat: seat,
          outcome: finish.outcome,
          endReason: finish.endReason,
          stakesMultiplier: stakesMultiplier,
          p1Bases: p1Bases,
          p2Bases: p2Bases,
          p1PartyBases: p1Seat.partyBases,
          p2PartyBases: p2Seat.partyBases,
          useDualPartyScoring: rules.useDualPartyScoring,
          useHorseshoeRules: rules.useHorseshoeRules,
          p1HalfPoints: p1Seat.halfPoints,
          p2HalfPoints: p2Seat.halfPoints,
          schedule: schedule,
          turns: persistedTurns
        )
        let existingRow = try await sql.raw(
          """
          SELECT accumulator::text AS accumulator
          FROM player_report_cards
          WHERE user_id = \(bind: uid)
          FOR UPDATE
          """
        ).first()
        var accumulator: PlayerStatsAccumulator
        if let text = try existingRow?.decode(column: "accumulator", as: String?.self) {
          do {
            accumulator = try StoredValues.decode(PlayerStatsAccumulator.self, from: text)
          } catch {
            // Never overwrite an unreadable accumulator AND never roll back match finish or block rollover.
            sql.logger.error(
              "Skipping report card upsert for \(uid): could not decode stored accumulator (\(error))"
            )
            continue
          }
        } else {
          accumulator = PlayerStatsAccumulator()
        }
        accumulator.record(record)
        let json = try StoredValues.json(accumulator)
        try await sql.raw(
          """
          INSERT INTO player_report_cards (user_id, accumulator, updated_at)
          VALUES (\(bind: uid), \(bind: json)::jsonb, now())
          ON CONFLICT (user_id) DO UPDATE
          SET accumulator = EXCLUDED.accumulator,
              updated_at = now()
          """
        ).run()
      }
    }

    if isRatedHumanMatch {
      let historyEntries: [(UUID, RatingChange)] = [
        (p1Id, resolvedP1), (p2Id, resolvedP2),
      ].sorted { $0.0.uuidString < $1.0.uuidString }
      for (uid, change) in historyEntries {
        try await sql.raw(
          """
          INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at)
          VALUES (\(bind: UUID()), \(bind: uid), \(bind: seasonId), \(bind: matchId),
                  \(bind: change.after), \(bind: change.delta), \(bind: Int16(isFriendMatch ? 1 : stakesMultiplier)), now())
          """
        ).run()
      }
    }

    let p1HasConsent = p1User.consentVersion == GameWire.currentConsentVersion
    let p2HasConsent = p2User.consentVersion == GameWire.currentConsentVersion
    let electionResults = try await settleMatchElection(
      matchId: matchId,
      seasonId: seasonId,
      seriesId: seriesId,
      seriesGame: seriesGame,
      matchOrigin: matchOrigin,
      electionContext: effectiveElectionContext,
      effectiveFriendEfficiencyBps: effectiveFriendBps,
      isRatedHumanMatch: isRatedHumanMatch,
      outcome: finish.outcome,
      endReason: finish.endReason,
      p1Id: p1Id,
      p2Id: p2Id,
      p1PartyId: p1Seat.partyId,
      p2PartyId: p2Seat.partyId,
      p1HasConsent: p1HasConsent,
      p2HasConsent: p2HasConsent,
      p1MultRank: p1Seat.partyMultRank ?? 1,
      p2MultRank: p2Seat.partyMultRank ?? 1,
      p1EloAfter: resolvedP1.after,
      p2EloAfter: resolvedP2.after,
      on: sql
    )

    // Unrated Salon Exhibition friend matches (0% efficiency) earn zero Pass EXP & zero Mastery
    // so pairs cannot farm Content Pass levels or Object Mastery infinitely outside weekly caps.
    if !(matchOrigin == .friendMatch && effectiveFriendBps <= 0) {
      let effectiveSeriesGame = matchOrigin == .friendMatch ? 1 : seriesGame
      try await creditPassProgress(
        matchId: matchId,
        p1Id: p1Id,
        p2Id: p2Id,
        seriesGame: effectiveSeriesGame,
        seatLooks: [
          p1Id: (p1Seat.look, p1Seat.stageLook),
          p2Id: (p2Seat.look, p2Seat.stageLook),
        ],
        finish: finish,
        on: sql
      )
    }

    return MatchRatingChanges(
      playerOne: WireRatingChange(before: resolvedP1.before, after: resolvedP1.after),
      playerTwo: WireRatingChange(before: resolvedP2.before, after: resolvedP2.after),
      p1ElectionResult: electionResults.p1,
      p2ElectionResult: electionResults.p2
    )
  }

  private func deactivateSeatsRespectingConsent(matchId: UUID, on sql: any SQLDatabase) async throws
  {
    _ = try await sql.raw(
      """
      SELECT id FROM users
      WHERE id IN (
        SELECT user_id FROM match_players
        WHERE match_id = \(bind: matchId) AND user_id IS NOT NULL
      )
      ORDER BY id
      FOR SHARE
      """
    ).all()
    try await sql.raw(
      """
      UPDATE match_players mp
      SET is_active = false,
          bases = CASE
            WHEN mp.user_id IS NOT NULL AND EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.bases
          END,
          party_id = CASE
            WHEN mp.user_id IS NOT NULL AND EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_id
          END,
          party_bases = CASE
            WHEN mp.user_id IS NOT NULL AND EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_bases
          END,
          party_mult_rank_at_match = CASE
            WHEN mp.user_id IS NOT NULL AND EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_mult_rank_at_match
          END,
          party_votes_delta = CASE
            WHEN mp.user_id IS NOT NULL AND EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_votes_delta
          END
      WHERE mp.match_id = \(bind: matchId)
      """
    ).run()
  }

  /// Credits Content Pass EXP (including Morning Edition once-per-UTC-day first-debate bonus &
  /// Bo3 series escalation bonus) and Printing Press Object Mastery counters idempotently inside
  /// the match-finish transaction. Strictly runs AFTER Elo resolution and never mutates ratings.
  private func creditPassProgress(
    matchId: UUID,
    p1Id: UUID,
    p2Id: UUID,
    seriesGame: Int,
    seatLooks: [UUID: (CandidateLook?, StageLook?)],
    finish: MatchFinishInput,
    on sql: any SQLDatabase
  ) async throws {
    // Count only turns where BOTH candidates actively submitted a move so an idle opponent who
    // misses two turns into a timeout forfeit cannot farm Pass points for either seat.
    let turnsRow = try await one(
      sql.raw(
        """
        SELECT count(*)::integer AS resolved_turns
        FROM match_turns
        WHERE match_id = \(bind: matchId)
          AND resolved_at IS NOT NULL
          AND p1_move IS NOT NULL
          AND p2_move IS NOT NULL
          AND NOT p1_is_auto_pick
          AND NOT p2_is_auto_pick
        """))
    let resolvedTurns = try turnsRow.decode(column: "resolved_turns", as: Int.self)

    let seatPairs: [(PlayerSeat, UUID)] = [(.playerOne, p1Id), (.playerTwo, p2Id)]
      .sorted { $0.1.uuidString < $1.1.uuidString }

    for (seat, userId) in seatPairs {
      let alreadyCredited =
        try await sql.raw(
          """
          SELECT 1 FROM pass_match_credits
          WHERE user_id = \(bind: userId) AND match_id = \(bind: matchId)
          """
        ).first() != nil
      if alreadyCredited { continue }

      let passOutcome = PassCreditClassifier.outcome(
        for: seat,
        matchOutcome: finish.outcome,
        endReason: finish.endReason,
        resolvedTurns: resolvedTurns
      )

      let activeRow = try await sql.raw(
        "SELECT active_season_id FROM user_active_pass WHERE user_id = \(bind: userId)"
      ).first()
      let selectedSeason = try activeRow?.decode(column: "active_season_id", as: String.self)

      let targetSeasonId: String
      let ownsPass: Bool
      if let selectedSeason,
        try await hasEffectivePassOwnership(userId: userId, seasonId: selectedSeason, on: sql)
      {
        targetSeasonId = selectedSeason
        ownsPass = true
      } else {
        targetSeasonId = PassCatalog.activeSeasonId
        ownsPass = try await hasEffectivePassOwnership(
          userId: userId, seasonId: targetSeasonId, on: sql)
      }

      let seasonDef = PassCatalog.season(id: targetSeasonId) ?? PassCatalog.season1
      let eligibleForBonusAndMastery =
        passOutcome == .completedHumanMatch || passOutcome == .opponentForfeitedAfterOpening

      // Claim pass_match_credits idempotency slot FIRST before touching pass_daily_bonus_dates
      // or user_passes so a duplicate invocation can never consume today's Morning Edition bonus.
      let inserted = try await sql.raw(
        """
        INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded, credited_at)
        VALUES (\(bind: userId), \(bind: matchId), \(bind: targetSeasonId), 0, now())
        ON CONFLICT (user_id, match_id) DO NOTHING
        RETURNING points_awarded
        """
      ).first()
      guard inserted != nil else { continue }

      var claimedDailyBonus = false
      if eligibleForBonusAndMastery {
        let dailyBonusPoints =
          ownsPass ? seasonDef.dailyFirstMatchPassBonus : seasonDef.dailyFirstMatchBaseBonus
        if dailyBonusPoints > 0 {
          let dailyRow = try await sql.raw(
            """
            INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points, awarded_at)
            VALUES (\(bind: userId), \(bind: targetSeasonId), (now() AT TIME ZONE 'UTC')::date, \(bind: dailyBonusPoints), now())
            ON CONFLICT (user_id, bonus_date) DO NOTHING
            RETURNING awarded_points
            """
          ).first()
          claimedDailyBonus = dailyRow != nil
        }
      }

      let points = PassProgressEngine.pointsAwarded(
        for: passOutcome,
        ownsPass: ownsPass,
        isDailyFirstMatch: claimedDailyBonus,
        seriesGame: seriesGame,
        season: seasonDef
      )

      if points > 0 {
        try await sql.raw(
          """
          UPDATE pass_match_credits
          SET points_awarded = \(bind: points)
          WHERE user_id = \(bind: userId) AND match_id = \(bind: matchId)
          """
        ).run()

        try await sql.raw(
          """
          INSERT INTO user_passes (user_id, season_id, owns_pass, owns_completion, earned_points, updated_at)
          VALUES (\(bind: userId), \(bind: targetSeasonId), false, false, \(bind: points), now())
          ON CONFLICT (user_id, season_id) DO UPDATE
          SET earned_points = user_passes.earned_points + EXCLUDED.earned_points,
              updated_at = now()
          """
        ).run()
      }

      // Printing Press Object Mastery: increment debates_count for equipped wearables & stage theme
      // strictly on completed/eligible human debates (0 on quits, idle timeouts, bots, or exhibitions).
      if eligibleForBonusAndMastery, let pair = seatLooks[userId] {
        var masteryKeys: [String] = []
        if let look = pair.0 {
          masteryKeys = ObjectMasteryEngine.equippedKeys(
            look: look, stageLook: pair.1 ?? .standardBroadsheet)
        } else if let stageLook = pair.1, StageCatalog.theme(id: stageLook.themeId) != nil {
          masteryKeys = [ObjectMasteryEngine.stageThemeKey(themeId: stageLook.themeId)]
        }
        for key in Set(masteryKeys).sorted() {
          try await sql.raw(
            """
            INSERT INTO user_item_mastery (user_id, item_key, debates_count, updated_at)
            VALUES (\(bind: userId), \(bind: key), 1, now())
            ON CONFLICT (user_id, item_key) DO UPDATE
            SET debates_count = user_item_mastery.debates_count + 1,
                updated_at = now()
            """
          ).run()
        }
      }
    }
  }

  // MARK: - Content Pass Library

  public func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
    let db = try sql()
    return try await loadUserPassLibrary(userId: userId, on: db)
  }

  func loadUserPassLibrary(userId: UUID, on sql: any SQLDatabase) async throws
    -> UserPassLibrary
  {
    let exists =
      try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId)").first() != nil
    guard exists else { throw MatchStoreError.accountNotFound }

    let activeRow = try await sql.raw(
      "SELECT active_season_id FROM user_active_pass WHERE user_id = \(bind: userId)"
    ).first()
    let selectedActive = try activeRow?.decode(column: "active_season_id", as: String.self)

    let passRows = try await sql.raw(
      """
      SELECT
        up.season_id,
        CASE
          WHEN \(bind: allowSandboxReceipts) = true THEN up.owns_pass
          ELSE up.owns_pass AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          )
        END AS owns_pass,
        CASE
          WHEN \(bind: allowSandboxReceipts) = true THEN up.owns_completion
          ELSE up.owns_pass AND up.owns_completion AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          ) AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'completion'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'completion'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          )
        END AS owns_completion,
        up.earned_points,
        up.purchased_at,
        up.completed_at
      FROM user_passes up
      WHERE up.user_id = \(bind: userId)
      ORDER BY up.season_id ASC
      """
    ).all()

    struct RawPassRow {
      let ownsPass: Bool
      let ownsCompletion: Bool
      let earnedPoints: Int
      let purchasedAt: Date?
      let completedAt: Date?
    }
    var passMap: [String: RawPassRow] = [:]
    for row in passRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      passMap[sid] = RawPassRow(
        ownsPass: try row.decode(column: "owns_pass", as: Bool.self),
        ownsCompletion: try row.decode(column: "owns_completion", as: Bool.self),
        earnedPoints: try row.decode(column: "earned_points", as: Int.self),
        purchasedAt: try row.decode(column: "purchased_at", as: Date?.self),
        completedAt: try row.decode(column: "completed_at", as: Date?.self)
      )
    }

    let claimRows = try await sql.raw(
      """
      SELECT season_id, track, level, claimed_via_pass
      FROM pass_claimed_rewards
      WHERE user_id = \(bind: userId)
      """
    ).all()
    var freeClaims: [String: Set<Int>] = [:]
    var paidClaims: [String: Set<Int>] = [:]
    for row in claimRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      let track = try row.decode(column: "track", as: String.self)
      let level = try row.decode(column: "level", as: Int.self)
      let claimedViaPass = try row.decode(column: "claimed_via_pass", as: Bool.self)
      let ownsSeasonPass = passMap[sid]?.ownsPass ?? false
      if track == PassTrackKind.free.rawValue {
        // Free rewards claimed in-season (`claimed_via_pass == false`) persist forever; Free
        // rewards reopened post-season via a Paid Pass require live `owns_pass == true` so
        // refunding the Pass revokes them cleanly (and refund reversal restores them!).
        if !claimedViaPass || ownsSeasonPass {
          freeClaims[sid, default: []].insert(level)
        }
      } else if track == PassTrackKind.paid.rawValue {
        paidClaims[sid, default: []].insert(level)
      }
    }

    let dailyClaimedToday =
      try await sql.raw(
        """
        SELECT 1
        FROM pass_daily_bonus_dates
        WHERE user_id = \(bind: userId)
          AND bonus_date = (now() AT TIME ZONE 'UTC')::date
        LIMIT 1
        """
      ).first() != nil

    let offerRows = try await sql.raw(
      """
      SELECT
        season_id,
        CASE
          WHEN offer_state = 'special_reoffer'
            AND (now() < special_starts_at OR now() >= special_ends_at)
          THEN 'vault_closed'
          ELSE offer_state
        END AS effective_state,
        CASE
          WHEN offer_state = 'special_reoffer'
            AND now() >= special_starts_at AND now() < special_ends_at
          THEN special_ends_at
          ELSE NULL
        END AS effective_ends_at
      FROM pass_season_offers
      """
    ).all()
    var offerStates: [String: (PassSeasonOfferState, Date?)] = [:]
    for row in offerRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      let rawState = try row.decode(column: "effective_state", as: String.self)
      let endsAt = try row.decode(column: "effective_ends_at", as: Date?.self)
      offerStates[sid] = (PassSeasonOfferState(rawValue: rawState) ?? .active, endsAt)
    }

    let masteryRows = try await sql.raw(
      """
      SELECT item_key, debates_count
      FROM user_item_mastery
      WHERE user_id = \(bind: userId)
      """
    ).all()
    var mastery: [String: Int] = [:]
    for row in masteryRows {
      let key = try row.decode(column: "item_key", as: String.self)
      let count = try row.decode(column: "debates_count", as: Int.self)
      if count > 0 {
        mastery[key] = count
      }
    }

    let allSeasonIds = Set(passMap.keys)
      .union(freeClaims.keys)
      .union(paidClaims.keys)
      .union(offerStates.keys)
      .sorted()

    let records: [UserPassRecord] = allSeasonIds.map { sid in
      let raw = passMap[sid]
      let offer = offerStates[sid] ?? (.active, nil)
      return UserPassRecord(
        seasonId: sid,
        ownsPass: raw?.ownsPass ?? false,
        ownsCompletion: raw?.ownsCompletion ?? false,
        earnedPoints: raw?.earnedPoints ?? 0,
        purchasedAt: raw?.purchasedAt,
        completedAt: raw?.completedAt,
        claimedFreeLevels: freeClaims[sid] ?? [],
        claimedPaidLevels: paidClaims[sid] ?? [],
        offerState: offer.0,
        specialOfferEndsAt: offer.1,
        dailyBonusClaimedToday: dailyClaimedToday
      )
    }
    return UserPassLibrary(
      selectedActivePassId: selectedActive, passes: records, itemMastery: mastery)
  }

  public func claimPassRewards(
    userId: UUID,
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws -> UserPassLibrary {
    guard let season = PassCatalog.season(id: seasonId) else {
      throw MatchStoreError.invalidPassSeason
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      let currentLib = try await loadUserPassLibrary(userId: userId, on: sql)
      let entitlement =
        currentLib.entitlementsBySeason[seasonId] ?? PassEntitlement(seasonId: seasonId)

      if claimAll {
        let claimable = PassProgressEngine.claimableRewards(for: entitlement, in: season)
        for pair in claimable {
          let viaPass = pair.track == .paid || entitlement.offerState != .active
          try await sql.raw(
            """
            INSERT INTO pass_claimed_rewards (user_id, season_id, track, level, claimed_via_pass, claimed_at)
            VALUES (\(bind: userId), \(bind: seasonId), \(bind: pair.track.rawValue), \(bind: Int16(pair.level)), \(bind: viaPass), now())
            ON CONFLICT (user_id, season_id, track, level) DO UPDATE
              SET claimed_via_pass = (pass_claimed_rewards.claimed_via_pass AND EXCLUDED.claimed_via_pass)
            """
          ).run()
        }
        return try await loadUserPassLibrary(userId: userId, on: sql)
      }

      guard let track, let level, level >= 1, level <= season.maxLevel else {
        throw MatchStoreError.passClaimNotEligible
      }
      if track == .paid && !entitlement.ownsPass {
        throw MatchStoreError.passNotOwned
      }
      // Idempotent retry when this exact (track, level) is already claimed & still owned.
      if (track == .free && entitlement.claimedFreeLevels.contains(level))
        || (track == .paid && entitlement.ownsPass && entitlement.claimedPaidLevels.contains(level))
        || (entitlement.ownsPass && entitlement.ownsCompletion)
      {
        return currentLib
      }
      guard
        PassProgressEngine.canClaim(
          track: track, level: level, entitlement: entitlement, in: season)
      else {
        throw MatchStoreError.passClaimNotEligible
      }

      let viaPass = track == .paid || entitlement.offerState != .active
      try await sql.raw(
        """
        INSERT INTO pass_claimed_rewards (user_id, season_id, track, level, claimed_via_pass, claimed_at)
        VALUES (\(bind: userId), \(bind: seasonId), \(bind: track.rawValue), \(bind: Int16(level)), \(bind: viaPass), now())
        ON CONFLICT (user_id, season_id, track, level) DO UPDATE
          SET claimed_via_pass = (pass_claimed_rewards.claimed_via_pass AND EXCLUDED.claimed_via_pass)
        """
      ).run()

      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  public func setPassSeasonOffer(
    seasonId: String,
    offerState: PassSeasonOfferState,
    specialStartsAt: Date?,
    specialEndsAt: Date?
  ) async throws {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    if offerState == .specialReoffer {
      guard let start = specialStartsAt, let end = specialEndsAt, end > start else {
        throw MatchStoreError.invalidPassSeason
      }
    }
    try await sql().raw(
      """
      INSERT INTO pass_season_offers (season_id, offer_state, special_starts_at, special_ends_at, updated_at)
      VALUES (\(bind: seasonId), \(bind: offerState.rawValue), \(bind: specialStartsAt), \(bind: specialEndsAt), now())
      ON CONFLICT (season_id) DO UPDATE
      SET offer_state = EXCLUDED.offer_state,
          special_starts_at = EXCLUDED.special_starts_at,
          special_ends_at = EXCLUDED.special_ends_at,
          updated_at = now()
      """
    ).run()
  }

  public func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR SHARE").first()
        != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      if seasonId != PassCatalog.activeSeasonId {
        let ownsPass = try await hasEffectivePassOwnership(
          userId: userId, seasonId: seasonId, on: sql)
        if !ownsPass {
          if PassCatalog.season(id: seasonId) != nil {
            throw MatchStoreError.passNotOwned
          }
          throw MatchStoreError.invalidPassSeason
        }
      }

      try await sql.raw(
        """
        INSERT INTO user_active_pass (user_id, active_season_id, updated_at)
        VALUES (\(bind: userId), \(bind: seasonId), now())
        ON CONFLICT (user_id) DO UPDATE
        SET active_season_id = EXCLUDED.active_season_id,
            updated_at = now()
        """
      ).run()

      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  public func grantPassEntitlement(
    userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    guard !ownsCompletion || ownsPass else {
      throw MatchStoreError.passNotOwned
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      let seasonDef = PassCatalog.season(id: seasonId)
      if ownsPass {
        let existingPass = try await sql.raw(
          """
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass' AND status = 'active'
          LIMIT 1
          """
        ).first()
        if existingPass == nil {
          let grantId = "grant:\(UUID().uuidString.lowercased()):pass"
          let productId = seasonDef?.passProductId ?? "grant.pass.\(seasonId)"
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: grantId), \(bind: grantId), \(bind: userId), \(bind: productId),
              \(bind: seasonId), 'pass', 'Production', 'active', \(bind: userId),
              now(), NULL, now(), now()
            )
            """
          ).run()
        }
      }
      if ownsCompletion {
        let existingComp = try await sql.raw(
          """
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
            AND purchase_kind = 'completion' AND status = 'active'
          LIMIT 1
          """
        ).first()
        if existingComp == nil {
          let grantId = "grant:\(UUID().uuidString.lowercased()):completion"
          let productId = seasonDef?.completionProductId ?? "grant.completion.\(seasonId)"
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: grantId), \(bind: grantId), \(bind: userId), \(bind: productId),
              \(bind: seasonId), 'completion', 'Production', 'active', \(bind: userId),
              now(), NULL, now(), now()
            )
            """
          ).run()
        }
      }

      try await recomputeUserPassFromTransactions(userId: userId, seasonId: seasonId, on: sql)
      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  private struct CanonicalLockOwnerChangedRetry: Error {}

  public func recordVerifiedPurchase(
    userId: UUID,
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    // Commit revocation BEFORE throwing so a revoked receipt sent during Restore/Verify is persisted.
    if let revokedAt = transaction.revocationDate {
      _ = try await applyPurchaseRevocation(
        transaction: transaction,
        seasonId: seasonId,
        kind: kind,
        revokedAt: revokedAt
      )
      throw MatchStoreError.purchaseRevoked
    }
    return try await transactionWithResult { sql in
      // Canonical lock order: users -> purchase_transactions -> user_passes
      let userExists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard userExists else { throw MatchStoreError.accountNotFound }

      // Enforce appAccountToken binding when the originating account still exists (prevents
      // wrong-account claim on shared devices while still allowing restore after account deletion).
      if let token = transaction.appAccountToken, token != userId {
        let tokenOwnerExists =
          try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: token)").first() != nil
        if tokenOwnerExists {
          throw MatchStoreError.purchaseBoundToAnotherAccount
        }
      }
      // Never write back a deleted account's UUID when rebinding on restore.
      let safeAccountToken: UUID? = (transaction.appAccountToken == userId) ? userId : nil

      // Atomic insert-if-absent followed by FOR UPDATE closes the concurrent first-claim race.
      // If a later check throws (e.g. passNotOwned), Postgres rolls back the entire transaction.
      try await sql.raw(
        """
        INSERT INTO purchase_transactions (
          original_transaction_id, transaction_id, user_id, product_id, season_id,
          purchase_kind, environment, status, app_account_token, purchased_at,
          revoked_at, signed_at, updated_at
        )
        VALUES (
          \(bind: transaction.originalTransactionId), \(bind: transaction.transactionId),
          \(bind: userId), \(bind: transaction.productId), \(bind: seasonId),
          \(bind: kind.rawValue), \(bind: transaction.environment.rawValue),
          'active', \(bind: safeAccountToken), \(bind: transaction.purchaseDate),
          NULL, \(bind: transaction.signedDate), now()
        )
        ON CONFLICT (original_transaction_id) DO NOTHING
        """
      ).run()

      let lockedRow = try await one(
        sql.raw(
          """
          SELECT user_id, status, signed_at
          FROM purchase_transactions
          WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
          FOR UPDATE
          """
        ))

      let existingOwner = try lockedRow.decode(column: "user_id", as: UUID?.self)
      let existingStatus = try lockedRow.decode(column: "status", as: String.self)
      let existingSignedAt = try lockedRow.decode(column: "signed_at", as: Date.self)

      if let existingOwner, existingOwner != userId {
        throw MatchStoreError.purchaseBoundToAnotherAccount
      }
      if existingStatus == "revoked" && transaction.signedDate <= existingSignedAt {
        throw MatchStoreError.purchaseRevoked
      }

      if kind == .completion {
        let ownsPass = try await hasEffectivePassOwnership(
          userId: userId, seasonId: seasonId, forUpdate: true, on: sql)
        guard ownsPass else {
          throw MatchStoreError.passNotOwned
        }
      }

      try await sql.raw(
        """
        UPDATE purchase_transactions
        SET transaction_id = CASE
              WHEN \(bind: transaction.signedDate) >= signed_at THEN \(bind: transaction.transactionId)
              ELSE transaction_id
            END,
            user_id = \(bind: userId),
            status = 'active',
            app_account_token = COALESCE(\(bind: safeAccountToken), app_account_token),
            revoked_at = NULL,
            signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
            updated_at = now()
        WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
          AND (user_id IS NULL OR user_id = \(bind: userId))
        """
      ).run()

      try await recomputeUserPassFromTransactions(userId: userId, seasonId: seasonId, on: sql)
      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  @discardableResult
  public func applyPurchaseRevocation(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind,
    revokedAt: Date
  ) async throws -> UUID? {
    for _ in 0..<4 {
      do {
        return try await transactionWithResult { sql in
          // Peek user_id so we lock `users` BEFORE `purchase_transactions` (canonical lock order).
          let peek = try await sql.raw(
            """
            SELECT user_id
            FROM purchase_transactions
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).first()
          let peekUserId = try peek?.decode(column: "user_id", as: UUID?.self)
          if let peekUserId {
            _ = try await sql.raw(
              "SELECT 1 FROM users WHERE id = \(bind: peekUserId) FOR NO KEY UPDATE"
            ).first()
          }

          // Persist unknown transactions as revoked (`user_id = NULL`) so pre-refund receipts
          // submitted later can never grant entitlements.
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: transaction.originalTransactionId), \(bind: transaction.transactionId),
              NULL, \(bind: transaction.productId), \(bind: seasonId),
              \(bind: kind.rawValue), \(bind: transaction.environment.rawValue),
              'revoked', NULL, \(bind: transaction.purchaseDate),
              \(bind: revokedAt), \(bind: transaction.signedDate), now()
            )
            ON CONFLICT (original_transaction_id) DO NOTHING
            """
          ).run()

          let locked = try await one(
            sql.raw(
              """
              SELECT user_id, season_id, signed_at
              FROM purchase_transactions
              WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
              FOR UPDATE
              """
            ))

          let ownerId = try locked.decode(column: "user_id", as: UUID?.self)
          let storedSeasonId = try locked.decode(column: "season_id", as: String.self)
          let existingSignedAt = try locked.decode(column: "signed_at", as: Date.self)

          // If ownership changed between peek and lock, abort & retry with the real owner locked first.
          if let ownerId, ownerId != peekUserId {
            throw CanonicalLockOwnerChangedRetry()
          }

          // Ignore stale out-of-order notifications older than recorded state.
          guard transaction.signedDate >= existingSignedAt else {
            return ownerId
          }

          try await sql.raw(
            """
            UPDATE purchase_transactions
            SET transaction_id = \(bind: transaction.transactionId),
                status = 'revoked',
                revoked_at = \(bind: revokedAt),
                signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
                updated_at = now()
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).run()

          if let ownerId {
            try await recomputeUserPassFromTransactions(
              userId: ownerId, seasonId: storedSeasonId, on: sql)
          }
          return ownerId
        }
      } catch is CanonicalLockOwnerChangedRetry {
        continue
      }
    }
    throw CanonicalLockOwnerChangedRetry()
  }

  @discardableResult
  public func applyPurchaseReversal(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UUID? {
    for _ in 0..<4 {
      do {
        return try await transactionWithResult { sql in
          let peek = try await sql.raw(
            """
            SELECT user_id
            FROM purchase_transactions
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).first()
          guard let peek else { return nil }
          let peekUserId = try peek.decode(column: "user_id", as: UUID?.self)
          if let peekUserId {
            _ = try await sql.raw(
              "SELECT 1 FROM users WHERE id = \(bind: peekUserId) FOR NO KEY UPDATE"
            ).first()
          }

          guard
            let locked = try await sql.raw(
              """
              SELECT user_id, season_id, signed_at
              FROM purchase_transactions
              WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
              FOR UPDATE
              """
            ).first()
          else {
            return nil
          }

          let ownerId = try locked.decode(column: "user_id", as: UUID?.self)
          let storedSeasonId = try locked.decode(column: "season_id", as: String.self)
          let existingSignedAt = try locked.decode(column: "signed_at", as: Date.self)

          if let ownerId, ownerId != peekUserId {
            throw CanonicalLockOwnerChangedRetry()
          }

          // Only apply REFUND_REVERSED when signed at or after the recorded state.
          guard transaction.signedDate >= existingSignedAt else {
            return ownerId
          }

          try await sql.raw(
            """
            UPDATE purchase_transactions
            SET transaction_id = \(bind: transaction.transactionId),
                status = 'active',
                revoked_at = NULL,
                signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
                updated_at = now()
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).run()

          if let ownerId {
            try await recomputeUserPassFromTransactions(
              userId: ownerId, seasonId: storedSeasonId, on: sql)
          }
          return ownerId
        }
      } catch is CanonicalLockOwnerChangedRetry {
        continue
      }
    }
    throw CanonicalLockOwnerChangedRetry()
  }

  private func transactionWithResult<T: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> T
  ) async throws -> T {
    try await transaction(body)
  }

  /// Checks whether a user effectively owns the given season's Pass, enforcing `allowSandboxReceipts`
  /// so disabling Sandbox IAP post-review prevents Sandbox-only `purchase_transactions` rows from
  /// granting 2x Pass EXP, switching to vault seasons, or unlocking Pass Completion.
  private func hasEffectivePassOwnership(
    userId: UUID,
    seasonId: String,
    forUpdate: Bool = false,
    on sql: any SQLDatabase
  ) async throws -> Bool {
    let row: (any SQLRow)?
    if forUpdate {
      row = try await sql.raw(
        """
        SELECT owns_pass FROM user_passes
        WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
        FOR UPDATE
        """
      ).first()
    } else {
      row = try await sql.raw(
        """
        SELECT owns_pass FROM user_passes
        WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
        """
      ).first()
    }
    guard try row?.decode(column: "owns_pass", as: Bool.self) == true else {
      return false
    }
    if allowSandboxReceipts {
      return true
    }
    let txRow = try await sql.raw(
      """
      SELECT
        EXISTS (
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId)
            AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass'
            AND status = 'active'
        ) AS has_any_active,
        EXISTS (
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId)
            AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass'
            AND status = 'active'
            AND environment = 'Production'
        ) AS has_prod_active
      """
    ).first()
    let hasAnyActive = try txRow?.decode(column: "has_any_active", as: Bool.self) ?? false
    let hasProdActive = try txRow?.decode(column: "has_prod_active", as: Bool.self) ?? false
    return !hasAnyActive || hasProdActive
  }

  /// Recomputes `user_passes` flags purely from active `purchase_transactions` while preserving
  /// `earned_points` intact (revoking a $9.99 Completion drops the player cleanly back to their
  /// earned level without losing earned points!).
  private func recomputeUserPassFromTransactions(
    userId: UUID, seasonId: String, on sql: any SQLDatabase
  ) async throws {
    let summary = try await one(
      sql.raw(
        """
        SELECT
          COALESCE(BOOL_OR(purchase_kind = 'pass' AND status = 'active'), false) AS has_pass,
          COALESCE(BOOL_OR(purchase_kind = 'completion' AND status = 'active'), false) AS has_completion,
          MIN(purchased_at) FILTER (WHERE purchase_kind = 'pass' AND status = 'active') AS pass_purchased_at,
          MIN(purchased_at) FILTER (WHERE purchase_kind = 'completion' AND status = 'active') AS completion_purchased_at
        FROM purchase_transactions
        WHERE user_id = \(bind: userId)
          AND season_id = \(bind: seasonId)
          AND (\(bind: allowSandboxReceipts) = true OR environment = 'Production')
        """))

    let hasPass = try summary.decode(column: "has_pass", as: Bool.self)
    let rawCompletion = try summary.decode(column: "has_completion", as: Bool.self)
    let hasCompletion = hasPass && rawCompletion
    let passPurchasedAt = try summary.decode(column: "pass_purchased_at", as: Date?.self)
    let completionPurchasedAt = try summary.decode(
      column: "completion_purchased_at", as: Date?.self)

    try await sql.raw(
      """
      INSERT INTO user_passes (
        user_id, season_id, owns_pass, owns_completion, earned_points,
        purchased_at, completed_at, updated_at
      )
      VALUES (
        \(bind: userId), \(bind: seasonId), \(bind: hasPass), \(bind: hasCompletion), 0,
        \(bind: hasPass ? passPurchasedAt : nil),
        \(bind: hasCompletion ? completionPurchasedAt : nil),
        now()
      )
      ON CONFLICT (user_id, season_id) DO UPDATE
      SET owns_pass = EXCLUDED.owns_pass,
          owns_completion = EXCLUDED.owns_completion,
          purchased_at = CASE
            WHEN EXCLUDED.owns_pass THEN COALESCE(user_passes.purchased_at, EXCLUDED.purchased_at, now())
            ELSE NULL
          END,
          completed_at = CASE
            WHEN EXCLUDED.owns_completion THEN COALESCE(user_passes.completed_at, EXCLUDED.completed_at, now())
            ELSE NULL
          END,
          updated_at = now()
      """
    ).run()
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
    // Lock both players' user rows in deterministic UUID order so any overlapping
    // uncommitted withdrawConsent transaction commits before we read bases_consent_version.
    _ = try await sql.raw(
      """
      SELECT id FROM users
      WHERE id IN (
        SELECT user_id FROM match_players
        WHERE match_id = \(bind: matchId) AND user_id IS NOT NULL
      )
      ORDER BY id
      FOR SHARE
      """
    ).all()
    try await sql.raw(
      """
      UPDATE match_players mp
      SET is_active = false,
          bases = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.bases
          END,
          party_id = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_id
          END,
          party_bases = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_bases
          END,
          party_mult_rank_at_match = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_mult_rank_at_match
          END,
          party_votes_delta = CASE
            WHEN EXISTS (
              SELECT 1 FROM users u
              WHERE u.id = mp.user_id AND u.bases_consent_version IS NULL
            ) THEN NULL
            ELSE mp.party_votes_delta
          END
      WHERE mp.match_id = \(bind: matchId)
      """
    ).run()
  }

  private func load(
    matchId: UUID, on sql: any SQLDatabase
  ) async throws -> PersistedMatchBundle {
    let row = try await sql.raw(
      """
      SELECT season_id, status, room_epoch, owner_instance, rules::text AS rules,
             schedule::text AS schedule, reveal_ms, grace_ms, stage_host_seat,
             series_id, series_game, stakes_multiplier, is_computer_match,
             match_origin, election_context, friend_efficiency_bps,
             outcome, end_reason, started_at
      FROM matches WHERE id = \(bind: matchId)
      """
    ).first()
    guard let row else { throw MatchStoreError.matchNotFound }
    let endReason = try row.decode(column: "end_reason", as: String?.self)
    let status = try StoredValues.status(
      row.decode(column: "status", as: String.self), endReason: endReason)
    let stageHostSeat = try row.decode(column: "stage_host_seat", as: Int?.self).map {
      try StoredValues.seat($0)
    }
    let seasonId = try row.decode(column: "season_id", as: String.self)
    let playerRows = try await sql.raw(
      """
      SELECT mp.seat, mp.user_id, mp.computer_difficulty, mp.is_active,
             mp.bases::text AS bases, mp.party_id, mp.party_bases::text AS party_bases,
             mp.party_mult_rank_at_match, mp.party_votes_delta,
             (pspt.public_net_votes + pspt.friend_net_votes) AS season_party_votes_total,
             pspt.effective_votes AS season_effective_votes,
             mp.look::text AS look,
             mp.stage_look::text AS stage_look, mp.half_points, mp.elo_before, mp.elo_after, u.username
      FROM match_players mp
      LEFT JOIN users u ON u.id = mp.user_id
      LEFT JOIN player_season_party_totals pspt
        ON pspt.season_id = \(bind: seasonId)
       AND pspt.user_id = mp.user_id
       AND pspt.party_id = mp.party_id
       AND pspt.is_active_affiliation = true
      WHERE mp.match_id = \(bind: matchId)
      ORDER BY mp.seat
      """
    ).all()
    let players = try playerRows.map { try player($0, logger: sql.logger) }
    var multRankBySeat: [PlayerSeat: Int] = [:]
    for pRow in playerRows {
      let s = try StoredValues.seat(pRow.decode(column: "seat", as: Int.self))
      if let rank = try pRow.decode(column: "party_mult_rank_at_match", as: Int?.self) {
        multRankBySeat[s] = rank
      }
    }
    let turns = try await sql.raw(
      "SELECT * FROM match_turns WHERE match_id = \(bind: matchId) ORDER BY turn_index"
    ).all().map(turn)

    let seriesId = try row.decode(column: "series_id", as: UUID?.self)
    let seriesGame = try row.decode(column: "series_game", as: Int.self)
    let isComputerMatch = try row.decode(column: "is_computer_match", as: Bool.self)
    let matchOrigin =
      MatchOrigin(rawValue: try row.decode(column: "match_origin", as: Int.self))
      ?? (isComputerMatch ? .computerFallback : .publicQueue)
    let electionContext =
      PersistedElectionContext(
        rawValue: try row.decode(column: "election_context", as: Int.self))
      ?? (isComputerMatch ? .computerFallback : .generalElection)
    let friendEfficiencyBps = try row.decode(column: "friend_efficiency_bps", as: Int.self)
    let seriesState = try await loadSeriesState(
      matchId: matchId, seriesId: seriesId, seriesGame: seriesGame, players: players, on: sql)

    let p1Player = players.first { $0.seat == .playerOne }
    let p2Player = players.first { $0.seat == .playerTwo }
    var p1CaucusRank: Int?
    var p2CaucusRank: Int?
    if electionContext == .partyPrimary,
      let sharedParty = p1Player?.partyId, sharedParty == p2Player?.partyId
    {
      if let p1Uid = p1Player?.userId {
        p1CaucusRank = try await loadCaucusRank(
          seasonId: seasonId, partyId: sharedParty, userId: p1Uid, on: sql)
      }
      if let p2Uid = p2Player?.userId {
        p2CaucusRank = try await loadCaucusRank(
          seasonId: seasonId, partyId: sharedParty, userId: p2Uid, on: sql)
      }
    }
    let p1PriorNet: Int
    let p2PriorNet: Int
    if let seriesId, matchOrigin == .publicQueue, seriesGame > 1 {
      p1PriorNet =
        if let p1Uid = p1Player?.userId {
          try await loadPriorSeriesNetVotes(seriesId: seriesId, userId: p1Uid, on: sql)
        } else { 0 }
      p2PriorNet =
        if let p2Uid = p2Player?.userId {
          try await loadPriorSeriesNetVotes(seriesId: seriesId, userId: p2Uid, on: sql)
        } else { 0 }
    } else {
      p1PriorNet = 0
      p2PriorNet = 0
    }
    let isRatedForBanner: Bool
    if matchOrigin == .publicQueue,
      let p1Uid = p1Player?.userId,
      let p2Uid = p2Player?.userId
    {
      let priorSeries = try await countPriorRatedSeriesLast24h(
        between: p1Uid, and: p2Uid, excludingSeriesId: seriesId, excludingMatchId: matchId,
        on: sql)
      isRatedForBanner = (priorSeries == 0)
    } else {
      isRatedForBanner = true
    }
    let p1Eligible =
      if let p1Uid = p1Player?.userId {
        try await isSeasonAffiliationElectorallyEligible(
          seasonId: seasonId, userId: p1Uid, on: sql)
      } else { true }
    let p2Eligible =
      if let p2Uid = p2Player?.userId {
        try await isSeasonAffiliationElectorallyEligible(
          seasonId: seasonId, userId: p2Uid, on: sql)
      } else { true }
    let p1Banner = Self.buildElectionBanner(
      yourPartyId: p1Player?.partyId,
      opponentPartyId: p2Player?.partyId,
      yourPartyRank: multRankBySeat[.playerOne] ?? 1,
      opponentPartyRank: multRankBySeat[.playerTwo] ?? 1,
      yourCaucusRank: p1CaucusRank,
      opponentCaucusRank: p2CaucusRank,
      origin: matchOrigin,
      context: electionContext,
      seriesGame: seriesGame,
      friendEfficiencyBps: friendEfficiencyBps,
      priorSeriesNetVotes: p1PriorNet,
      isRated: isRatedForBanner && p1Eligible
    )
    let p2Banner = Self.buildElectionBanner(
      yourPartyId: p2Player?.partyId,
      opponentPartyId: p1Player?.partyId,
      yourPartyRank: multRankBySeat[.playerTwo] ?? 1,
      opponentPartyRank: multRankBySeat[.playerOne] ?? 1,
      yourCaucusRank: p2CaucusRank,
      opponentCaucusRank: p1CaucusRank,
      origin: matchOrigin,
      context: electionContext,
      seriesGame: seriesGame,
      friendEfficiencyBps: friendEfficiencyBps,
      priorSeriesNetVotes: p2PriorNet,
      isRated: isRatedForBanner && p2Eligible
    )

    return PersistedMatchBundle(
      matchId: matchId,
      seasonId: seasonId,
      status: status,
      roomEpoch: try row.decode(column: "room_epoch", as: Int.self),
      ownerInstance: try row.decode(column: "owner_instance", as: UUID.self),
      rules: try StoredValues.decode(
        RuleSet.self, from: row.decode(column: "rules", as: String.self)),
      schedule: try StoredValues.decode(
        TopicSchedule.self, from: row.decode(column: "schedule", as: String.self)),
      revealMs: try row.decode(column: "reveal_ms", as: Int.self),
      graceMs: try row.decode(column: "grace_ms", as: Int.self),
      stageHostSeat: stageHostSeat,
      seriesId: seriesId,
      seriesGame: seriesGame,
      stakesMultiplier: try row.decode(column: "stakes_multiplier", as: Int.self),
      isComputerMatch: isComputerMatch,
      matchOrigin: matchOrigin,
      electionContext: electionContext,
      friendEfficiencyBps: friendEfficiencyBps,
      p1ElectionBanner: p1Banner,
      p2ElectionBanner: p2Banner,
      seriesState: seriesState,
      outcome: try row.decode(column: "outcome", as: String?.self).map {
        try StoredValues.outcome($0)
      },
      endReason: status == .voided ? nil : try endReason.map { try StoredValues.endReason($0) },
      players: players,
      turns: turns,
      startedAt: try row.decode(column: "started_at", as: Date?.self))
  }

  private func loadSeriesState(
    matchId: UUID,
    seriesId: UUID?,
    seriesGame: Int,
    players: [PersistedMatchPlayer],
    on sql: any SQLDatabase
  ) async throws -> RematchSeriesState? {
    guard let effectiveSeriesId = seriesId ?? (seriesGame > 1 ? matchId : nil) else {
      return nil
    }
    let curP1 = players.first { $0.seat == .playerOne }?.userId
    let curP2 = players.first { $0.seat == .playerTwo }?.userId

    let priorRows = try await sql.raw(
      """
      SELECT m.outcome, p1.user_id AS p1_user_id, p2.user_id AS p2_user_id
      FROM matches m
      LEFT JOIN match_players p1 ON p1.match_id = m.id AND p1.seat = 1
      LEFT JOIN match_players p2 ON p2.match_id = m.id AND p2.seat = 2
      WHERE (m.series_id = \(bind: effectiveSeriesId) OR m.id = \(bind: effectiveSeriesId))
        AND m.id <> \(bind: matchId)
        AND m.status = 'finished'
        AND m.end_reason IS DISTINCT FROM 'voided'
      ORDER BY m.series_game ASC, m.started_at ASC
      """
    ).all()

    var p1Wins = 0
    var p2Wins = 0
    var draws = 0
    for prior in priorRows {
      guard let rawOutcome = try prior.decode(column: "outcome", as: String?.self) else {
        continue
      }
      let outcome = try StoredValues.outcome(rawOutcome)
      let priorP1 = try prior.decode(column: "p1_user_id", as: UUID?.self)
      let priorP2 = try prior.decode(column: "p2_user_id", as: UUID?.self)
      switch outcome {
      case .winner(.playerOne):
        if let priorP1 {
          if priorP1 == curP1 { p1Wins += 1 } else if priorP1 == curP2 { p2Wins += 1 }
        }
      case .winner(.playerTwo):
        if let priorP2 {
          if priorP2 == curP1 { p1Wins += 1 } else if priorP2 == curP2 { p2Wins += 1 }
        }
      case .draw:
        draws += 1
      }
    }

    let promptRows = try await sql.raw(
      """
      SELECT mt.prompt_id
      FROM match_turns mt
      JOIN matches m ON m.id = mt.match_id
      WHERE (m.series_id = \(bind: effectiveSeriesId) OR m.id = \(bind: effectiveSeriesId))
        AND m.id <> \(bind: matchId)
        AND m.status = 'finished'
        AND mt.resolved_at IS NOT NULL
        AND mt.prompt_id IS NOT NULL
      ORDER BY m.series_game ASC, m.started_at ASC, mt.turn_index ASC
      """
    ).all()

    var usedPromptIds: [String] = []
    var seenPrompts = Set<String>()
    for pRow in promptRows {
      let pid = try pRow.decode(column: "prompt_id", as: String.self)
      if seenPrompts.insert(pid).inserted {
        usedPromptIds.append(pid)
      }
    }

    return RematchSeriesState(
      seriesId: effectiveSeriesId.uuidString.lowercased(),
      gameNumber: seriesGame,
      p1Wins: p1Wins,
      p2Wins: p2Wins,
      draws: draws,
      usedPromptIds: usedPromptIds
    )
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
    var stageLook: StageLook?
    if let text = try row.decode(column: "stage_look", as: String?.self) {
      do {
        stageLook = try StoredValues.decode(StageLook.self, from: text)
      } catch {
        logger.warning("Ignored a stored stage look: \(String(reflecting: error))")
      }
    }
    let difficulty = try row.decode(column: "computer_difficulty", as: String?.self)
      .flatMap(ComputerMatchDifficulty.init(rawValue:))
    let rawUsername = try row.decode(column: "username", as: String?.self)
    let resolvedUsername =
      difficulty.map(MatchStatsHelper.computerStageName(for:)) ?? rawUsername
    return PersistedMatchPlayer(
      seat: try StoredValues.seat(row.decode(column: "seat", as: Int.self)),
      userId: try row.decode(column: "user_id", as: UUID?.self),
      isActive: try row.decode(column: "is_active", as: Bool.self),
      bases: try row.decode(column: "bases", as: String?.self).map {
        try StoredValues.decode(CategoryBaseProfile.self, from: $0)
      },
      look: look,
      halfPoints: try row.decode(column: "half_points", as: Int.self),
      eloBefore: try row.decode(column: "elo_before", as: Int?.self),
      eloAfter: try row.decode(column: "elo_after", as: Int?.self),
      username: resolvedUsername,
      stageLook: stageLook,
      computerDifficulty: difficulty,
      partyId: try row.decode(column: "party_id", as: String?.self),
      partyBases: try row.decode(column: "party_bases", as: String?.self).map {
        try StoredValues.decode(CategoryBaseProfile.self, from: $0)
      },
      partyVotesDelta: try row.decode(column: "party_votes_delta", as: Int?.self),
      seasonPartyVotesTotal: try row.decode(column: "season_party_votes_total", as: Int?.self),
      seasonEffectiveVotes: try row.decode(column: "season_effective_votes", as: Int?.self))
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
      p1IsAutoPick: try row.decode(column: "p1_is_auto_pick", as: Bool.self),
      p2IsAutoPick: try row.decode(column: "p2_is_auto_pick", as: Bool.self),
      p1LatencyMs: try row.decode(column: "p1_latency_ms", as: Int?.self),
      p2LatencyMs: try row.decode(column: "p2_latency_ms", as: Int?.self),
      result: result)
  }

  // MARK: - Stats, Report Cards & Moderation

  public func loadPlayerReportCard(userId: UUID) async throws -> PlayerReportCard {
    let db = try sql()
    let consentRow = try await db.raw(
      "SELECT bases_consent_version FROM users WHERE id = \(bind: userId)"
    ).first()
    let consentVersion = try consentRow?.decode(column: "bases_consent_version", as: Int?.self)
    guard consentVersion != nil else {
      return PlayerStatsAccumulator().reportCard()
    }
    return try await loadAccumulator(userId: userId, on: db).reportCard()
  }

  public func loadYourStats(userId: UUID) async throws -> WireYourStatsResponse {
    try await transaction { sql in
      guard
        let userRow = try await sql.raw(
          """
          SELECT season_computer_net_gain
          FROM users
          WHERE id = \(bind: userId)
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      let netGain = try userRow.decode(column: "season_computer_net_gain", as: Int.self)
      let accumulator = try await loadAccumulator(userId: userId, on: sql)

      let historyRows = try await sql.raw(
        """
        SELECT recorded_at, rating_after, delta, stakes_multiplier
        FROM player_rating_history
        WHERE user_id = \(bind: userId)
        ORDER BY recorded_at DESC
        LIMIT 50
        """
      ).all()
      let ratingHistory = try historyRows.reversed().map { row in
        WireRatingHistoryPoint(
          recordedAt: try row.decode(column: "recorded_at", as: Date.self),
          rating: try row.decode(column: "rating_after", as: Int.self),
          delta: try row.decode(column: "delta", as: Int.self),
          stakesMultiplier: try row.decode(column: "stakes_multiplier", as: Int.self)
        )
      }

      let stageLook = try await loadLatestStageLook(userId: userId, on: sql)
      return WireYourStatsResponse(
        summary: accumulator.summary(),
        ratingHistory: ratingHistory,
        seasonComputerNetGain: netGain,
        seasonComputerNetGainCap: RatingSystem.computerSeasonNetGainCap,
        stageLook: stageLook
      )
    }
  }

  public func loadPlayerProfile(
    targetUserId: UUID, viewerUserId: UUID
  ) async throws -> WirePlayerProfileResponse? {
    try await transaction { sql in
      guard
        let userRow = try await sql.raw(
          """
          SELECT id, username, current_season_elo, lifetime_best_elo, look::text AS look,
                 bases_consent_version, party_id
          FROM users
          WHERE id = \(bind: targetUserId)
          """
        ).first()
      else {
        return nil
      }

      // Hide blocker's profile from a user they have blocked (404 playerNotFound).
      let targetBlockedViewer =
        try await sql.raw(
          """
          SELECT 1 FROM player_blocks
          WHERE blocker_user_id = \(bind: targetUserId) AND blocked_user_id = \(bind: viewerUserId)
          LIMIT 1
          """
        ).first() != nil
      if targetBlockedViewer {
        return nil
      }

      let latestRow = try await sql.raw(
        """
        SELECT mp.look::text AS look, mp.stage_look::text AS stage_look
        FROM match_players mp
        JOIN matches m ON m.id = mp.match_id
        WHERE mp.user_id = \(bind: targetUserId)
          AND (mp.look IS NOT NULL OR mp.stage_look IS NOT NULL)
        ORDER BY COALESCE(m.finished_at, m.started_at) DESC, m.id
        LIMIT 1
        """
      ).first()

      let matchLook = try latestRow?.decode(column: "look", as: String?.self).flatMap {
        try? StoredValues.decode(CandidateLook.self, from: $0)
      }
      let userLook = try userRow.decode(column: "look", as: String?.self).flatMap {
        try? StoredValues.decode(CandidateLook.self, from: $0)
      }
      let resolvedLook = matchLook ?? userLook ?? .boarMagnate

      let resolvedStageLook =
        try latestRow?.decode(column: "stage_look", as: String?.self).flatMap {
          try? StoredValues.decode(StageLook.self, from: $0)
        } ?? .standardBroadsheet

      let badgeRows = try await sql.raw(
        """
        SELECT season_id, badge, awarded_at
        FROM user_badges
        WHERE user_id = \(bind: targetUserId)
        ORDER BY season_id DESC
        """
      ).all()
      let badges = try badgeRows.map { row in
        WireSeasonBadge(
          seasonId: try row.decode(column: "season_id", as: String.self),
          badge: WireBadgeTier(rawValue: try row.decode(column: "badge", as: String.self)),
          awardedAt: try row.decode(column: "awarded_at", as: Date.self)
        )
      }

      let consentVersion = try userRow.decode(column: "bases_consent_version", as: Int?.self)
      let accumulator: PlayerStatsAccumulator =
        if consentVersion != nil {
          try await loadAccumulator(userId: targetUserId, on: sql)
        } else {
          PlayerStatsAccumulator()
        }
      let isBlocked =
        try await sql.raw(
          """
          SELECT 1 FROM player_blocks
          WHERE blocker_user_id = \(bind: viewerUserId) AND blocked_user_id = \(bind: targetUserId)
          LIMIT 1
          """
        ).first() != nil

      return WirePlayerProfileResponse(
        userId: try userRow.decode(column: "id", as: UUID.self),
        username: try userRow.decode(column: "username", as: String?.self),
        currentSeasonElo: try userRow.decode(column: "current_season_elo", as: Int.self),
        lifetimeBestElo: try userRow.decode(column: "lifetime_best_elo", as: Int.self),
        look: resolvedLook,
        stageLook: resolvedStageLook,
        badges: badges,
        reportCard: WirePlayerReportCard(from: accumulator.reportCard()),
        isBlocked: isBlocked,
        partyId: (consentVersion ?? 0) >= GameWire.currentConsentVersion
          ? try userRow.decode(column: "party_id", as: String?.self) : nil
      )
    }
  }

  public func submitPlayerReport(
    reporterId: UUID, reportedId: UUID, reason: WireReportReason, details: String?
  ) async throws -> UUID {
    guard reporterId != reportedId else { throw MatchStoreError.cannotReportSelf }
    guard let reasonSQL = MatchStatsHelper.reportReasonSQL(reason) else {
      throw MatchStoreError.invalidStoredData("unsupported report reason")
    }
    return try await transaction { sql in
      guard
        let targetRow = try await sql.raw(
          "SELECT username, apple_sub_hmac FROM users WHERE id = \(bind: reportedId)"
        ).first()
      else { throw MatchStoreError.playerNotFound }
      let reportedUsername = try targetRow.decode(column: "username", as: String?.self)
      let reportedHMAC = try targetRow.decode(column: "apple_sub_hmac", as: Data?.self)

      let reportId = UUID()
      do {
        try await sql.raw(
          """
          INSERT INTO player_reports (
            id, reporter_user_id, reported_user_id, reported_subject_hmac,
            reported_username_snapshot, reason, details, created_at
          )
          VALUES (
            \(bind: reportId), \(bind: reporterId), \(bind: reportedId),
            \(bind: reportedHMAC), \(bind: reportedUsername),
            \(bind: reasonSQL), \(bind: details), now()
          )
          """
        ).run()
      } catch let error as PSQLError
        where error.serverInfo?[.sqlState] == "23505"
        && error.serverInfo?[.constraintName] == "player_reports_unique_pair_reason"
      {
        throw MatchStoreError.reportAlreadySubmitted
      }
      return reportId
    }
  }

  public func blockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    guard blockerId != blockedId else { throw MatchStoreError.cannotReportSelf }
    try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: blockedId)").first() != nil
      guard exists else { throw MatchStoreError.playerNotFound }
      try await sql.raw(
        """
        INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at)
        VALUES (\(bind: blockerId), \(bind: blockedId), now())
        ON CONFLICT (blocker_user_id, blocked_user_id) DO NOTHING
        """
      ).run()
    }
  }

  public func unblockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    try await sql().raw(
      """
      DELETE FROM player_blocks
      WHERE blocker_user_id = \(bind: blockerId) AND blocked_user_id = \(bind: blockedId)
      """
    ).run()
  }

  public func loadBlockedPlayers(userId: UUID) async throws -> BlockedPlayersResponse {
    let rows = try await sql().raw(
      """
      SELECT b.blocked_user_id, u.username, b.created_at
      FROM player_blocks b
      JOIN users u ON u.id = b.blocked_user_id
      WHERE b.blocker_user_id = \(bind: userId)
      ORDER BY b.created_at DESC
      """
    ).all()
    let entries = try rows.map { row in
      WireBlockedPlayer(
        userId: try row.decode(column: "blocked_user_id", as: UUID.self),
        username: try row.decode(column: "username", as: String?.self),
        blockedAt: try row.decode(column: "created_at", as: Date.self)
      )
    }
    return BlockedPlayersResponse(
      blockedUserIds: entries.map(\.userId),
      blockedPlayers: entries
    )
  }

  public func areUsersBlocked(_ a: UUID, _ b: UUID) async throws -> Bool {
    try await areUsersBlocked(a, b, on: try sql())
  }

  func areUsersBlocked(_ a: UUID, _ b: UUID, on sql: any SQLDatabase) async throws -> Bool {
    try await sql.raw(
      """
      SELECT 1 FROM player_blocks
      WHERE (blocker_user_id = \(bind: a) AND blocked_user_id = \(bind: b))
         OR (blocker_user_id = \(bind: b) AND blocked_user_id = \(bind: a))
      LIMIT 1
      """
    ).first() != nil
  }

  public func countPriorRatedSeriesLast24h(
    between a: UUID, and b: UUID, excludingSeriesId: UUID?
  ) async throws -> Int {
    try await countPriorRatedSeriesLast24h(
      between: a, and: b, excludingSeriesId: excludingSeriesId, excludingMatchId: nil, on: try sql()
    )
  }

  private func countPriorRatedSeriesLast24h(
    between a: UUID, and b: UUID, excludingSeriesId: UUID?, excludingMatchId: UUID?,
    on sql: any SQLDatabase
  ) async throws -> Int {
    let row = try await one(
      sql.raw(
        """
        SELECT count(DISTINCT COALESCE(m.series_id, m.id))::integer AS series_count
        FROM matches m
        JOIN match_players mp1 ON mp1.match_id = m.id AND mp1.user_id = \(bind: a)
        JOIN match_players mp2 ON mp2.match_id = m.id AND mp2.user_id = \(bind: b)
        WHERE m.status = 'finished'
          AND m.is_computer_match = false
          AND m.end_reason IS DISTINCT FROM 'voided'
          AND m.end_reason <> 'double_forfeit'
          AND m.finished_at >= now() - interval '24 hours'
          AND (\(bind: excludingMatchId)::uuid IS NULL OR m.id <> \(bind: excludingMatchId)::uuid)
          AND (\(bind: excludingSeriesId)::uuid IS NULL OR COALESCE(m.series_id, m.id) <> \(bind: excludingSeriesId)::uuid)
        """))
    return try row.decode(column: "series_count", as: Int.self)
  }

  private func loadAccumulator(
    userId: UUID, on sql: any SQLDatabase
  ) async throws -> PlayerStatsAccumulator {
    guard
      let row = try await sql.raw(
        "SELECT accumulator::text AS accumulator FROM player_report_cards WHERE user_id = \(bind: userId)"
      ).first(),
      let text = try row.decode(column: "accumulator", as: String?.self)
    else {
      return PlayerStatsAccumulator()
    }
    return try StoredValues.decode(PlayerStatsAccumulator.self, from: text)
  }

  private func loadLatestStageLook(userId: UUID, on sql: any SQLDatabase) async throws -> StageLook
  {
    guard
      let row = try await sql.raw(
        """
        SELECT mp.stage_look::text AS stage_look
        FROM match_players mp
        JOIN matches m ON m.id = mp.match_id
        WHERE mp.user_id = \(bind: userId) AND mp.stage_look IS NOT NULL
        ORDER BY COALESCE(m.finished_at, m.started_at) DESC, m.id
        LIMIT 1
        """
      ).first(),
      let text = try row.decode(column: "stage_look", as: String?.self),
      let decoded = try? StoredValues.decode(StageLook.self, from: text)
    else {
      return .standardBroadsheet
    }
    return decoded
  }
}
