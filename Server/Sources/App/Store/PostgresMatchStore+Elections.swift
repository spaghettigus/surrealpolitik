import Crypto
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import SQLKit

extension PostgresMatchStore {
  // MARK: - Snapshot Cache & Standings

  public func loadLatestPartyMultiplierRanks() async throws -> (
    snapshotId: Int64?, ranks: [String: Int]
  ) {
    try await reportsTransaction { sql in
      let season = try await resolveOrCreateCurrentSeason(on: sql)
      let snapshot = try await loadOrRefreshElectionSnapshot(seasonId: season.id, on: sql)
      var ranks: [String: Int] = [:]
      for standing in snapshot.standings {
        ranks[standing.partyId] = standing.multiplierRank
      }
      return (snapshot.snapshotId, ranks)
    }
  }

  func loadLatestMultiplierRanks(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> (snapshotId: Int64?, ranks: [String: Int]) {
    let maps = try await loadLatestPartyRankMaps(seasonId: seasonId, on: sql)
    return (maps.snapshotId, maps.multiplierRanks)
  }

  func loadLatestPartyRankMaps(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> (
    snapshotId: Int64?, multiplierRanks: [String: Int], displayRanks: [String: Int]
  ) {
    guard
      let row = try await sql.raw(
        """
        SELECT snapshot_id, standings_json::text AS standings_json
        FROM party_election_snapshots
        WHERE season_id = \(bind: seasonId)
        ORDER BY snapshot_id DESC
        LIMIT 1
        """
      ).first()
    else {
      return (nil, [:], [:])
    }
    let snapshotId = try row.decode(column: "snapshot_id", as: Int64.self)
    let json = try row.decode(column: "standings_json", as: String.self)
    let decoded = (try? StoredValues.decode([PartyElectionStanding].self, from: json)) ?? []
    var multRanks: [String: Int] = [:]
    var dispRanks: [String: Int] = [:]
    for standing in decoded {
      multRanks[standing.partyId] = standing.multiplierRank
      dispRanks[standing.partyId] = standing.displayRank
    }
    return (snapshotId, multRanks, dispRanks)
  }

  public func loadElectionStandings(
    seasonId requestedSeasonId: String?, viewerUserId: UUID
  ) async throws -> ElectionStandingsResponse {
    try await reportsTransaction { sql in
      let season: SeasonTimeWindow
      let isFinalized: Bool
      let persistedWinningPartyId: String?
      if let requestedSeasonId {
        guard SeasonIdValidator.isValid(requestedSeasonId) else {
          throw LeagueReportError.invalidSeasonId(requestedSeasonId)
        }
        guard
          let row = try await sql.raw(
            """
            SELECT id, starts_at, ends_at, now() AS txn_now,
                   reset_completed_at IS NOT NULL AS is_final,
                   winning_party_id
            FROM seasons
            WHERE id = \(bind: requestedSeasonId)
            """
          ).first()
        else {
          throw LeagueReportError.seasonNotFound(requestedSeasonId)
        }
        season = SeasonTimeWindow(
          id: try row.decode(column: "id", as: String.self),
          startsAt: try row.decode(column: "starts_at", as: Date.self),
          endsAt: try row.decode(column: "ends_at", as: Date.self),
          txnNow: try row.decode(column: "txn_now", as: Date.self)
        )
        isFinalized = try row.decode(column: "is_final", as: Bool.self)
        persistedWinningPartyId = try row.decode(column: "winning_party_id", as: String?.self)
      } else {
        season = try await resolveOrCreateCurrentSeason(on: sql)
        let metaRow = try await sql.raw(
          """
          SELECT reset_completed_at IS NOT NULL AS is_final, winning_party_id
          FROM seasons
          WHERE id = \(bind: season.id)
          """
        ).first()
        isFinalized = try metaRow?.decode(column: "is_final", as: Bool.self) ?? false
        persistedWinningPartyId = try metaRow?.decode(column: "winning_party_id", as: String?.self)
      }

      let snapshot: ElectionSnapshotRow
      if isFinalized {
        snapshot = try await loadFrozenElectionSnapshot(seasonId: season.id, on: sql)
      } else {
        snapshot = try await loadOrRefreshElectionSnapshot(seasonId: season.id, on: sql)
      }

      // Load qualified cabinet leaders per party for display.
      let cabinetByParty = try await loadCabinetLeadersByParty(seasonId: season.id, on: sql)

      let minConsented = PartyElectionConfig.v1.minConsentedCandidatesForPublicBreakdown
      let wireStandings: [WirePartyElectionStanding] = snapshot.standings.map { s in
        let meetsPrivacy = s.activeMembers >= minConsented
        return WirePartyElectionStanding(
          partyId: s.partyId,
          displayRank: s.displayRank,
          multiplierRank: s.multiplierRank,
          activeMembers: meetsPrivacy ? s.activeMembers : 0,
          effectiveVotes: meetsPrivacy ? Int(min(Int64(Int.max), s.rawPartyVotes)) : 0,
          tier1Bps: s.tier1Bps,
          tier2Bps: s.tier2Bps,
          tier3Bps: s.tier3Bps,
          totalBps: s.totalBps,
          meetsPrivacyThreshold: meetsPrivacy,
          cabinetLeaders: meetsPrivacy ? (cabinetByParty[s.partyId] ?? []) : []
        )
      }

      let winningPartyId: String? =
        if isFinalized {
          persistedWinningPartyId
        } else {
          snapshot.standings.allSatisfy({ $0.rawPartyVotes == 0 })
            ? nil : snapshot.standings.first?.partyId
        }
      // Sum only parties meeting the >=10 privacy threshold so total - visible never leaks masked counts.
      let totalActiveVoters = wireStandings.reduce(0) { $0 + $1.activeMembers }

      // Load viewer personal contribution and switch eligibility.
      let viewerRow = try await sql.raw(
        """
        SELECT u.party_id AS user_party_id,
               u.season_human_matches,
               u.current_season_elo,
               spa.current_party_id AS aff_party_id,
               spa.updated_at AS aff_updated_at,
               COALESCE(spsl.had_prior_affiliation, spa.current_party_id IS NOT NULL) AS had_prior_affiliation,
               COALESCE(spsl.grace_switch_used, spa.grace_switch_used, false) AS grace_switch_used,
               COALESCE(spsl.midseason_switch_count, spa.midseason_switch_count, 0) AS midseason_switch_count
        FROM users u
        LEFT JOIN season_party_affiliations spa
          ON spa.season_id = \(bind: season.id) AND spa.user_id = u.id
        LEFT JOIN season_party_switch_ledger spsl
          ON spsl.season_id = \(bind: season.id) AND spsl.user_id = u.id
        WHERE u.id = \(bind: viewerUserId)
        """
      ).first()

      let affPartyId = try viewerRow?.decode(column: "aff_party_id", as: String?.self)
      let affUpdatedAt = try viewerRow?.decode(column: "aff_updated_at", as: Date?.self)
      let userPartyId = try viewerRow?.decode(column: "user_party_id", as: String?.self)
      let yourPartyId: String? = isFinalized ? affPartyId : (affPartyId ?? userPartyId)
      let seasonHumanMatches =
        isFinalized
        ? 0 : (try viewerRow?.decode(column: "season_human_matches", as: Int?.self) ?? 0)
      let hadPriorAffiliation =
        try viewerRow?.decode(column: "had_prior_affiliation", as: Bool?.self) ?? false
      let graceSwitchUsed =
        try viewerRow?.decode(column: "grace_switch_used", as: Bool?.self) ?? false
      let midSeasonSwitchCount =
        try viewerRow?.decode(column: "midseason_switch_count", as: Int?.self) ?? 0

      var yourPublicNetVotes = 0
      var yourFriendNetVotes = 0
      var yourEffectiveVotes = 0
      var yourPublicGEMatches = 0
      var yourCabinetScore: Int?
      var yourCaucusRank: Int?
      var yourSeasonUpsets: Int?
      var yourBestArena: TopicCategory?
      var yourWorstArena: TopicCategory?
      var yourLoyaltyRateBps: Int?

      if let yourPartyId {
        if let totRow = try await sql.raw(
          """
          SELECT public_net_votes, friend_net_votes, effective_votes, public_ge_matches, cabinet_score
          FROM player_season_party_totals
          WHERE season_id = \(bind: season.id)
            AND user_id = \(bind: viewerUserId)
            AND party_id = \(bind: yourPartyId)
            AND is_active_affiliation = true
          """
        ).first() {
          yourPublicNetVotes = try totRow.decode(column: "public_net_votes", as: Int.self)
          yourFriendNetVotes = try totRow.decode(column: "friend_net_votes", as: Int.self)
          yourEffectiveVotes = try totRow.decode(column: "effective_votes", as: Int.self)
          yourPublicGEMatches = try totRow.decode(column: "public_ge_matches", as: Int.self)
          yourCabinetScore = try totRow.decode(column: "cabinet_score", as: Int.self)
        }
        yourCaucusRank = try await loadCaucusRank(
          seasonId: season.id, partyId: yourPartyId, userId: viewerUserId, on: sql)

        if let upsetRow = try await sql.raw(
          """
          SELECT COUNT(*)::int AS upsets
          FROM party_vote_events
          WHERE season_id = \(bind: season.id)
            AND user_id = \(bind: viewerUserId)
            AND party_id = \(bind: yourPartyId)
            AND is_cross_party_win = true
            AND winner_mult_rank > loser_mult_rank
            AND (\(bind: affUpdatedAt)::timestamptz IS NULL OR created_at >= \(bind: affUpdatedAt))
          """
        ).first() {
          let upsets = try upsetRow.decode(column: "upsets", as: Int.self)
          if upsets > 0 {
            yourSeasonUpsets = upsets
          }
        }
      }

      // Single-PK lookup on viewer's report card accumulator for Party HQ Society Page lore.
      if let rcRow = try await sql.raw(
        """
        SELECT accumulator::text AS accumulator
        FROM player_report_cards
        WHERE user_id = \(bind: viewerUserId)
        """
      ).first(),
        let accJSON = try rcRow.decode(column: "accumulator", as: String?.self)
      {
        do {
          let acc = try StoredValues.decode(PlayerStatsAccumulator.self, from: accJSON)
          let card = acc.reportCard()
          yourBestArena = card.strongestCategory
          yourWorstArena = card.weakestCategory
          yourLoyaltyRateBps = card.loyaltyRateBps
        } catch {
          sql.logger.warning(
            "Skipping corrupt player_report_cards JSON during election standings for \(viewerUserId): \(error)"
          )
        }
      }

      let switchStatus: WirePartySwitchStatus
      if isFinalized {
        switchStatus = WirePartySwitchStatus(
          canSwitch: false,
          denialReason: .filingFreeze,
          graceSwitchUsed: graceSwitchUsed,
          midSeasonSwitchCount: midSeasonSwitchCount,
          filingFreezeActive: true,
          daysUntilRollover: 0,
          frontrunnerPartyId: winningPartyId
        )
      } else {
        switchStatus = Self.buildPartySwitchStatus(
          currentPartyId: yourPartyId,
          hadPriorAffiliation: hadPriorAffiliation,
          frontrunnerPartyId: winningPartyId,
          seasonHumanMatches: seasonHumanMatches,
          graceSwitchUsed: graceSwitchUsed,
          midSeasonSwitchCount: midSeasonSwitchCount,
          season: season
        )
      }

      return ElectionStandingsResponse(
        seasonId: season.id,
        seasonEndsAt: season.endsAt,
        k2SlateSize: snapshot.k2SlateSize,
        k3SlateSize: snapshot.k3SlateSize,
        totalActiveVoters: totalActiveVoters,
        computedAt: snapshot.computedAt,
        standings: wireStandings,
        winningPartyId: winningPartyId,
        yourPartyId: yourPartyId,
        yourPublicNetVotes: yourPublicNetVotes,
        yourFriendNetVotes: yourFriendNetVotes,
        yourEffectiveVotes: yourEffectiveVotes,
        yourPublicGEMatches: yourPublicGEMatches,
        yourCabinetScore: yourCabinetScore,
        yourCaucusRank: yourCaucusRank,
        yourBestArena: yourBestArena,
        yourWorstArena: yourWorstArena,
        yourSeasonUpsets: yourSeasonUpsets,
        yourLoyaltyRateBps: yourLoyaltyRateBps,
        partySwitchStatus: switchStatus
      )
    }
  }

  // MARK: - Anti-Carpetbagger Party Switch

  public func switchParty(
    userId: UUID, partyId: String, bases: CategoryBaseProfile
  ) async throws -> SwitchPartyResponse {
    guard PoliticalPartyCatalog.strictResolve(partyId: partyId, for: bases) != nil else {
      throw MatchStoreError.invalidParty
    }

    // Ensure the election snapshot is fresh (<= 15s) on `.reports` BEFORE opening the write lock.
    _ = try? await loadLatestPartyMultiplierRanks()

    return try await transaction { sql in
      let season = try await resolveOrCreateCurrentSeason(on: sql)

      guard
        let userRow = try await sql.raw(
          """
          SELECT bases_consent_version, current_season_elo, season_human_matches,
                 bases_json::text AS bases_json,
                 (bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour') AS bases_next_update_at,
                 (bases_updated_at IS NOT NULL
                   AND bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour' > now()) AS bases_in_cooldown
          FROM users
          WHERE id = \(bind: userId)
          FOR UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }

      let consentVersion = try userRow.decode(column: "bases_consent_version", as: Int?.self)
      guard consentVersion == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: userId)
      }
      let currentElo = try userRow.decode(column: "current_season_elo", as: Int.self)
      let seasonHumanMatches = try userRow.decode(column: "season_human_matches", as: Int.self)
      let existingBasesText = try userRow.decode(column: "bases_json", as: String?.self)
      let existingBases = existingBasesText.flatMap {
        try? StoredValues.decode(CategoryBaseProfile.self, from: $0)
      }
      let basesChanged = existingBases != bases
      let basesInCooldown = try userRow.decode(column: "bases_in_cooldown", as: Bool.self)

      // Refuse mid-match party switches first so active match votes are never silently dropped.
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

      if basesChanged && basesInCooldown,
        let retryAfter = try userRow.decode(column: "bases_next_update_at", as: Date?.self)
      {
        throw MatchStoreError.basesCooldown(retryAfter: retryAfter)
      }

      let affRow = try await sql.raw(
        """
        SELECT current_party_id, grace_switch_used, midseason_switch_count
        FROM season_party_affiliations
        WHERE season_id = \(bind: season.id) AND user_id = \(bind: userId)
        FOR UPDATE
        """
      ).first()

      let ledgerRow = try await sql.raw(
        """
        SELECT had_prior_affiliation, grace_switch_used, midseason_switch_count
        FROM season_party_switch_ledger
        WHERE season_id = \(bind: season.id) AND user_id = \(bind: userId)
        FOR UPDATE
        """
      ).first()
      let ledgerHadPrior =
        try ledgerRow?.decode(column: "had_prior_affiliation", as: Bool.self) ?? false
      let ledgerGraceUsed =
        try ledgerRow?.decode(column: "grace_switch_used", as: Bool.self) ?? false
      let ledgerMidCount =
        try ledgerRow?.decode(column: "midseason_switch_count", as: Int.self) ?? 0

      // Read latest snapshot (or refresh on .reports outside user lock? Read latest frozen/recent snapshot
      // without blocking `.psql` on a full-table scan while holding a `users FOR UPDATE` row lock!).
      let latestSnap = try await loadLatestOrFreshStandingsForSwitch(seasonId: season.id, on: sql)
      let frontrunnerPartyId: String? =
        latestSnap.allSatisfy({ $0.rawPartyVotes == 0 })
        ? nil : latestSnap.first?.partyId

      let seasonDay = Self.seasonDayZeroIndexed(season: season)
      let daysUntilRollover = Self.daysUntilRollover(season: season)

      let switchKind: String
      var nextGraceUsed = ledgerGraceUsed
      var nextMidSeasonCount = ledgerMidCount
      var nextElectoralIneligible = false

      if let affRow {
        let currentPartyId = try affRow.decode(column: "current_party_id", as: String.self)
        let affGraceUsed = try affRow.decode(column: "grace_switch_used", as: Bool.self)
        let graceUsed = ledgerGraceUsed || affGraceUsed
        let midCount = max(
          ledgerMidCount, try affRow.decode(column: "midseason_switch_count", as: Int.self))

        let decision = PartyElectionCalculator.evaluatePartySwitch(
          currentPartyId: currentPartyId,
          targetPartyId: partyId,
          currentFrontrunnerPartyId: frontrunnerPartyId,
          seasonalHumanMatches: seasonHumanMatches,
          graceSwitchUsed: graceUsed,
          midSeasonSwitchCount: midCount,
          seasonDayZeroIndexed: seasonDay,
          daysUntilRollover: daysUntilRollover
        )

        switch decision {
        case .allowedGrace:
          switchKind = "grace"
          nextGraceUsed = true
          nextMidSeasonCount = midCount
        case .allowedMidSeason:
          switchKind = "mid_season"
          nextGraceUsed = graceUsed
          nextMidSeasonCount = midCount + 1
        case .deniedSameParty, .deniedFrontrunnerEmbargo, .deniedFilingFreeze,
          .deniedAlreadyUsedMidSeasonSwitch:
          throw MatchStoreError.partySwitchDenied(decision)
        }

        // Non-destructive vote severance: fold prior party's active votes & voter units into anon rollups.
        try await foldActivePartyTotalsForUser(
          seasonId: season.id, userId: userId, partyId: currentPartyId, on: sql)

        try await sql.raw(
          """
          UPDATE player_season_party_totals
          SET is_active_affiliation = false, updated_at = now()
          WHERE season_id = \(bind: season.id)
            AND user_id = \(bind: userId)
            AND party_id = \(bind: currentPartyId)
          """
        ).run()

        try await sql.raw(
          """
          UPDATE season_party_affiliations
          SET current_party_id = \(bind: partyId),
              grace_switch_used = \(bind: nextGraceUsed),
              midseason_switch_count = \(bind: Int16(nextMidSeasonCount)),
              electoral_ineligible = false,
              updated_at = now()
          WHERE season_id = \(bind: season.id) AND user_id = \(bind: userId)
          """
        ).run()
      } else if ledgerHadPrior {
        // Re-consenting after withdrawing consent earlier in THIS season.
        // If switch rules permit a switch, grant a normal affiliation; otherwise allow re-enrolling
        // with `electoral_ineligible = true` (0 Party Votes & 0 Cabinet credit this quarter) so
        // withdrawing and re-consenting can neither lock a player out of online play nor bypass
        // anti-carpetbagger limits or the 14-day filing freeze.
        let decision = PartyElectionCalculator.evaluatePartySwitch(
          currentPartyId: "__withdrawn__",
          targetPartyId: partyId,
          currentFrontrunnerPartyId: frontrunnerPartyId,
          seasonalHumanMatches: seasonHumanMatches,
          graceSwitchUsed: ledgerGraceUsed,
          midSeasonSwitchCount: ledgerMidCount,
          seasonDayZeroIndexed: seasonDay,
          daysUntilRollover: daysUntilRollover
        )
        switch decision {
        case .allowedGrace:
          switchKind = "grace"
          nextGraceUsed = true
          nextMidSeasonCount = ledgerMidCount
          nextElectoralIneligible = false
        case .allowedMidSeason:
          switchKind = "mid_season"
          nextGraceUsed = ledgerGraceUsed
          nextMidSeasonCount = ledgerMidCount + 1
          nextElectoralIneligible = false
        case .deniedFrontrunnerEmbargo, .deniedFilingFreeze, .deniedAlreadyUsedMidSeasonSwitch,
          .deniedSameParty:
          switchKind = "reinstated"
          nextGraceUsed = ledgerGraceUsed
          nextMidSeasonCount = ledgerMidCount
          nextElectoralIneligible = true
        }
        try await sql.raw(
          """
          INSERT INTO season_party_affiliations (
            season_id, user_id, current_party_id, grace_switch_used, midseason_switch_count,
            electoral_ineligible
          )
          VALUES (
            \(bind: season.id), \(bind: userId), \(bind: partyId), \(bind: nextGraceUsed),
            \(bind: Int16(nextMidSeasonCount)), \(bind: nextElectoralIneligible)
          )
          """
        ).run()
      } else {
        // New season (no affiliation and no prior switch ledger this quarter):
        // confirming last season's party or choosing any qualified party is always `initial`.
        switchKind = "initial"
        nextGraceUsed = false
        nextMidSeasonCount = 0
        try await sql.raw(
          """
          INSERT INTO season_party_affiliations (
            season_id, user_id, current_party_id, grace_switch_used, midseason_switch_count,
            electoral_ineligible
          )
          VALUES (\(bind: season.id), \(bind: userId), \(bind: partyId), false, 0, false)
          ON CONFLICT (season_id, user_id) DO UPDATE
          SET current_party_id = EXCLUDED.current_party_id,
              electoral_ineligible = false,
              updated_at = now()
          """
        ).run()
      }

      // Persist non-political switch ledger so withdrawing & re-consenting cannot reset limits.
      try await sql.raw(
        """
        INSERT INTO season_party_switch_ledger (
          season_id, user_id, had_prior_affiliation, grace_switch_used, midseason_switch_count, updated_at
        )
        VALUES (
          \(bind: season.id), \(bind: userId), true, \(bind: nextGraceUsed),
          \(bind: Int16(nextMidSeasonCount)), now()
        )
        ON CONFLICT (season_id, user_id) DO UPDATE
        SET had_prior_affiliation = true,
            grace_switch_used = EXCLUDED.grace_switch_used,
            midseason_switch_count = EXCLUDED.midseason_switch_count,
            updated_at = now()
        """
      ).run()

      // Deactivate any other party row before activating `partyId` (satisfies pspt_one_active_party_uq).
      try await sql.raw(
        """
        UPDATE player_season_party_totals
        SET is_active_affiliation = false, updated_at = now()
        WHERE season_id = \(bind: season.id)
          AND user_id = \(bind: userId)
          AND party_id <> \(bind: partyId)
          AND is_active_affiliation = true
        """
      ).run()

      // Initial affiliation preserves any pre-existing row; true switches reset to 0 votes & 0 GE tenure.
      if switchKind == "initial" {
        try await sql.raw(
          """
          INSERT INTO player_season_party_totals (
            season_id, user_id, party_id, is_active_affiliation,
            public_net_votes, friend_net_votes, public_ge_matches, public_ge_wins,
            cross_party_wins_total, personal_elo_snapshot, first_ge_25_match_at, updated_at
          )
          VALUES (
            \(bind: season.id), \(bind: userId), \(bind: partyId), true,
            0, 0, 0, 0, 0, \(bind: currentElo), NULL, now()
          )
          ON CONFLICT (season_id, user_id, party_id) DO UPDATE
          SET is_active_affiliation = true,
              personal_elo_snapshot = \(bind: currentElo),
              updated_at = now()
          """
        ).run()
      } else {
        try await sql.raw(
          """
          INSERT INTO player_season_party_totals (
            season_id, user_id, party_id, is_active_affiliation,
            public_net_votes, friend_net_votes, public_ge_matches, public_ge_wins,
            cross_party_wins_total, personal_elo_snapshot, first_ge_25_match_at, updated_at
          )
          VALUES (
            \(bind: season.id), \(bind: userId), \(bind: partyId), true,
            0, 0, 0, 0, 0, \(bind: currentElo), NULL, now()
          )
          ON CONFLICT (season_id, user_id, party_id) DO UPDATE
          SET is_active_affiliation = true,
              public_net_votes = 0,
              friend_net_votes = 0,
              public_ge_matches = 0,
              public_ge_wins = 0,
              cross_party_wins_total = 0,
              personal_elo_snapshot = \(bind: currentElo),
              first_ge_25_match_at = NULL,
              updated_at = now()
          """
        ).run()
      }

      let switchBasesJSON = try StoredValues.json(bases)
      if existingBases == nil || basesChanged {
        try await sql.raw(
          """
          UPDATE users
          SET party_id = \(bind: partyId),
              bases_json = \(bind: switchBasesJSON)::jsonb,
              bases_updated_at = COALESCE(
                CASE WHEN \(bind: basesChanged) THEN now() ELSE bases_updated_at END,
                now()
              ),
              updated_at = now()
          WHERE id = \(bind: userId)
          """
        ).run()
      } else {
        try await sql.raw(
          """
          UPDATE users
          SET party_id = \(bind: partyId),
              updated_at = now()
          WHERE id = \(bind: userId)
          """
        ).run()
      }

      let status = Self.buildPartySwitchStatus(
        currentPartyId: partyId,
        hadPriorAffiliation: true,
        frontrunnerPartyId: frontrunnerPartyId,
        seasonHumanMatches: seasonHumanMatches,
        graceSwitchUsed: nextGraceUsed,
        midSeasonSwitchCount: nextMidSeasonCount,
        season: season
      )

      return SwitchPartyResponse(
        partyId: partyId, switchKind: switchKind, partySwitchStatus: status)
    }
  }

  // MARK: - Stateless 6-Char Friend Challenges

  public func createFriendChallenge(
    challengerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async throws -> CreateFriendChallengeResponse {
    guard PoliticalPartyCatalog.party(id: partyId) != nil else {
      throw MatchStoreError.invalidParty
    }
    let basesJSON = try StoredValues.json(bases)
    let lookJSON = try StoredValues.json(look)
    let stageLookJSON = try stageLook.map { try StoredValues.json($0) }

    return try await transaction { sql in
      _ = try await resolveOrCreateCurrentSeason(on: sql)
      guard
        let userRow = try await sql.raw(
          """
          SELECT u.username, u.bases_consent_version, u.bases_json::text AS bases_json,
                 (u.bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour') AS bases_next_update_at,
                 (u.bases_updated_at IS NOT NULL
                   AND u.bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour' > now()) AS bases_in_cooldown,
                 (us.subject_hmac IS NOT NULL) AS is_suspended
          FROM users u
          LEFT JOIN user_suspensions us
            ON us.subject_hmac = u.apple_sub_hmac
           AND us.lifted_at IS NULL
           AND (us.expires_at IS NULL OR us.expires_at > now())
          WHERE u.id = \(bind: challengerId)
          FOR NO KEY UPDATE OF u
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      if try userRow.decode(column: "is_suspended", as: Bool.self) {
        throw MatchStoreError.accountSuspended
      }
      let username = try userRow.decode(column: "username", as: String?.self)
      guard let username, !username.isEmpty else {
        throw MatchStoreError.usernameRequired(userId: challengerId)
      }
      let consentVersion = try userRow.decode(column: "bases_consent_version", as: Int?.self)
      guard consentVersion == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: challengerId)
      }
      // Enforce authoritative stored quiz bases (binding on first consented use, subject to 24h
      // retake cooldown even after consent withdrawal) so friend matches cannot bypass cooldown.
      let authoritativeBasesJSON: String
      if let storedBasesText = try userRow.decode(column: "bases_json", as: String?.self),
        let decoded = try? StoredValues.decode(CategoryBaseProfile.self, from: storedBasesText),
        TopicCategory.allCases.allSatisfy({ decoded.bases[$0] != nil })
      {
        authoritativeBasesJSON = try StoredValues.json(decoded)
      } else {
        if try userRow.decode(column: "bases_in_cooldown", as: Bool.self),
          let retryAfter = try userRow.decode(column: "bases_next_update_at", as: Date?.self)
        {
          throw MatchStoreError.basesCooldown(retryAfter: retryAfter)
        }
        authoritativeBasesJSON = basesJSON
        try await sql.raw(
          """
          UPDATE users
          SET bases_json = \(bind: basesJSON)::jsonb,
              bases_updated_at = now(),
              updated_at = now()
          WHERE id = \(bind: challengerId)
          """
        ).run()
      }

      // Friend challenges allow any of the 8 parties for that round only without requiring or
      // mutating the player's seasonal campaign party affiliation.

      // Cancel any prior open challenge by this user and scrub challenger_bases.
      // Scrub globally lapsed open invites and cancel any existing open invite from this challenger.
      try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'expired', challenger_bases = NULL
        WHERE status = 'open' AND expires_at <= now()
        """
      ).run()
      try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'cancelled', challenger_bases = NULL
        WHERE challenger_id = \(bind: challengerId) AND status = 'open'
        """
      ).run()

      // Generate a unique 6-char code with bounded retries.
      var rng = SystemRandomNumberGenerator()
      var createdCode: String?
      var expiresAt: Date?
      let ttlSeconds = FriendMatchConfig.v1.inviteExpirationSeconds

      for _ in 0..<8 {
        let candidate = FriendInviteCode.generate(using: &rng).value
        // Expire any stale open row holding this candidate code and scrub its bases.
        try await sql.raw(
          """
          UPDATE friend_challenges
          SET status = 'expired', challenger_bases = NULL
          WHERE code = \(bind: candidate) AND status = 'open' AND expires_at <= now()
          """
        ).run()
        if let row = try await sql.raw(
          """
          INSERT INTO friend_challenges (
            challenge_id, code, challenger_id, challenger_bases, challenger_party_id,
            challenger_look, challenger_stage_look, status, expires_at
          )
          VALUES (
            \(bind: UUID()), \(bind: candidate), \(bind: challengerId),
            \(bind: authoritativeBasesJSON)::jsonb, \(bind: partyId),
            \(bind: lookJSON)::jsonb, \(bind: stageLookJSON)::jsonb,
            'open', now() + \(bind: ttlSeconds) * interval '1 second'
          )
          ON CONFLICT (code) WHERE status = 'open' DO NOTHING
          RETURNING expires_at
          """
        ).first() {
          createdCode = candidate
          expiresAt = try row.decode(column: "expires_at", as: Date.self)
          break
        }
      }

      guard let code = createdCode, let expiresAt else {
        throw MatchStoreError.invalidStoredData("could not allocate a unique friend challenge code")
      }

      let weeklyUsed = try await loadWeeklyGlobalFriendCount(userId: challengerId, on: sql)
      let starter = FriendMatchPolicy.evaluate(
        priorGlobalMatchesPlayerA: weeklyUsed,
        priorGlobalMatchesPlayerB: 0,
        priorPairMatchesThisWeek: 0
      )

      return CreateFriendChallengeResponse(
        code: code,
        shareUrl: "\(shareBaseURL)/c/\(code)",
        expiresAt: expiresAt,
        starterEfficiencyBps: starter.efficiencyBps,
        starterEfficiencyTier: Self.wireEfficiencyTier(starter.tier),
        weeklyFriendMatchesUsed: weeklyUsed,
        weeklyFullCap: FriendMatchConfig.v1.weeklyFullMatchesGlobal,
        weeklyHardCap: FriendMatchConfig.v1.weeklyHardCapGlobal
      )
    }
  }

  public func loadFriendChallengeStatus(
    code rawCode: String, viewerUserId: UUID
  ) async throws -> (response: FriendChallengeStatusResponse, etag: String) {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value else {
      throw MatchStoreError.challengeNotFound
    }

    return try await transaction { sql in
      guard
        let row = try await sql.raw(
          """
          SELECT fc.challenge_id, fc.code, fc.challenger_id, fc.challenger_party_id,
                 fc.redeemer_id, fc.match_id, fc.efficiency_bps, fc.status, fc.expires_at,
                 (fc.expires_at <= now()) AS is_past_expiry,
                 u.username AS challenger_username
          FROM friend_challenges fc
          JOIN users u ON u.id = fc.challenger_id
          WHERE fc.code = \(bind: normalized)
          ORDER BY fc.created_at DESC
          LIMIT 1
          """
        ).first()
      else {
        throw MatchStoreError.challengeNotFound
      }

      let challengeId = try row.decode(column: "challenge_id", as: UUID.self)
      let challengerId = try row.decode(column: "challenger_id", as: UUID.self)
      let redeemerId = try row.decode(column: "redeemer_id", as: UUID?.self)
      var statusText = try row.decode(column: "status", as: String.self)
      let isPastExpiry = try row.decode(column: "is_past_expiry", as: Bool.self)
      let expiresAt = try row.decode(column: "expires_at", as: Date.self)
      let matchId = try row.decode(column: "match_id", as: UUID?.self)
      let efficiencyBps = try row.decode(column: "efficiency_bps", as: Int?.self)
      let challengerUsername = try row.decode(column: "challenger_username", as: String?.self)
      let challengerPartyId = try row.decode(column: "challenger_party_id", as: String.self)

      // Bidirectional block check: never leak block status (Apple Guideline 1.2).
      if viewerUserId != challengerId {
        let blocked = try await areUsersBlocked(challengerId, viewerUserId, on: sql)
        if blocked {
          throw MatchStoreError.challengeNotFound
        }
        if statusText != "open" && redeemerId != viewerUserId {
          throw MatchStoreError.challengeNotFound
        }
      }

      if statusText == "open" && isPastExpiry {
        try await sql.raw(
          """
          UPDATE friend_challenges
          SET status = 'expired', challenger_bases = NULL
          WHERE challenge_id = \(bind: challengeId) AND status = 'open'
          """
        ).run()
        statusText = "expired"
      }

      let wireStatus = WireFriendChallengeStatus(rawValue: statusText)
      let tier: WireFriendEfficiencyTier? = efficiencyBps.map { bps in
        if bps <= 0 {
          return .salonExhibition
        } else if bps >= 10_000 {
          return .full
        } else {
          return .reduced
        }
      }

      let response = FriendChallengeStatusResponse(
        code: normalized,
        status: wireStatus,
        expiresAt: expiresAt,
        matchId: matchId,
        efficiencyBps: efficiencyBps,
        efficiencyTier: tier,
        challengerUsername: challengerUsername,
        challengerPartyId: challengerPartyId
      )
      let etag = Self.challengeETag(
        code: normalized, status: statusText, matchId: matchId, expiresAt: expiresAt)
      return (response, etag)
    }
  }

  public func acceptFriendChallenge(
    code rawCode: String,
    redeemerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?,
    ownerInstance: UUID,
    rules: RuleSet,
    schedule: TopicSchedule,
    stageHostSeat: PlayerSeat?,
    introMs: Int,
    revealMs: Int,
    graceMs: Int
  ) async throws -> AcceptFriendChallengeResponse {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value else {
      throw MatchStoreError.challengeNotFound
    }
    guard let redeemerParty = PoliticalPartyCatalog.party(id: partyId) else {
      throw MatchStoreError.invalidParty
    }

    // Ensure party multiplier ranks snapshot is <= 15s fresh on `.reports` BEFORE write locks.
    let freshRankInfo = try? await loadLatestPartyMultiplierRanks()

    enum AcceptTxOutcome: Sendable {
      case accepted(AcceptFriendChallengeResponse)
      case expired
      case unavailable
    }

    let outcome: AcceptTxOutcome = try await transaction { sql in
      // Step 1: Non-locking lookup to identify `challenge_id` and `challenger_id` so locks are
      // acquired strictly in canonical order: seasons -> users (ORDER BY id) -> friend_challenges.
      guard
        let probeRow = try await sql.raw(
          """
          SELECT challenge_id, challenger_id
          FROM friend_challenges
          WHERE code = \(bind: normalized)
          ORDER BY created_at DESC
          LIMIT 1
          """
        ).first()
      else {
        throw MatchStoreError.challengeNotFound
      }
      let probeChallengeId = try probeRow.decode(column: "challenge_id", as: UUID.self)
      let probeChallengerId = try probeRow.decode(column: "challenger_id", as: UUID.self)
      if probeChallengerId == redeemerId {
        throw MatchStoreError.cannotChallengeSelf
      }

      // Step 2: Lock season gate first (canonical order: seasons -> users -> friend_challenges).
      let season = try await resolveOrCreateCurrentSeason(on: sql)
      try await checkPairingGate(seasonId: season.id, on: sql)

      // Step 3: Lock both user rows in canonical ID order and verify username, consent, cooldown, suspension.
      let userIds = [probeChallengerId, redeemerId].sorted { $0.uuidString < $1.uuidString }
      let userRows = try await sql.raw(
        """
        SELECT u.id, u.username, u.bases_consent_version, u.current_season_elo,
               u.bases_json::text AS bases_json,
               (u.bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour') AS bases_next_update_at,
               (u.bases_updated_at IS NOT NULL
                 AND u.bases_updated_at + \(bind: Self.basesRetakeCooldownHours) * interval '1 hour' > now()) AS bases_in_cooldown,
               (us.subject_hmac IS NOT NULL) AS is_suspended,
               CASE
                 WHEN u.queue_cooldown_until > now()
                 THEN GREATEST(1, CEIL(EXTRACT(EPOCH FROM (u.queue_cooldown_until - now()))))::integer
                 ELSE NULL
               END AS cooldown_remaining_seconds
        FROM users u
        LEFT JOIN user_suspensions us
          ON us.subject_hmac = u.apple_sub_hmac
         AND us.lifted_at IS NULL
         AND (us.expires_at IS NULL OR us.expires_at > now())
        WHERE u.id = ANY(\(bind: userIds)::uuid[])
        ORDER BY u.id
        FOR NO KEY UPDATE OF u
        """
      ).all()
      var usersById:
        [UUID: (
          username: String?, consentVersion: Int?, elo: Int, bases: CategoryBaseProfile?,
          basesInCooldown: Bool, basesNextUpdateAt: Date?, isSuspended: Bool
        )] = [:]
      var cooldownById: [UUID: Int] = [:]
      for row in userRows {
        let id = try row.decode(column: "id", as: UUID.self)
        let basesText = try row.decode(column: "bases_json", as: String?.self)
        let decodedBases = basesText.flatMap {
          try? StoredValues.decode(CategoryBaseProfile.self, from: $0)
        }
        usersById[id] = (
          try row.decode(column: "username", as: String?.self),
          try row.decode(column: "bases_consent_version", as: Int?.self),
          try row.decode(column: "current_season_elo", as: Int.self),
          decodedBases,
          try row.decode(column: "bases_in_cooldown", as: Bool.self),
          try row.decode(column: "bases_next_update_at", as: Date?.self),
          try row.decode(column: "is_suspended", as: Bool.self)
        )
        if let cd = try row.decode(column: "cooldown_remaining_seconds", as: Int?.self), cd > 0 {
          cooldownById[id] = cd
        }
      }

      // Step 4: Lock `friend_challenges` AFTER `users` (prevents AB-BA deadlock with delete/withdraw/create).
      guard
        let challengeRow = try await sql.raw(
          """
          SELECT challenge_id, challenger_id, challenger_bases::text AS challenger_bases,
                 challenger_party_id, challenger_look::text AS challenger_look,
                 challenger_stage_look::text AS challenger_stage_look,
                 status, expires_at, (expires_at <= now()) AS is_past_expiry
          FROM friend_challenges
          WHERE challenge_id = \(bind: probeChallengeId)
          FOR UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.challengeNotFound
      }

      let challengeId = try challengeRow.decode(column: "challenge_id", as: UUID.self)
      let challengerId = try challengeRow.decode(column: "challenger_id", as: UUID.self)
      let statusText = try challengeRow.decode(column: "status", as: String.self)
      let isPastExpiry = try challengeRow.decode(column: "is_past_expiry", as: Bool.self)

      // Bidirectional block -> generic 404 challengeNotFound (Apple Guideline 1.2).
      if try await areUsersBlocked(challengerId, redeemerId, on: sql) {
        throw MatchStoreError.challengeNotFound
      }

      if statusText == "open" && isPastExpiry {
        try await sql.raw(
          """
          UPDATE friend_challenges
          SET status = 'expired', challenger_bases = NULL
          WHERE challenge_id = \(bind: challengeId)
          """
        ).run()
        return .expired
      }
      if statusText == "expired" {
        throw MatchStoreError.challengeExpired
      }
      guard statusText == "open",
        let challengerBasesText = try challengeRow.decode(
          column: "challenger_bases", as: String?.self)
      else {
        throw MatchStoreError.challengeNotFound
      }

      // Check redeemer eligibility first so the redeemer only ever sees their own errors.
      guard let redeemerInfo = usersById[redeemerId] else {
        throw MatchStoreError.accountNotFound
      }
      if redeemerInfo.isSuspended {
        throw MatchStoreError.accountSuspended
      }
      guard let redeemerName = redeemerInfo.username, !redeemerName.isEmpty else {
        throw MatchStoreError.usernameRequired(userId: redeemerId)
      }
      guard redeemerInfo.consentVersion == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: redeemerId)
      }
      if let redeemerCooldown = cooldownById[redeemerId], redeemerCooldown > 0 {
        throw MatchStoreError.queueCooldown(remainingSeconds: redeemerCooldown)
      }
      let authoritativeRedeemerBases: CategoryBaseProfile
      if let existing = redeemerInfo.bases,
        TopicCategory.allCases.allSatisfy({ existing.bases[$0] != nil })
      {
        authoritativeRedeemerBases = existing
      } else {
        if redeemerInfo.basesInCooldown, let retryAfter = redeemerInfo.basesNextUpdateAt {
          throw MatchStoreError.basesCooldown(retryAfter: retryAfter)
        }
        authoritativeRedeemerBases = bases
        let redeemerBasesJSON = try StoredValues.json(bases)
        try await sql.raw(
          """
          UPDATE users
          SET bases_json = \(bind: redeemerBasesJSON)::jsonb,
              bases_updated_at = now(),
              updated_at = now()
          WHERE id = \(bind: redeemerId)
          """
        ).run()
      }

      let challengerBases = try StoredValues.decode(
        CategoryBaseProfile.self, from: challengerBasesText)
      let challengerPartyId = try challengeRow.decode(
        column: "challenger_party_id", as: String.self)
      let challengerLook = try StoredValues.decode(
        CandidateLook.self,
        from: challengeRow.decode(column: "challenger_look", as: String.self))
      let challengerStageLook: StageLook =
        try challengeRow.decode(
          column: "challenger_stage_look", as: String?.self
        ).map {
          try StoredValues.decode(StageLook.self, from: $0)
        } ?? .standardBroadsheet

      // Verify challenger eligibility without leaking challenger's cooldown, consent, or
      // pass-refund state as the redeemer's own error. Custom friend matches allow any party
      // for that round only without enforcing or mutating seasonal campaign affiliations.
      let challengerParty = PoliticalPartyCatalog.party(id: challengerPartyId)
      let challengerValidBasic: Bool = {
        guard let cInfo = usersById[challengerId],
          !cInfo.isSuspended,
          let cName = cInfo.username, !cName.isEmpty,
          cInfo.consentVersion == GameWire.currentConsentVersion,
          (cooldownById[challengerId] ?? 0) <= 0,
          challengerParty != nil
        else { return false }
        return true
      }()

      var challengerEligible = challengerValidBasic
      if challengerEligible {
        let challengerPassLib = try await loadUserPassLibrary(userId: challengerId, on: sql)
        let challengerEnt = challengerPassLib.entitlementsBySeason
        var unownedChallenger = challengerLook.unownedPartReasons(entitlements: challengerEnt)
        for (slot, itemId) in challengerStageLook.unownedStageReasons(entitlements: challengerEnt) {
          unownedChallenger[slot] = itemId
        }
        for (slot, itemId) in ObjectMasteryEngine.unmasteredInkReasons(
          look: challengerLook, stageLook: challengerStageLook,
          mastery: challengerPassLib.itemMastery)
        {
          unownedChallenger[slot] = itemId
        }
        if !unownedChallenger.isEmpty {
          challengerEligible = false
        }
      }
      guard challengerEligible, let challengerParty else {
        try await sql.raw(
          """
          UPDATE friend_challenges
          SET status = 'cancelled', challenger_bases = NULL
          WHERE challenge_id = \(bind: challengeId)
          """
        ).run()
        return .unavailable
      }

      // Check neither player is already in an active match.
      let activeConflict =
        try await sql.raw(
          """
          SELECT 1 FROM match_players
          WHERE user_id = ANY(\(bind: userIds)::uuid[]) AND is_active = true
          LIMIT 1
          """
        ).first() != nil
      if activeConflict {
        throw MatchStoreError.activeMatchInProgress
      }

      // Compute weekly friend efficiency (before match outcome; favorite-lead taper is applied at finish).
      let usage = try await loadWeeklyFriendUsage(userA: challengerId, userB: redeemerId, on: sql)
      let eval = FriendMatchPolicy.evaluate(
        priorGlobalMatchesPlayerA: usage.globalA,
        priorGlobalMatchesPlayerB: usage.globalB,
        priorPairMatchesThisWeek: usage.pair
      )
      let effBps = eval.efficiencyBps
      let sameParty = challengerParty.id == redeemerParty.id
      let electionContext: PersistedElectionContext =
        if effBps <= 0 {
          .friendSalonExhibition
        } else if sameParty {
          .partyPrimary
        } else {
          .generalElection
        }

      let snapshotId: Int64?
      let ranks: [String: Int]
      if let freshRankInfo, !freshRankInfo.ranks.isEmpty {
        snapshotId = freshRankInfo.snapshotId
        ranks = freshRankInfo.ranks
      } else {
        let fallback = try await loadLatestMultiplierRanks(seasonId: season.id, on: sql)
        snapshotId = fallback.snapshotId
        ranks = fallback.ranks
      }
      let p1Rank = ranks[challengerParty.id] ?? 1
      let p2Rank = ranks[redeemerParty.id] ?? 1

      let p1Player = NewMatchPlayer(
        userId: challengerId,
        bases: challengerBases,
        look: challengerLook,
        eloBefore: usersById[challengerId]?.elo,
        username: usersById[challengerId]?.username,
        stageLook: challengerStageLook,
        partyId: challengerParty.id,
        partyBases: challengerParty.platformProfile(for: challengerBases)
      )
      let p2Player = NewMatchPlayer(
        userId: redeemerId,
        bases: authoritativeRedeemerBases,
        look: look,
        eloBefore: usersById[redeemerId]?.elo,
        username: usersById[redeemerId]?.username,
        stageLook: stageLook ?? .standardBroadsheet,
        partyId: redeemerParty.id,
        partyBases: redeemerParty.platformProfile(for: authoritativeRedeemerBases)
      )

      let matchId = UUID()
      let matchInput = NewMatchInput(
        matchId: matchId,
        ownerInstance: ownerInstance,
        rules: rules,
        schedule: schedule,
        playerOne: p1Player,
        playerTwo: p2Player,
        stageHostSeat: stageHostSeat,
        seriesId: nil,
        seriesGame: 1,
        stakesMultiplier: 1,
        isComputerMatch: false,
        matchOrigin: .friendMatch,
        electionContext: electionContext,
        friendEfficiencyBps: effBps,
        standingsSnapshotId: snapshotId,
        p1PartyMultRank: p1Rank,
        p2PartyMultRank: p2Rank,
        introMs: introMs,
        revealMs: revealMs,
        graceMs: graceMs
      )

      let lockedUsersForMatch = usersById.mapValues {
        (username: $0.username, consentVersion: $0.consentVersion, elo: $0.elo)
      }
      let created = try await insertMatchInTransaction(
        matchInput, seasonId: season.id, txnNow: season.txnNow, lockedUsers: lockedUsersForMatch,
        on: sql)

      // Scrub challenger_bases immediately upon acceptance so unscheduled bases never persist.
      try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'accepted',
            challenger_bases = NULL,
            redeemer_id = \(bind: redeemerId),
            match_id = \(bind: matchId),
            efficiency_bps = \(bind: effBps),
            accepted_at = now()
        WHERE challenge_id = \(bind: challengeId)
        """
      ).run()

      return .accepted(
        AcceptFriendChallengeResponse(
          matchId: matchId,
          efficiencyBps: effBps,
          efficiencyTier: Self.wireEfficiencyTier(eval.tier),
          electionBanner: created.p2ElectionBanner
        ))
    }

    switch outcome {
    case .accepted(let response):
      return response
    case .expired:
      throw MatchStoreError.challengeExpired
    case .unavailable:
      throw MatchStoreError.challengeNotFound
    }
  }

  public func cancelFriendChallenge(code rawCode: String, challengerId: UUID) async throws {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value else {
      throw MatchStoreError.challengeNotFound
    }
    try await transaction { sql in
      let updated = try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'cancelled', challenger_bases = NULL
        WHERE code = \(bind: normalized)
          AND challenger_id = \(bind: challengerId)
          AND status = 'open'
        RETURNING challenge_id
        """
      ).first()
      guard updated != nil else {
        throw MatchStoreError.challengeNotFound
      }
    }
  }

  public func markSeatJoined(matchId: UUID, roomEpoch: Int, seat: PlayerSeat) async throws {
    try await transaction { sql in
      switch seat {
      case .playerOne:
        try await sql.raw(
          """
          UPDATE matches
          SET p1_joined_at = COALESCE(p1_joined_at, now())
          WHERE id = \(bind: matchId) AND room_epoch = \(bind: roomEpoch) AND status = 'in_progress'
          """
        ).run()
      case .playerTwo:
        try await sql.raw(
          """
          UPDATE matches
          SET p2_joined_at = COALESCE(p2_joined_at, now())
          WHERE id = \(bind: matchId) AND room_epoch = \(bind: roomEpoch) AND status = 'in_progress'
          """
        ).run()
      }
    }
  }

  @discardableResult
  public func purgeExpiredFriendChallenges() async throws -> Int {
    try await transaction { sql in
      let rows = try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'expired', challenger_bases = NULL
        WHERE status = 'open' AND expires_at <= now()
        RETURNING challenge_id
        """
      ).all()
      return rows.count
    }
  }

  // MARK: - Internal Election Helpers (Called from PostgresMatchStore)

  struct SeasonTimeWindow: Sendable {
    let id: String
    let startsAt: Date
    let endsAt: Date
    let txnNow: Date
  }

  struct ElectionSnapshotRow: Sendable {
    let snapshotId: Int64
    let k2SlateSize: Int
    let k3SlateSize: Int
    let standings: [PartyElectionStanding]
    let computedAt: Date
  }

  func resolveOrCreateCurrentSeason(on sql: any SQLDatabase) async throws -> SeasonTimeWindow {
    let seasonRow = try await one(
      sql.raw(
        """
        SELECT to_char(q, 'YYYY"-Q"Q') AS id, q AT TIME ZONE 'UTC' AS starts_at,
               (q + interval '3 months') AT TIME ZONE 'UTC' AS ends_at
        FROM (SELECT date_trunc('quarter', now() AT TIME ZONE 'UTC') AS q) AS quarter
        """))
    let id = try seasonRow.decode(column: "id", as: String.self)
    let startsAt = try seasonRow.decode(column: "starts_at", as: Date.self)
    let endsAt = try seasonRow.decode(column: "ends_at", as: Date.self)
    try await sql.raw(
      """
      INSERT INTO seasons (id, starts_at, ends_at)
      VALUES (\(bind: id), \(bind: startsAt), \(bind: endsAt))
      ON CONFLICT DO NOTHING
      """
    ).run()
    let persisted = try await one(
      sql.raw(
        """
        SELECT id, starts_at, ends_at, now() AS txn_now
        FROM seasons
        WHERE id = \(bind: id)
        """))
    return SeasonTimeWindow(
      id: try persisted.decode(column: "id", as: String.self),
      startsAt: try persisted.decode(column: "starts_at", as: Date.self),
      endsAt: try persisted.decode(column: "ends_at", as: Date.self),
      txnNow: try persisted.decode(column: "txn_now", as: Date.self)
    )
  }

  func loadFrozenElectionSnapshot(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> ElectionSnapshotRow {
    if let existing = try await sql.raw(
      """
      SELECT snapshot_id, k2_slate_size, k3_slate_size, standings_json::text AS standings_json,
             computed_at
      FROM party_election_snapshots
      WHERE season_id = \(bind: seasonId)
      ORDER BY snapshot_id DESC
      LIMIT 1
      """
    ).first() {
      let json = try existing.decode(column: "standings_json", as: String.self)
      let decoded = (try? StoredValues.decode([PartyElectionStanding].self, from: json)) ?? []
      return ElectionSnapshotRow(
        snapshotId: try existing.decode(column: "snapshot_id", as: Int64.self),
        k2SlateSize: try existing.decode(column: "k2_slate_size", as: Int.self),
        k3SlateSize: try existing.decode(column: "k3_slate_size", as: Int.self),
        standings: decoded,
        computedAt: try existing.decode(column: "computed_at", as: Date.self)
      )
    }
    // Pre-M19 finalized season with no stored snapshot: evaluate read-only without mutating DB.
    let evaluated = try await evaluateSeasonFromDatabase(seasonId: seasonId, on: sql)
    return ElectionSnapshotRow(
      snapshotId: 0,
      k2SlateSize: evaluated.k2SlateSize,
      k3SlateSize: evaluated.k3SlateSize,
      standings: evaluated.standings,
      computedAt: Date(timeIntervalSince1970: 0)
    )
  }

  func loadLatestOrFreshStandingsForSwitch(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> [PartyElectionStanding] {
    if let existing = try await sql.raw(
      """
      SELECT standings_json::text AS standings_json
      FROM party_election_snapshots
      WHERE season_id = \(bind: seasonId)
      ORDER BY snapshot_id DESC
      LIMIT 1
      """
    ).first() {
      let json = try existing.decode(column: "standings_json", as: String.self)
      if let decoded = try? StoredValues.decode([PartyElectionStanding].self, from: json),
        !decoded.isEmpty
      {
        return decoded
      }
    }
    return try await evaluateSeasonFromDatabase(seasonId: seasonId, on: sql).standings
  }

  func loadOrRefreshElectionSnapshot(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> ElectionSnapshotRow {
    let existing = try await sql.raw(
      """
      SELECT snapshot_id, k2_slate_size, k3_slate_size, standings_json::text AS standings_json,
             computed_at, (now() - computed_at > interval '15 seconds') AS is_stale
      FROM party_election_snapshots
      WHERE season_id = \(bind: seasonId)
      ORDER BY snapshot_id DESC
      LIMIT 1
      """
    ).first()

    var priorRanks: [String: Int]?
    if let existing {
      let isStale = try existing.decode(column: "is_stale", as: Bool.self)
      let json = try existing.decode(column: "standings_json", as: String.self)
      let decoded = (try? StoredValues.decode([PartyElectionStanding].self, from: json)) ?? []
      if !isStale {
        return ElectionSnapshotRow(
          snapshotId: try existing.decode(column: "snapshot_id", as: Int64.self),
          k2SlateSize: try existing.decode(column: "k2_slate_size", as: Int.self),
          k3SlateSize: try existing.decode(column: "k3_slate_size", as: Int.self),
          standings: decoded,
          computedAt: try existing.decode(column: "computed_at", as: Date.self)
        )
      }
      var map: [String: Int] = [:]
      for s in decoded { map[s.partyId] = s.multiplierRank }
      priorRanks = map
    }

    // Non-blocking advisory lock so concurrent readers never pile up.
    let lockRow = try await one(
      sql.raw("SELECT pg_try_advisory_xact_lock(7919, hashtext(\(bind: seasonId))) AS acquired"))
    let acquired = try lockRow.decode(column: "acquired", as: Bool.self)
    if !acquired, let existing {
      let json = try existing.decode(column: "standings_json", as: String.self)
      let decoded = (try? StoredValues.decode([PartyElectionStanding].self, from: json)) ?? []
      return ElectionSnapshotRow(
        snapshotId: try existing.decode(column: "snapshot_id", as: Int64.self),
        k2SlateSize: try existing.decode(column: "k2_slate_size", as: Int.self),
        k3SlateSize: try existing.decode(column: "k3_slate_size", as: Int.self),
        standings: decoded,
        computedAt: try existing.decode(column: "computed_at", as: Date.self)
      )
    }

    let result = try await evaluateSeasonFromDatabase(
      seasonId: seasonId, previousMultiplierRanks: priorRanks, on: sql)
    let standingsJSON = try StoredValues.json(result.standings)

    let inserted = try await one(
      sql.raw(
        """
        INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json)
        VALUES (\(bind: seasonId), \(bind: Int16(result.k2SlateSize)), \(bind: Int16(result.k3SlateSize)),
                \(bind: standingsJSON)::jsonb)
        RETURNING snapshot_id, computed_at
        """))
    let insertedId = try inserted.decode(column: "snapshot_id", as: Int64.self)

    // Prune older snapshots for this active season so disk stays O(1) per season.
    try await sql.raw(
      """
      DELETE FROM party_election_snapshots
      WHERE season_id = \(bind: seasonId)
        AND snapshot_id < \(bind: insertedId)
        AND snapshot_id NOT IN (
          SELECT snapshot_id FROM party_election_snapshots
          WHERE season_id = \(bind: seasonId)
          ORDER BY snapshot_id DESC
          LIMIT 2
        )
      """
    ).run()

    return ElectionSnapshotRow(
      snapshotId: insertedId,
      k2SlateSize: result.k2SlateSize,
      k3SlateSize: result.k3SlateSize,
      standings: result.standings,
      computedAt: try inserted.decode(column: "computed_at", as: Date.self)
    )
  }

  func evaluateSeasonFromDatabase(
    seasonId: String,
    previousMultiplierRanks: [String: Int]? = nil,
    on sql: any SQLDatabase
  ) async throws -> SeasonElectionResult {
    let memberRows = try await sql.raw(
      """
      SELECT t.user_id, t.party_id, t.personal_elo_snapshot, t.public_net_votes, t.friend_net_votes,
             t.public_ge_matches, t.public_ge_wins, t.cross_party_wins_total,
             EXTRACT(EPOCH FROM t.first_ge_25_match_at)::bigint AS first_ge_25_epoch
      FROM player_season_party_totals t
      JOIN season_party_affiliations spa
        ON spa.season_id = t.season_id
       AND spa.user_id = t.user_id
       AND spa.electoral_ineligible = false
      WHERE t.season_id = \(bind: seasonId) AND t.is_active_affiliation = true
      """
    ).all()

    let members: [PartyMemberSnapshot] = try memberRows.map { row in
      PartyMemberSnapshot(
        memberKey: try row.decode(column: "user_id", as: UUID.self).uuidString.lowercased(),
        partyId: try row.decode(column: "party_id", as: String.self),
        seasonalElo: try row.decode(column: "personal_elo_snapshot", as: Int.self),
        publicNetVotes: try row.decode(column: "public_net_votes", as: Int.self),
        friendNetVotes: try row.decode(column: "friend_net_votes", as: Int.self),
        publicGEMatches: try row.decode(column: "public_ge_matches", as: Int.self),
        publicGEWins: try row.decode(column: "public_ge_wins", as: Int.self),
        crossPartyWinsTotal: try row.decode(column: "cross_party_wins_total", as: Int.self),
        firstGE25MatchEpochSec: try row.decode(column: "first_ge_25_epoch", as: Int64?.self)
      )
    }

    let anonRows = try await sql.raw(
      """
      SELECT party_id, anon_votes_total, anon_voter_units, anon_cross_party_wins
      FROM party_season_anon_rollups
      WHERE season_id = \(bind: seasonId)
      """
    ).all()

    let anonRollups: [PartyAnonRollup] = try anonRows.map { row in
      PartyAnonRollup(
        partyId: try row.decode(column: "party_id", as: String.self),
        anonVotesTotal: try row.decode(column: "anon_votes_total", as: Int64.self),
        anonVoterUnits: try row.decode(column: "anon_voter_units", as: Int64.self),
        anonCrossPartyWins: try row.decode(column: "anon_cross_party_wins", as: Int64.self)
      )
    }

    return PartyElectionCalculator.evaluateSeason(
      members: members,
      anonRollups: anonRollups,
      previousMultiplierRanks: previousMultiplierRanks
    )
  }

  /// Verifies that `requestedPartyId` matches any active seasonal affiliation (and rejects users
  /// who withdrew consent and re-consented without explicitly going through `PUT /v1/account/party`).
  func verifyPartyMatchesActiveAffiliation(
    seasonId: String, userId: UUID, requestedPartyId: String, on sql: any SQLDatabase
  ) async throws {
    let affRow = try await sql.raw(
      """
      SELECT current_party_id
      FROM season_party_affiliations
      WHERE season_id = \(bind: seasonId) AND user_id = \(bind: userId)
      FOR KEY SHARE
      """
    ).first()
    if let affRow {
      let currentPartyId = try affRow.decode(column: "current_party_id", as: String.self)
      guard currentPartyId == requestedPartyId else {
        throw MatchStoreError.invalidParty
      }
      return
    }
    let ledgerRow = try await sql.raw(
      """
      SELECT had_prior_affiliation
      FROM season_party_switch_ledger
      WHERE season_id = \(bind: seasonId) AND user_id = \(bind: userId)
      FOR KEY SHARE
      """
    ).first()
    if let ledgerRow, try ledgerRow.decode(column: "had_prior_affiliation", as: Bool.self) {
      throw MatchStoreError.invalidParty
    }
  }

  /// Enforces seasonal party affiliation lock on match creation and binds an initial affiliation
  /// only for a player with no prior affiliation in this season. Returns `true` when the player is
  /// eligible to earn Party Electoral Votes (false only for post-withdrawal reinstatement).
  @discardableResult
  func enforceAndBindMatchPartyAffiliation(
    seasonId: String,
    userId: UUID,
    partyId: String,
    elo: Int,
    on sql: any SQLDatabase
  ) async throws -> Bool {
    try await verifyPartyMatchesActiveAffiliation(
      seasonId: seasonId, userId: userId, requestedPartyId: partyId, on: sql)

    try await sql.raw(
      """
      INSERT INTO season_party_affiliations (season_id, user_id, current_party_id)
      VALUES (\(bind: seasonId), \(bind: userId), \(bind: partyId))
      ON CONFLICT (season_id, user_id) DO NOTHING
      """
    ).run()
    try await sql.raw(
      """
      INSERT INTO season_party_switch_ledger (season_id, user_id, had_prior_affiliation)
      VALUES (\(bind: seasonId), \(bind: userId), true)
      ON CONFLICT (season_id, user_id) DO UPDATE
      SET had_prior_affiliation = true, updated_at = now()
      """
    ).run()
    try await sql.raw(
      """
      INSERT INTO player_season_party_totals (
        season_id, user_id, party_id, is_active_affiliation, personal_elo_snapshot
      )
      VALUES (\(bind: seasonId), \(bind: userId), \(bind: partyId), true, \(bind: elo))
      ON CONFLICT (season_id, user_id, party_id) DO NOTHING
      """
    ).run()
    try await sql.raw(
      """
      UPDATE users
      SET party_id = \(bind: partyId), updated_at = now()
      WHERE id = \(bind: userId) AND (party_id IS NULL OR party_id <> \(bind: partyId))
      """
    ).run()
    return try await isSeasonAffiliationElectorallyEligible(
      seasonId: seasonId, userId: userId, on: sql)
  }

  func isSeasonAffiliationElectorallyEligible(
    seasonId: String, userId: UUID, on sql: any SQLDatabase
  ) async throws -> Bool {
    let row = try await sql.raw(
      """
      SELECT electoral_ineligible
      FROM season_party_affiliations
      WHERE season_id = \(bind: seasonId) AND user_id = \(bind: userId)
      """
    ).first()
    let ineligible = try row?.decode(column: "electoral_ineligible", as: Bool.self) ?? false
    return !ineligible
  }

  func ensureAffiliationAndTotalsOnMatchCreate(
    seasonId: String,
    userId: UUID,
    partyId: String,
    elo: Int,
    on sql: any SQLDatabase
  ) async throws {
    try await sql.raw(
      """
      INSERT INTO season_party_affiliations (season_id, user_id, current_party_id)
      VALUES (\(bind: seasonId), \(bind: userId), \(bind: partyId))
      ON CONFLICT (season_id, user_id) DO NOTHING
      """
    ).run()
    try await sql.raw(
      """
      INSERT INTO player_season_party_totals (
        season_id, user_id, party_id, is_active_affiliation, personal_elo_snapshot
      )
      VALUES (\(bind: seasonId), \(bind: userId), \(bind: partyId), true, \(bind: elo))
      ON CONFLICT (season_id, user_id, party_id) DO NOTHING
      """
    ).run()
  }

  func loadCaucusRank(
    seasonId: String, partyId: String, userId: UUID, on sql: any SQLDatabase
  ) async throws -> Int? {
    let row = try await sql.raw(
      """
      SELECT r.caucus_rank
      FROM (
        SELECT user_id,
               row_number() OVER (
                 ORDER BY cabinet_score DESC, personal_elo_snapshot DESC,
                          public_net_votes DESC, public_ge_wins DESC,
                          first_ge_25_match_at ASC NULLS LAST, user_id ASC
               ) AS caucus_rank
        FROM player_season_party_totals
        WHERE season_id = \(bind: seasonId)
          AND party_id = \(bind: partyId)
          AND is_active_affiliation = true
      ) r
      WHERE r.user_id = \(bind: userId)
      """
    ).first()
    return try row?.decode(column: "caucus_rank", as: Int.self)
  }

  func loadCabinetLeadersByParty(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> [String: [WireCabinetLeader]] {
    let rows = try await sql.raw(
      """
      SELECT t.party_id, t.user_id, COALESCE(u.username, 'Former Candidate') AS username,
             t.cabinet_score, t.personal_elo_snapshot, t.public_net_votes,
             t.public_ge_matches, t.public_ge_wins, t.first_ge_25_match_at,
             u.look::text AS look
      FROM player_season_party_totals t
      JOIN users u ON u.id = t.user_id
      JOIN season_party_affiliations spa
        ON spa.season_id = t.season_id
       AND spa.user_id = t.user_id
       AND spa.electoral_ineligible = false
      WHERE t.season_id = \(bind: seasonId)
        AND t.is_active_affiliation = true
        AND t.public_ge_matches >= \(bind: PartyElectionConfig.v1.cabinetFallbackMinPublicGEMatches)
      ORDER BY t.party_id, t.cabinet_score DESC, t.personal_elo_snapshot DESC,
               t.public_net_votes DESC, t.public_ge_wins DESC,
               t.first_ge_25_match_at ASC NULLS LAST, t.user_id ASC
      """
    ).all()

    struct CandidateRow {
      let partyId: String
      let userId: UUID
      let username: String
      let cabinetScore: Int
      let seasonalElo: Int
      let publicNetVotes: Int
      let publicGEMatches: Int
      let look: CandidateLook?
    }

    var grouped: [String: [CandidateRow]] = [:]
    for row in rows {
      let partyId = try row.decode(column: "party_id", as: String.self)
      let lookText = try row.decode(column: "look", as: String?.self)
      let look = lookText.flatMap { try? StoredValues.decode(CandidateLook.self, from: $0) }
      grouped[partyId, default: []].append(
        CandidateRow(
          partyId: partyId,
          userId: try row.decode(column: "user_id", as: UUID.self),
          username: try row.decode(column: "username", as: String.self),
          cabinetScore: try row.decode(column: "cabinet_score", as: Int.self),
          seasonalElo: try row.decode(column: "personal_elo_snapshot", as: Int.self),
          publicNetVotes: try row.decode(column: "public_net_votes", as: Int.self),
          publicGEMatches: try row.decode(column: "public_ge_matches", as: Int.self),
          look: look
        ))
    }

    let primaryGate = PartyElectionConfig.v1.cabinetMinPublicGEMatches
    var result: [String: [WireCabinetLeader]] = [:]
    for (partyId, list) in grouped {
      let qualified25 = list.filter { $0.publicGEMatches >= primaryGate }
      let fallbackOnly = list.filter { $0.publicGEMatches < primaryGate }
      let pool = qualified25.count >= 2 ? qualified25 : (qualified25 + fallbackOnly)
      var leaders: [WireCabinetLeader] = []
      for (index, item) in pool.prefix(2).enumerated() {
        leaders.append(
          WireCabinetLeader(
            role: index == 0 ? .president : .vicePresident,
            userId: item.userId,
            username: item.username,
            cabinetScore: item.cabinetScore,
            seasonalElo: item.seasonalElo,
            publicNetVotes: item.publicNetVotes,
            publicGEMatches: item.publicGEMatches,
            look: item.look
          ))
      }
      result[partyId] = leaders
    }
    return result
  }

  /// Settles Party Electoral Votes & Cabinet snapshots inside `finish(...)`, with deterministic
  /// `user_id ASC` row locking and idempotent `party_vote_events` insertion.
  func settleMatchElection(
    matchId: UUID,
    seasonId: String,
    seriesId: UUID?,
    seriesGame: Int,
    matchOrigin: MatchOrigin,
    electionContext: PersistedElectionContext,
    effectiveFriendEfficiencyBps: Int,
    isRatedHumanMatch: Bool,
    outcome: MatchOutcome,
    endReason: MatchEndReason,
    p1Id: UUID,
    p2Id: UUID,
    p1PartyId: String?,
    p2PartyId: String?,
    p1HasConsent: Bool,
    p2HasConsent: Bool,
    p1MultRank: Int,
    p2MultRank: Int,
    p1EloAfter: Int,
    p2EloAfter: Int,
    on sql: any SQLDatabase
  ) async throws -> (p1: WireMatchElectionResult?, p2: WireMatchElectionResult?) {
    guard matchOrigin != .computerFallback else {
      return (nil, nil)
    }

    let wireContext = electionContext.wireContext(origin: matchOrigin)
    let isFriend = (matchOrigin == .friendMatch)
    let isPublicGE =
      (matchOrigin == .publicQueue && electionContext == .generalElection && isRatedHumanMatch)
    // Custom friend matches settle Personal Elo (with weekly efficiency caps) but NEVER award
    // or deduct Party Campaign Votes, and NEVER alter either player's seasonal party affiliation.
    let isElectoralMatch = isPublicGE && endReason != .doubleForfeit

    // Ensure consented public-queue players have active totals rows and lock them in canonical
    // `user_id ASC` order. Friend matches skip creating/binding an affiliation for the round's
    // guest party and only refresh `personal_elo_snapshot` on any existing seasonal affiliation.
    let orderedSeats:
      [(seat: PlayerSeat, uid: UUID, partyId: String?, hasConsent: Bool, eloAfter: Int)] = [
        (.playerOne, p1Id, p1PartyId, p1HasConsent, p1EloAfter),
        (.playerTwo, p2Id, p2PartyId, p2HasConsent, p2EloAfter),
      ].sorted { $0.uid.uuidString < $1.uid.uuidString }

    if !isFriend {
      for item in orderedSeats where item.hasConsent {
        if let partyId = item.partyId {
          try await ensureAffiliationAndTotalsOnMatchCreate(
            seasonId: seasonId, userId: item.uid, partyId: partyId, elo: item.eloAfter, on: sql)
        }
      }
    }

    // Lock the consented players' rows in `user_id ASC` order (zero party-wide hot-row contention).
    let consentedIds = orderedSeats.filter(\.hasConsent).map(\.uid)
    if !consentedIds.isEmpty {
      _ = try await sql.raw(
        """
        SELECT user_id, party_id
        FROM player_season_party_totals
        WHERE season_id = \(bind: seasonId)
          AND user_id = ANY(\(bind: consentedIds)::uuid[])
          AND is_active_affiliation = true
        ORDER BY user_id ASC, party_id ASC
        FOR UPDATE
        """
      ).all()
    }

    var p1Delta = 0
    var p2Delta = 0
    var p1WonCrossParty = false
    var p2WonCrossParty = false

    if isElectoralMatch,
      let p1Party = p1PartyId, let p2Party = p2PartyId, p1Party != p2Party
    {
      switch outcome {
      case .winner(.playerOne):
        let award = PartyElectionCalculator.voteAward(
          kind: .generalElection,
          winnerPartyId: p1Party,
          loserPartyId: p2Party,
          winnerMultRank: p1MultRank,
          loserMultRank: p2MultRank,
          seriesGameNumber: seriesGame,
          friendEfficiencyBps: effectiveFriendEfficiencyBps
        )
        var winDelta = award.winnerVotesDelta
        if let seriesId {
          let priorNet = try await loadPriorSeriesNetVotes(
            seriesId: seriesId, userId: p1Id, on: sql)
          winDelta = PartyElectionCalculator.cappedSeriesNetAward(
            rawWinDelta: winDelta, priorSeriesNetVotes: priorNet)
        }
        p1Delta = winDelta
        p2Delta = award.loserVotesDelta
        p1WonCrossParty = true
      case .winner(.playerTwo):
        let award = PartyElectionCalculator.voteAward(
          kind: .generalElection,
          winnerPartyId: p2Party,
          loserPartyId: p1Party,
          winnerMultRank: p2MultRank,
          loserMultRank: p1MultRank,
          seriesGameNumber: seriesGame,
          friendEfficiencyBps: effectiveFriendEfficiencyBps
        )
        var winDelta = award.winnerVotesDelta
        if let seriesId {
          let priorNet = try await loadPriorSeriesNetVotes(
            seriesId: seriesId, userId: p2Id, on: sql)
          winDelta = PartyElectionCalculator.cappedSeriesNetAward(
            rawWinDelta: winDelta, priorSeriesNetVotes: priorNet)
        }
        p2Delta = winDelta
        p1Delta = award.loserVotesDelta
        p2WonCrossParty = true
      case .draw:
        break
      }
    }

    let winnerMultRank: Int
    let loserMultRank: Int
    switch outcome {
    case .winner(.playerOne):
      winnerMultRank = max(1, min(8, p1MultRank))
      loserMultRank = max(1, min(8, p2MultRank))
    case .winner(.playerTwo):
      winnerMultRank = max(1, min(8, p2MultRank))
      loserMultRank = max(1, min(8, p1MultRank))
    case .draw:
      winnerMultRank = max(1, min(8, p1MultRank))
      loserMultRank = max(1, min(8, p2MultRank))
    }

    var resultsBySeat: [PlayerSeat: WireMatchElectionResult] = [:]
    let rankMaps = try await loadLatestPartyRankMaps(seasonId: seasonId, on: sql)

    for item in orderedSeats {
      let isP1 = item.seat == .playerOne
      let seatNumber = StoredValues.number(item.seat)
      guard item.hasConsent, let partyId = item.partyId else {
        try await sql.raw(
          """
          UPDATE match_players
          SET party_votes_delta = NULL
          WHERE match_id = \(bind: matchId) AND seat = \(bind: seatNumber)
          """
        ).run()
        continue
      }

      if isFriend {
        // Refresh personal_elo_snapshot on any existing active seasonal affiliation (if present)
        // without creating or altering an affiliation for the custom round's guest party.
        try await sql.raw(
          """
          UPDATE player_season_party_totals
          SET personal_elo_snapshot = \(bind: item.eloAfter),
              updated_at = now()
          WHERE season_id = \(bind: seasonId)
            AND user_id = \(bind: item.uid)
            AND is_active_affiliation = true
          """
        ).run()

        let totRow = try await sql.raw(
          """
          SELECT party_id, public_net_votes, friend_net_votes, effective_votes
          FROM player_season_party_totals
          WHERE season_id = \(bind: seasonId)
            AND user_id = \(bind: item.uid)
            AND is_active_affiliation = true
          LIMIT 1
          """
        ).first()
        let activePartyId = try totRow?.decode(column: "party_id", as: String.self)
        let pubVotes = try totRow?.decode(column: "public_net_votes", as: Int.self) ?? 0
        let frVotes = try totRow?.decode(column: "friend_net_votes", as: Int.self) ?? 0
        let effVotes = try totRow?.decode(column: "effective_votes", as: Int.self) ?? 0
        resultsBySeat[item.seat] = WireMatchElectionResult(
          context: wireContext,
          yourPartyVotesDelta: 0,
          yourPartyVotesTotal: pubVotes + frVotes,
          yourEffectiveVotes: effVotes,
          partyDisplayRankAfter: activePartyId.flatMap { rankMaps.displayRanks[$0] },
          friendEfficiencyBps: effectiveFriendEfficiencyBps
        )

        try await sql.raw(
          """
          UPDATE match_players
          SET party_votes_delta = 0
          WHERE match_id = \(bind: matchId) AND seat = \(bind: seatNumber)
          """
        ).run()
        continue
      }

      let seatEligible = try await isSeasonAffiliationElectorallyEligible(
        seasonId: seasonId, userId: item.uid, on: sql)
      let delta = seatEligible ? (isP1 ? p1Delta : p2Delta) : 0
      let wonCrossParty = seatEligible ? (isP1 ? p1WonCrossParty : p2WonCrossParty) : false
      let opponentHasConsent = isP1 ? p2HasConsent : p1HasConsent
      let opponentPartyId: String? = opponentHasConsent ? (isP1 ? p2PartyId : p1PartyId) : nil

      var appliedDelta = 0
      if seatEligible && isElectoralMatch && (delta != 0 || isPublicGE || wonCrossParty) {
        // Key by seat (never user UUID) so post-deletion anonymization leaves zero user identifier.
        let idemKey = "match:\(matchId.uuidString.lowercased()):seat:\(seatNumber)"
        let insertedEvent = try await sql.raw(
          """
          INSERT INTO party_vote_events (
            idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id,
            is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win
          )
          VALUES (
            \(bind: idemKey), \(bind: seasonId), \(bind: matchId), \(bind: item.uid),
            \(bind: partyId), \(bind: opponentPartyId), \(bind: isFriend),
            \(bind: Int16(winnerMultRank)), \(bind: Int16(loserMultRank)),
            \(bind: delta), \(bind: wonCrossParty)
          )
          ON CONFLICT (idempotency_key) DO NOTHING
          RETURNING event_id
          """
        ).first()

        if insertedEvent != nil {
          appliedDelta = delta
          let pubDelta = isFriend ? 0 : delta
          let frDelta = isFriend ? delta : 0
          let geMatchInc = isPublicGE ? 1 : 0
          let geWinInc = (isPublicGE && wonCrossParty) ? 1 : 0
          let cpWinInc = wonCrossParty ? 1 : 0

          try await sql.raw(
            """
            UPDATE player_season_party_totals
            SET public_net_votes = GREATEST(0, public_net_votes + \(bind: pubDelta)),
                friend_net_votes = GREATEST(0, friend_net_votes + \(bind: frDelta)),
                public_ge_matches = public_ge_matches + \(bind: geMatchInc),
                public_ge_wins = public_ge_wins + \(bind: geWinInc),
                cross_party_wins_total = cross_party_wins_total + \(bind: cpWinInc),
                personal_elo_snapshot = \(bind: item.eloAfter),
                first_ge_25_match_at = COALESCE(
                  first_ge_25_match_at,
                  CASE WHEN public_ge_matches + \(bind: geMatchInc) >= 25 THEN now() END
                ),
                updated_at = now()
            WHERE season_id = \(bind: seasonId)
              AND user_id = \(bind: item.uid)
              AND party_id = \(bind: partyId)
              AND is_active_affiliation = true
            """
          ).run()
        }
      } else {
        // Party Primary, unrated rematch, or Exhibition: refresh personal_elo_snapshot only.
        try await sql.raw(
          """
          UPDATE player_season_party_totals
          SET personal_elo_snapshot = \(bind: item.eloAfter),
              updated_at = now()
          WHERE season_id = \(bind: seasonId)
            AND user_id = \(bind: item.uid)
            AND party_id = \(bind: partyId)
            AND is_active_affiliation = true
          """
        ).run()
      }

      let totRow = try await sql.raw(
        """
        SELECT public_net_votes, friend_net_votes, effective_votes
        FROM player_season_party_totals
        WHERE season_id = \(bind: seasonId)
          AND user_id = \(bind: item.uid)
          AND party_id = \(bind: partyId)
          AND is_active_affiliation = true
        """
      ).first()
      let pubVotes = try totRow?.decode(column: "public_net_votes", as: Int.self) ?? 0
      let frVotes = try totRow?.decode(column: "friend_net_votes", as: Int.self) ?? 0
      let effVotes = try totRow?.decode(column: "effective_votes", as: Int.self) ?? 0
      resultsBySeat[item.seat] = WireMatchElectionResult(
        context: wireContext,
        yourPartyVotesDelta: appliedDelta,
        yourPartyVotesTotal: pubVotes + frVotes,
        yourEffectiveVotes: effVotes,
        partyDisplayRankAfter: rankMaps.displayRanks[partyId],
        friendEfficiencyBps: isFriend ? effectiveFriendEfficiencyBps : nil
      )

      try await sql.raw(
        """
        UPDATE match_players
        SET party_votes_delta = \(bind: appliedDelta)
        WHERE match_id = \(bind: matchId) AND seat = \(bind: seatNumber)
        """
      ).run()
    }

    return (resultsBySeat[.playerOne], resultsBySeat[.playerTwo])
  }

  /// Folds one user's active party totals into `party_season_anon_rollups` for a specific party
  /// (used on party switch) or all seasons/parties (used on `deleteAccount` and `withdrawConsent`).
  func foldActivePartyTotalsForUser(
    seasonId: String?, userId: UUID, partyId: String?, on sql: any SQLDatabase
  ) async throws {
    let rows: [any SQLRow]
    if let seasonId, let partyId {
      rows = try await sql.raw(
        """
        SELECT season_id, party_id, effective_votes, cross_party_wins_total
        FROM player_season_party_totals
        WHERE season_id = \(bind: seasonId)
          AND user_id = \(bind: userId)
          AND party_id = \(bind: partyId)
          AND is_active_affiliation = true
        FOR UPDATE
        """
      ).all()
    } else {
      rows = try await sql.raw(
        """
        SELECT season_id, party_id, effective_votes, cross_party_wins_total
        FROM player_season_party_totals
        WHERE user_id = \(bind: userId)
          AND is_active_affiliation = true
        ORDER BY season_id, party_id
        FOR UPDATE
        """
      ).all()
    }

    for row in rows {
      let rowSeason = try row.decode(column: "season_id", as: String.self)
      let rowParty = try row.decode(column: "party_id", as: String.self)
      let effVotes = Int64(max(0, try row.decode(column: "effective_votes", as: Int.self)))
      let cpWins = Int64(max(0, try row.decode(column: "cross_party_wins_total", as: Int.self)))
      let units = Int64(PartyElectionCalculator.voterUnits(crossPartyWins: Int(cpWins)))
      guard effVotes > 0 || units > 0 || cpWins > 0 else { continue }
      try await sql.raw(
        """
        INSERT INTO party_season_anon_rollups (
          season_id, party_id, anon_votes_total, anon_voter_units, anon_cross_party_wins, updated_at
        )
        VALUES (\(bind: rowSeason), \(bind: rowParty), \(bind: effVotes), \(bind: units), \(bind: cpWins), now())
        ON CONFLICT (season_id, party_id) DO UPDATE
        SET anon_votes_total = party_season_anon_rollups.anon_votes_total + EXCLUDED.anon_votes_total,
            anon_voter_units = party_season_anon_rollups.anon_voter_units + EXCLUDED.anon_voter_units,
            anon_cross_party_wins = party_season_anon_rollups.anon_cross_party_wins + EXCLUDED.anon_cross_party_wins,
            updated_at = now()
        """
      ).run()
    }
  }

  /// Crowns the winning party, `#1 President`, and `#2 Vice President` inside `runSeasonRollover`.
  /// Freezes the final standings snapshot and writes Cabinet winners to `seasonal_cabinet` (so
  /// winners outside the overall Elo Top 100 are preserved) as well as `seasonal_hall_of_fame`.
  func coronateSeasonElection(seasonId: String, on sql: any SQLDatabase) async throws {
    let result = try await evaluateSeasonFromDatabase(seasonId: seasonId, on: sql)
    let standingsJSON = try StoredValues.json(result.standings)
    try await sql.raw(
      """
      INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json)
      VALUES (\(bind: seasonId), \(bind: Int16(result.k2SlateSize)), \(bind: Int16(result.k3SlateSize)),
              \(bind: standingsJSON)::jsonb)
      """
    ).run()

    guard let winningPartyId = result.winningPartyId else { return }

    try await sql.raw(
      """
      UPDATE seasons
      SET winning_party_id = \(bind: winningPartyId)
      WHERE id = \(bind: seasonId)
      """
    ).run()

    let cabinetKeys: [(role: Int16, key: String?)] = [
      (1, result.presidentMemberKey),
      (2, result.vicePresidentMemberKey),
    ]
    for (role, key) in cabinetKeys {
      guard let key, let userId = UUID(uuidString: key) else { continue }
      let scoreRow = try await sql.raw(
        """
        SELECT t.cabinet_score,
               u.current_season_elo AS final_elo,
               u.look::text AS user_look,
               (
                 SELECT mp.look::text
                 FROM matches m
                 JOIN match_players mp ON mp.match_id = m.id
                 WHERE m.season_id = \(bind: seasonId) AND mp.user_id = u.id AND m.status = 'finished'
                 ORDER BY m.finished_at DESC, m.id DESC
                 LIMIT 1
               ) AS match_look,
               (
                 SELECT mp.stage_look::text
                 FROM matches m
                 JOIN match_players mp ON mp.match_id = m.id
                 WHERE m.season_id = \(bind: seasonId) AND mp.user_id = u.id AND m.status = 'finished'
                 ORDER BY m.finished_at DESC, m.id DESC
                 LIMIT 1
               ) AS match_stage_look
        FROM player_season_party_totals t
        JOIN users u ON u.id = t.user_id
        WHERE t.season_id = \(bind: seasonId)
          AND t.user_id = \(bind: userId)
          AND t.party_id = \(bind: winningPartyId)
          AND t.is_active_affiliation = true
        """
      ).first()
      let cabinetScore = try scoreRow?.decode(column: "cabinet_score", as: Int.self)
      let finalElo = try scoreRow?.decode(column: "final_elo", as: Int.self) ?? Elo.start
      let matchLook = try scoreRow?.decode(column: "match_look", as: String?.self)
      let userLook = try scoreRow?.decode(column: "user_look", as: String?.self)
      let resolvedLook = matchLook ?? userLook
      let resolvedStageLook = try scoreRow?.decode(column: "match_stage_look", as: String?.self)

      try await sql.raw(
        """
        INSERT INTO seasonal_cabinet (
          season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo, look, stage_look
        )
        VALUES (
          \(bind: seasonId), \(bind: role), \(bind: userId), \(bind: winningPartyId),
          \(bind: cabinetScore), \(bind: finalElo), \(bind: resolvedLook)::jsonb,
          \(bind: resolvedStageLook)::jsonb
        )
        ON CONFLICT (season_id, cabinet_role) DO UPDATE
        SET user_id = EXCLUDED.user_id,
            party_id = EXCLUDED.party_id,
            cabinet_score = EXCLUDED.cabinet_score,
            final_elo = EXCLUDED.final_elo,
            look = EXCLUDED.look,
            stage_look = EXCLUDED.stage_look
        """
      ).run()

      try await sql.raw(
        """
        UPDATE seasonal_hall_of_fame
        SET cabinet_role = \(bind: role),
            cabinet_score = \(bind: cabinetScore)
        WHERE season_id = \(bind: seasonId) AND user_id = \(bind: userId)
        """
      ).run()
    }
  }

  // MARK: - Weekly Friend Usage Helpers

  func loadWeeklyGlobalFriendCount(userId: UUID, on sql: any SQLDatabase) async throws -> Int {
    let row = try await sql.raw(
      """
      SELECT completed_matches
      FROM friend_user_weekly_usage
      WHERE iso_week_start = date_trunc('week', now() AT TIME ZONE 'UTC')::date
        AND user_id = \(bind: userId)
      """
    ).first()
    return try row?.decode(column: "completed_matches", as: Int.self) ?? 0
  }

  func loadWeeklyFriendUsage(
    userA: UUID, userB: UUID, on sql: any SQLDatabase
  ) async throws -> (globalA: Int, globalB: Int, pair: Int) {
    let (low, high) = userA.uuidString < userB.uuidString ? (userA, userB) : (userB, userA)
    let globalA = try await loadWeeklyGlobalFriendCount(userId: userA, on: sql)
    let globalB = try await loadWeeklyGlobalFriendCount(userId: userB, on: sql)
    let pairRow = try await sql.raw(
      """
      SELECT completed_matches
      FROM friend_pair_weekly_usage
      WHERE iso_week_start = date_trunc('week', now() AT TIME ZONE 'UTC')::date
        AND user_low_id = \(bind: low)
        AND user_high_id = \(bind: high)
      """
    ).first()
    let pair = try pairRow?.decode(column: "completed_matches", as: Int.self) ?? 0
    return (globalA, globalB, pair)
  }

  func incrementWeeklyFriendUsage(userA: UUID, userB: UUID, on sql: any SQLDatabase) async throws {
    let (low, high) = userA.uuidString < userB.uuidString ? (userA, userB) : (userB, userA)
    try await sql.raw(
      """
      INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches, updated_at)
      VALUES (date_trunc('week', now() AT TIME ZONE 'UTC')::date, \(bind: low), \(bind: high), 1, now())
      ON CONFLICT (iso_week_start, user_low_id, user_high_id) DO UPDATE
      SET completed_matches = friend_pair_weekly_usage.completed_matches + 1,
          updated_at = now()
      """
    ).run()
    // Increment per-user survivor-safe weekly counters in canonical `user_id ASC` order so
    // deleting an alternate account never drops the surviving user's weekly global count.
    for uid in [low, high] {
      try await sql.raw(
        """
        INSERT INTO friend_user_weekly_usage (iso_week_start, user_id, completed_matches, updated_at)
        VALUES (date_trunc('week', now() AT TIME ZONE 'UTC')::date, \(bind: uid), 1, now())
        ON CONFLICT (iso_week_start, user_id) DO UPDATE
        SET completed_matches = friend_user_weekly_usage.completed_matches + 1,
            updated_at = now()
        """
      ).run()
    }
  }

  func loadPriorSeriesNetVotes(
    seriesId: UUID, userId: UUID, on sql: any SQLDatabase
  ) async throws -> Int {
    let row = try await one(
      sql.raw(
        """
        SELECT COALESCE(SUM(pve.applied_vote_delta), 0)::integer AS net_votes
        FROM party_vote_events pve
        JOIN matches m ON m.id = pve.match_id
        WHERE m.series_id = \(bind: seriesId)
          AND pve.user_id = \(bind: userId)
        """))
    return try row.decode(column: "net_votes", as: Int.self)
  }

  // MARK: - Pure Builders

  static func seriesVoteMultBps(
    origin: MatchOrigin, context: PersistedElectionContext, seriesGame: Int
  ) -> Int {
    guard origin == .publicQueue,
      context != .computerFallback,
      context != .partyPrimary,
      context != .friendSalonExhibition
    else { return 0 }
    switch seriesGame {
    case 3...: return PartyElectionConfig.v1.seriesVoteBpsG3
    case 2: return PartyElectionConfig.v1.seriesVoteBpsG2
    default: return PartyElectionConfig.v1.seriesVoteBpsG1
    }
  }

  static func buildElectionBanner(
    yourPartyId: String?,
    opponentPartyId: String?,
    yourPartyRank: Int,
    opponentPartyRank: Int,
    yourCaucusRank: Int?,
    opponentCaucusRank: Int?,
    origin: MatchOrigin,
    context: PersistedElectionContext,
    seriesGame: Int,
    friendEfficiencyBps: Int,
    priorSeriesNetVotes: Int = 0,
    isRated: Bool = true
  ) -> WireMatchElectionBanner {
    let wireContext = context.wireContext(origin: origin)
    let isFriend = (origin == .friendMatch)
    let effTier: WireFriendEfficiencyTier? =
      isFriend
      ? (friendEfficiencyBps <= 0
        ? .salonExhibition : (friendEfficiencyBps >= 10_000 ? .full : .reduced))
      : nil
    let seriesMult =
      isRated ? seriesVoteMultBps(origin: origin, context: context, seriesGame: seriesGame) : 0

    guard !isFriend, isRated, let yourPartyId, let opponentPartyId,
      context != .computerFallback, context != .partyPrimary, context != .friendSalonExhibition,
      yourPartyId != opponentPartyId
    else {
      return WireMatchElectionBanner(
        context: wireContext,
        yourPartyRank: yourPartyRank,
        opponentPartyRank: opponentPartyRank,
        winPartyVotes: 0,
        lossPartyVotes: 0,
        yourCaucusRank: context == .partyPrimary && !isFriend ? yourCaucusRank : nil,
        opponentCaucusRank: context == .partyPrimary && !isFriend ? opponentCaucusRank : nil,
        friendEfficiencyBps: isFriend ? friendEfficiencyBps : nil,
        friendEfficiencyTier: effTier,
        seriesVoteMultBps: seriesMult > 0 ? seriesMult : nil
      )
    }

    let ifWin = PartyElectionCalculator.voteAward(
      kind: .generalElection,
      winnerPartyId: yourPartyId,
      loserPartyId: opponentPartyId,
      winnerMultRank: yourPartyRank,
      loserMultRank: opponentPartyRank,
      seriesGameNumber: seriesGame,
      friendEfficiencyBps: friendEfficiencyBps
    )
    let cappedWin = PartyElectionCalculator.cappedSeriesNetAward(
      rawWinDelta: ifWin.winnerVotesDelta, priorSeriesNetVotes: priorSeriesNetVotes)
    let ifLoss = PartyElectionCalculator.voteAward(
      kind: .generalElection,
      winnerPartyId: opponentPartyId,
      loserPartyId: yourPartyId,
      winnerMultRank: opponentPartyRank,
      loserMultRank: yourPartyRank,
      seriesGameNumber: seriesGame,
      friendEfficiencyBps: friendEfficiencyBps
    )
    return WireMatchElectionBanner(
      context: wireContext,
      yourPartyRank: yourPartyRank,
      opponentPartyRank: opponentPartyRank,
      winPartyVotes: cappedWin,
      lossPartyVotes: ifLoss.loserVotesDelta,
      yourCaucusRank: nil,
      opponentCaucusRank: nil,
      friendEfficiencyBps: nil,
      friendEfficiencyTier: nil,
      seriesVoteMultBps: seriesMult > 0 ? seriesMult : nil
    )
  }

  static func wireEfficiencyTier(_ tier: FriendMatchEfficiencyTier) -> WireFriendEfficiencyTier {
    switch tier {
    case .full: .full
    case .reduced: .reduced
    case .salonExhibition: .salonExhibition
    }
  }

  static func challengeETag(
    code: String, status: String, matchId: UUID?, expiresAt: Date
  ) -> String {
    let raw =
      "\(code)|\(status)|\(matchId?.uuidString.lowercased() ?? "none")|\(Int64(expiresAt.timeIntervalSince1970))"
    let digest = SHA256.hash(data: Data(raw.utf8))
    let hex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    return "\"fc-\(hex)\""
  }

  static func seasonDayZeroIndexed(season: SeasonTimeWindow) -> Int {
    let elapsed = season.txnNow.timeIntervalSince(season.startsAt)
    return max(0, Int(floor(elapsed / 86_400)))
  }

  static func daysUntilRollover(season: SeasonTimeWindow) -> Int {
    let remaining = season.endsAt.timeIntervalSince(season.txnNow)
    return max(0, Int(ceil(remaining / 86_400)))
  }

  static func buildPartySwitchStatus(
    currentPartyId: String?,
    hadPriorAffiliation: Bool = false,
    frontrunnerPartyId: String?,
    seasonHumanMatches: Int,
    graceSwitchUsed: Bool,
    midSeasonSwitchCount: Int,
    season: SeasonTimeWindow
  ) -> WirePartySwitchStatus {
    let daysLeft = daysUntilRollover(season: season)
    let filingFreeze = daysLeft <= PartyElectionConfig.v1.filingFreezeDaysBeforeRollover
    guard let effectiveCurrent = currentPartyId else {
      // Brand-new initial party selection OR post-withdrawal re-enrollment is always allowed
      // (with `electoral_ineligible = true` if re-enrolling past freeze/switch caps).
      return WirePartySwitchStatus(
        canSwitch: true,
        denialReason: nil,
        graceSwitchUsed: graceSwitchUsed,
        midSeasonSwitchCount: midSeasonSwitchCount,
        filingFreezeActive: filingFreeze,
        daysUntilRollover: daysLeft,
        frontrunnerPartyId: frontrunnerPartyId
      )
    }

    // Check against a hypothetical non-frontrunner target to determine if ANY switch is allowed.
    let probeTarget =
      PoliticalPartyCatalog.all.first {
        $0.id != effectiveCurrent && $0.id != frontrunnerPartyId
      }?.id ?? ""
    let decision = PartyElectionCalculator.evaluatePartySwitch(
      currentPartyId: effectiveCurrent,
      targetPartyId: probeTarget,
      currentFrontrunnerPartyId: frontrunnerPartyId,
      seasonalHumanMatches: seasonHumanMatches,
      graceSwitchUsed: graceSwitchUsed,
      midSeasonSwitchCount: midSeasonSwitchCount,
      seasonDayZeroIndexed: seasonDayZeroIndexed(season: season),
      daysUntilRollover: daysLeft
    )

    let canSwitch: Bool
    let denial: WirePartySwitchDenialReason?
    switch decision {
    case .allowedGrace, .allowedMidSeason:
      canSwitch = true
      denial = nil
    case .deniedFilingFreeze:
      canSwitch = false
      denial = .filingFreeze
    case .deniedAlreadyUsedMidSeasonSwitch:
      canSwitch = false
      denial = .alreadyUsedMidSeasonSwitch
    case .deniedFrontrunnerEmbargo:
      canSwitch = false
      denial = .frontrunnerEmbargo
    case .deniedSameParty:
      canSwitch = false
      denial = .sameParty
    }

    return WirePartySwitchStatus(
      canSwitch: canSwitch,
      denialReason: denial,
      graceSwitchUsed: graceSwitchUsed,
      midSeasonSwitchCount: midSeasonSwitchCount,
      filingFreezeActive: filingFreeze,
      daysUntilRollover: daysLeft,
      frontrunnerPartyId: frontrunnerPartyId
    )
  }
}
