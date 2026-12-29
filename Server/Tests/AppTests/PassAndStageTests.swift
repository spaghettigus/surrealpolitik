import Foundation
import GameCore
import GameWire
import Logging
import Testing
import Vapor
import VaporTesting

@testable import App

@Suite("Content Pass Ownership, 50/50 Stage Hosting & Rating Invariance")
struct PassAndStageUnitTests {
  @Test("Matchmaker refuses unowned Pass wearables, emotes, and stages on joinQueue")
  func refusesUnownedItemsAndAcceptsOwnedItems() async throws {
    let store = InMemoryMatchStore()
    let clock = TestClock()
    let logger = Logger(label: "pass-ownership-test")
    let config = ConnectionConfig()
    let registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let matchmaker = MatchmakerActor(
      store: store, registry: registry, clock: clock, logger: logger,
      drawSchedule: { Fixtures.schedule },
      pickStageHost: { .playerOne }
    )

    let p1 = UUID()
    await store.addUser(p1, rating: 1_200, username: "Alice")
    let ch1 = FakeOutboundChannel()

    // Unowned Pass 1 Instant hat + reaction + Level 10 dance + Level 11 stage must be refused
    var lockedLook = CandidateLook.boarMagnate
    lockedLook.hat = "gilded_fez"
    lockedLook.reaction = "dramatic_faint"
    lockedLook.dance = "charleston"
    await matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: lockedLook,
        stageLook: .midnightGrandOpera
      ),
      clientSeq: 1
    )
    let firstMsg = await ch1.sent.last?.message
    guard case .error(let err1) = firstMsg else {
      Issue.record("Expected .error(.unownedItem), got \(String(describing: firstMsg))")
      return
    }
    #expect(err1.code == .unownedItem)
    #expect(err1.unknownParts?["hat"] == "gilded_fez")
    #expect(err1.unknownParts?["reaction"] == "dramatic_faint")
    #expect(err1.unknownParts?["dance"] == "charleston")
    #expect(err1.unknownParts?["stage.theme"] == StageCatalog.midnightGrandOperaId)
    #expect(err1.unknownParts?["stage.podium"] == StageCatalog.grandOperaPodiumId)
    #expect(err1.unknownParts?["stage.lighting"] == StageCatalog.gildedFootlightsId)

    // Buying $2.99 Pass unlocks Instant Package (`gilded_fez`, `dramatic_faint`) immediately,
    // while Level 10 `charleston` and Level 11 Capstone stage stay refused until earned or Completed!
    _ = try await store.grantPassEntitlement(
      userId: p1, seasonId: PassCatalog.season1Id, ownsPass: true, ownsCompletion: false)

    await matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: lockedLook,
        stageLook: .midnightGrandOpera
      ),
      clientSeq: 2
    )
    guard case .error(let err2) = await ch1.sent.last?.message else {
      Issue.record("Expected .error(.unownedItem) for unowned Level 10/11 items")
      return
    }
    #expect(err2.code == .unownedItem)
    #expect(err2.unknownParts?["hat"] == nil)
    #expect(err2.unknownParts?["reaction"] == nil)
    #expect(err2.unknownParts?["dance"] == "charleston")
    #expect(err2.unknownParts?["stage.theme"] == StageCatalog.midnightGrandOperaId)

    // With Standard Broadsheet stage + Instant Package items only, player queues cleanly!
    var instantOnlyLook = lockedLook
    instantOnlyLook.dance = "gentle_sway"
    await matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: instantOnlyLook,
        stageLook: .standardBroadsheet
      ),
      clientSeq: 3
    )
    guard case .queueStatus = await ch1.sent.last?.message else {
      Issue.record("Expected .queueStatus for owned Instant Package look")
      return
    }
    await matchmaker.leaveQueue(userId: p1, connectionId: ch1.id)

    // Grant Completion ($9.99) -> Capstone Midnight Grand Opera stage is now accepted!
    _ = try await store.grantPassEntitlement(
      userId: p1, seasonId: PassCatalog.season1Id, ownsPass: true, ownsCompletion: true)
    await matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: lockedLook,
        stageLook: .midnightGrandOpera
      ),
      clientSeq: 4
    )
    guard case .queueStatus = await ch1.sent.last?.message else {
      Issue.record("Expected .queueStatus once Pass Completion unlocks Capstone stage")
      return
    }
  }

  @Test("50/50 stage host flips once at pairing, projects symmetrically, and survives takeover")
  func stageHostProjectsSymmetricallyAndSurvivesTakeover() async throws {
    let store = InMemoryMatchStore()
    let clock = TestClock()
    let logger = Logger(label: "stage-host-test")
    let config = ConnectionConfig()
    let registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let matchmaker = MatchmakerActor(
      store: store, registry: registry, clock: clock, logger: logger,
      drawSchedule: { Fixtures.schedule },
      pickStageHost: { .playerTwo }
    )

    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1_200, username: "Alice")
    await store.addUser(p2, rating: 1_200, username: "Bob")
    _ = try await store.grantPassEntitlement(
      userId: p2, seasonId: PassCatalog.season1Id, ownsPass: true, ownsCompletion: true)

    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()
    await matchmaker.joinQueue(
      userId: p1, channel: ch1,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: .boarMagnate,
        stageLook: .standardBroadsheet),
      clientSeq: 1)
    await matchmaker.joinQueue(
      userId: p2, channel: ch2,
      join: JoinQueue(
        bases: Fixtures.profile(.moderate).bases,
        look: .vultureSenator,
        stageLook: .midnightGrandOpera),
      clientSeq: 1)

    try await eventually {
      await ch1.sent.contains(where: { if case .matchFound = $0.message { true } else { false } })
    }
    try await eventually {
      await ch2.sent.contains(where: { if case .matchFound = $0.message { true } else { false } })
    }

    guard
      let p1Found = await ch1.sent.compactMap({ env -> (MatchFound, UUID?)? in
        if case .matchFound(let found) = env.message { return (found, env.matchId) }
        return nil
      }).first,
      let p2Found = await ch2.sent.compactMap({ env -> (MatchFound, UUID?)? in
        if case .matchFound(let found) = env.message { return (found, env.matchId) }
        return nil
      }).first
    else {
      Issue.record("Missing matchFound messages")
      return
    }

    // Player 2 hosted on Midnight Grand Opera; both see Opera theme/footlights, each sees own podium!
    #expect(p1Found.0.setup.stage?.host == .opponent)
    #expect(p1Found.0.setup.stage?.activeThemeId == StageCatalog.midnightGrandOperaId)
    #expect(p1Found.0.setup.stage?.activeLightingId == StageCatalog.gildedFootlightsId)
    #expect(p1Found.0.setup.stage?.yourPodiumId == StageCatalog.broadsheetLecternId)
    #expect(p1Found.0.setup.stage?.opponentPodiumId == StageCatalog.grandOperaPodiumId)

    #expect(p2Found.0.setup.stage?.host == .you)
    #expect(p2Found.0.setup.stage?.activeThemeId == StageCatalog.midnightGrandOperaId)
    #expect(p2Found.0.setup.stage?.yourPodiumId == StageCatalog.grandOperaPodiumId)
    #expect(p2Found.0.setup.stage?.opponentPodiumId == StageCatalog.broadsheetLecternId)

    // Takeover on a second server preserves the EXACT same host and stages (no re-flip!)
    let matchId = try #require(p1Found.1)
    let secondRegistry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let reconnectedCh1 = FakeOutboundChannel()
    await secondRegistry.reattach(userId: p1, to: matchId, channel: reconnectedCh1, clientSeq: 9)
    try await eventually {
      await reconnectedCh1.count("matchSnapshot") == 1
    }
    let snapshot = await reconnectedCh1.sent.compactMap { env -> MatchSnapshot? in
      if case .matchSnapshot(let snap) = env.message { return snap }
      return nil
    }.first
    #expect(snapshot?.setup.stage == p1Found.0.setup.stage)
  }

  @Test(
    "Pass HTTP routes GET /v1/passes and PUT /v1/passes/active enforce ownership and switch passes")
  func passRoutesLibrarySwitching() async throws {
    let store = InMemoryMatchStore()
    let clock = TestClock()
    let userId = UUID()
    await store.addUser(userId, rating: 1_200, username: "Mabel")
    await store.addSession(
      token: "pass-token", userId: userId, expiresAt: Date().addingTimeInterval(3_600))
    _ = try await store.grantPassEntitlement(
      userId: userId, seasonId: "2026-s2", ownsPass: true, ownsCompletion: false)

    try await withApp(
      configure: { app in
        _ = try configure(
          app, store: store, clock: clock, startsBackgroundWork: false,
          registerAuthRoutes: false, passConfig: PassFeatureConfig(purchasesEnabled: false))
      },
      { app in
        // GET /v1/passes returns activeSeasonId, purchasesEnabled=false, and owned prior pass
        try await app.testing().test(
          .GET, "v1/passes",
          beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: "pass-token")
          },
          afterResponse: { res async throws in
            #expect(res.status == .ok)
            let status = try WireJSON.makeDecoder().decode(
              PassStatusResponse.self, from: Data(buffer: res.body))
            #expect(status.activeSeasonId == PassCatalog.activeSeasonId)
            #expect(status.selectedActivePassId == PassCatalog.activeSeasonId)
            #expect(status.purchasesEnabled == false)
            #expect(status.entitlements.count == 1)
            #expect(status.entitlements[0].seasonId == "2026-s2")
          })

        // PUT /v1/passes/active switches to owned prior non-expiring pass "2026-s2"
        let switchBody = try WireJSON.makeEncoder().encode(
          SetActivePassRequest(seasonId: "2026-s2"))
        try await app.testing().test(
          .PUT, "v1/passes/active",
          beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: "pass-token")
            req.headers.contentType = .json
            req.body = ByteBuffer(data: switchBody)
          },
          afterResponse: { res async throws in
            #expect(res.status == .ok)
            let status = try WireJSON.makeDecoder().decode(
              PassStatusResponse.self, from: Data(buffer: res.body))
            #expect(status.selectedActivePassId == "2026-s2")
          })

        // PUT /v1/passes/active rejects an unowned unknown season with 400 invalidPassSeason
        let badBody = try WireJSON.makeEncoder().encode(SetActivePassRequest(seasonId: "1999-s1"))
        try await app.testing().test(
          .PUT, "v1/passes/active",
          beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: "pass-token")
            req.headers.contentType = .json
            req.body = ByteBuffer(data: badBody)
          },
          afterResponse: { res async throws in
            #expect(res.status == .badRequest)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: res.body))
            #expect(err.code == .invalidPassSeason)
          })
      })
  }
}

