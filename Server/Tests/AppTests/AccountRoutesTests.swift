import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Testing
import Vapor
import VaporTesting

@testable import App

@Suite("Queue Eligibility & Usernames on WireMatchSetup")
struct QueueEligibilityAndUsernameTests {
  @Test("joinQueue refuses missing username and missing consent")
  func joinQueueRequiresUsernameAndConsent() async throws {
    let engine = Engine()
    let noNameUser = UUID()
    await engine.store.addRawUser(
      noNameUser, rating: 1_200, username: nil, consentVersion: GameWire.currentConsentVersion)
    let noConsentUser = UUID()
    await engine.store.addRawUser(
      noConsentUser, rating: 1_200, username: "ValidName", consentVersion: nil)

    let ch1 = FakeOutboundChannel()
    await engine.join(noNameUser, on: ch1, seq: 1)
    let msg1 = try await ch1.next()
    #expect(msg1 == .error(WireError(code: .usernameRequired, clientSeq: 1)))

    let ch2 = FakeOutboundChannel()
    await engine.join(noConsentUser, on: ch2, seq: 2)
    let msg2 = try await ch2.next()
    #expect(msg2 == .error(WireError(code: .consentRequired, clientSeq: 2)))
  }

  @Test("WireMatchSetup carries yourUsername and opponentUsername in matchFound and matchSnapshot")
  func wireMatchSetupCarriesUsernames() async throws {
    let engine = Engine()
    let p1User = UUID()
    let p2User = UUID()
    await engine.store.addUser(p1User, rating: 1_200, username: "BaronOne")
    await engine.store.addUser(p2User, rating: 1_200, username: "SenatorTwo")

    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()
    await engine.join(p1User, on: ch1, seq: 1)
    await engine.join(p2User, on: ch2, seq: 1)

    guard case .matchFound(let found1) = try await ch1.next("matchFound") else {
      Issue.record("Expected matchFound for player 1")
      return
    }
    guard case .matchFound(let found2) = try await ch2.next("matchFound") else {
      Issue.record("Expected matchFound for player 2")
      return
    }

    #expect(found1.setup.yourUsername == "BaronOne")
    #expect(found1.setup.opponentUsername == "SenatorTwo")
    #expect(found2.setup.yourUsername == "SenatorTwo")
    #expect(found2.setup.opponentUsername == "BaronOne")

    // Reattach triggers matchSnapshot with usernames intact.
    let matchId = try #require(await ch1.matchId)
    let ch1Reconnect = FakeOutboundChannel()
    await engine.registry.reattach(
      userId: p1User, to: matchId, channel: ch1Reconnect, clientSeq: nil)
    guard case .matchSnapshot(let snap) = try await ch1Reconnect.next("matchSnapshot") else {
      Issue.record("Expected matchSnapshot on reattach")
      return
    }
    #expect(snap.setup.yourUsername == "BaronOne")
    #expect(snap.setup.opponentUsername == "SenatorTwo")
  }
}

