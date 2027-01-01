import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import SQLKit
import Testing
import VaporTesting

@testable import App

@Suite("Track 4 4-Phase Cross-Party Matchmaker", .timeLimit(.minutes(1)))
struct Track4MatchmakerTests {
  @Test("Phase 1 (0..9s) holds same-party pairs, Phase 2 (10..21s) opens Party Primary")
  func phase1HoldAndPhase2Primary() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let (u1, u2) = (await engine.addUser(rating: 1_200), await engine.addUser(rating: 1_200))
    await engine.join(u1, on: a, join: .valid)
    await engine.join(u2, on: b, join: .valid)
    await engine.matchmaker.start()

    // Held through 9 seconds because both belong to the same party (wait for sleeper at 10s so sweep at 9s ran).
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(9))
    try await engine.clock.waitForSleeper(at: .seconds(10))
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)
    #expect(try await engine.store.findActiveMatch(for: u2) == nil)

    // At 10s, Phase 2 penalty is 196 <= tol 325, so equal-Elo same-party pairs as Party Primary.
    engine.clock.advance(by: .seconds(1))
    var foundId: UUID?
    while foundId == nil {
      let env = try await a.nextEnvelope()
      if env.message.type == "matchFound" { foundId = env.matchId }
    }
    #expect(try await b.next("matchFound").type == "matchFound")
    let stored = try await engine.store.loadMatch(matchId: try #require(foundId))
    #expect(stored.electionContext == .partyPrimary)
    await engine.matchmaker.drain()
  }

  @Test(
    "Phase 3 (22..25s) parity removes same-party penalty and Phase 4 (26..29s) rescues 1000-Elo gap"
  )
  func phase3ParityAndPhase4Rescue() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let (u1, u2) = (await engine.addUser(rating: 1_200), await engine.addUser(rating: 2_100))
    await engine.join(u1, on: a, join: .valid)
    await engine.join(u2, on: b, join: .validAlternate)
    await engine.matchmaker.start()

    // Gap is 900; at 25s tol is 700, so still waiting (wait for sleeper at 26s so sweep at 25s ran).
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(25))
    try await engine.clock.waitForSleeper(at: .seconds(26))
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)

    // At 26s, Phase 4 rescue tolerance jumps to 1,000 >= 900.
    engine.clock.advance(by: .seconds(1))
    #expect(try await a.next("matchFound").type == "matchFound")
    #expect(try await b.next("matchFound").type == "matchFound")
    await engine.matchmaker.drain()
  }

  @Test("Blocked pairs are never paired even during Phase 4 rescue")
  func blockedPairsNeverMatch() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let (u1, u2) = (await engine.addUser(rating: 1_200), await engine.addUser(rating: 1_200))
    try await engine.store.blockPlayer(blockerId: u1, blockedId: u2)
    await engine.join(u1, on: a, join: .valid)
    await engine.join(u2, on: b, join: .validAlternate)
    await engine.matchmaker.start()

    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(28))
    try await engine.clock.waitForSleeper(at: .seconds(29))
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)
    #expect(try await engine.store.findActiveMatch(for: u2) == nil)
    await engine.matchmaker.drain()
  }

  @Test("Queue rejects mismatched activeSeasonPartyId and requiresExplicitPartySelection")
  func queueGuardsActiveSeasonPartyAndPostWithdrawal() async throws {
    let engine = Engine()
    let u1 = await engine.addUser(rating: 1_200)
    // Bind u1 to partyB (conservative -> bleached_brass) via switchParty.
    _ = try await engine.store.switchParty(
      userId: u1,
      partyId: PoliticalPartyCatalog.bestMatch(for: .uniform(.conservative)).id,
      bases: .uniform(.conservative))
    let ch1 = FakeOutboundChannel()
    // Try to queue with .valid (honest_hairplugs / moderate) -> rejected with invalidParty.
    await engine.join(u1, on: ch1, join: .valid)
    let firstFrames = await ch1.sent
    #expect(
      firstFrames.contains {
        if case .error(let err) = $0.message { return err.code == .invalidParty }
        return false
      })

    // Withdraw consent & re-consent -> requiresExplicitPartySelection == true until switchParty!
    _ = try await engine.store.withdrawConsent(userId: u1)
    _ = try await engine.store.updateConsent(userId: u1, version: GameWire.currentConsentVersion)
    let ch2 = FakeOutboundChannel()
    await engine.join(u1, on: ch2, join: .validAlternate)
    let secondFrames = await ch2.sent
    #expect(
      secondFrames.contains {
        if case .error(let err) = $0.message { return err.code == .invalidParty }
        return false
      })
    await engine.matchmaker.drain()
  }
}

extension PostgresSuite {
  @Suite("Track 4 Party Elections & Friend Challenges (Postgres)", .timeLimit(.minutes(2)))
  struct Track4ElectionsAndFriendsServerTests {
    private static let partyAProfile = CategoryBaseProfile.uniform(.radical)
    private static let partyBProfile = CategoryBaseProfile.uniform(.conservative)
    private static let partyA = PoliticalPartyCatalog.bestMatch(for: partyAProfile)
    private static let partyB = PoliticalPartyCatalog.bestMatch(for: partyBProfile)

    private static func seedUser(
      _ sql: any SQLDatabase,
      name: String,
      elo: Int = 1_200,
      partyId: String? = nil,
      seasonHumanMatches: Int = 0
    ) async throws -> (userId: UUID, token: String) {
      let uid = UUID()
      let token = "tok-\(uid.uuidString)"
      try await sql.raw(
        """
        INSERT INTO users (
          id, username, current_season_elo, lifetime_best_elo,
          bases_consent_version, bases_consent_at, party_id, season_human_matches,
          created_at, updated_at
        )
        VALUES (
          \(bind: uid), \(bind: name), \(bind: elo), \(bind: elo),
          \(bind: Int16(GameWire.currentConsentVersion)), now(), \(bind: partyId),
          \(bind: seasonHumanMatches), now(), now()
        )
        """
      ).run()
      try await sql.raw(
        """
        INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
        VALUES (\(bind: UUID()), \(bind: uid), \(bind: SessionTokenHasher.hash(token)),
                now(), now() + interval '30 days')
        """
      ).run()
      return (uid, token)
    }

