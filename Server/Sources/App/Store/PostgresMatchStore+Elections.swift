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
    try await transaction { sql in
      let season = try await resolveOrCreateCurrentSeason(on: sql)
      return try await loadLatestMultiplierRanks(seasonId: season.id, on: sql)
    }
  }

  func loadLatestMultiplierRanks(
    seasonId: String, on sql: any SQLDatabase
  ) async throws -> (snapshotId: Int64?, ranks: [String: Int]) {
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
      return (nil, [:])
    }
    let snapshotId = try row.decode(column: "snapshot_id", as: Int64.self)
    let json = try row.decode(column: "standings_json", as: String.self)
    let decoded = (try? StoredValues.decode([PartyElectionStanding].self, from: json)) ?? []
    var ranks: [String: Int] = [:]
    for standing in decoded {
      ranks[standing.partyId] = standing.multiplierRank
    }
    return (snapshotId, ranks)
  }

  public func loadElectionStandings(
    seasonId requestedSeasonId: String?, viewerUserId: UUID
  ) async throws -> ElectionStandingsResponse {
    try await transaction { sql in
      let season: SeasonTimeWindow
      if let requestedSeasonId {
        guard SeasonIdValidator.isValid(requestedSeasonId) else {
          throw LeagueReportError.invalidSeasonId(requestedSeasonId)
        }
        guard
          let row = try await sql.raw(
            """
            SELECT id, starts_at, ends_at, now() AS txn_now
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
      } else {
        season = try await resolveOrCreateCurrentSeason(on: sql)
      }

      let snapshot = try await loadOrRefreshElectionSnapshot(seasonId: season.id, on: sql)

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
        snapshot.standings.allSatisfy({ $0.rawPartyVotes == 0 })
        ? nil : snapshot.standings.first?.partyId
      let totalActiveVoters = snapshot.standings.reduce(0) { $0 + $1.activeMembers }

      // Load viewer personal contribution and switch eligibility.
      let viewerRow = try await sql.raw(
        """
        SELECT u.party_id AS user_party_id,
               u.season_human_matches,
               u.current_season_elo,
               spa.current_party_id AS aff_party_id,
               spa.grace_switch_used,
               spa.midseason_switch_count
        FROM users u
        LEFT JOIN season_party_affiliations spa
          ON spa.season_id = \(bind: season.id) AND spa.user_id = u.id
        WHERE u.id = \(bind: viewerUserId)
        """
      ).first()

      let yourPartyId: String? =
        try viewerRow?.decode(column: "aff_party_id", as: String?.self)
        ?? (try viewerRow?.decode(column: "user_party_id", as: String?.self))
      let seasonHumanMatches =
        try viewerRow?.decode(column: "season_human_matches", as: Int?.self) ?? 0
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
      }

      let switchStatus = Self.buildPartySwitchStatus(
        currentPartyId: yourPartyId,
        frontrunnerPartyId: winningPartyId,
        seasonHumanMatches: seasonHumanMatches,
        graceSwitchUsed: graceSwitchUsed,
        midSeasonSwitchCount: midSeasonSwitchCount,
        season: season
      )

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

    return try await transaction { sql in
      let season = try await resolveOrCreateCurrentSeason(on: sql)

      guard
        let userRow = try await sql.raw(
          """
          SELECT bases_consent_version, current_season_elo, season_human_matches, party_id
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
      let userPartyId = try userRow.decode(column: "party_id", as: String?.self)

      let affRow = try await sql.raw(
        """
        SELECT current_party_id, grace_switch_used, midseason_switch_count
        FROM season_party_affiliations
        WHERE season_id = \(bind: season.id) AND user_id = \(bind: userId)
        FOR UPDATE
        """
      ).first()

      let snapshot = try await loadOrRefreshElectionSnapshot(seasonId: season.id, on: sql)
      let frontrunnerPartyId: String? =
        snapshot.standings.allSatisfy({ $0.rawPartyVotes == 0 })
        ? nil : snapshot.standings.first?.partyId

      let seasonDay = Self.seasonDayZeroIndexed(season: season)
      let daysUntilRollover = Self.daysUntilRollover(season: season)

      let switchKind: String
      var nextGraceUsed = false
      var nextMidSeasonCount = 0

      if let affRow {
        let currentPartyId = try affRow.decode(column: "current_party_id", as: String.self)
        let graceUsed = try affRow.decode(column: "grace_switch_used", as: Bool.self)
        let midCount = try affRow.decode(column: "midseason_switch_count", as: Int.self)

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
              updated_at = now()
          WHERE season_id = \(bind: season.id) AND user_id = \(bind: userId)
          """
        ).run()
      } else if let existingUserParty = userPartyId, existingUserParty != partyId {
        // User had a party_id on users but no season_party_affiliations row yet; treat via rules.
        let decision = PartyElectionCalculator.evaluatePartySwitch(
          currentPartyId: existingUserParty,
          targetPartyId: partyId,
          currentFrontrunnerPartyId: frontrunnerPartyId,
          seasonalHumanMatches: seasonHumanMatches,
          graceSwitchUsed: false,
          midSeasonSwitchCount: 0,
          seasonDayZeroIndexed: seasonDay,
          daysUntilRollover: daysUntilRollover
        )
        switch decision {
        case .allowedGrace:
          switchKind = "grace"
          nextGraceUsed = true
          nextMidSeasonCount = 0
        case .allowedMidSeason:
          switchKind = "mid_season"
          nextGraceUsed = false
          nextMidSeasonCount = 1
        case .deniedSameParty, .deniedFrontrunnerEmbargo, .deniedFilingFreeze,
          .deniedAlreadyUsedMidSeasonSwitch:
          throw MatchStoreError.partySwitchDenied(decision)
        }
        try await foldActivePartyTotalsForUser(
          seasonId: season.id, userId: userId, partyId: existingUserParty, on: sql)
        try await sql.raw(
          """
          UPDATE player_season_party_totals
          SET is_active_affiliation = false, updated_at = now()
          WHERE season_id = \(bind: season.id)
            AND user_id = \(bind: userId)
            AND party_id = \(bind: existingUserParty)
          """
        ).run()
        try await sql.raw(
          """
          INSERT INTO season_party_affiliations (
            season_id, user_id, current_party_id, grace_switch_used, midseason_switch_count
          )
          VALUES (\(bind: season.id), \(bind: userId), \(bind: partyId), \(bind: nextGraceUsed), \(bind: Int16(nextMidSeasonCount)))
          """
        ).run()
      } else {
        switchKind = "initial"
        nextGraceUsed = false
        nextMidSeasonCount = 0
        try await sql.raw(
          """
          INSERT INTO season_party_affiliations (
            season_id, user_id, current_party_id, grace_switch_used, midseason_switch_count
          )
          VALUES (\(bind: season.id), \(bind: userId), \(bind: partyId), false, 0)
          ON CONFLICT (season_id, user_id) DO UPDATE
          SET current_party_id = EXCLUDED.current_party_id, updated_at = now()
          """
        ).run()
      }

      // Create or reactivate the new party row at 0 votes & 0 GE tenure, preserving personal_elo_snapshot.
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

      try await sql.raw(
        """
        UPDATE users
        SET party_id = \(bind: partyId), updated_at = now()
        WHERE id = \(bind: userId)
        """
      ).run()

      let status = Self.buildPartySwitchStatus(
        currentPartyId: partyId,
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
    guard PoliticalPartyCatalog.strictResolve(partyId: partyId, for: bases) != nil else {
      throw MatchStoreError.invalidParty
    }
    let basesJSON = try StoredValues.json(bases)
    let lookJSON = try StoredValues.json(look)
    let stageLookJSON = try stageLook.map { try StoredValues.json($0) }

    return try await transaction { sql in
      guard
        let userRow = try await sql.raw(
          """
          SELECT username, bases_consent_version
          FROM users
          WHERE id = \(bind: challengerId)
          FOR NO KEY UPDATE
          """
        ).first()
      else {
        throw MatchStoreError.accountNotFound
      }
      let username = try userRow.decode(column: "username", as: String?.self)
      guard let username, !username.isEmpty else {
        throw MatchStoreError.usernameRequired(userId: challengerId)
      }
      let consentVersion = try userRow.decode(column: "bases_consent_version", as: Int?.self)
      guard consentVersion == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: challengerId)
      }

      // Cancel any prior open challenge by this user.
      try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'cancelled'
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
        // Expire any stale open row holding this candidate code.
        try await sql.raw(
          """
          UPDATE friend_challenges
          SET status = 'expired'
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
            \(bind: basesJSON)::jsonb, \(bind: partyId),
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
        shareUrl: "https://surrealpolitik.app/c/\(code)",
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
          SET status = 'expired'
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
    guard let redeemerParty = PoliticalPartyCatalog.strictResolve(partyId: partyId, for: bases)
    else {
      throw MatchStoreError.invalidParty
    }

    return try await transaction { sql in
      guard
        let challengeRow = try await sql.raw(
          """
          SELECT challenge_id, challenger_id, challenger_bases::text AS challenger_bases,
                 challenger_party_id, challenger_look::text AS challenger_look,
                 challenger_stage_look::text AS challenger_stage_look,
                 status, expires_at, (expires_at <= now()) AS is_past_expiry
          FROM friend_challenges
          WHERE code = \(bind: normalized)
          ORDER BY created_at DESC
          LIMIT 1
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

      if challengerId == redeemerId {
        throw MatchStoreError.cannotChallengeSelf
      }

      // Bidirectional block -> generic 404 challengeNotFound (Apple Guideline 1.2).
      if try await areUsersBlocked(challengerId, redeemerId, on: sql) {
        throw MatchStoreError.challengeNotFound
      }

      if statusText == "open" && isPastExpiry {
        try await sql.raw(
          "UPDATE friend_challenges SET status = 'expired' WHERE challenge_id = \(bind: challengeId)"
        ).run()
        throw MatchStoreError.challengeExpired
      }
      if statusText == "expired" {
        throw MatchStoreError.challengeExpired
      }
      guard statusText == "open" else {
        throw MatchStoreError.challengeNotFound
      }

      let challengerBases = try StoredValues.decode(
        CategoryBaseProfile.self,
        from: challengeRow.decode(column: "challenger_bases", as: String.self))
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

      guard
        let challengerParty = PoliticalPartyCatalog.strictResolve(
          partyId: challengerPartyId, for: challengerBases)
      else {
        throw MatchStoreError.invalidParty
      }

      // Season gate
      let season = try await resolveOrCreateCurrentSeason(on: sql)
      try await checkPairingGate(seasonId: season.id, on: sql)

      // Lock both user rows in canonical ID order and verify username & consent.
      let userIds = [challengerId, redeemerId].sorted { $0.uuidString < $1.uuidString }
      let userRows = try await sql.raw(
        """
        SELECT id, username, bases_consent_version, current_season_elo
        FROM users
        WHERE id = ANY(\(bind: userIds)::uuid[])
        ORDER BY id
        FOR NO KEY UPDATE
        """
      ).all()
      var usersById: [UUID: (username: String?, consentVersion: Int?, elo: Int)] = [:]
      for row in userRows {
        let id = try row.decode(column: "id", as: UUID.self)
        usersById[id] = (
          try row.decode(column: "username", as: String?.self),
          try row.decode(column: "bases_consent_version", as: Int?.self),
          try row.decode(column: "current_season_elo", as: Int.self)
        )
      }
      for uid in [challengerId, redeemerId] {
        guard let info = usersById[uid] else { throw MatchStoreError.accountNotFound }
        guard let name = info.username, !name.isEmpty else {
          throw MatchStoreError.usernameRequired(userId: uid)
        }
        guard info.consentVersion == GameWire.currentConsentVersion else {
          throw MatchStoreError.consentRequired(userId: uid)
        }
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

      let (snapshotId, ranks) = try await loadLatestMultiplierRanks(seasonId: season.id, on: sql)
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
        bases: bases,
        look: look,
        eloBefore: usersById[redeemerId]?.elo,
        username: usersById[redeemerId]?.username,
        stageLook: stageLook ?? .standardBroadsheet,
        partyId: redeemerParty.id,
        partyBases: redeemerParty.platformProfile(for: bases)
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

      let created = try await insertMatchInTransaction(
        matchInput, seasonId: season.id, txnNow: season.txnNow, lockedUsers: usersById, on: sql)

      try await sql.raw(
        """
        UPDATE friend_challenges
        SET status = 'accepted',
            redeemer_id = \(bind: redeemerId),
            match_id = \(bind: matchId),
            efficiency_bps = \(bind: effBps),
            accepted_at = now()
        WHERE challenge_id = \(bind: challengeId)
        """
      ).run()

      return AcceptFriendChallengeResponse(
        matchId: matchId,
        efficiencyBps: effBps,
        efficiencyTier: Self.wireEfficiencyTier(eval.tier),
        electionBanner: created.p2ElectionBanner
      )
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
        SET status = 'cancelled'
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

    return ElectionSnapshotRow(
      snapshotId: try inserted.decode(column: "snapshot_id", as: Int64.self),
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
      SELECT user_id, party_id, personal_elo_snapshot, public_net_votes, friend_net_votes,
             public_ge_matches, public_ge_wins, cross_party_wins_total,
             EXTRACT(EPOCH FROM first_ge_25_match_at)::bigint AS first_ge_25_epoch
      FROM player_season_party_totals
      WHERE season_id = \(bind: seasonId) AND is_active_affiliation = true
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
    outcome: MatchOutcome,
    endReason: MatchEndReason,
    p1Id: UUID,
    p2Id: UUID,
    p1PartyId: String?,
    p2PartyId: String?,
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
    let isPublicGE = (matchOrigin == .publicQueue && electionContext == .generalElection)
    let isRatedCrossPartyFriend =
      (isFriend && electionContext == .generalElection && effectiveFriendEfficiencyBps > 0
        && p1PartyId != nil && p2PartyId != nil && p1PartyId != p2PartyId)
    let isElectoralMatch = (isPublicGE || isRatedCrossPartyFriend) && endReason != .doubleForfeit

    // Ensure both players have active totals rows and lock them in canonical `user_id ASC` order.
    let orderedSeats: [(seat: PlayerSeat, uid: UUID, partyId: String?, eloAfter: Int)] = [
      (.playerOne, p1Id, p1PartyId, p1EloAfter),
      (.playerTwo, p2Id, p2PartyId, p2EloAfter),
    ].sorted { $0.uid.uuidString < $1.uid.uuidString }

    for item in orderedSeats {
      if let partyId = item.partyId {
        try await ensureAffiliationAndTotalsOnMatchCreate(
          seasonId: seasonId, userId: item.uid, partyId: partyId, elo: item.eloAfter, on: sql)
      }
    }

    // Lock the 2 players' rows in `user_id ASC` order (zero party-wide hot-row contention).
    _ = try await sql.raw(
      """
      SELECT user_id, party_id
      FROM player_season_party_totals
      WHERE season_id = \(bind: seasonId)
        AND user_id IN (\(bind: orderedSeats[0].uid), \(bind: orderedSeats[1].uid))
        AND is_active_affiliation = true
      ORDER BY user_id ASC, party_id ASC
      FOR UPDATE
      """
    ).all()

    var p1Delta = 0
    var p2Delta = 0
    var p1WonCrossParty = false
    var p2WonCrossParty = false

    if isElectoralMatch,
      let p1Party = p1PartyId, let p2Party = p2PartyId, p1Party != p2Party
    {
      let coreKind: MatchElectionKind = isFriend ? .friendMatch : .generalElection
      switch outcome {
      case .winner(.playerOne):
        let award = PartyElectionCalculator.voteAward(
          kind: coreKind,
          winnerPartyId: p1Party,
          loserPartyId: p2Party,
          winnerMultRank: p1MultRank,
          loserMultRank: p2MultRank,
          seriesGameNumber: seriesGame,
          friendEfficiencyBps: effectiveFriendEfficiencyBps
        )
        var winDelta = award.winnerVotesDelta
        if !isFriend, let seriesId {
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
          kind: coreKind,
          winnerPartyId: p2Party,
          loserPartyId: p1Party,
          winnerMultRank: p2MultRank,
          loserMultRank: p1MultRank,
          seriesGameNumber: seriesGame,
          friendEfficiencyBps: effectiveFriendEfficiencyBps
        )
        var winDelta = award.winnerVotesDelta
        if !isFriend, let seriesId {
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
    let (_, latestRanks) = try await loadLatestMultiplierRanks(seasonId: seasonId, on: sql)

    for item in orderedSeats {
      let isP1 = item.seat == .playerOne
      let delta = isP1 ? p1Delta : p2Delta
      let wonCrossParty = isP1 ? p1WonCrossParty : p2WonCrossParty
      let opponentPartyId = isP1 ? (p2PartyId ?? "") : (p1PartyId ?? "")

      var appliedDelta = 0
      if let partyId = item.partyId {
        if isElectoralMatch && (delta != 0 || isPublicGE || wonCrossParty) {
          let idemKey =
            "match:\(matchId.uuidString.lowercased()):user:\(item.uid.uuidString.lowercased())"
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
          // Party Primary or Exhibition: always refresh personal_elo_snapshot on active row.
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
          partyDisplayRankAfter: latestRanks[partyId],
          friendEfficiencyBps: isFriend ? effectiveFriendEfficiencyBps : nil
        )
      }

      let seatNumber = StoredValues.number(item.seat)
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
  func coronateSeasonElection(seasonId: String, on sql: any SQLDatabase) async throws {
    let result = try await evaluateSeasonFromDatabase(seasonId: seasonId, on: sql)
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
        SELECT cabinet_score
        FROM player_season_party_totals
        WHERE season_id = \(bind: seasonId)
          AND user_id = \(bind: userId)
          AND party_id = \(bind: winningPartyId)
          AND is_active_affiliation = true
        """
      ).first()
      let cabinetScore = try scoreRow?.decode(column: "cabinet_score", as: Int.self)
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
    let row = try await one(
      sql.raw(
        """
        SELECT COALESCE(SUM(completed_matches), 0)::integer AS total
        FROM friend_pair_weekly_usage
        WHERE iso_week_start = date_trunc('week', now() AT TIME ZONE 'UTC')::date
          AND (user_low_id = \(bind: userId) OR user_high_id = \(bind: userId))
        """))
    return try row.decode(column: "total", as: Int.self)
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
    guard origin != .computerFallback,
      context != .computerFallback,
      context != .partyPrimary,
      context != .friendSalonExhibition
    else { return 0 }
    if origin == .friendMatch { return 10_000 }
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
    friendEfficiencyBps: Int
  ) -> WireMatchElectionBanner {
    let wireContext = context.wireContext(origin: origin)
    let isFriend = (origin == .friendMatch)
    let effTier: WireFriendEfficiencyTier? =
      isFriend
      ? (friendEfficiencyBps <= 0
        ? .salonExhibition : (friendEfficiencyBps >= 10_000 ? .full : .reduced))
      : nil
    let seriesMult = seriesVoteMultBps(origin: origin, context: context, seriesGame: seriesGame)

    guard let yourPartyId, let opponentPartyId,
      context != .computerFallback, context != .partyPrimary, context != .friendSalonExhibition,
      yourPartyId != opponentPartyId
    else {
      return WireMatchElectionBanner(
        context: wireContext,
        yourPartyRank: yourPartyRank,
        opponentPartyRank: opponentPartyRank,
        winPartyVotes: 0,
        lossPartyVotes: 0,
        yourCaucusRank: context == .partyPrimary ? yourCaucusRank : nil,
        opponentCaucusRank: context == .partyPrimary ? opponentCaucusRank : nil,
        friendEfficiencyBps: isFriend ? friendEfficiencyBps : nil,
        friendEfficiencyTier: effTier,
        seriesVoteMultBps: seriesMult > 0 ? seriesMult : nil
      )
    }

    let coreKind: MatchElectionKind = isFriend ? .friendMatch : .generalElection
    let ifWin = PartyElectionCalculator.voteAward(
      kind: coreKind,
      winnerPartyId: yourPartyId,
      loserPartyId: opponentPartyId,
      winnerMultRank: yourPartyRank,
      loserMultRank: opponentPartyRank,
      seriesGameNumber: seriesGame,
      friendEfficiencyBps: friendEfficiencyBps
    )
    let ifLoss = PartyElectionCalculator.voteAward(
      kind: coreKind,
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
      winPartyVotes: ifWin.winnerVotesDelta,
      lossPartyVotes: ifLoss.loserVotesDelta,
      yourCaucusRank: nil,
      opponentCaucusRank: nil,
      friendEfficiencyBps: isFriend ? friendEfficiencyBps : nil,
      friendEfficiencyTier: effTier,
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
    frontrunnerPartyId: String?,
    seasonHumanMatches: Int,
    graceSwitchUsed: Bool,
    midSeasonSwitchCount: Int,
    season: SeasonTimeWindow
  ) -> WirePartySwitchStatus {
    let daysLeft = daysUntilRollover(season: season)
    let filingFreeze = daysLeft <= PartyElectionConfig.v1.filingFreezeDaysBeforeRollover
    guard let currentPartyId else {
      return WirePartySwitchStatus(
        canSwitch: !filingFreeze,
        denialReason: filingFreeze ? .filingFreeze : nil,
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
        $0.id != currentPartyId && $0.id != frontrunnerPartyId
      }?.id ?? ""
    let decision = PartyElectionCalculator.evaluatePartySwitch(
      currentPartyId: currentPartyId,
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
