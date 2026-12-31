import Fluent
import Foundation
import GameCore
import GameWire
import SQLKit

/// Executes leaderboard, Hall of Fame, and meta report queries strictly on the dedicated `.reports`
/// 1-connection pool inside a `REPEATABLE READ, READ ONLY` transaction with a 5-second timeout and
/// parallel query workers disabled.
public struct PostgresLeagueReportStore: LeagueReportStore {
  private let database: @Sendable () -> any Database

  public init(database: @escaping @Sendable () -> any Database) {
    self.database = database
  }

  public func loadLeaderboardSnapshot(minimumMatches: Int) async throws -> LeaderboardSnapshot {
    try await readOnlyTransaction { sql in
      let season = try await resolveCurrentSeason(on: sql)
      let rows = try await sql.raw(
        """
        WITH played AS (
          SELECT mp.user_id, count(*) AS matches_played,
                 (array_agg(mp.look ORDER BY m.finished_at DESC, m.id))[1] AS look,
                 (array_agg(mp.stage_look ORDER BY m.finished_at DESC, m.id))[1] AS stage_look,
                 (array_agg(mp.party_id ORDER BY m.finished_at DESC, m.id))[1] AS party_id
          FROM matches m
          JOIN match_players mp ON mp.match_id = m.id
          WHERE m.season_id = \(bind: season.id)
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
          SELECT u.id, COALESCE(u.username, 'Former Candidate') AS username,
                 u.current_season_elo, u.lifetime_best_elo, p.matches_played,
                 p.look, p.stage_look,
                 CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion))
                   THEN COALESCE(u.party_id, p.party_id)
                 END AS party_id,
                 row_number() OVER (
                   ORDER BY u.current_season_elo DESC, u.lifetime_best_elo DESC, u.id
                 ) AS rank
          FROM users u
          JOIN played p ON p.user_id = u.id
        )
        SELECT id, username, current_season_elo, lifetime_best_elo, matches_played,
               CASE WHEN rank <= 100 THEN look::text END AS look,
               CASE WHEN rank <= 100 THEN stage_look::text END AS stage_look,
               CASE WHEN rank <= 100 THEN party_id END AS party_id,
               rank
        FROM ranked
        ORDER BY rank
        """
      ).all()

      let ranked = try rows.map { row in
        let lookText = try row.decode(column: "look", as: String?.self)
        let stageLookText = try row.decode(column: "stage_look", as: String?.self)
        let look: CandidateLook? = lookText.flatMap {
          try? StoredValues.decode(CandidateLook.self, from: $0)
        }
        let stageLook: StageLook? = stageLookText.flatMap {
          try? StoredValues.decode(StageLook.self, from: $0)
        }
        let partyId = try row.decode(column: "party_id", as: String?.self)
        let userId = try row.decode(column: "id", as: UUID.self)
        return RankedLeaderboardRow(
          userId: userId,
          entry: SeasonStandingEntry(
            rank: try row.decode(column: "rank", as: Int.self),
            userId: userId,
            username: try row.decode(column: "username", as: String.self),
            currentSeasonElo: try row.decode(column: "current_season_elo", as: Int.self),
            lifetimeBestElo: try row.decode(column: "lifetime_best_elo", as: Int.self),
            matchesPlayed: try row.decode(column: "matches_played", as: Int.self),
            look: look,
            stageLook: stageLook,
            partyId: partyId
          )
        )
      }

      return LeaderboardSnapshot(
        seasonId: season.id,
        seasonEndsAt: season.endsAt,
        minimumMatches: minimumMatches,
        ranked: ranked
      )
    }
  }