    private static func playQuickMatch(
      store: PostgresMatchStore,
      p1: UUID,
      p2: UUID,
      p1Profile: CategoryBaseProfile = partyAProfile,
      p2Profile: CategoryBaseProfile = partyBProfile,
      p1Party: PoliticalParty = partyA,
      p2Party: PoliticalParty = partyB,
      p1Rank: Int = 1,
      p2Rank: Int = 1,
      origin: MatchOrigin = .publicQueue,
      context: PersistedElectionContext? = nil,
      seriesId: UUID? = nil,
      seriesGame: Int = 1,
      stakesMultiplier: Int = 1,
      friendEfficiencyBps: Int = 10_000,
      markBothJoined: Bool = true,
      winner: PlayerSeat = .playerOne
    ) async throws -> (matchId: UUID, changes: MatchRatingChanges?) {
      let matchId = UUID()
      let schedule = MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: [])
      let input = NewMatchInput(
        matchId: matchId,
        ownerInstance: UUID(),
        rules: .v5Online,
        schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: p1Profile, look: .vultureSenator, eloBefore: 1_200,
          partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Profile)),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: p2Profile, look: .boarMagnate, eloBefore: 1_200,
          partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Profile)),
        seriesId: seriesId,
        seriesGame: seriesGame,
        stakesMultiplier: stakesMultiplier,
        isComputerMatch: false,
        matchOrigin: origin,
        electionContext: context,
        friendEfficiencyBps: friendEfficiencyBps,
        p1PartyMultRank: p1Rank,
        p2PartyMultRank: p2Rank
      )
      _ = try await store.createMatch(input)
      if origin == .friendMatch && markBothJoined {
        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerOne)
        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerTwo)
      }
      let quitter: PlayerSeat = (winner == .playerOne) ? .playerTwo : .playerOne
      let changes = try await store.recordQuitForfeit(
        QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: quitter))
      return (matchId, changes)
    }

    @Test(
      "General Election upset (+150 / -28 floored at 0), Party Primary, Automaton, Bo3 +450 cap, idempotency & Elo decoupling"
    )
    func matchSettlementInvariants() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let (u1, _) = try await Self.seedUser(
          sql, name: "Underdog", elo: 1_200, partyId: Self.partyA.id)
        let (u2, _) = try await Self.seedUser(
          sql, name: "Frontrunner", elo: 1_200, partyId: Self.partyB.id)
        let (u3, _) = try await Self.seedUser(
          sql, name: "PrimaryMate", elo: 1_200, partyId: Self.partyA.id)

        // 1. General Election underdog upset: rank 8 beats rank 1 -> +150 winner, -28 loser (floored at 0)
        let (_, geChanges) = try await Self.playQuickMatch(
          store: store, p1: u1, p2: u2, p1Rank: 8, p2Rank: 1, winner: .playerOne)
        #expect(geChanges?.p1ElectionResult?.yourPartyVotesDelta == 150)
        #expect(geChanges?.p1ElectionResult?.yourPartyVotesTotal == 150)
        #expect(geChanges?.p2ElectionResult?.yourPartyVotesDelta == -28)
        #expect(geChanges?.p2ElectionResult?.yourPartyVotesTotal == 0)

        // LastMatchSummary carries electionResult after socket drop recovery
        let profile = try #require(try await store.loadAccountProfile(userId: u1))
        #expect(profile.lastMatch?.electionResult?.yourPartyVotesDelta == 150)

        // 2. Elo decoupling: underdog rank 8 vs rank 1 produced exact same Elo delta as rank 1 vs rank 8
        let geP1 = try #require(geChanges?.playerOne)
        let geEloDelta = geP1.after - geP1.before
        let (e1, _) = try await Self.seedUser(
          sql, name: "EqualA", elo: 1_200, partyId: Self.partyA.id)
        let (e2, _) = try await Self.seedUser(
          sql, name: "EqualB", elo: 1_200, partyId: Self.partyB.id)
        let (_, eqChanges) = try await Self.playQuickMatch(
          store: store, p1: e1, p2: e2, p1Rank: 1, p2Rank: 8, winner: .playerOne)
        let eqP1 = try #require(eqChanges?.playerOne)
        let eqEloDelta = eqP1.after - eqP1.before
        #expect(geEloDelta == eqEloDelta)

        // 3. Party Primary: 0 Party Votes, full Elo, updates personal_elo_snapshot
        let (_, primaryChanges) = try await Self.playQuickMatch(
          store: store, p1: u1, p2: u3,
          p1Profile: Self.partyAProfile, p2Profile: Self.partyAProfile,
          p1Party: Self.partyA, p2Party: Self.partyA,
          context: .partyPrimary, winner: .playerOne)
        #expect(primaryChanges?.p1ElectionResult?.yourPartyVotesDelta == 0)
        #expect(primaryChanges?.p1ElectionResult?.context == .partyPrimary)
        let snapRow = try #require(
          try await sql.raw(
            "SELECT personal_elo_snapshot FROM player_season_party_totals WHERE user_id = \(bind: u1) AND party_id = \(bind: Self.partyA.id)"
          ).first())
        #expect(
          try snapRow.decode(column: "personal_elo_snapshot", as: Int.self)
            == primaryChanges?.playerOne.after)

        // 4. Automaton match: 0 Party Votes, 0 voter units
        let autoMatchId = UUID()
        _ = try await store.createMatch(
          NewMatchInput(
            matchId: autoMatchId, ownerInstance: UUID(), rules: .v5Online,
            schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
            playerOne: NewMatchPlayer(
              userId: u2, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
              partyId: Self.partyB.id,
              partyBases: Self.partyB.platformProfile(for: Self.partyBProfile)),
            playerTwo: NewMatchPlayer(
              userId: nil, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: nil,
              computerDifficulty: .medium,
              partyId: Self.partyA.id,
              partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
            isComputerMatch: true))
        let autoChanges = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: autoMatchId, roomEpoch: 1, quitter: .playerTwo))
        #expect(autoChanges?.p1ElectionResult == nil)

        // 5. Bo3 series +450 cumulative net vote cap (rank 8 upset: G1=150, G2=225 -> sum 375, G3 raw 300 capped to 75!)
        let (b1, _) = try await Self.seedUser(
          sql, name: "Bo3Win", elo: 1_200, partyId: Self.partyA.id)
        let (b2, _) = try await Self.seedUser(
          sql, name: "Bo3Lose", elo: 1_200, partyId: Self.partyB.id)
        let seriesId = UUID()
        let (_, g1) = try await Self.playQuickMatch(
          store: store, p1: b1, p2: b2, p1Rank: 8, p2Rank: 1,
          seriesId: seriesId, seriesGame: 1, stakesMultiplier: 1, winner: .playerOne)
        let (_, g2) = try await Self.playQuickMatch(
          store: store, p1: b1, p2: b2, p1Rank: 8, p2Rank: 1,
          seriesId: seriesId, seriesGame: 2, stakesMultiplier: 2, winner: .playerOne)
        let (g3Id, g3) = try await Self.playQuickMatch(
          store: store, p1: b1, p2: b2, p1Rank: 8, p2Rank: 1,
          seriesId: seriesId, seriesGame: 3, stakesMultiplier: 3, winner: .playerOne)
        #expect(g1?.p1ElectionResult?.yourPartyVotesDelta == 150)
        #expect(g2?.p1ElectionResult?.yourPartyVotesDelta == 225)
        #expect(g3?.p1ElectionResult?.yourPartyVotesDelta == 75)
        #expect(g3?.p1ElectionResult?.yourPartyVotesTotal == 450)

        // 6. Real idempotent double settlement: invoking settleMatchElection a 2nd time for g3Id
        // must hit ON CONFLICT (idempotency_key) DO NOTHING and leave totals & event count unchanged.
        let seasonIdRow = try #require(
          try await sql.raw("SELECT season_id FROM matches WHERE id = \(bind: g3Id)").first())
        let g3SeasonId = try seasonIdRow.decode(column: "season_id", as: String.self)
        let dupRes = try await store.settleMatchElection(
          matchId: g3Id, seasonId: g3SeasonId, seriesId: seriesId, seriesGame: 3,
          matchOrigin: .publicQueue, electionContext: .generalElection,
          effectiveFriendEfficiencyBps: 10_000, isRatedHumanMatch: true,
          outcome: .winner(.playerOne), endReason: .forfeitQuit,
          p1Id: b1, p2Id: b2, p1PartyId: Self.partyA.id, p2PartyId: Self.partyB.id,
          p1HasConsent: true, p2HasConsent: true,
          p1MultRank: 8, p2MultRank: 1, p1EloAfter: 1_250, p2EloAfter: 1_150, on: sql)
        #expect(dupRes.p1?.yourPartyVotesDelta == 0)
        #expect(dupRes.p1?.yourPartyVotesTotal == 450)
        let countAfter = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_vote_events WHERE user_id = \(bind: b1)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(countAfter == 3)

        // 7. Unrated 24h rematch (2nd series between b1 and b2) awards 0 Elo, 0 Party Votes, 0 GE tenure!
        let geBefore = try #require(
          try await sql.raw(
            "SELECT public_ge_matches, public_net_votes FROM player_season_party_totals WHERE user_id = \(bind: b1) AND party_id = \(bind: Self.partyA.id)"
          ).first())
        let geMatchesBefore = try geBefore.decode(column: "public_ge_matches", as: Int.self)
        let (_, unratedRematch) = try await Self.playQuickMatch(
          store: store, p1: b1, p2: b2, p1Rank: 8, p2Rank: 1,
          seriesId: UUID(), seriesGame: 1, stakesMultiplier: 1, winner: .playerOne)
        #expect(unratedRematch?.p1ElectionResult?.yourPartyVotesDelta == 0)
        #expect(unratedRematch?.p1ElectionResult?.yourPartyVotesTotal == 450)
        let geAfter = try #require(
          try await sql.raw(
            "SELECT public_ge_matches FROM player_season_party_totals WHERE user_id = \(bind: b1) AND party_id = \(bind: Self.partyA.id)"
          ).first())
        #expect(try geAfter.decode(column: "public_ge_matches", as: Int.self) == geMatchesBefore)
      }
    }

    @Test(
      "Lazy <= 15s standings snapshot, < 10 privacy threshold, and anti-carpetbagger PUT /v1/account/party"
    )
    func standingsPrivacyAndPartySwitch() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let clock = TestClock()
        _ = try configure(app, store: store, clock: clock, startsBackgroundWork: false)

        let (viewer, viewerToken) = try await Self.seedUser(
          sql, name: "VoterOne", elo: 1_200, partyId: Self.partyA.id)
        let (rival, _) = try await Self.seedUser(
          sql, name: "RivalOne", elo: 1_200, partyId: Self.partyB.id)
        _ = try await Self.playQuickMatch(store: store, p1: viewer, p2: rival, winner: .playerOne)

        // GET /v1/elections/standings creates snapshot; < 10 members -> privacy mask active!
        try await app.testing().test(
          .GET, "v1/elections/standings",
          headers: ["Authorization": "Bearer \(viewerToken)"]
        ) { res async throws in
          #expect(res.status == .ok)
          let body = try WireJSON.makeDecoder().decode(
            ElectionStandingsResponse.self, from: Data(buffer: res.body))
          #expect(body.standings.count == 8)
          let partyARow = try #require(body.standings.first { $0.partyId == Self.partyA.id })
          #expect(partyARow.meetsPrivacyThreshold == false)
          #expect(partyARow.activeMembers == 0)
          #expect(body.yourPublicNetVotes == 100)
          #expect(body.yourPartyId == Self.partyA.id)
        }

        // Ensure we are well outside the 14-day filing freeze for the grace switch check.
        try await sql.raw(
          "UPDATE seasons SET starts_at = now() - interval '2 days', ends_at = now() + interval '60 days'"
        ).run()

        // Grace switch (< 5 human matches) -> 200 grace & folds 100 votes into party_season_anon_rollups
        let switchBody = try WireJSON.makeEncoder().encode(
          SwitchPartyRequest(partyId: Self.partyB.id, bases: Self.partyBProfile.bases))
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(viewerToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: switchBody)
        ) { res async throws in
          #expect(res.status == .ok)
          let resp = try WireJSON.makeDecoder().decode(
            SwitchPartyResponse.self, from: Data(buffer: res.body))
          #expect(resp.switchKind == "grace")
          #expect(resp.partyId == Self.partyB.id)
        }

        let rollupRow = try #require(
          try await sql.raw(
            "SELECT anon_votes_total, anon_voter_units FROM party_season_anon_rollups WHERE party_id = \(bind: Self.partyA.id)"
          ).first())
        #expect(try rollupRow.decode(column: "anon_votes_total", as: Int64.self) == 100)
        #expect(try rollupRow.decode(column: "anon_voter_units", as: Int64.self) == 1)

        // Frontrunner embargo after Day 7: push season starts_at back 10 days and ends_at +60 days
        try await sql.raw(
          "UPDATE seasons SET starts_at = now() - interval '10 days', ends_at = now() + interval '60 days'"
        ).run()
        let (switcher, switcherToken) = try await Self.seedUser(
          sql, name: "Bandwagon", elo: 1_200, partyId: Self.partyB.id, seasonHumanMatches: 10)
        try await sql.raw(
          """
          INSERT INTO season_party_affiliations (season_id, user_id, current_party_id)
          SELECT id, \(bind: switcher), \(bind: Self.partyB.id) FROM seasons LIMIT 1
          """
        ).run()
        let toFrontrunner = try WireJSON.makeEncoder().encode(
          SwitchPartyRequest(partyId: Self.partyA.id, bases: Self.partyAProfile.bases))
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(switcherToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: toFrontrunner)
        ) { res async throws in
          #expect(res.status == .conflict)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .frontrunnerEmbargo)
        }

        // 14-day filing freeze
        try await sql.raw(
          "UPDATE seasons SET ends_at = now() + interval '5 days'"
        ).run()
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(switcherToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: toFrontrunner)
        ) { res async throws in
          #expect(res.status == .conflict)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .filingFreezeActive)
        }
      }
    }

    @Test(
      "Stateless /v1/challenges: 5/min rate limit, ETag 304, bidirectional block 404, self-accept 400, weekly caps & 3+2 Standings gate"
    )
    func friendChallengesEndToEnd() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let clock = TestClock()
        _ = try configure(app, store: store, clock: clock, startsBackgroundWork: false)

        let (alice, aliceToken) = try await Self.seedUser(
          sql, name: "Alice", elo: 1_200, partyId: Self.partyA.id)
        let (bob, bobToken) = try await Self.seedUser(
          sql, name: "Bob", elo: 1_200, partyId: Self.partyB.id)
        let (blockedUser, blockedToken) = try await Self.seedUser(
          sql, name: "Blocked", elo: 1_200, partyId: Self.partyB.id)
        try await store.blockPlayer(blockerId: alice, blockedId: blockedUser)

        let createPayload = try WireJSON.makeEncoder().encode(
          CreateFriendChallengeRequest(
            bases: Self.partyAProfile.bases, partyId: Self.partyA.id, look: .vultureSenator))

        // Rate limit: 5/min/user succeeds, 6th returns 429
        var lastCode = ""
        for i in 1...6 {
          try await app.testing().test(
            .POST, "v1/challenges",
            headers: [
              "Authorization": "Bearer \(aliceToken)",
              "Content-Type": "application/json",
            ],
            body: ByteBuffer(data: createPayload)
          ) { res async throws in
            if i <= 5 {
              #expect(res.status == .ok)
              let created = try WireJSON.makeDecoder().decode(
                CreateFriendChallengeResponse.self, from: Data(buffer: res.body))
              #expect(created.code.count == 6)
              #expect(
                created.shareUrl
                  == "\(ServerPublicConfig.defaultShareBaseURL)/c/\(created.code)")
              lastCode = created.code
            } else {
              #expect(res.status == .tooManyRequests)
            }
          }
        }

        // GET /v1/challenges/:code returns 200 + ETag, then 304 on If-None-Match
        var etag = ""
        try await app.testing().test(
          .GET, "v1/challenges/\(lastCode)",
          headers: ["Authorization": "Bearer \(aliceToken)"]
        ) { res async throws in
          #expect(res.status == .ok)
          etag = try #require(res.headers.first(name: .eTag))
        }
        try await app.testing().test(
          .GET, "v1/challenges/\(lastCode)",
          headers: [
            "Authorization": "Bearer \(aliceToken)",
            "If-None-Match": etag,
          ]
        ) { res async throws in
          #expect(res.status == .notModified)
        }

        // Bidirectional block -> generic 404 challengeNotFound
        try await app.testing().test(
          .GET, "v1/challenges/\(lastCode)",
          headers: ["Authorization": "Bearer \(blockedToken)"]
        ) { res async throws in
          #expect(res.status == .notFound)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .challengeNotFound)
        }

        // Self-accept -> 400 cannotChallengeSelf
        let acceptPayload = try WireJSON.makeEncoder().encode(
          AcceptFriendChallengeRequest(
            bases: Self.partyBProfile.bases, partyId: Self.partyB.id, look: .boarMagnate))
        try await app.testing().test(
          .POST, "v1/challenges/\(lastCode)/accept",
          headers: [
            "Authorization": "Bearer \(aliceToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: acceptPayload)
        ) { res async throws in
          #expect(res.status == .badRequest)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .cannotChallengeSelf)
        }

        // Bob accepts -> creates live match atomically
        var acceptedMatchId: UUID?
        try await app.testing().test(
          .POST, "v1/challenges/\(lastCode)/accept",
          headers: [
            "Authorization": "Bearer \(bobToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: acceptPayload)
        ) { res async throws in
          #expect(res.status == .ok)
          let accepted = try WireJSON.makeDecoder().decode(
            AcceptFriendChallengeResponse.self, from: Data(buffer: res.body))
          #expect(accepted.efficiencyBps == 10_000)
          #expect(accepted.efficiencyTier == .full)
          acceptedMatchId = accepted.matchId
        }
        let matchId = try #require(acceptedMatchId)
        // Accepting immediately scrubs challenger_bases to NULL (never retains unscheduled bases).
        let basesAfterAccept = try #require(
          try await sql.raw(
            "SELECT challenger_bases IS NULL AS cleared FROM friend_challenges WHERE code = \(bind: lastCode)"
          ).first()
        ).decode(column: "cleared", as: Bool.self)
        #expect(basesAfterAccept == true)

        // Both seats connect before playing so match is rated (away-challenger guard tested separately).
        // Friend matches settle Personal Elo (1.0x -> 0.33x -> 0x weekly curve) and NEVER award Campaign Votes.
        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerOne)
        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerTwo)
        let friendFinish = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: .playerTwo))
        #expect(friendFinish?.p1ElectionResult?.yourPartyVotesDelta == 0)
        #expect(
          ((friendFinish?.playerOne.after ?? 0) - (friendFinish?.playerOne.before ?? 0)) > 0)

        // Play 6 more friend matches ALWAYS passing 10_000 so the SERVER computes 1.0x (1..3) -> 0.33x (4..6) -> 0x (7+)
        // purely from `friend_pair_weekly_usage` and `friend_user_weekly_usage`.
        for i in 2...7 {
          let (mid, ch) = try await Self.playQuickMatch(
            store: store, p1: alice, p2: bob, origin: .friendMatch,
            friendEfficiencyBps: 10_000, winner: .playerOne)
          #expect(ch?.p1ElectionResult?.yourPartyVotesDelta == 0)
          let expectedBps =
            i <= 3 ? 10_000 : (i <= 6 ? FriendMatchConfig.v1.reducedEfficiencyBps : 0)
          #expect(ch?.p1ElectionResult?.friendEfficiencyBps == expectedBps)
          let storedBps = try #require(
            try await sql.raw(
              "SELECT friend_efficiency_bps FROM matches WHERE id = \(bind: mid)"
            ).first()
          ).decode(column: "friend_efficiency_bps", as: Int.self)
          #expect(storedBps == expectedBps)
          let delta = (ch?.playerOne.after ?? 0) - (ch?.playerOne.before ?? 0)
          if i <= 6 {
            #expect(delta > 0)
          } else {
            #expect(delta == 0)
          }
        }

        // 3 public + 2 friend Standings gate: Alice has 6 rated friend matches and 0 public -> NOT qualified!
        let reportStore = PostgresLeagueReportStore(database: { app.db(.psql) })
        let boardBefore = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 5)
        #expect(!boardBefore.ranked.contains { $0.userId == alice })

        // Play 3 public matches against distinct rivals for Alice -> now qualified (3 public + 2 friend >= 5)!
        for i in 0..<3 {
          let (pubRival, _) = try await Self.seedUser(
            sql, name: "PubRival\(i)", elo: 1_200, partyId: Self.partyB.id)
          _ = try await Self.playQuickMatch(
            store: store, p1: alice, p2: pubRival, origin: .publicQueue, winner: .playerOne)
        }
        let boardAfter = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 5)
        #expect(boardAfter.ranked.contains { $0.userId == alice })
      }
    }

    @Test(
      "5.1.1(v) deleteAccount & Consent v3 withdrawConsent preserve 0 bps Tier 1 EV drift and scrub PII"
    )
    func deletionAndConsentWithdrawalInvariance() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let (star, _) = try await Self.seedUser(
          sql, name: "StarOne", elo: 1_400, partyId: Self.partyA.id)
        let (mate, _) = try await Self.seedUser(
          sql, name: "MateTwo", elo: 1_300, partyId: Self.partyA.id)
        let (rival, _) = try await Self.seedUser(
          sql, name: "Rival", elo: 1_200, partyId: Self.partyB.id)

        for _ in 0..<4 {
          _ = try await Self.playQuickMatch(store: store, p1: star, p2: rival, winner: .playerOne)
        }
        _ = try await Self.playQuickMatch(store: store, p1: mate, p2: rival, winner: .playerOne)

        let before = try await store.loadElectionStandings(seasonId: nil, viewerUserId: mate)
        let tier1Before = try #require(before.standings.first { $0.partyId == Self.partyA.id })
          .tier1Bps

        // Delete #1 star mid-season
        _ = try await store.deleteAccount(userId: star, enqueueRevocation: false)
        // Force fresh snapshot by aging existing one
        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '60 seconds'"
        ).run()

        let afterDelete = try await store.loadElectionStandings(seasonId: nil, viewerUserId: mate)
        let tier1AfterDelete = try #require(
          afterDelete.standings.first { $0.partyId == Self.partyA.id }
        ).tier1Bps
        #expect(tier1AfterDelete == tier1Before)

        // All party_vote_events for deleted star have user_id = NULL, no UUID in idempotency_key,
        // and opponent's event has opponent_party_id scrubbed to NULL.
        let unanonCount = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_vote_events WHERE user_id = \(bind: star)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(unanonCount == 0)
        let leakedKeyCount = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_vote_events WHERE idempotency_key LIKE \(bind: "%\(star.uuidString.lowercased())%")"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(leakedKeyCount == 0)
        let leakedOppPartyCount = try #require(
          try await sql.raw(
            """
            SELECT count(*) AS n
            FROM party_vote_events pve
            JOIN match_players mp ON mp.match_id = pve.match_id
            WHERE mp.user_id = \(bind: rival)
              AND pve.user_id = \(bind: rival)
              AND pve.opponent_party_id IS NOT NULL
              AND EXISTS (
                SELECT 1 FROM match_players mp2
                WHERE mp2.match_id = pve.match_id AND mp2.user_id IS NULL
              )
            """
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(leakedOppPartyCount == 0)

        // Consent v3 withdrawal on mate preserves 0 bps Tier 1 EV drift and keeps account/Elo intact
        let mateEloBefore = try #require(try await store.loadUserRating(userId: mate))
        _ = try await store.withdrawConsent(userId: mate)
        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '60 seconds'"
        ).run()
        let afterWithdraw = try await store.loadElectionStandings(
          seasonId: nil, viewerUserId: rival)
        let tier1AfterWithdraw = try #require(
          afterWithdraw.standings.first { $0.partyId == Self.partyA.id }
        ).tier1Bps
        #expect(tier1AfterWithdraw == tier1Before)
        #expect(try await store.loadUserRating(userId: mate) == mateEloBefore)
      }
    }

    @Test(
      "runSeasonRollover crowns winning party, #1 President, and #2 Vice President in Hall of Fame")
    func rolloverCoronation() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let (pres, _) = try await Self.seedUser(
          sql, name: "President", elo: 1_500, partyId: Self.partyA.id)
        let (vp, _) = try await Self.seedUser(
          sql, name: "VicePres", elo: 1_350, partyId: Self.partyA.id)

        // Play 5 public GE matches each against distinct rivals so both qualify for Hall of Fame and fallback Cabinet (>= 5 GE).
        for i in 0..<5 {
          let (rival, _) = try await Self.seedUser(
            sql, name: "Rival\(i)", elo: 1_200, partyId: Self.partyB.id)
          _ = try await Self.playQuickMatch(store: store, p1: pres, p2: rival, winner: .playerOne)
          _ = try await Self.playQuickMatch(store: store, p1: vp, p2: rival, winner: .playerOne)
        }

        // End the season in the past so rollover can run.
        try await sql.raw(
          "UPDATE seasons SET starts_at = LEAST(starts_at, now() - interval '2 hours'), ends_at = now() - interval '15 minutes'"
        ).run()

        let outcome = try await store.runSeasonRollover(minimumMatches: 5)
        guard case .completed(let seasonId, let rankedCount) = outcome else {
          Issue.record("Expected rollover to complete, got \(outcome)")
          return
        }
        #expect(rankedCount >= 2)

        let reportStore = PostgresLeagueReportStore(database: { app.db(.psql) })
        let hof = try await reportStore.loadHallOfFame(seasonId: seasonId)
        #expect(hof.winningPartyId == Self.partyA.id)
        let presEntry = try #require(hof.entries.first { $0.userId == pres })
        let vpEntry = try #require(hof.entries.first { $0.userId == vp })
        #expect(presEntry.cabinetRole == .president)
        #expect(vpEntry.cabinetRole == .vicePresident)
        #expect((presEntry.cabinetScore ?? 0) > (vpEntry.cabinetScore ?? 0))
      }
    }

    @Test(
      "Audit regressions: C1 anti-carpetbagger match lock, C2 mid-match consent withdrawal, H1 away-challenger & mid-match switch 409, H4 alt-delete weekly cap, H5 re-consent switch ledger, C3 Cabinet outside Top 100, M3 favorite taper, M4 privacy total & frozen historical season, concurrent snapshots"
    )
    func dualFamilyAuditRegressions() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(
          database: { app.db(.psql) }, reportsDatabase: { app.db(.reports) })
        let clock = TestClock()
        _ = try configure(app, store: store, clock: clock, startsBackgroundWork: false)

        // 1. C1: Affiliated player cannot switch party via match creation or friend challenge
        let (locked, lockedToken) = try await Self.seedUser(
          sql, name: "LockedA", elo: 1_200, partyId: Self.partyA.id)
        let (opp, oppToken) = try await Self.seedUser(
          sql, name: "OppB", elo: 1_200, partyId: Self.partyB.id)
        _ = try await Self.playQuickMatch(store: store, p1: locked, p2: opp, winner: .playerOne)
        // Attempting to start a public-queue match as Party B must still throw invalidParty!
        await #expect(throws: MatchStoreError.invalidParty) {
          _ = try await Self.playQuickMatch(
            store: store, p1: locked, p2: opp,
            p1Profile: Self.partyBProfile, p2Profile: Self.partyAProfile,
            p1Party: Self.partyB, p2Party: Self.partyA)
        }
        // Custom friend challenges ALLOW trying any known guest party (e.g. Party B) for that round
        // only without modifying the player's seasonal campaign affiliation (Party A).
        let guestInvite = try await store.createFriendChallenge(
          challengerId: locked, bases: Self.partyBProfile, partyId: Self.partyB.id,
          look: .boarMagnate, stageLook: nil)
        try await store.cancelFriendChallenge(code: guestInvite.code, challengerId: locked)
        let stillPartyA = try #require(
          try await sql.raw(
            "SELECT current_party_id FROM season_party_affiliations WHERE user_id = \(bind: locked)"
          ).first()
        ).decode(column: "current_party_id", as: String.self)
        #expect(stillPartyA == Self.partyA.id)

        // 2. Mid-match PUT /v1/account/party returns 409 activeMatchInProgress (Gemini H1 / Claude M1)
        try await sql.raw(
          "UPDATE seasons SET starts_at = now() - interval '2 days', ends_at = now() + interval '60 days'"
        ).run()
        let activeMatchId = UUID()
        _ = try await store.createMatch(
          NewMatchInput(
            matchId: activeMatchId, ownerInstance: UUID(), rules: .v5Online,
            schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
            playerOne: NewMatchPlayer(
              userId: locked, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_200,
              partyId: Self.partyA.id,
              partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
            playerTwo: NewMatchPlayer(
              userId: opp, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
              partyId: Self.partyB.id,
              partyBases: Self.partyB.platformProfile(for: Self.partyBProfile))
          ))
        let midMatchSwitch = try WireJSON.makeEncoder().encode(
          SwitchPartyRequest(partyId: Self.partyB.id, bases: Self.partyBProfile.bases))
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(lockedToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: midMatchSwitch)
        ) { res async throws in
          #expect(res.status == .conflict)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .activeMatchInProgress)
        }

        // 3. C2 & Round-2 #3: Mid-match consent withdrawal never recreates affiliation/totals/vote
        //    events for withdrawn seat, AND still awards the consented winner their promised votes!
        //    Also verify C3: withdrawn user's historical `party_vote_events` scrub `match_id` & `idempotency_key`.
        // Close activeMatchId so locked earns a prior vote event first.
        _ = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: activeMatchId, roomEpoch: 1, quitter: .playerTwo))
        let (priorOpp, _) = try await Self.seedUser(
          sql, name: "PriorOpp", elo: 1_200, partyId: Self.partyB.id)
        let activeMatch2 = UUID()
        let activeMatch2Created = try await store.createMatch(
          NewMatchInput(
            matchId: activeMatch2, ownerInstance: UUID(), rules: .v5Online,
            schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
            playerOne: NewMatchPlayer(
              userId: locked, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_200,
              partyId: Self.partyA.id,
              partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
            playerTwo: NewMatchPlayer(
              userId: priorOpp, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
              partyId: Self.partyB.id,
              partyBases: Self.partyB.platformProfile(for: Self.partyBProfile))
          ))
        _ = try await store.withdrawConsent(userId: locked)
        // C3: withdrawn player's prior vote event has match_id = NULL and anon idempotency key!
        let leakedMatchLinks = try #require(
          try await sql.raw(
            """
            SELECT count(*) AS n
            FROM party_vote_events
            WHERE anonymized_at IS NOT NULL
              AND (match_id IS NOT NULL OR idempotency_key NOT LIKE 'anon:%')
            """
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(leakedMatchLinks == 0)

        // Loser (locked) withdrew mid-match; consented winner (priorOpp) still gets exact promised votes!
        let finishAfterWithdraw = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: activeMatch2, roomEpoch: 1, quitter: .playerOne))
        #expect(finishAfterWithdraw?.p1ElectionResult == nil)
        let promisedWinVotes = try #require(activeMatch2Created.p2ElectionBanner?.winPartyVotes)
        #expect(promisedWinVotes >= 100)
        #expect(finishAfterWithdraw?.p2ElectionResult?.yourPartyVotesDelta == promisedWinVotes)
        let recreatedTotals = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM player_season_party_totals WHERE user_id = \(bind: locked)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(recreatedTotals == 0)
        let recreatedAff = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM season_party_affiliations WHERE user_id = \(bind: locked)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(recreatedAff == 0)

        // 4. Round-2 #2: Re-consenting during 14-day filing freeze reinstates online play cleanly
        //    with `switchKind == "reinstated"` and `electoral_ineligible == true` (0 Party Votes,
        //    zero lockout, zero carpetbagging bypass!).
        _ = try await store.updateConsent(userId: locked, version: GameWire.currentConsentVersion)
        // Simulate re-consenting past the 24-hour quiz retake cooldown while inside the 14-day filing freeze.
        try await sql.raw(
          "UPDATE users SET bases_updated_at = now() - interval '25 hours' WHERE id = \(bind: locked)"
        ).run()
        try await sql.raw("UPDATE seasons SET ends_at = now() + interval '5 days'").run()
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(lockedToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: midMatchSwitch)
        ) { res async throws in
          #expect(res.status == .ok)
          let resp = try WireJSON.makeDecoder().decode(
            SwitchPartyResponse.self, from: Data(buffer: res.body))
          #expect(resp.switchKind == "reinstated")
        }
        let reinstatedIneligible = try #require(
          try await sql.raw(
            "SELECT electoral_ineligible FROM season_party_affiliations WHERE user_id = \(bind: locked)"
          ).first()
        ).decode(column: "electoral_ineligible", as: Bool.self)
        #expect(reinstatedIneligible == true)
        // Reinstated player can debate online immediately, earns 0 Party Votes on win, while rival still earns!
        let (reinstatedOpp, _) = try await Self.seedUser(
          sql, name: "ReinstatedOpp", elo: 1_200, partyId: Self.partyA.id)
        let (_, reinstatedMatch) = try await Self.playQuickMatch(
          store: store, p1: locked, p2: reinstatedOpp,
          p1Profile: Self.partyBProfile, p2Profile: Self.partyAProfile,
          p1Party: Self.partyB, p2Party: Self.partyA, winner: .playerOne)
        #expect(reinstatedMatch?.p1ElectionResult?.yourPartyVotesDelta == 0)
        // Meanwhile an ALREADY-affiliated player (opp) is still blocked by the 14-day filing freeze!
        let oppSwitchBody = try WireJSON.makeEncoder().encode(
          SwitchPartyRequest(partyId: Self.partyA.id, bases: Self.partyAProfile.bases))
        try await app.testing().test(
          .PUT, "v1/account/party",
          headers: [
            "Authorization": "Bearer \(oppToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: oppSwitchBody)
        ) { res async throws in
          #expect(res.status == .conflict)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .filingFreezeActive)
        }
        try await sql.raw("UPDATE seasons SET ends_at = now() + interval '60 days'").run()

        // 5. H1 (away challenger no-show: 0 Elo, 0 votes, 0 abandon streak/cooldown!),
        //    M3 (favorite-lead taper 0 bps does not burn weekly cap),
        //    H4 (deleting alt preserves survivor weekly count), & DELETE /v1/challenges/:code + 410 expiry!
        let (mainUser, mainToken) = try await Self.seedUser(
          sql, name: "MainStar", elo: 1_600, partyId: Self.partyA.id)
        let (altUser, _) = try await Self.seedUser(
          sql, name: "AltFeeder", elo: 1_200, partyId: Self.partyB.id)
        let (peerUser, _) = try await Self.seedUser(
          sql, name: "PeerRival", elo: 1_600, partyId: Self.partyB.id)

        // Away challenger no-show (markBothJoined: false) -> 0 Elo, 0 votes, 0 abandon streak!
        let (_, noShow) = try await Self.playQuickMatch(
          store: store, p1: mainUser, p2: peerUser, origin: .friendMatch,
          friendEfficiencyBps: 10_000, markBothJoined: false, winner: .playerTwo)
        #expect(noShow?.playerOne.after == noShow?.playerOne.before)
        #expect(noShow?.p2ElectionResult?.yourPartyVotesDelta == 0)
        let noShowStreak = try #require(
          try await sql.raw(
            "SELECT abandon_streak FROM users WHERE id = \(bind: mainUser)"
          ).first()
        ).decode(column: "abandon_streak", as: Int.self)
        #expect(noShowStreak == 0)

        // Favorite-lead taper (+400 Elo favorite wins) -> 0 Elo, 0 votes, 0 weekly cap burned!
        let (_, tapered) = try await Self.playQuickMatch(
          store: store, p1: mainUser, p2: altUser, origin: .friendMatch,
          friendEfficiencyBps: 10_000, markBothJoined: true, winner: .playerOne)
        #expect(tapered?.playerOne.after == tapered?.playerOne.before)
        #expect(tapered?.p1ElectionResult?.yourPartyVotesDelta == 0)
        let countAfterZeroStakes = try await store.loadWeeklyGlobalFriendCount(
          userId: mainUser, on: sql)
        #expect(countAfterZeroStakes == 0)

        // Rated friend match vs equal-Elo peer increments both; deleting peer keeps mainUser's count = 1!
        _ = try await Self.playQuickMatch(
          store: store, p1: mainUser, p2: peerUser, origin: .friendMatch,
          friendEfficiencyBps: 10_000, markBothJoined: true, winner: .playerOne)
        _ = try await store.deleteAccount(userId: peerUser, enqueueRevocation: false)
        let countAfterAltDelete = try await store.loadWeeklyGlobalFriendCount(
          userId: mainUser, on: sql)
        #expect(countAfterAltDelete == 1)

        // DELETE /v1/challenges/:code cancels & scrubs challenger_bases; expired challenge returns 410 & commits scrub
        let createdCancel = try await store.createFriendChallenge(
          challengerId: mainUser, bases: Self.partyAProfile, partyId: Self.partyA.id,
          look: .vultureSenator, stageLook: nil)
        try await app.testing().test(
          .DELETE, "v1/challenges/\(createdCancel.code)",
          headers: ["Authorization": "Bearer \(mainToken)"]
        ) { res async in
          #expect(res.status == .noContent)
        }
        let cancelledRow = try #require(
          try await sql.raw(
            "SELECT status, challenger_bases IS NULL AS cleared FROM friend_challenges WHERE code = \(bind: createdCancel.code)"
          ).first())
        #expect(try cancelledRow.decode(column: "status", as: String.self) == "cancelled")
        #expect(try cancelledRow.decode(column: "cleared", as: Bool.self) == true)

        let createdExpire = try await store.createFriendChallenge(
          challengerId: mainUser, bases: Self.partyAProfile, partyId: Self.partyA.id,
          look: .vultureSenator, stageLook: nil)
        try await sql.raw(
          "UPDATE friend_challenges SET expires_at = now() - interval '1 minute' WHERE code = \(bind: createdExpire.code)"
        ).run()
        let acceptReq = try WireJSON.makeEncoder().encode(
          AcceptFriendChallengeRequest(
            bases: Self.partyBProfile.bases, partyId: Self.partyB.id, look: .boarMagnate))
        try await app.testing().test(
          .POST, "v1/challenges/\(createdExpire.code)/accept",
          headers: [
            "Authorization": "Bearer \(oppToken)",
            "Content-Type": "application/json",
          ],
          body: ByteBuffer(data: acceptReq)
        ) { res async throws in
          #expect(res.status == .gone)
          let err = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: res.body))
          #expect(err.code == .challengeExpired)
        }
        let expiredRow = try #require(
          try await sql.raw(
            "SELECT status, challenger_bases IS NULL AS cleared FROM friend_challenges WHERE code = \(bind: createdExpire.code)"
          ).first())
        #expect(try expiredRow.decode(column: "status", as: String.self) == "expired")
        #expect(try expiredRow.decode(column: "cleared", as: Bool.self) == true)

        // 6. M4 privacy leak check (`totalActiveVoters` excludes <10 parties) + concurrent advisory-lock snapshots
        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '60 seconds'"
        ).run()
        let snap1 = try await store.loadElectionStandings(seasonId: nil, viewerUserId: mainUser)
        #expect(snap1.totalActiveVoters == snap1.standings.reduce(0) { $0 + $1.activeMembers })

        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '60 seconds'"
        ).run()
        let concurrentResults = try await withThrowingTaskGroup(of: ElectionStandingsResponse.self)
        { group in
          for _ in 0..<4 {
            group.addTask {
              try await store.loadElectionStandings(seasonId: nil, viewerUserId: mainUser)
            }
          }
          var collected: [ElectionStandingsResponse] = []
          for try await item in group { collected.append(item) }
          return collected
        }
        #expect(concurrentResults.count == 4)
      }
    }

    @Test("C3/H6: President & VP outside overall Elo Top 100 are preserved via seasonal_cabinet")
    func cabinetOutsideTop100PreservedOnRollover() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(
          database: { app.db(.psql) }, reportsDatabase: { app.db(.reports) })

        // Seed winning party's President & VP at modest Elo (1250 & 1220) with 5 GE wins each.
        let (pres, _) = try await Self.seedUser(
          sql, name: "GrassrootsPres", elo: 1_250, partyId: Self.partyA.id)
        let (vp, _) = try await Self.seedUser(
          sql, name: "GrassrootsVP", elo: 1_220, partyId: Self.partyA.id)
        for i in 0..<5 {
          let (r, _) = try await Self.seedUser(
            sql, name: "OppLoss\(i)", elo: 1_200, partyId: Self.partyB.id)
          _ = try await Self.playQuickMatch(store: store, p1: pres, p2: r, winner: .playerOne)
          _ = try await Self.playQuickMatch(store: store, p1: vp, p2: r, winner: .playerOne)
        }

        // Seed 100 higher-Elo players (1700+) with 5 Party Primary matches (so they fill Top 100 Elo
        // Hall of Fame while adding 0 Party Votes to partyB, leaving partyA the election winner!).
        let seasonId = try #require(
          try await sql.raw("SELECT id FROM seasons LIMIT 1").first()
        ).decode(column: "id", as: String.self)
        for i in 0..<100 {
          let uid = UUID()
          let elo = 1_800 + i
          try await sql.raw(
            """
            INSERT INTO users (
              id, username, current_season_elo, lifetime_best_elo,
              bases_consent_version, bases_consent_at, party_id, created_at, updated_at
            )
            VALUES (
              \(bind: uid), \(bind: "TopElo\(i)"), \(bind: elo), \(bind: elo),
              \(bind: Int16(GameWire.currentConsentVersion)), now(), \(bind: Self.partyB.id), now(), now()
            )
            """
          ).run()
          for mIdx in 0..<5 {
            let mid = UUID()
            try await sql.raw(
              """
              INSERT INTO matches (
                id, season_id, status, room_epoch, owner_instance, rules_version, rules, schedule,
                reveal_ms, grace_ms, outcome, end_reason, is_computer_match,
                match_origin, election_context, started_at, finished_at
              )
              VALUES (
                \(bind: mid), \(bind: seasonId), 'finished', 1, \(bind: uid), 5, '{}'::jsonb, '{}'::jsonb,
                0, 0, 'p1_win', 'completed', false, 0, 2, now() - interval '1 hour', now() - interval '50 minutes'
              )
              """
            ).run()
            try await sql.raw(
              """
              INSERT INTO match_players (
                match_id, seat, user_id, is_active, bases, party_id, elo_before, elo_after
              )
              VALUES (\(bind: mid), 1, \(bind: uid), false, '{}'::jsonb, \(bind: Self.partyB.id), \(bind: elo), \(bind: elo))
              """
            ).run()
            _ = mIdx
          }
        }

        try await sql.raw(
          "UPDATE seasons SET starts_at = LEAST(starts_at, now() - interval '2 hours'), ends_at = now() - interval '15 minutes'"
        ).run()
        let outcome = try await store.runSeasonRollover(minimumMatches: 5)
        guard case .completed(let closedSeason, let rankedCount) = outcome else {
          Issue.record("Expected rollover to complete, got \(outcome)")
          return
        }
        #expect(rankedCount == 100)

        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let hof = try await reportStore.loadHallOfFame(seasonId: closedSeason)
        #expect(hof.winningPartyId == Self.partyA.id)
        // Top-100 entries strictly keep ranks 1..100 (never fake 101/102!).
        #expect(hof.entries.count == 100)
        #expect(hof.entries.allSatisfy { $0.rank <= 100 })
        // Outside-Top-100 President & VP are preserved in `hof.cabinet`.
        let cabinet = try #require(hof.cabinet)
        let presEntry = try #require(cabinet.first { $0.userId == pres })
        let vpEntry = try #require(cabinet.first { $0.userId == vp })
        #expect(presEntry.role == .president)
        #expect(vpEntry.role == .vicePresident)

        // Round-2 #9: In a fresh season with no affiliation/ledger yet (even though `users.party_id`
        // survived rollover from the prior quarter), confirming that same party succeeds as `initial`!
        let (carryoverUser, _) = try await Self.seedUser(
          sql, name: "CarryoverVoter", elo: 1_250, partyId: Self.partyA.id)
        let newSeasonSwitch = try await store.switchParty(
          userId: carryoverUser, partyId: Self.partyA.id, bases: Self.partyAProfile)
        #expect(newSeasonSwitch.switchKind == "initial")

        // Round-2 #5: Deleting a Top-100 Cabinet winner never duplicates a Former Candidate row!
        let (topPres, _) = try await Self.seedUser(
          sql, name: "TopHundredPres", elo: 2_500, partyId: Self.partyA.id)
        try await sql.raw(
          """
          UPDATE seasonal_hall_of_fame
          SET user_id = \(bind: topPres), cabinet_role = 1, cabinet_score = 2600
          WHERE season_id = \(bind: closedSeason) AND rank = 1
          """
        ).run()
        try await sql.raw(
          """
          UPDATE seasonal_cabinet
          SET user_id = \(bind: topPres), cabinet_score = 2600, final_elo = 2500
          WHERE season_id = \(bind: closedSeason) AND cabinet_role = 1
          """
        ).run()
        _ = try await store.deleteAccount(userId: topPres, enqueueRevocation: false)
        let hofAfterDelete = try await reportStore.loadHallOfFame(seasonId: closedSeason)
        #expect(hofAfterDelete.entries.count == 100)
        #expect(hofAfterDelete.entries.filter(\.isFormerCandidate).count == 1)
        #expect(hofAfterDelete.cabinet?.first?.username == "Former Candidate")
        #expect(hofAfterDelete.cabinet?.first?.userId == nil)

        // Finalized historical season standings remain frozen (no new snapshots inserted on read).
        let snapCountBefore = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_election_snapshots WHERE season_id = \(bind: closedSeason)"
          ).first()
        ).decode(column: "n", as: Int.self)
        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '1 hour' WHERE season_id = \(bind: closedSeason)"
        ).run()
        let historical = try await store.loadElectionStandings(
          seasonId: closedSeason, viewerUserId: pres)
        #expect(historical.winningPartyId == Self.partyA.id)
        #expect(historical.partySwitchStatus.canSwitch == false)
        let snapCountAfter = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_election_snapshots WHERE season_id = \(bind: closedSeason)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(snapCountAfter == snapCountBefore)
      }
    }

    @Test(
      "Round-2 gaps: concurrent settlement, real friend room join, 10-member privacy, lapsed sweep, unrated rematch banner, & challenger error masking"
    )
    func round2GapRegressions() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(
          database: { app.db(.psql) }, reportsDatabase: { app.db(.reports) })

        // 1. Concurrent settlement of two simultaneous cross-party matches (zero deadlocks, exact totals)
        let (c1, _) = try await Self.seedUser(
          sql, name: "ConcA1", elo: 1_200, partyId: Self.partyA.id)
        let (c2, _) = try await Self.seedUser(
          sql, name: "ConcB1", elo: 1_200, partyId: Self.partyB.id)
        let (c3, _) = try await Self.seedUser(
          sql, name: "ConcA2", elo: 1_200, partyId: Self.partyA.id)
        let (c4, _) = try await Self.seedUser(
          sql, name: "ConcB2", elo: 1_200, partyId: Self.partyB.id)
        let m1 = UUID()
        let m2 = UUID()
        for (mid, p1, p2) in [(m1, c1, c2), (m2, c3, c4)] {
          _ = try await store.createMatch(
            NewMatchInput(
              matchId: mid, ownerInstance: UUID(), rules: .v5Online,
              schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
              playerOne: NewMatchPlayer(
                userId: p1, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_200,
                partyId: Self.partyA.id,
                partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
              playerTwo: NewMatchPlayer(
                userId: p2, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
                partyId: Self.partyB.id,
                partyBases: Self.partyB.platformProfile(for: Self.partyBProfile))
            ))
        }
        let settled = try await withThrowingTaskGroup(of: MatchRatingChanges?.self) { group in
          group.addTask {
            try await store.recordQuitForfeit(
              QuitForfeitWrite(matchId: m1, roomEpoch: 1, quitter: .playerTwo))
          }
          group.addTask {
            try await store.recordQuitForfeit(
              QuitForfeitWrite(matchId: m2, roomEpoch: 1, quitter: .playerTwo))
          }
          var out: [MatchRatingChanges?] = []
          for try await r in group { out.append(r) }
          return out
        }
        #expect(settled.count == 2)
        #expect(settled.allSatisfy { $0?.p1ElectionResult?.yourPartyVotesDelta == 100 })

        // 2. Unrated 24h rematch banner promises 0 votes (never lies!)
        let unratedRematchId = UUID()
        let unratedCreated = try await store.createMatch(
          NewMatchInput(
            matchId: unratedRematchId, ownerInstance: UUID(), rules: .v5Online,
            schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
            playerOne: NewMatchPlayer(
              userId: c1, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_210,
              partyId: Self.partyA.id,
              partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
            playerTwo: NewMatchPlayer(
              userId: c2, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_190,
              partyId: Self.partyB.id,
              partyBases: Self.partyB.platformProfile(for: Self.partyBProfile)),
            seriesId: UUID(), seriesGame: 1, stakesMultiplier: 1
          ))
        #expect(unratedCreated.p1ElectionBanner?.winPartyVotes == 0)
        #expect(unratedCreated.p2ElectionBanner?.winPartyVotes == 0)
        let loadedUnrated = try await store.loadMatch(matchId: unratedRematchId)
        #expect(loadedUnrated.p1ElectionBanner?.winPartyVotes == 0)
        _ = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: unratedRematchId, roomEpoch: 1, quitter: .playerTwo))

        // 3. Real MatchRoomActor friend match exercises `markSeatJoined(matchId:roomEpoch:seat:)`!
        let (f1, _) = try await Self.seedUser(
          sql, name: "FriendHost", elo: 1_200, partyId: Self.partyA.id)
        let (f2, _) = try await Self.seedUser(
          sql, name: "FriendGuest", elo: 1_200, partyId: Self.partyB.id)
        let createdInvite = try await store.createFriendChallenge(
          challengerId: f1, bases: Self.partyAProfile, partyId: Self.partyA.id,
          look: .vultureSenator, stageLook: nil)
        let acceptedInvite = try await store.acceptFriendChallenge(
          code: createdInvite.code, redeemerId: f2, bases: Self.partyBProfile,
          partyId: Self.partyB.id, look: .boarMagnate, stageLook: nil,
          ownerInstance: UUID(), rules: .v5Online,
          schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
          stageHostSeat: .playerOne, introMs: 0, revealMs: 0, graceMs: 0)
        let registry = RoomRegistry(
          store: store, clock: TestClock(), config: ConnectionConfig(), instanceId: UUID(),
          logger: app.logger)
        let room = try await registry.roomForReconnect(matchId: acceptedInvite.matchId)
        let ch1 = FakeOutboundChannel()
        let ch2 = FakeOutboundChannel()
        await room.attach(seat: .playerOne, channel: ch1)
        await room.attach(seat: .playerTwo, channel: ch2)
        let joinTimes = try #require(
          try await sql.raw(
            """
            SELECT p1_joined_at IS NOT NULL AS p1_joined, p2_joined_at IS NOT NULL AS p2_joined
            FROM matches WHERE id = \(bind: acceptedInvite.matchId)
            """
          ).first())
        #expect(try joinTimes.decode(column: "p1_joined", as: Bool.self) == true)
        #expect(try joinTimes.decode(column: "p2_joined", as: Bool.self) == true)
        await registry.drain()
        let friendBundle = try await store.loadMatch(matchId: acceptedInvite.matchId)
        let friendFinish = try await store.recordQuitForfeit(
          QuitForfeitWrite(
            matchId: acceptedInvite.matchId, roomEpoch: friendBundle.roomEpoch, quitter: .playerTwo)
        )
        // Custom friend matches settle Personal Elo (never Party Campaign Votes).
        #expect(friendFinish?.p1ElectionResult?.yourPartyVotesDelta == 0)
        #expect(
          ((friendFinish?.playerOne.after ?? 0) - (friendFinish?.playerOne.before ?? 0)) > 0)

        // 4. Lapsed invite sweeper scrubs bases without lookup; challenger cooldown masks error as 404!
        let (coolHost, _) = try await Self.seedUser(
          sql, name: "CoolHost", elo: 1_200, partyId: Self.partyA.id)
        let (cleanGuest, _) = try await Self.seedUser(
          sql, name: "CleanGuest", elo: 1_200, partyId: Self.partyB.id)
        let lapseInvite = try await store.createFriendChallenge(
          challengerId: coolHost, bases: Self.partyAProfile, partyId: Self.partyA.id,
          look: .vultureSenator, stageLook: nil)
        try await sql.raw(
          "UPDATE friend_challenges SET expires_at = now() - interval '2 minutes' WHERE code = \(bind: lapseInvite.code)"
        ).run()
        let purged = try await store.purgeExpiredFriendChallenges()
        #expect(purged >= 1)
        let sweptRow = try #require(
          try await sql.raw(
            "SELECT status, challenger_bases IS NULL AS cleared FROM friend_challenges WHERE code = \(bind: lapseInvite.code)"
          ).first())
        #expect(try sweptRow.decode(column: "status", as: String.self) == "expired")
        #expect(try sweptRow.decode(column: "cleared", as: Bool.self) == true)

        let coolInvite = try await store.createFriendChallenge(
          challengerId: coolHost, bases: Self.partyAProfile, partyId: Self.partyA.id,
          look: .vultureSenator, stageLook: nil)
        try await sql.raw(
          "UPDATE users SET queue_cooldown_until = now() + interval '5 minutes' WHERE id = \(bind: coolHost)"
        ).run()
        await #expect(throws: MatchStoreError.challengeNotFound) {
          _ = try await store.acceptFriendChallenge(
            code: coolInvite.code, redeemerId: cleanGuest, bases: Self.partyBProfile,
            partyId: Self.partyB.id, look: .boarMagnate, stageLook: nil,
            ownerInstance: UUID(), rules: .v5Online,
            schedule: MatchmakerSchedule.random(rules: .v5Online, excludedPromptIds: []),
            stageHostSeat: .playerOne, introMs: 0, revealMs: 0, graceMs: 0)
        }

        // 5. Party reaching >= 10 active consented voters unlocks `meetsPrivacyThreshold == true`!
        let (sparringOpp, _) = try await Self.seedUser(
          sql, name: "SparOpp", elo: 1_200, partyId: Self.partyB.id)
        for idx in 0..<10 {
          let (voter, _) = try await Self.seedUser(
            sql, name: "VoterTen\(idx)", elo: 1_200, partyId: Self.partyA.id)
          _ = try await Self.playQuickMatch(
            store: store, p1: voter, p2: sparringOpp, winner: .playerOne)
        }
        try await sql.raw(
          "UPDATE party_election_snapshots SET computed_at = now() - interval '60 seconds'"
        ).run()
        let standings10 = try await store.loadElectionStandings(seasonId: nil, viewerUserId: c1)
        let partyARow = try #require(standings10.standings.first { $0.partyId == Self.partyA.id })
        #expect(partyARow.meetsPrivacyThreshold == true)
        #expect(partyARow.activeMembers >= 10)
        #expect(standings10.totalActiveVoters >= 10)
      }
    }

    @Test(
      "RuleSet v6 on Postgres: 50/50 poll init, Flip-Flop + Conviction Clash rebuild, Mathematical Knockout, and Custom Friend Match guest-party isolation"
    )
    func ruleSetV6PollAndCustomFriendIsolation() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(
          database: { app.db(.psql) }, reportsDatabase: { app.db(.reports) })
        let (alice, _) = try await Self.seedUser(
          sql, name: "V6Alice", elo: 1_200, partyId: Self.partyA.id)
        let (bob, _) = try await Self.seedUser(
          sql, name: "V6Bob", elo: 1_200, partyId: Self.partyB.id)

        // 1. Establish Alice's seasonal campaign affiliation in Party A via a public match.
        _ = try await Self.playQuickMatch(store: store, p1: alice, p2: bob, winner: .playerOne)

        // 2. Create a custom v6 friend match where Alice tries guest Party B (which her Party A
        //    bases don't even qualify for!) and Bob tries guest Party A.
        let invite = try await store.createFriendChallenge(
          challengerId: alice, bases: Self.partyAProfile, partyId: Self.partyB.id,
          look: .vultureSenator, stageLook: nil)
        let prompts = DebatePrompts.prompts(for: .monetarySurrealism)
        let v6ShortRules = RuleSet(
          version: 6,
          categoriesPerMatch: 1,
          questionsPerCategory: 3,
          standardTurns: 3,
          maxSuddenDeathTurns: 1,
          turnTimeLimitMilliseconds: 20_000,
          enforceDialWindow: true,
          forfeitAfterConsecutiveMisses: nil,
          targetHalfPoints: 200,
          autoPickOnTimeout: true,
          fastForwardAutoPickThreshold: 2,
          useDualPartyScoring: true,
          unalignedWinHalfPoints: 10,
          personalMatchBonusHalfPoints: 2,
          partyMatchBonusHalfPoints: 2,
          useHorseshoeRules: true,
          usePollTugOfWar: true,
          startingPollHalfPoints: 100,
          personalBetrayalPenaltyHalfPoints: 2,
          partyBetrayalPenaltyHalfPoints: 2,
          allowFlipFlop: true,
          flipFlopPenaltyHalfPoints: 2,
          minWinHalfPoints: 2,
          mirrorAuthenticWinHalfPoints: 2
        )
        let schedule = TopicSchedule(
          blocks: [TopicBlock(category: .monetarySurrealism, prompts: Array(prompts.prefix(3)))],
          suddenDeathCategory: .monetarySurrealism,
          suddenDeathPrompts: [prompts[3]]
        )
        let accepted = try await store.acceptFriendChallenge(
          code: invite.code, redeemerId: bob, bases: Self.partyBProfile,
          partyId: Self.partyA.id, look: .boarMagnate, stageLook: nil,
          ownerInstance: UUID(), rules: v6ShortRules, schedule: schedule,
          stageHostSeat: .playerOne, introMs: 0, revealMs: 0, graceMs: 0)
        #expect(accepted.electionBanner?.winPartyVotes == 0)
        #expect(accepted.electionBanner?.lossPartyVotes == 0)

        let matchId = accepted.matchId
        // Verify match_players.half_points initialized directly to 100 (50% / 50%).
        let initialHalfPoints = try await sql.raw(
          "SELECT seat, half_points FROM match_players WHERE match_id = \(bind: matchId) ORDER BY seat"
        ).all().map { try $0.decode(column: "half_points", as: Int.self) }
        #expect(initialHalfPoints == [100, 100])

        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerOne)
        try await store.markSeatJoined(matchId: matchId, roomEpoch: 1, seat: .playerTwo)

        // Play through via MatchRebuilder + MatchReducer: Turn 0 Flip-Flop, Turn 1 & Turn 2 -> finish.
        var bundle = try await store.loadMatch(matchId: matchId)
        var state = try MatchRebuilder.rebuild(from: bundle)
        #expect(state.p1HalfPoints == 100 && state.p2HalfPoints == 100)

        // Turn 0: Alice (anchor Radical) Flip-Flops to Conservative (-1%) vs Bob (anchor Conservative) plays Moderate -> Mainstream beats Moderate!
        // Alice base=Radical, partyB(Bleached Brass) on Taxes=Conservative, Flip-Flop -> 10 + 0 + 2 - 2 = 10 hp -> 110 / 90.
        (state, _) = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .conservative))
        let res0: TurnResolution?
        (state, res0) = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate))
        let turn0 = try #require(res0)
        #expect(turn0.p1WasFlipFlop == true)
        #expect(turn0.p1DeltaHalfPoints == 10 && turn0.p2DeltaHalfPoints == -10)
        #expect(turn0.p1TotalHalfPoints == 110 && turn0.p2TotalHalfPoints == 90)
        let next1 = try #require(
          NextTurnInput(state: state, revealMs: 0, graceMs: 0, turnTimeLimitMs: 20_000))
        _ = try await store.resolveTurn(
          TurnResolutionWrite(
            matchId: matchId, roomEpoch: 1, resolution: turn0, p1LatencyMs: 900, p2LatencyMs: 800,
            continuation: .nextTurn(next1)))

        // Rebuild mid-match from Postgres to prove signed poll deltas & Flip-Flop replay bit-for-bit.
        bundle = try await store.loadMatch(matchId: matchId)
        let rebuiltMid = try MatchRebuilder.rebuild(from: bundle)
        #expect(rebuiltMid.p1HalfPoints == 110 && rebuiltMid.p2HalfPoints == 90)
        #expect(rebuiltMid.history.first?.p1WasFlipFlop == true)

        // Turn 1: Alice (anchor Conservative) plays Conservative (+12 hp: base=Rad 0, partyB=Con +2)
        // vs Bob (anchor Moderate) plays Moderate -> 122 / 78 (lead 22 > 1 * 14 = 14) -> MUST fire
        // Mathematical Knockout strictly on Turn 1!
        (state, _) = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .conservative))
        let res1: TurnResolution?
        (state, res1) = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate))
        let turn1 = try #require(res1)
        #expect(state.history.count == 2)
        #expect(state.p1HalfPoints == 122 && state.p2HalfPoints == 78)
        #expect(state.phase == .finished(.winner(.playerOne)))
        #expect(state.endReason == .completed)
        let receipt1 = try await store.resolveTurn(
          TurnResolutionWrite(
            matchId: matchId, roomEpoch: 1, resolution: turn1, p1LatencyMs: 500, p2LatencyMs: 500,
            continuation: .finish(
              MatchFinishInput(outcome: .winner(.playerOne), endReason: .completed))))
        #expect(receipt1.ratingChanges?.p1ElectionResult?.yourPartyVotesDelta == 0)
        let p1Delta1 =
          (receipt1.ratingChanges?.playerOne.after ?? 0)
          - (receipt1.ratingChanges?.playerOne.before ?? 0)
        #expect(p1Delta1 > 0)

        // L1 check: Alice's lastMatch recap reports her REAL Party A campaign totals (100 from step 1),
        // NOT 0 from looking up guest Party B!
        let lastMatchRecap = try #require(
          try await store.loadAccountProfile(userId: alice)?.lastMatch)
        #expect(lastMatchRecap.electionResult?.yourPartyVotesDelta == 0)
        #expect((lastMatchRecap.electionResult?.yourPartyVotesTotal ?? 0) > 0)

        // Verify Alice's seasonal campaign party is STILL Party A, zero party_vote_events for this
        // friend match exist, and her Party A personal_elo_snapshot reflects her updated Elo!
        let voteEvents = try #require(
          try await sql.raw(
            "SELECT count(*)::integer AS c FROM party_vote_events WHERE match_id = \(bind: matchId)"
          ).first()
        ).decode(column: "c", as: Int.self)
        #expect(voteEvents == 0)

        let aliceAff = try #require(
          try await sql.raw(
            "SELECT current_party_id FROM season_party_affiliations WHERE user_id = \(bind: alice)"
          ).first()
        ).decode(column: "current_party_id", as: String.self)
        #expect(aliceAff == Self.partyA.id)

        let aliceUserRow = try #require(
          try await sql.raw(
            "SELECT party_id, current_season_elo FROM users WHERE id = \(bind: alice)"
          ).first())
        #expect(try aliceUserRow.decode(column: "party_id", as: String?.self) == Self.partyA.id)
        let aliceElo = try aliceUserRow.decode(column: "current_season_elo", as: Int.self)

        let aliceSnapElo = try #require(
          try await sql.raw(
            """
            SELECT personal_elo_snapshot
            FROM player_season_party_totals
            WHERE user_id = \(bind: alice) AND party_id = \(bind: Self.partyA.id)
              AND is_active_affiliation = true
            """
          ).first()
        ).decode(column: "personal_elo_snapshot", as: Int.self)
        #expect(aliceSnapElo == aliceElo)

        // Verify MatchRebuilder rebuilds the finished v6 match cleanly from Postgres!
        let finishedBundle = try await store.loadMatch(matchId: matchId)
        let rebuiltDone = try MatchRebuilder.rebuild(from: finishedBundle)
        #expect(rebuiltDone.phase == state.phase)
        #expect(rebuiltDone.p1HalfPoints + rebuiltDone.p2HalfPoints == 200)
      }
    }

    @Test(
      "Party HQ election standings lore fields: upsets, report-card arenas, party-switch reset, corrupt JSON & InMemory parity"
    )
    func partyHQStandingsLoreFieldsAndParity() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let (underdog, _) = try await Self.seedUser(
          sql, name: "UnderdogLore", elo: 1_200, partyId: Self.partyA.id)
        let (frontrunner, _) = try await Self.seedUser(
          sql, name: "FrontrunnerLore", elo: 1_200, partyId: Self.partyB.id)
        let (rival2, _) = try await Self.seedUser(
          sql, name: "RivalTwoLore", elo: 1_200, partyId: Self.partyB.id)

        // 1. Underdog (rank 8) beats Frontrunner (rank 1) -> 1 season upset for Underdog
        _ = try await Self.playQuickMatch(
          store: store, p1: underdog, p2: frontrunner, p1Rank: 8, p2Rank: 1, winner: .playerOne)
        // 2. Frontrunner (rank 1) beats Rival (rank 8) -> 0 upsets for Frontrunner
        _ = try await Self.playQuickMatch(
          store: store, p1: frontrunner, p2: underdog,
          p1Profile: Self.partyBProfile, p2Profile: Self.partyAProfile,
          p1Party: Self.partyB, p2Party: Self.partyA,
          p1Rank: 1, p2Rank: 8, winner: .playerOne)

        // Seed a realistic report card for Underdog (>= 10 matches, best monetarySurrealism, worst publicSpectacle)
        var acc = PlayerStatsAccumulator()
        for idx in 0..<10 {
          let isStrong = idx < 6
          let cat: TopicCategory = isStrong ? .monetarySurrealism : .publicSpectacle
          acc.record(
            CompletedHumanMatchRecord(
              outcome: isStrong ? .youWon : .opponentWon,
              endReason: .completed,
              yourTotalHalfPoints: isStrong ? 120 : 80,
              opponentTotalHalfPoints: isStrong ? 80 : 120,
              stakesMultiplier: 1,
              turns: [
                MatchTurnTelemetry(
                  category: cat,
                  yourBase: .radical,
                  opponentBase: .moderate,
                  yourPartyBase: .radical,
                  opponentPartyBase: .moderate,
                  useDualPartyScoring: true,
                  useHorseshoeRules: true,
                  yourMove: .radical,
                  opponentMove: .moderate,
                  yourAnchorBefore: .moderate,
                  yourDeltaHalfPoints: isStrong ? 6 : 0,
                  opponentDeltaHalfPoints: isStrong ? 0 : 6
                )
              ]
            )
          )
        }
        let accJSON = try StoredValues.json(acc)
        try await sql.raw(
          """
          INSERT INTO player_report_cards (user_id, accumulator, updated_at)
          VALUES (\(bind: underdog), \(bind: accJSON)::jsonb, now())
          ON CONFLICT (user_id) DO UPDATE SET accumulator = EXCLUDED.accumulator, updated_at = now()
          """
        ).run()

        let underdogStandings = try await store.loadElectionStandings(
          seasonId: nil, viewerUserId: underdog)
        #expect(underdogStandings.yourSeasonUpsets == 1)
        #expect(underdogStandings.yourBestArena == .monetarySurrealism)
        #expect(underdogStandings.yourWorstArena == .publicSpectacle)
        #expect(underdogStandings.yourLoyaltyRateBps == 10_000)

        let frontrunnerStandings = try await store.loadElectionStandings(
          seasonId: nil, viewerUserId: frontrunner)
        #expect(frontrunnerStandings.yourSeasonUpsets == nil)

        // 3. Round-trip party switch A -> B -> A must exclude severed prior-stint upsets.
        // Pin season dates so the switch test never hits the final-14-day filing freeze on any calendar date.
        try await sql.raw(
          """
          UPDATE seasons
          SET starts_at = now() - interval '2 days',
              ends_at = now() + interval '60 days'
          WHERE id = \(bind: underdogStandings.seasonId)
          """
        ).run()
        try await sql.raw(
          """
          UPDATE party_vote_events
          SET created_at = now() - interval '5 seconds'
          WHERE user_id = \(bind: underdog)
          """
        ).run()
        _ = try await store.switchParty(
          userId: underdog, partyId: Self.partyB.id, bases: Self.partyBProfile)
        try await sql.raw(
          """
          UPDATE users
          SET bases_updated_at = now() - interval '25 hours'
          WHERE id = \(bind: underdog)
          """
        ).run()
        _ = try await store.switchParty(
          userId: underdog, partyId: Self.partyA.id, bases: Self.partyAProfile)

        let postSwitchStandings = try await store.loadElectionStandings(
          seasonId: nil, viewerUserId: underdog)
        #expect(postSwitchStandings.yourPartyId == Self.partyA.id)
        #expect(postSwitchStandings.yourSeasonUpsets == nil)
        #expect(postSwitchStandings.yourEffectiveVotes == 0)

        // 4. Corrupt report-card JSON degrades cleanly without breaking standings
        try await sql.raw(
          """
          UPDATE player_report_cards
          SET accumulator = '{"corrupt":true}'::jsonb
          WHERE user_id = \(bind: underdog)
          """
        ).run()
        let corruptStandings = try await store.loadElectionStandings(
          seasonId: nil, viewerUserId: underdog)
        #expect(corruptStandings.yourPartyId == Self.partyA.id)
        #expect(corruptStandings.yourBestArena == nil)
        #expect(corruptStandings.yourWorstArena == nil)
        #expect(corruptStandings.yourLoyaltyRateBps == nil)
        _ = rival2
      }

      // 5. InMemoryMatchStore parity: underdog win increments upsets, frontrunner win does not,
      // and both seats record publicGEMatches cleanly.
      let memStore = InMemoryMatchStore()
      let m1 = UUID()
      let m2 = UUID()
      let m3 = UUID()
      let m4 = UUID()
      await memStore.addUser(m1, rating: 1_200, username: "MemUnderdog")
      await memStore.addUser(m2, rating: 1_200, username: "MemFront")
      await memStore.addUser(m3, rating: 1_200, username: "MemFavWinner")
      await memStore.addUser(m4, rating: 1_200, username: "MemDogLoser")
      _ = try await memStore.switchParty(
        userId: m1, partyId: Self.partyA.id, bases: Self.partyAProfile)
      _ = try await memStore.switchParty(
        userId: m2, partyId: Self.partyB.id, bases: Self.partyBProfile)
      _ = try await memStore.switchParty(
        userId: m3, partyId: Self.partyB.id, bases: Self.partyBProfile)
      _ = try await memStore.switchParty(
        userId: m4, partyId: Self.partyA.id, bases: Self.partyAProfile)

      let matchId = UUID()
      let schedule = MatchmakerSchedule.random(rules: .v6Online, excludedPromptIds: [])
      _ = try await memStore.createMatch(
        NewMatchInput(
          matchId: matchId,
          ownerInstance: UUID(),
          rules: .v6Online,
          schedule: schedule,
          playerOne: NewMatchPlayer(
            userId: m1, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_200,
            partyId: Self.partyA.id,
            partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
          playerTwo: NewMatchPlayer(
            userId: m2, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
            partyId: Self.partyB.id,
            partyBases: Self.partyB.platformProfile(for: Self.partyBProfile)),
          matchOrigin: .publicQueue,
          electionContext: .generalElection,
          p1PartyMultRank: 8,
          p2PartyMultRank: 1
        ))
      _ = try await memStore.recordQuitForfeit(
        QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: .playerTwo))

      // Frontrunner (rank 1) beats Underdog (rank 8) -> MUST NOT count as an upset
      let favMatchId = UUID()
      _ = try await memStore.createMatch(
        NewMatchInput(
          matchId: favMatchId,
          ownerInstance: UUID(),
          rules: .v6Online,
          schedule: schedule,
          playerOne: NewMatchPlayer(
            userId: m3, bases: Self.partyBProfile, look: .boarMagnate, eloBefore: 1_200,
            partyId: Self.partyB.id,
            partyBases: Self.partyB.platformProfile(for: Self.partyBProfile)),
          playerTwo: NewMatchPlayer(
            userId: m4, bases: Self.partyAProfile, look: .vultureSenator, eloBefore: 1_200,
            partyId: Self.partyA.id,
            partyBases: Self.partyA.platformProfile(for: Self.partyAProfile)),
          matchOrigin: .publicQueue,
          electionContext: .generalElection,
          p1PartyMultRank: 1,
          p2PartyMultRank: 8
        ))
      _ = try await memStore.recordQuitForfeit(
        QuitForfeitWrite(matchId: favMatchId, roomEpoch: 1, quitter: .playerTwo))

      let memUnderdogStandings = try await memStore.loadElectionStandings(
        seasonId: nil, viewerUserId: m1)
      #expect(memUnderdogStandings.yourSeasonUpsets == 1)
      #expect(memUnderdogStandings.yourPublicGEMatches == 1)
      let memFrontStandings = try await memStore.loadElectionStandings(
        seasonId: nil, viewerUserId: m2)
      #expect(memFrontStandings.yourSeasonUpsets == nil)
      #expect(memFrontStandings.yourPublicGEMatches == 1)
      let memFavWinnerStandings = try await memStore.loadElectionStandings(
        seasonId: nil, viewerUserId: m3)
      #expect(memFavWinnerStandings.yourSeasonUpsets == nil)
      #expect(memFavWinnerStandings.yourPublicGEMatches == 1)
    }
  }
}
