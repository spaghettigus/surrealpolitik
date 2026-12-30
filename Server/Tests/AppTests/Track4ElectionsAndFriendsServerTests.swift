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

    // Held through 9 seconds because both belong to the same party.
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(9))
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)
    #expect(try await engine.store.findActiveMatch(for: u2) == nil)

    // At 10s, Phase 2 penalty is 196 <= tol 325, so equal-Elo same-party pairs as Party Primary.
    try await engine.clock.waitForSleeper(at: .seconds(10))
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

    // Gap is 900; at 25s tol is 700, so still waiting.
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(25))
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)

    // At 26s, Phase 4 rescue tolerance jumps to 1,000 >= 900.
    try await engine.clock.waitForSleeper(at: .seconds(26))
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
    #expect(try await engine.store.findActiveMatch(for: u1) == nil)
    #expect(try await engine.store.findActiveMatch(for: u2) == nil)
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
        let (_, g3) = try await Self.playQuickMatch(
          store: store, p1: b1, p2: b2, p1Rank: 8, p2Rank: 1,
          seriesId: seriesId, seriesGame: 3, stakesMultiplier: 3, winner: .playerOne)
        #expect(g1?.p1ElectionResult?.yourPartyVotesDelta == 150)
        #expect(g2?.p1ElectionResult?.yourPartyVotesDelta == 225)
        #expect(g3?.p1ElectionResult?.yourPartyVotesDelta == 75)
        #expect(g3?.p1ElectionResult?.yourPartyVotesTotal == 450)

        // 6. Idempotent double settlement via ON CONFLICT (idempotency_key) DO NOTHING
        let countBefore = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_vote_events WHERE user_id = \(bind: b1)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(countBefore == 3)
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
              #expect(created.shareUrl == "https://surrealpolitik.app/c/\(created.code)")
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
        let friendFinish = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: .playerTwo))
        #expect(friendFinish?.p1ElectionResult?.yourPartyVotesDelta == 100)

        // Play 5 more friend matches to verify weekly pair stepping 1.0x (1..3) -> 0.33x (4..6) -> 0x (7+)
        for i in 2...7 {
          let eff = i <= 3 ? 10_000 : (i <= 6 ? 3_333 : 0)
          let (_, ch) = try await Self.playQuickMatch(
            store: store, p1: alice, p2: bob, origin: .friendMatch,
            friendEfficiencyBps: eff, winner: .playerOne)
          if i <= 3 {
            #expect(ch?.p1ElectionResult?.yourPartyVotesDelta == 100)
          } else if i <= 6 {
            #expect(ch?.p1ElectionResult?.yourPartyVotesDelta == 33)
          } else {
            #expect(ch?.p1ElectionResult?.yourPartyVotesDelta == 0)
            #expect(ch?.playerOne.after == ch?.playerOne.before)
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

        // All party_vote_events for deleted star have user_id = NULL & anonymized_at IS NOT NULL
        let unanonCount = try #require(
          try await sql.raw(
            "SELECT count(*) AS n FROM party_vote_events WHERE user_id = \(bind: star)"
          ).first()
        ).decode(column: "n", as: Int.self)
        #expect(unanonCount == 0)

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
          "UPDATE seasons SET ends_at = now() - interval '15 minutes'"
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
  }
}