  public func loadUserStandingFallback(userId: UUID, seasonId: String) async throws
    -> UserStandingFallback?
  {
    try await readOnlyTransaction { sql in
      let row = try await sql.raw(
        """
        SELECT u.username, u.current_season_elo, u.lifetime_best_elo,
               (
                 SELECT count(*)
                 FROM matches m
                 JOIN match_players mp ON mp.match_id = m.id
                 WHERE m.season_id = \(bind: seasonId)
                   AND m.status = 'finished'
                   AND m.is_computer_match = false
                   AND m.end_reason <> 'double_forfeit'
                   AND mp.user_id = u.id
                   AND mp.computer_difficulty IS NULL
                   AND mp.elo_after IS NOT NULL
               ) AS matches_played
        FROM users u
        WHERE u.id = \(bind: userId)
        """
      ).first()
      guard let row else { return nil }
      return UserStandingFallback(
        username: try row.decode(column: "username", as: String?.self),
        currentSeasonElo: try row.decode(column: "current_season_elo", as: Int.self),
        lifetimeBestElo: try row.decode(column: "lifetime_best_elo", as: Int.self),
        matchesPlayed: try row.decode(column: "matches_played", as: Int.self)
      )
    }
  }

  public func loadHallOfFame(seasonId: String?) async throws -> HallOfFameResponse {
    if let seasonId, !SeasonIdValidator.isValid(seasonId) {
      throw LeagueReportError.invalidSeasonId(seasonId)
    }
    return try await readOnlyTransaction { sql in
      let availableRows = try await sql.raw(
        """
        SELECT id
        FROM seasons
        WHERE reset_completed_at IS NOT NULL
        ORDER BY ends_at DESC
        """
      ).all()
      let availableSeasons = try availableRows.map { try $0.decode(column: "id", as: String.self) }

      let resolvedId: String
      let isFinal: Bool
      let winningPartyId: String?

      if let requested = seasonId {
        guard
          let row = try await sql.raw(
            "SELECT id, reset_completed_at IS NOT NULL AS is_final, winning_party_id FROM seasons WHERE id = \(bind: requested)"
          ).first()
        else {
          throw LeagueReportError.seasonNotFound(requested)
        }
        resolvedId = try row.decode(column: "id", as: String.self)
        isFinal = try row.decode(column: "is_final", as: Bool.self)
        winningPartyId = try row.decode(column: "winning_party_id", as: String?.self)
      } else if let latestEnded = try await sql.raw(
        """
        SELECT id, reset_completed_at IS NOT NULL AS is_final, winning_party_id
        FROM seasons
        WHERE reset_completed_at IS NOT NULL OR ends_at <= now()
        ORDER BY ends_at DESC
        LIMIT 1
        """
      ).first() {
        resolvedId = try latestEnded.decode(column: "id", as: String.self)
        isFinal = try latestEnded.decode(column: "is_final", as: Bool.self)
        winningPartyId = try latestEnded.decode(column: "winning_party_id", as: String?.self)
      } else {
        let current = try await resolveCurrentSeason(on: sql)
        resolvedId = current.id
        isFinal = false
        winningPartyId = nil
      }

      guard isFinal else {
        return HallOfFameResponse(
          seasonId: resolvedId,
          status: .closing,
          availableSeasons: availableSeasons,
          entries: []
        )
      }

      let rows = try await sql.raw(
        """
        SELECT h.rank,
               h.user_id,
               COALESCE(u.username, 'Former Candidate') AS display_name,
               (h.user_id IS NULL) AS is_former_candidate,
               h.final_elo,
               h.look::text AS look,
               h.stage_look::text AS stage_look,
               CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion)) THEN h.party_id END AS party_id,
               CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion)) THEN h.cabinet_role END AS cabinet_role,
               CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion)) THEN h.cabinet_score END AS cabinet_score
        FROM seasonal_hall_of_fame h
        LEFT JOIN users u ON u.id = h.user_id
        WHERE h.season_id = \(bind: resolvedId)
        ORDER BY h.rank
        """
      ).all()

      var entries = try rows.map { row -> HallOfFameEntry in
        let rank = try row.decode(column: "rank", as: Int.self)
        let isFormerCandidate = try row.decode(column: "is_former_candidate", as: Bool.self)
        let lookText = try row.decode(column: "look", as: String?.self)
        let stageLookText = try row.decode(column: "stage_look", as: String?.self)
        let look: CandidateLook? =
          isFormerCandidate
          ? nil
          : lookText.flatMap {
            try? StoredValues.decode(CandidateLook.self, from: $0)
          }
        let stageLook: StageLook? =
          isFormerCandidate
          ? nil
          : stageLookText.flatMap {
            try? StoredValues.decode(StageLook.self, from: $0)
          }
        let partyId: String? =
          isFormerCandidate ? nil : try row.decode(column: "party_id", as: String?.self)
        let rawCabinetRole: Int? =
          isFormerCandidate ? nil : try row.decode(column: "cabinet_role", as: Int?.self)
        let cabinetRole: WireCabinetRole? =
          switch rawCabinetRole {
          case 1: .president
          case 2: .vicePresident
          default: nil
          }
        let cabinetScore: Int? =
          isFormerCandidate ? nil : try row.decode(column: "cabinet_score", as: Int?.self)
        let badge: WireBadgeTier?
        if isFormerCandidate {
          badge = nil
        } else if rank == 1 {
          badge = .seasonChampion
        } else if rank <= 3 {
          badge = .seasonPodium
        } else if rank <= 10 {
          badge = .seasonTopTen
        } else {
          badge = nil
        }
        let hofUserId = isFormerCandidate ? nil : try row.decode(column: "user_id", as: UUID?.self)
        return HallOfFameEntry(
          rank: rank,
          userId: hofUserId,
          displayName: try row.decode(column: "display_name", as: String.self),
          isFormerCandidate: isFormerCandidate,
          finalElo: try row.decode(column: "final_elo", as: Int?.self),
          look: look,
          stageLook: stageLook,
          badge: badge,
          partyId: partyId,
          cabinetRole: cabinetRole,
          cabinetScore: cabinetScore
        )
      }

      // Load independent `seasonal_cabinet` winners so President (#1) and Vice President (#2)
      // are returned in `cabinet` (including outside Top 100 overall Elo) and annotated on
      // matching Top-100 rows without ever inventing fake ranks or duplicate Former Candidate rows.
      let cabinetRows = try await sql.raw(
        """
        SELECT c.cabinet_role,
               c.user_id,
               COALESCE(u.username, 'Former Candidate') AS display_name,
               (c.user_id IS NULL) AS is_former_candidate,
               c.final_elo,
               c.look::text AS look,
               c.stage_look::text AS stage_look,
               CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion)) THEN c.party_id END AS party_id,
               CASE WHEN u.bases_consent_version >= \(bind: Int16(GameWire.currentConsentVersion)) THEN c.cabinet_score END AS cabinet_score
        FROM seasonal_cabinet c
        LEFT JOIN users u ON u.id = c.user_id
        WHERE c.season_id = \(bind: resolvedId)
        ORDER BY c.cabinet_role ASC
        """
      ).all()

      var cabinet: [WireCabinetLeader] = []
      for cRow in cabinetRows {
        let rawRole = try cRow.decode(column: "cabinet_role", as: Int.self)
        let role: WireCabinetRole = rawRole == 1 ? .president : .vicePresident
        let isFormer = try cRow.decode(column: "is_former_candidate", as: Bool.self)
        let uid = isFormer ? nil : try cRow.decode(column: "user_id", as: UUID?.self)
        let partyId = isFormer ? nil : try cRow.decode(column: "party_id", as: String?.self)
        let cabinetScore =
          isFormer ? nil : try cRow.decode(column: "cabinet_score", as: Int?.self)
        if let uid, let existingIdx = entries.firstIndex(where: { $0.userId == uid }) {
          let existing = entries[existingIdx]
          if existing.cabinetRole == nil && partyId != nil {
            entries[existingIdx] = HallOfFameEntry(
              rank: existing.rank,
              userId: existing.userId,
              displayName: existing.displayName,
              isFormerCandidate: existing.isFormerCandidate,
              finalElo: existing.finalElo,
              look: existing.look,
              stageLook: existing.stageLook,
              badge: existing.badge,
              partyId: existing.partyId ?? partyId,
              cabinetRole: role,
              cabinetScore: cabinetScore
            )
          }
        }

        // Withdrawn-consent active account: omit political Cabinet plaque without showing deleted.
        if !isFormer && partyId == nil {
          continue
        }
        let lookText = try cRow.decode(column: "look", as: String?.self)
        let stageLookText = try cRow.decode(column: "stage_look", as: String?.self)
        let look: CandidateLook? =
          isFormer
          ? nil : lookText.flatMap { try? StoredValues.decode(CandidateLook.self, from: $0) }
        let stageLook: StageLook? =
          isFormer
          ? nil : stageLookText.flatMap { try? StoredValues.decode(StageLook.self, from: $0) }
        cabinet.append(
          WireCabinetLeader(
            role: role,
            userId: uid,
            username: isFormer
              ? "Former Candidate" : try cRow.decode(column: "display_name", as: String.self),
            cabinetScore: cabinetScore ?? 0,
            seasonalElo: isFormer ? 0 : (try cRow.decode(column: "final_elo", as: Int?.self) ?? 0),
            publicNetVotes: 0,
            publicGEMatches: 0,
            look: look,
            stageLook: stageLook
          )
        )
      }

      return HallOfFameResponse(
        seasonId: resolvedId,
        status: .final,
        availableSeasons: availableSeasons,
        entries: entries,
        winningPartyId: winningPartyId,
        cabinet: cabinet.isEmpty ? nil : cabinet
      )
    }
  }