extension PostgresSuite {
  @Suite("Content Pass Progress, Rollover & Rating Invariance (Postgres 17)")
  struct PostgresPassTests {
    @Test(
      "Completed match credits win/loss equally (+100 Pass / +50 free), self-forfeit earns 0, and Elo is byte-for-byte invariant"
    )
    func passProgressAndRatingInvariance() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })

        // Pair A: p1 owns Pass 1, p2 is free base
        let p1 = try await insertUser(elo: 1_200, on: sql)
        let p2 = try await insertUser(elo: 1_200, on: sql)
        _ = try await store.grantPassEntitlement(
          userId: p1, seasonId: PassCatalog.season1Id, ownsPass: true, ownsCompletion: false)

        // Pair B: identical ratings/moves, NEITHER owns a Pass (control for Rating invariance!)
        let c1 = try await insertUser(elo: 1_200, on: sql)
        let c2 = try await insertUser(elo: 1_200, on: sql)

        func playCompleteMatch(_ u1: UUID, _ u2: UUID) async throws -> MatchRatingChanges? {
          var room = try await Room(
            store: store,
            input: NewMatchInput(
              matchId: UUID(), ownerInstance: UUID(), rules: .standardOnline,
              schedule: Fixtures.schedule,
              playerOne: NewMatchPlayer(
                userId: u1, bases: Fixtures.profile(.moderate), look: .boarMagnate,
                eloBefore: 1_200, stageLook: .standardBroadsheet),
              playerTwo: NewMatchPlayer(
                userId: u2, bases: Fixtures.profile(.moderate), look: .vultureSenator,
                eloBefore: 1_200, stageLook: .standardBroadsheet),
              stageHostSeat: .playerOne
            )
          )
          // Player 1 loses on turn 0 (conservative defeats moderate? Wait: moderate defeats liberal,
          // liberal defeats radical, conservative defeats moderate -> p2 picks conservative, p1 moderate -> p2 wins!)
          var finalReceipt: TurnResolutionReceipt?
          for turnIdx in 0..<9 {
            if turnIdx == 0 {
              finalReceipt = try await room.turn(.moderate, .conservative)
            } else {
              finalReceipt = try await room.turn(.moderate, .moderate)
            }
          }
          return finalReceipt?.ratingChanges
        }

        let passChanges = try await playCompleteMatch(p1, p2)
        let controlChanges = try await playCompleteMatch(c1, c2)

        // 1. Competitive Rating math MUST be byte-for-byte identical regardless of Pass ownership!
        #expect(passChanges == controlChanges)
        #expect(
          try await store.loadUserRating(userId: p1) == (try await store.loadUserRating(userId: c1))
        )
        #expect(
          try await store.loadUserRating(userId: p2) == (try await store.loadUserRating(userId: c2))
        )

        // 2. Pass owner p1 LOST the match yet earned +100 Pass pts (2x); free winner p2 earned +50 base pts!
        let p1Lib = try await store.loadUserPassLibrary(userId: p1)
        let p2Lib = try await store.loadUserPassLibrary(userId: p2)
        #expect(p1Lib.entitlementsBySeason[PassCatalog.season1Id]?.earnedPoints == 100)
        #expect(p2Lib.entitlementsBySeason[PassCatalog.season1Id]?.earnedPoints == 50)

        // 3. Early quit (turn 0) awards 0 to BOTH quitter and opponent (anti-win-trade!)
        let earlyQuitRoom = try await Room(store: store, input: Fixtures.input(p1, p2))
        try await store.recordQuitForfeit(
          QuitForfeitWrite(
            matchId: earlyQuitRoom.matchId, roomEpoch: earlyQuitRoom.epoch, quitter: .playerOne))
        #expect(
          (try await store.loadUserPassLibrary(userId: p1)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 100
        )
        #expect(
          (try await store.loadUserPassLibrary(userId: p2)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 50
        )

        // 4. Opponent quit AFTER 2 resolved turns awards full credit to staying player, 0 to quitter!
        var lateQuitRoom = try await Room(store: store, input: Fixtures.input(p1, p2))
        try await lateQuitRoom.turn(.moderate, .moderate)
        try await lateQuitRoom.turn(.moderate, .moderate)
        try await store.recordQuitForfeit(
          QuitForfeitWrite(
            matchId: lateQuitRoom.matchId, roomEpoch: lateQuitRoom.epoch, quitter: .playerTwo))
        #expect(
          (try await store.loadUserPassLibrary(userId: p1)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 200
        )
        #expect(
          (try await store.loadUserPassLibrary(userId: p2)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 50
        )

        // 5. Idle opponent who NEVER picks (2 consecutive misses -> forfeitMissedTurns) earns 0 for BOTH seats!
        var idleForfeitRoom = try await Room(store: store, input: Fixtures.input(p1, p2))
        try await idleForfeitRoom.turn(.moderate, nil)
        try await idleForfeitRoom.turn(.moderate, nil)
        #expect(
          (try await store.loadUserPassLibrary(userId: p1)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 200
        )
        #expect(
          (try await store.loadUserPassLibrary(userId: p2)).entitlementsBySeason[
            PassCatalog.season1Id]?.earnedPoints == 50
        )
      }
    }

    @Test("Owned Pass survives season rollover without expiring and accepts active-pass switching")
    func ownedPassSurvivesRolloverAndSwitches() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let u1 = try await insertUser(elo: 1_200, on: sql)
        let u2 = try await insertUser(elo: 1_200, on: sql)

        // Player 1 owns an earlier season pass ("2026-s2") and switches active pass to it
        _ = try await store.grantPassEntitlement(
          userId: u1, seasonId: "2026-s2", ownsPass: true, ownsCompletion: false)
        _ = try await store.setActivePass(userId: u1, seasonId: "2026-s2")

        // Insert an ended quarterly competitive season and run rollover
        try await sql.raw(
          """
          INSERT INTO seasons (id, starts_at, ends_at)
          VALUES ('2025-Q1', '2025-01-01Z', '2025-04-01Z')
          """
        ).run()
        let rollover = try await store.runSeasonRollover(minimumMatches: 5)
        if case .completed = rollover {
          // expected
        } else {
          Issue.record("Expected rollover to complete, got \(rollover)")
        }

        // Owned pass and active pass selection survive season rollover intact!
        let afterRollover = try await store.loadUserPassLibrary(userId: u1)
        #expect(afterRollover.selectedActivePassId == "2026-s2")
        #expect(afterRollover.entitlementsBySeason["2026-s2"]?.ownsPass == true)

        // Next completed match credits the player's selected non-expiring owned pass ("2026-s2")!
        var room = try await Room(store: store, input: Fixtures.input(u1, u2))
        for turnIdx in 0..<9 {
          if turnIdx == 0 {
            try await room.turn(.moderate, .conservative)
          } else {
            try await room.turn(.moderate, .moderate)
          }
        }
        let afterMatch = try await store.loadUserPassLibrary(userId: u1)
        #expect(afterMatch.entitlementsBySeason["2026-s2"]?.earnedPoints == 100)
        #expect(afterMatch.entitlementsBySeason[PassCatalog.season1Id] == nil)

        // Account deletion scrubs stage_look and cascades user_passes / user_active_pass / pass_match_credits!
        _ = try await store.deleteAccount(userId: u1, enqueueRevocation: false)
        let passesRemaining = try await sql.raw(
          "SELECT count(*) AS n FROM user_passes WHERE user_id = \(bind: u1)"
        ).first()?.decode(column: "n", as: Int.self)
        let creditsRemaining = try await sql.raw(
          "SELECT count(*) AS n FROM pass_match_credits WHERE user_id = \(bind: u1)"
        ).first()?.decode(column: "n", as: Int.self)
        let stageLooksRemaining = try await sql.raw(
          "SELECT count(*) AS n FROM match_players WHERE match_id = \(bind: room.matchId) AND seat = 1 AND stage_look IS NOT NULL"
        ).first()?.decode(column: "n", as: Int.self)
        #expect(passesRemaining == 0)
        #expect(creditsRemaining == 0)
        #expect(stageLooksRemaining == 0)
      }
    }
  }
}