#if DEBUG
  @Suite("Debug Test Sign-In Gate")
  struct DebugTestSignInTests {
    @Test(
      "POST /v1/auth/test-signin-local works only in non-production with SURREALPOLITIK_TEST_SIGNIN=1"
    )
    func debugTestSignInGating() async throws {
      // Enabled in testing with env=1
      try await withApp(
        configure: { app in
          let store = InMemoryMatchStore()
          DebugTestSignIn.register(
            on: app, store: store,
            getEnv: { $0 == "SURREALPOLITIK_TEST_SIGNIN" ? "1" : nil })
        },
        { app in
          let payload = Data(#"{"handle":"LocalHero","withConsent":true}"#.utf8)
          try await app.testing().test(
            .POST, "v1/auth/test-signin-local",
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: payload)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let session = try WireJSON.makeDecoder().decode(
                AuthSessionResponse.self, from: Data(buffer: res.body))
              #expect(!session.sessionToken.isEmpty)
              #expect(session.account.username == "LocalHero")
              #expect(session.account.consentVersion == GameWire.currentConsentVersion)
            })
        })

      // Disabled when env var is unset -> 404
      try await withApp(
        configure: { app in
          let store = InMemoryMatchStore()
          DebugTestSignIn.register(on: app, store: store, getEnv: { _ in nil })
        },
        { app in
          try await app.testing().test(.POST, "v1/auth/test-signin-local") { res async in
            #expect(res.status == .notFound)
          }
        })

      // Disabled in production even when env var is 1 -> 404
      let prodApp = try await Application.make(.production)
      do {
        let store = InMemoryMatchStore()
        DebugTestSignIn.register(
          on: prodApp, store: store,
          getEnv: { $0 == "SURREALPOLITIK_TEST_SIGNIN" ? "1" : nil })
        try await prodApp.testing().test(.POST, "v1/auth/test-signin-local") { res async in
          #expect(res.status == .notFound)
        }
        try await prodApp.asyncShutdown()
      } catch {
        try? await prodApp.asyncShutdown()
        throw error
      }
    }
  }
#endif