  public func loadMetaReports(seasonId: String?, minimumPlayers: Int) async throws
    -> MetaReportsResponse
  {
    if let seasonId, !SeasonIdValidator.isValid(seasonId) {
      throw LeagueReportError.invalidSeasonId(seasonId)
    }
    return try await readOnlyTransaction { sql in
      let availableRows = try await sql.raw(
        "SELECT id FROM seasons ORDER BY ends_at DESC"
      ).all()
      let availableSeasons = try availableRows.map { try $0.decode(column: "id", as: String.self) }

      let resolvedId: String
      if let seasonId {
        resolvedId = seasonId
      } else {
        resolvedId = try await resolveCurrentSeason(on: sql).id
      }

      let playerRow = try await sql.raw(
        """
        SELECT count(DISTINCT mp.user_id) AS players
        FROM matches m
        JOIN match_players mp ON mp.match_id = m.id
        WHERE m.season_id = \(bind: resolvedId)
          AND m.status = 'finished'
          AND m.is_computer_match = false
          AND m.end_reason IS DISTINCT FROM 'voided'
          AND mp.user_id IS NOT NULL
          AND mp.computer_difficulty IS NULL
        """
      ).first()
      let distinctPlayers = try playerRow?.decode(column: "players", as: Int.self) ?? 0

      guard distinctPlayers >= minimumPlayers else {
        return MetaReportsResponse(
          seasonId: resolvedId,
          availableSeasons: availableSeasons,
          distinctPlayers: distinctPlayers,
          minimumPlayers: minimumPlayers,
          isAvailable: false,
          matchupMatrix: [],
          baseLoyalty: [],
          pickSpeed: [],
          popularParts: []
        )
      }

      let matchupMatrix = try await loadMatchupMatrix(seasonId: resolvedId, on: sql)
      let baseLoyalty = try await loadBaseLoyalty(seasonId: resolvedId, on: sql)
      let pickSpeed = try await loadPickSpeed(seasonId: resolvedId, on: sql)
      let popularParts = try await loadPopularParts(seasonId: resolvedId, on: sql)

      return MetaReportsResponse(
        seasonId: resolvedId,
        availableSeasons: availableSeasons,
        distinctPlayers: distinctPlayers,
        minimumPlayers: minimumPlayers,
        isAvailable: true,
        matchupMatrix: matchupMatrix,
        baseLoyalty: baseLoyalty,
        pickSpeed: pickSpeed,
        popularParts: popularParts
      )
    }
  }

  // MARK: - Report Queries (internal for EXPLAIN plan verification)

  static func matchupMatrixQuery(seasonId: String) -> SQLQueryString {
    """
    WITH cells AS (
      SELECT s.pick, s.opp, count(*) AS picks,
             count(*) FILTER (WHERE s.delta > 0) AS turn_wins,
             sum(s.delta) AS half_points,
             count(*) FILTER (WHERE m.outcome = s.win) AS match_wins,
             count(*) FILTER (WHERE m.outcome = 'draw') AS match_draws
      FROM matches m JOIN match_turns t ON t.match_id = m.id
      CROSS JOIN LATERAL (VALUES
        (t.p1_move, t.p2_move, t.p1_delta_half_points, 'p1_win'),
        (t.p2_move, t.p1_move, t.p2_delta_half_points, 'p2_win')) AS s(pick, opp, delta, win)
      WHERE m.season_id = \(bind: seasonId)
        AND m.status = 'finished'
        AND m.is_computer_match = false
        AND m.end_reason IS DISTINCT FROM 'voided'
        AND t.resolved_at IS NOT NULL
        AND NOT t.p1_is_auto_pick
        AND NOT t.p2_is_auto_pick
        AND num_nonnulls(t.p1_move, t.p2_move) = 2
      GROUP BY s.pick, s.opp)
    SELECT r.pick, c.opp, COALESCE(x.picks, 0) AS picks, COALESCE(x.turn_wins, 0) AS turn_wins,
           COALESCE(x.half_points, 0) AS half_points, COALESCE(x.match_wins, 0) AS match_wins,
           COALESCE(x.match_draws, 0) AS match_draws
    FROM generate_series(0, 4) r(pick) CROSS JOIN generate_series(0, 4) c(opp)
    LEFT JOIN cells x ON x.pick = r.pick AND x.opp = c.opp
    ORDER BY 1, 2
    """
  }