extension PostgresSuite {
  @Suite("Account, Consent & Sign-Out Routes on Postgres")
  struct PostgresAccountRoutesTests {
    @Test(
      "GET /v1/account shows activeMatchId and lastMatch; consent withdrawal nulls finished bases; signout closes live WS with 4004"
    )
    func accountConsentAndSignOut() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          let user1 = UUID()
          let user2 = UUID()
          let token1 = "acct-token-1"
          let token2 = "acct-token-2"
          for (user, name, token) in [(user1, "AliceOne", token1), (user2, "BobTwo", token2)] {
            try await sql.raw(
              """
              INSERT INTO users (id, username, created_at, updated_at)
              VALUES (\(bind: user), \(bind: name), now(), now())
              """
            ).run()
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
              VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)),
                      now(), now() + interval '90 days')
              """
            ).run()
          }

          // PUT /v1/account/consent with invalid version -> 400 invalidConsentVersion
          let badConsentData = try WireJSON.makeEncoder().encode(UpdateConsentRequest(version: 99))
          try await app.testing().test(
            .PUT, "v1/account/consent",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
              req.headers.contentType = .json
              req.body = .init(data: badConsentData)
            },
            afterResponse: { res async throws in
              #expect(res.status == .badRequest)
              let err = try WireJSON.makeDecoder().decode(
                HTTPErrorResponse.self, from: Data(buffer: res.body))
              #expect(err.code == .invalidConsentVersion)
            })

          // PUT /v1/account/consent with current version -> 200
          let goodConsentData = try WireJSON.makeEncoder().encode(
            UpdateConsentRequest(version: GameWire.currentConsentVersion))
          try await app.testing().test(
            .PUT, "v1/account/consent",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
              req.headers.contentType = .json
              req.body = .init(data: goodConsentData)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let profile = try WireJSON.makeDecoder().decode(
                AccountProfile.self, from: Data(buffer: res.body))
              #expect(profile.consentVersion == GameWire.currentConsentVersion)
            })

          // Create an active match and verify GET /v1/account reports activeMatchId.
          _ = try await runtime.store.updateConsent(
            userId: user2, version: GameWire.currentConsentVersion)
          let matchInput = Fixtures.input(user1, user2)
          let created = try await runtime.store.createMatch(matchInput)
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let profile = try WireJSON.makeDecoder().decode(
                AccountProfile.self, from: Data(buffer: res.body))
              #expect(profile.activeMatchId == created.matchId)
              #expect(profile.lastMatch == nil)
            })

          // Finish the match via quit forfeit (user2 quits -> user1 wins).
          try await runtime.store.recordQuitForfeit(
            QuitForfeitWrite(
              matchId: created.matchId, roomEpoch: created.roomEpoch, quitter: .playerTwo))

          // GET /v1/account now reports activeMatchId == nil and populated lastMatch!
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let profile = try WireJSON.makeDecoder().decode(
                AccountProfile.self, from: Data(buffer: res.body))
              #expect(profile.activeMatchId == nil)
              let last = try #require(profile.lastMatch)
              #expect(last.matchId == created.matchId)
              #expect(last.outcome == .youWon)
              #expect(last.reason == .forfeitQuit)
              #expect(last.forfeitedBy == .opponent)
              #expect(last.opponentUsername == "BobTwo")
            })

          // DELETE /v1/account/consent nulls consentVersion AND finished seat bases!
          try await app.testing().test(
            .DELETE, "v1/account/consent",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let profile = try WireJSON.makeDecoder().decode(
                AccountProfile.self, from: Data(buffer: res.body))
              #expect(profile.consentVersion == nil)
            })
          let basesRow = try #require(
            try await sql.raw(
              "SELECT bases IS NULL AS cleared FROM match_players WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: user1)"
            ).first())
          #expect(try basesRow.decode(column: "cleared", as: Bool.self) == true)

          // Attach a live channel to ConnectionTracker for user1, then POST /v1/auth/signout!
          let liveChannel = FakeOutboundChannel()
          let accepted = runtime.connections.start(userId: user1, channel: liveChannel) {
            _ = try? await liveChannel.waitForClose()
          }
          #expect(accepted)

          try await app.testing().test(
            .POST, "v1/auth/signout",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .noContent)
            })

          // Live WebSocket was closed with 4004 (unauthorized)!
          #expect(try await liveChannel.waitForClose() == .unauthorized)

          // Signed-out token is immediately rejected with 401.
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .unauthorized)
            })
        })
    }

    @Test(
      "Consent withdrawal evicts queued user and nulls active match bases when that match finishes"
    )
    func consentWithdrawalEvictsQueueAndClearsActiveMatchOnFinish() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          let user1 = UUID()
          let user2 = UUID()
          let token1 = "h1-token-1"
          let token2 = "h1-token-2"
          for (user, name, token) in [(user1, "QueuedOne", token1), (user2, "QueuedTwo", token2)] {
            try await sql.raw(
              """
              INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                                 created_at, updated_at)
              VALUES (\(bind: user), \(bind: name), \(bind: Int16(GameWire.currentConsentVersion)),
                      now(), now(), now())
              """
            ).run()
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
              VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)),
                      now(), now() + interval '90 days')
              """
            ).run()
          }

          // Path 1: Queued user withdraws consent -> evicted and never paired.
          let ch1 = FakeOutboundChannel()
          await runtime.matchmaker.joinQueue(
            userId: user1, channel: ch1, join: .valid, clientSeq: 1)
          #expect(try await ch1.next().type == "queueStatus")

          try await app.testing().test(
            .DELETE, "v1/account/consent",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .ok)
            })

          #expect(try await ch1.next() == .queueLeft(QueueLeft(reason: .requested)))
          // Another player (opposing party) joins; user1 must NOT be paired.
          let ch2 = FakeOutboundChannel()
          await runtime.matchmaker.joinQueue(
            userId: user2, channel: ch2, join: .validAlternate, clientSeq: 1)
          #expect(try await ch2.next().type == "queueStatus")
          #expect(try await runtime.store.findActiveMatch(for: user1) == nil)
          await runtime.matchmaker.leaveQueue(userId: user2, connectionId: ch2.id)

          // Path 3: Active match finishes after consent withdrawal -> match_players.bases is NULL!
          _ = try await runtime.store.updateConsent(
            userId: user1, version: GameWire.currentConsentVersion)
          let created = try await runtime.store.createMatch(Fixtures.input(user1, user2))

          // Withdraw consent while the match is active.
          try await app.testing().test(
            .DELETE, "v1/account/consent",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .ok)
            })

          // Finish the match.
          try await runtime.store.recordQuitForfeit(
            QuitForfeitWrite(
              matchId: created.matchId, roomEpoch: created.roomEpoch, quitter: .playerTwo))

          // user1's bases must be NULL now; user2 still consented so user2's bases stay.
          let u1Row = try #require(
            try await sql.raw(
              "SELECT bases IS NULL AS cleared FROM match_players WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: user1)"
            ).first())
          #expect(try u1Row.decode(column: "cleared", as: Bool.self) == true)

          let u2Row = try #require(
            try await sql.raw(
              "SELECT bases IS NULL AS cleared FROM match_players WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: user2)"
            ).first())
          #expect(try u2Row.decode(column: "cleared", as: Bool.self) == false)
        })
    }

    @Test(
      "Consent withdrawal during createMatch is refused on both stores", arguments: Backend.allCases
    )
    func createMatchRefusesWithdrawnConsent(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let user1 = try await harness.addUser(1_200)
        let user2 = try await harness.addUser(1_200)
        _ = try await harness.store.withdrawConsent(userId: user2)
        await #expect(throws: MatchStoreError.consentRequired(userId: user2)) {
          _ = try await harness.store.createMatch(Fixtures.input(user1, user2))
        }
      }
    }

    @Test(
      "Concurrent withdrawConsent holding users row lock commits before end() reads consent"
    )
    func concurrentWithdrawConsentAndMatchEndClearsBases() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let user1 = UUID()
        let user2 = UUID()
        for (user, name) in [(user1, "RaceOne"), (user2, "RaceTwo")] {
          try await sql.raw(
            """
            INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                               created_at, updated_at)
            VALUES (\(bind: user), \(bind: name), \(bind: Int16(GameWire.currentConsentVersion)),
                    now(), now(), now())
            """
          ).run()
        }

        let created = try await store.createMatch(Fixtures.input(user1, user2))
        let withdrawReady = WriteGate()
        let allowCommit = WriteGate()

        // Transaction A: mirrors withdrawConsent's statements and holds the users row lock open
        // right before commit (after its finished-matches UPDATE saw 0 finished rows).
        let withdrawTask = Task {
          try await app.db(.psql).transaction { tx in
            let txSQL = try #require(tx as? any SQLDatabase)
            try await txSQL.raw(
              """
              UPDATE users
              SET bases_consent_version = NULL, bases_consent_at = NULL, updated_at = now()
              WHERE id = \(bind: user1)
              """
            ).run()
            try await txSQL.raw(
              """
              UPDATE match_players mp
              SET bases = NULL
              FROM matches m
              WHERE mp.match_id = m.id
                AND mp.user_id = \(bind: user1)
                AND mp.is_active = false
                AND m.status = 'finished'
              """
            ).run()
            await withdrawReady.open()
            await allowCommit.pass()
          }
        }

        await withdrawReady.pass()

        // Transaction B: finish the match concurrently while Transaction A still holds users lock.
        let endTask = Task {
          try await store.recordQuitForfeit(
            QuitForfeitWrite(
              matchId: created.matchId, roomEpoch: created.roomEpoch, quitter: .playerTwo))
        }

        // Give end() time to reach the FOR SHARE wait (without FOR SHARE it commits immediately
        // while reading the stale non-null bases_consent_version).
        try await Task.sleep(for: .milliseconds(150))
        await allowCommit.open()

        try await withdrawTask.value
        _ = try await endTask.value

        let u1Row = try #require(
          try await sql.raw(
            "SELECT bases IS NULL AS cleared FROM match_players WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: user1)"
          ).first())
        #expect(try u1Row.decode(column: "cleared", as: Bool.self) == true)

        let u2Row = try #require(
          try await sql.raw(
            "SELECT bases IS NULL AS cleared FROM match_players WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: user2)"
          ).first())
        #expect(try u2Row.decode(column: "cleared", as: Bool.self) == false)
      }
    }
  }
}