  static func baseLoyaltyQuery(seasonId: String) -> SQLQueryString {
    """
    WITH buckets AS (
      SELECT LEAST(
               abs(s.pick - (mp.bases->'bases'->>t.category)::integer),
               5 - abs(s.pick - (mp.bases->'bases'->>t.category)::integer)
             ) AS distance,
             count(*) AS picks,
             count(*) FILTER (WHERE s.delta > 0) AS turn_wins,
             count(*) FILTER (WHERE s.pick = s.opp) AS ties,
             COALESCE(sum(s.delta), 0) AS half_points,
             count(*) FILTER (WHERE m.outcome = s.win) AS match_wins
      FROM matches m
      JOIN match_turns t ON t.match_id = m.id
      CROSS JOIN LATERAL (VALUES
        (1::smallint, t.p1_move, t.p2_move, t.p1_delta_half_points, 'p1_win'),
        (2::smallint, t.p2_move, t.p1_move, t.p2_delta_half_points, 'p2_win')
      ) AS s(seat, pick, opp, delta, win)
      JOIN match_players mp ON mp.match_id = m.id AND mp.seat = s.seat
      WHERE m.season_id = \(bind: seasonId)
        AND m.status = 'finished'
        AND m.is_computer_match = false
        AND m.end_reason IS DISTINCT FROM 'voided'
        AND t.resolved_at IS NOT NULL
        AND NOT t.p1_is_auto_pick
        AND NOT t.p2_is_auto_pick
        AND num_nonnulls(t.p1_move, t.p2_move) = 2
        AND mp.computer_difficulty IS NULL
        AND mp.bases IS NOT NULL
        AND (mp.bases->'bases'->>t.category) IS NOT NULL
      GROUP BY 1
    )
    SELECT d.distance,
           COALESCE(b.picks, 0) AS picks,
           COALESCE(b.turn_wins, 0) AS turn_wins,
           COALESCE(b.ties, 0) AS ties,
           COALESCE(b.half_points, 0) AS half_points,
           COALESCE(b.match_wins, 0) AS match_wins
    FROM generate_series(0, 2) d(distance)
    LEFT JOIN buckets b ON b.distance = d.distance
    ORDER BY 1
    """
  }

  static func pickSpeedQuery(seasonId: String) -> SQLQueryString {
    """
    SELECT CASE WHEN s.ms = 0 THEN -1 ELSE LEAST(s.ms / 1000, 15) END AS second_bucket,
           count(*) AS picks
    FROM matches m JOIN match_turns t ON t.match_id = m.id
    CROSS JOIN LATERAL (VALUES
      (t.p1_latency_ms, t.p1_is_auto_pick),
      (t.p2_latency_ms, t.p2_is_auto_pick)
    ) AS s(ms, is_auto)
    WHERE m.season_id = \(bind: seasonId)
      AND m.status = 'finished'
      AND m.is_computer_match = false
      AND m.end_reason IS DISTINCT FROM 'voided'
      AND t.resolved_at IS NOT NULL
      AND NOT s.is_auto
      AND s.ms IS NOT NULL
    GROUP BY 1 ORDER BY 1
    """
  }

  static func popularPartsQuery(seasonId: String) -> SQLQueryString {
    """
    SELECT part.slot, part.value, count(DISTINCT mp.user_id) AS players, count(*) AS matches
    FROM matches m JOIN match_players mp ON mp.match_id = m.id
    CROSS JOIN LATERAL (
      SELECT p.key AS slot, p.value->>'item' AS value
      FROM jsonb_each(
        CASE WHEN jsonb_typeof(mp.look->'parts') = 'object' THEN mp.look->'parts' ELSE '{}'::jsonb END
      ) AS p(key, value)
      UNION ALL
      SELECT 'silkColor' AS slot, mp.look->>'silkColor' AS value
      WHERE jsonb_typeof(mp.look->'parts') = 'object'
        AND jsonb_typeof(mp.look->'silkColor') = 'string'
      UNION ALL
      SELECT e.key AS slot, e.value AS value
      FROM jsonb_each_text(
        CASE WHEN jsonb_typeof(mp.look->'emotes') = 'object' THEN mp.look->'emotes' ELSE '{}'::jsonb END
      ) AS e(key, value)
      UNION ALL
      SELECT f.key AS slot, f.value AS value
      FROM jsonb_each_text(
        CASE WHEN jsonb_typeof(mp.look->'parts') = 'object' THEN '{}'::jsonb ELSE mp.look END
      ) AS f(key, value)
    ) AS part(slot, value)
    WHERE m.season_id = \(bind: seasonId)
      AND m.status = 'finished'
      AND m.is_computer_match = false
      AND m.end_reason IS DISTINCT FROM 'voided'
      AND mp.computer_difficulty IS NULL
      AND mp.look IS NOT NULL
      AND part.value IS NOT NULL
      AND part.slot IN ('head','ears','eyes','nose','mouth','arms','legs','body','outfit','hair','hat','glasses','lapel','celebration','reaction','dance','silkColor')
    GROUP BY 1, 2 ORDER BY 1, 3 DESC, 2
    """
  }

  private func loadMatchupMatrix(seasonId: String, on sql: any SQLDatabase) async throws
    -> [MatchupMatrixCell]
  {
    let rows = try await sql.raw(Self.matchupMatrixQuery(seasonId: seasonId)).all()
    return try rows.map { row in
      let pickRaw = try row.decode(column: "pick", as: Int.self)
      let oppRaw = try row.decode(column: "opp", as: Int.self)
      guard let pick = Ideology(rawValue: pickRaw), let opp = Ideology(rawValue: oppRaw) else {
        throw MatchStoreError.invalidStoredData("invalid ideology \(pickRaw)/\(oppRaw)")
      }
      return MatchupMatrixCell(
        pick: pick,
        opponent: opp,
        picks: try row.decode(column: "picks", as: Int.self),
        turnWins: try row.decode(column: "turn_wins", as: Int.self),
        halfPoints: try row.decode(column: "half_points", as: Int.self),
        matchWins: try row.decode(column: "match_wins", as: Int.self),
        matchDraws: try row.decode(column: "match_draws", as: Int.self)
      )
    }
  }

  private func loadBaseLoyalty(seasonId: String, on sql: any SQLDatabase) async throws
    -> [BaseLoyaltyBucket]
  {
    let rows = try await sql.raw(Self.baseLoyaltyQuery(seasonId: seasonId)).all()
    return try rows.map { row in
      BaseLoyaltyBucket(
        distance: try row.decode(column: "distance", as: Int.self),
        picks: try row.decode(column: "picks", as: Int.self),
        turnWins: try row.decode(column: "turn_wins", as: Int.self),
        ties: try row.decode(column: "ties", as: Int.self),
        halfPoints: try row.decode(column: "half_points", as: Int.self),
        matchWins: try row.decode(column: "match_wins", as: Int.self)
      )
    }
  }

  private func loadPickSpeed(seasonId: String, on sql: any SQLDatabase) async throws
    -> [PickSpeedBucket]
  {
    let rows = try await sql.raw(Self.pickSpeedQuery(seasonId: seasonId)).all()
    return try rows.map { row in
      PickSpeedBucket(
        secondBucket: try row.decode(column: "second_bucket", as: Int.self),
        picks: try row.decode(column: "picks", as: Int.self)
      )
    }
  }

  private func loadPopularParts(seasonId: String, on sql: any SQLDatabase) async throws
    -> [PopularPartCount]
  {
    let rows = try await sql.raw(Self.popularPartsQuery(seasonId: seasonId)).all()
    return try rows.map { row in
      PopularPartCount(
        slot: try row.decode(column: "slot", as: String.self),
        value: try row.decode(column: "value", as: String.self),
        players: try row.decode(column: "players", as: Int.self),
        matches: try row.decode(column: "matches", as: Int.self)
      )
    }
  }

  // MARK: - Helpers

  private func resolveCurrentSeason(on sql: any SQLDatabase) async throws -> (
    id: String, endsAt: Date
  ) {
    if let active = try await sql.raw(
      """
      SELECT id, ends_at
      FROM seasons
      WHERE reset_completed_at IS NULL
      ORDER BY ends_at DESC
      LIMIT 1
      """
    ).first() {
      return (
        id: try active.decode(column: "id", as: String.self),
        endsAt: try active.decode(column: "ends_at", as: Date.self)
      )
    }

    guard
      let computed = try await sql.raw(
        """
        SELECT to_char(q, 'YYYY"-Q"Q') AS id,
               (q + interval '3 months') AT TIME ZONE 'UTC' AS ends_at
        FROM (SELECT date_trunc('quarter', now() AT TIME ZONE 'UTC') AS q) AS quarter
        """
      ).first()
    else {
      throw MatchStoreError.invalidStoredData("failed to compute current UTC quarter")
    }
    return (
      id: try computed.decode(column: "id", as: String.self),
      endsAt: try computed.decode(column: "ends_at", as: Date.self)
    )
  }

  /// Runs a read-only repeatable-read transaction on the dedicated `.reports` pool.
  func readOnlyTransaction<T: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> T
  ) async throws -> T {
    try await database().transaction { db in
      guard let sql = db as? any SQLDatabase else {
        throw MatchStoreError.invalidStoredData("reports database does not conform to SQLDatabase")
      }
      try await sql.raw("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY").run()
      try await sql.raw("SET LOCAL statement_timeout = '5s'").run()
      try await sql.raw("SET LOCAL max_parallel_workers_per_gather = 0").run()
      return try await body(sql)
    }
  }
}
