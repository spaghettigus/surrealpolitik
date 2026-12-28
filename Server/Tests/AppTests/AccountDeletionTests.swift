import Crypto
import CryptoExtras
import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import JWT
import Logging
import Testing
import Vapor
import VaporTesting

@testable import App

private func waitUntil(
  _ description: String,
  timeout: Duration = .seconds(2),
  _ condition: @Sendable () async -> Bool
) async throws {
  let deadline = ContinuousClock.now.advanced(by: timeout)
  while !(await condition()) {
    if ContinuousClock.now >= deadline {
      Issue.record("Timed out waiting for: \(description)")
      return
    }
    try await Task.sleep(for: .milliseconds(10))
  }
}

private struct S2SRSAKeypair: Sendable {
  let kid: String
  let privateKey: JWTKit.Insecure.RSA.PrivateKey
  let jwk: JWK

  init(kid: String) throws {
    let raw = try _RSA.Signing.PrivateKey(keySize: .bits2048)
    let priv = try JWTKit.Insecure.RSA.PrivateKey(backing: raw)
    let primitives = try priv.publicKey.getKeyPrimitives()
    let modulus = Self.base64URL(primitives.modulus)
    let exponent = Self.base64URL(primitives.publicExponent)
    self.kid = kid
    self.privateKey = priv
    self.jwk = JWK.rsa(
      .rs256, identifier: JWKIdentifier(string: kid), modulus: modulus, exponent: exponent)
  }

  private struct NotificationJWT: JWTPayload {
    let iss: IssuerClaim
    let aud: AudienceClaim
    let iat: IssuedAtClaim
    let jti: String
    let events: String

    func verify(using _: some JWTAlgorithm) throws {}
  }

  func signNotification(
    type: String,
    sub: String,
    iss: String = AppleSignInConfig.appleIssuer,
    aud: String = AppleSignInConfig.defaultBundleId,
    headerKid: String? = nil
  ) async throws -> String {
    let eventsObj: [String: String] = [
      "type": type,
      "sub": sub,
      "event_time": "1735400000000",
      "is_private_email": "true",
    ]
    let eventsJSON = try String(
      decoding: JSONEncoder().encode(eventsObj), as: UTF8.self)
    let payload = NotificationJWT(
      iss: IssuerClaim(value: iss),
      aud: AudienceClaim(value: [aud]),
      iat: IssuedAtClaim(value: Date()),
      jti: UUID().uuidString,
      events: eventsJSON)
    let keys = JWTKeyCollection()
    let effectiveKid = JWKIdentifier(string: headerKid ?? kid)
    await keys.add(rsa: privateKey, digestAlgorithm: .sha256, kid: effectiveKid)
    return try await keys.sign(payload, kid: effectiveKid)
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}

private actor StubRevoker: AppleTokenRevoking {
  struct Call: Sendable {
    let refreshToken: String
    let clientSecret: String
  }

  private(set) var calls: [Call] = []
  private var failuresRemaining: Int

  init(failFirst: Int = 0) {
    self.failuresRemaining = failFirst
  }

  func setFailuresRemaining(_ count: Int) {
    failuresRemaining = count
  }

  func revokeRefreshToken(_ refreshToken: String, clientSecret: String) async throws {
    calls.append(Call(refreshToken: refreshToken, clientSecret: clientSecret))
    if failuresRemaining > 0 {
      failuresRemaining -= 1
      throw AppleRevocationError.upstreamStatus(503)
    }
  }
}

@Suite("Account Deletion Unit & Outbox Tests", .timeLimit(.minutes(1)))
struct AccountDeletionUnitTests {
  @Test("AppleRevocationOutbox backoff doubles from 30s and caps at 1 hour")
  func backoffSchedule() {
    #expect(AppleRevocationOutbox<TestClock>.backoffSeconds(forAttempt: 0) == 30)
    #expect(AppleRevocationOutbox<TestClock>.backoffSeconds(forAttempt: 1) == 60)
    #expect(AppleRevocationOutbox<TestClock>.backoffSeconds(forAttempt: 2) == 120)
    #expect(AppleRevocationOutbox<TestClock>.backoffSeconds(forAttempt: 3) == 240)
    #expect(AppleRevocationOutbox<TestClock>.backoffSeconds(forAttempt: 10) == 3_600)
  }

  @Test("AppleRevocationOutbox decrypts rotated key versions and runs on TestClock schedule")
  func outboxRotatedKeyAndPeriodicLoop() async throws {
    let key1 = SymmetricKey(size: .bits256)
    let key2 = SymmetricKey(size: .bits256)
    let cipherV1 = try AppleTokenCipher(keys: [1: key1], activeKeyVersion: 1)
    let cipherV2 = try AppleTokenCipher(keys: [1: key1, 2: key2], activeKeyVersion: 2)
    let encrypted = try cipherV1.encrypt("rotated-refresh-token")

    let clock = TestClock()
    let store = InMemoryMatchStore()
    let signIn = try await store.signInWithApple(
      appleSub: "sub-rotated-user",
      encryptedRefreshToken: encrypted.ciphertext,
      tokenKeyVersion: encrypted.keyVersion,
      sessionTokenHash: SessionTokenHasher.hash("tok-rot"),
      sessionLifetimeDays: 90)
    let deleted = try await store.deleteAccount(userId: signIn.userId, enqueueRevocation: true)
    #expect(deleted == .deleted(revocationEnqueued: true))
    #expect(await store.allAppleRevocations().count == 1)

    let revoker = StubRevoker(failFirst: 0)
    let outbox = AppleRevocationOutbox(
      store: store,
      cipher: cipherV2,
      mintClientSecret: { "es256-client-secret" },
      revoker: revoker,
      clock: clock,
      sweepInterval: .seconds(30),
      logger: Logger(label: "test.outbox"))

    await outbox.start()
    try await waitUntil("boot sweep drains due revocation") {
      await store.allAppleRevocations().isEmpty
    }
    let calls = await revoker.calls
    #expect(calls.count == 1)
    #expect(calls.first?.refreshToken == "rotated-refresh-token")
    #expect(calls.first?.clientSecret == "es256-client-secret")

    // Enqueue a second user deletion and advance TestClock by 30s to verify periodic sweep.
    let signIn2 = try await store.signInWithApple(
      appleSub: "sub-periodic-user",
      encryptedRefreshToken: encrypted.ciphertext,
      tokenKeyVersion: encrypted.keyVersion,
      sessionTokenHash: SessionTokenHasher.hash("tok-per"),
      sessionLifetimeDays: 90)
    _ = try await store.deleteAccount(userId: signIn2.userId, enqueueRevocation: true)
    #expect(await store.allAppleRevocations().count == 1)

    clock.advance(by: .seconds(30))
    try await waitUntil("30s periodic sweep drains second revocation") {
      await store.allAppleRevocations().isEmpty
    }
    #expect(await revoker.calls.count == 2)

    await outbox.stop()
  }

  @Test("InMemoryMatchStore refuses deleteAccount while an active match exists")
  func inMemoryActiveMatchRaceGuard() async throws {
    let store = InMemoryMatchStore()
    let u1 = UUID()
    let u2 = UUID()
    await store.addUser(u1, rating: 1_200, username: "RaceOne")
    await store.addUser(u2, rating: 1_200, username: "RaceTwo")
    _ = try await store.createMatch(Fixtures.input(u1, u2))

    await #expect(throws: MatchStoreError.activeMatchInProgress) {
      _ = try await store.deleteAccount(userId: u1, enqueueRevocation: true)
    }
    #expect(try await store.loadAccountProfile(userId: u1) != nil)
  }
}

extension PostgresSuite {
  @Suite(
    "Account Deletion, Outbox & Apple S2S Notifications on Postgres", .timeLimit(.minutes(1)))
  struct PostgresAccountDeletionTests {
    @Test(
      "Mid-match DELETE /v1/account forfeits debate, notifies opponent, scrubs Postgres rows, and displays Former Candidate"
    )
    func midMatchDeletionForfeitsAndScrubsPostgres() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      let keypair = try S2SRSAKeypair(kid: "del-kid-1")
      let cipher = try AppleTokenCipher(
        keyData: Data(SHA256.hash(data: Data("test-deletion-key".utf8))), keyVersion: 1)
      let revoker = StubRevoker(failFirst: 0)

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let appleConfig = AppleSignInConfig(
            bundleId: AppleSignInConfig.defaultBundleId,
            teamId: "TEAM123456",
            keyId: "KEY1234567",
            privateKey: ES256PrivateKey())
          let appleSignIn = AppleSignInService(
            store: store,
            cipher: cipher,
            config: appleConfig,
            clock: ContinuousClock(),
            fetchJWKS: { JWKS(keys: [keypair.jwk]) },
            exchangeCode: { _, _ in AppleTokenExchangeResponse(refreshToken: "unused") },
            logger: app.logger)
          var config = ConnectionConfig()
          config.introMs = 0
          config.revealMs = 0
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(),
            config: config,
            startsBackgroundWork: false,
            appleSignIn: appleSignIn,
            appleRevoker: revoker)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          let encrypted = try cipher.encrypt("apple-refresh-for-user1")
          let token1 = "del-token-1"
          let token2 = "del-token-2"
          let u1Result = try await runtime.store.signInWithApple(
            appleSub: "apple-sub-user1",
            encryptedRefreshToken: encrypted.ciphertext,
            tokenKeyVersion: encrypted.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash(token1),
            sessionLifetimeDays: 90)
          let u2Result = try await runtime.store.signInWithApple(
            appleSub: "apple-sub-user2",
            encryptedRefreshToken: encrypted.ciphertext,
            tokenKeyVersion: encrypted.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash(token2),
            sessionLifetimeDays: 90)
          let user1 = u1Result.userId
          let user2 = u2Result.userId

          _ = try await runtime.store.updateUsername(userId: user1, username: "DeletingOne")
          _ = try await runtime.store.updateUsername(userId: user2, username: "OpponentTwo")
          _ = try await runtime.store.updateConsent(
            userId: user1, version: GameWire.currentConsentVersion)
          _ = try await runtime.store.updateConsent(
            userId: user2, version: GameWire.currentConsentVersion)

          // Pair both players into an active match via RoomRegistry with live channels.
          let ch1 = FakeOutboundChannel()
          let ch2 = FakeOutboundChannel()
          let accepted1 = runtime.connections.start(userId: user1, channel: ch1) {
            _ = try? await ch1.waitForClose()
          }
          let accepted2 = runtime.connections.start(userId: user2, channel: ch2) {
            _ = try? await ch2.waitForClose()
          }
          #expect(accepted1 && accepted2)

          let room = try await runtime.registry.createRoom(
            schedule: Fixtures.schedule,
            playerOne: NewMatchPlayer(
              userId: user1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200,
              username: "DeletingOne"),
            playerTwo: NewMatchPlayer(
              userId: user2, bases: .uniform(.moderate), look: .vultureSenator, eloBefore: 1_200,
              username: "OpponentTwo"),
            looks: (.boarMagnate, .vultureSenator),
            channels: (ch1, ch2))

          // Consume matchFound on both channels.
          #expect(try await ch1.next("matchFound").type == "matchFound")
          #expect(try await ch2.next("matchFound").type == "matchFound")

          // Resolve turn 0 so match_turns records non-null p1_latency_ms and p2_latency_ms!
          let p1Pick: Ideology = .moderate
          let p2Pick: Ideology = .moderate
          await room.submitMove(seat: .playerOne, turnIndex: 0, ideology: p1Pick, clientSeq: 1)
          await room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: p2Pick, clientSeq: 1)

          // Wait until turnResolved reaches opponent (which guarantees turn 0 committed in Postgres).
          var sawResolved = false
          for _ in 0..<4 {
            let msg = try await ch2.next()
            if case .turnResolved = msg {
              sawResolved = true
              break
            }
          }
          #expect(sawResolved)

          let preTurnRow = try #require(
            try await sql.raw(
              """
              SELECT p1_latency_ms IS NOT NULL AS has_p1_lat,
                     p2_latency_ms IS NOT NULL AS has_p2_lat
              FROM match_turns
              WHERE match_id = \(bind: room.matchId) AND turn_index = 0
              """
            ).first())
          #expect(try preTurnRow.decode(column: "has_p1_lat", as: Bool.self) == true)
          #expect(try preTurnRow.decode(column: "has_p2_lat", as: Bool.self) == true)

          // Act: user1 calls DELETE /v1/account mid-match!
          try await app.testing().test(
            .DELETE, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .noContent)
            })

          // Opponent receives matchFinished (forfeitQuit, forfeitedBy: .opponent)!
          let finishedMsg = try await ch2.next("matchFinished")
          guard case .matchFinished(let finished) = finishedMsg else {
            Issue.record("Expected matchFinished for opponent, got \(finishedMsg)")
            return
          }
          #expect(finished.outcome == .youWon)
          #expect(finished.reason == .forfeitQuit)
          #expect(finished.forfeitedBy == .opponent)

          // Deleting user's live socket was closed with 4004 (unauthorized).
          #expect(try await ch1.waitForClose() == .unauthorized)

          // Inline Apple /auth/revoke succeeded and cleared apple_revocations.
          let revokeCalls = await revoker.calls
          #expect(revokeCalls.count == 1)
          #expect(revokeCalls.first?.refreshToken == "apple-refresh-for-user1")
          let revCount = try #require(
            try await sql.raw("SELECT count(*)::int AS c FROM apple_revocations").first()
          ).decode(column: "c", as: Int.self)
          #expect(revCount == 0)

          // Post-deletion Postgres proof:
          // 1. ZERO rows remain in users or user_sessions for user1.
          let userCount = try #require(
            try await sql.raw(
              "SELECT count(*)::int AS c FROM users WHERE id = \(bind: user1)"
            ).first()
          ).decode(column: "c", as: Int.self)
          #expect(userCount == 0)

          let sessionCount = try #require(
            try await sql.raw(
              "SELECT count(*)::int AS c FROM user_sessions WHERE user_id = \(bind: user1)"
            ).first()
          ).decode(column: "c", as: Int.self)
          #expect(sessionCount == 0)

          // 2. ZERO match_players rows hold user1's user_id; seat 1 has NULL look/bases/elo_before/elo_after.
          let linkedPlayers = try #require(
            try await sql.raw(
              "SELECT count(*)::int AS c FROM match_players WHERE user_id = \(bind: user1)"
            ).first()
          ).decode(column: "c", as: Int.self)
          #expect(linkedPlayers == 0)

          let seat1Row = try #require(
            try await sql.raw(
              """
              SELECT user_id IS NULL AS no_user,
                     is_active,
                     bases IS NULL AS no_bases,
                     look IS NULL AS no_look,
                     elo_before IS NULL AS no_elo_before,
                     elo_after IS NULL AS no_elo_after
              FROM match_players
              WHERE match_id = \(bind: room.matchId) AND seat = 1
              """
            ).first())
          #expect(try seat1Row.decode(column: "no_user", as: Bool.self) == true)
          #expect(try seat1Row.decode(column: "is_active", as: Bool.self) == false)
          #expect(try seat1Row.decode(column: "no_bases", as: Bool.self) == true)
          #expect(try seat1Row.decode(column: "no_look", as: Bool.self) == true)
          #expect(try seat1Row.decode(column: "no_elo_before", as: Bool.self) == true)
          #expect(try seat1Row.decode(column: "no_elo_after", as: Bool.self) == true)

          // 3. match_turns latency column for seat 1 is NULL, while seat 2 stays intact!
          let postTurnRow = try #require(
            try await sql.raw(
              """
              SELECT p1_latency_ms IS NULL AS p1_lat_null,
                     p2_latency_ms IS NOT NULL AS p2_lat_kept
              FROM match_turns
              WHERE match_id = \(bind: room.matchId) AND turn_index = 0
              """
            ).first())
          #expect(try postTurnRow.decode(column: "p1_lat_null", as: Bool.self) == true)
          #expect(try postTurnRow.decode(column: "p2_lat_kept", as: Bool.self) == true)

          // 4. Opponent's GET /v1/account lastMatch reads "Former Candidate" and opponentLook == nil.
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token2)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let profile = try WireJSON.makeDecoder().decode(
                AccountProfile.self, from: Data(buffer: res.body))
              #expect(profile.activeMatchId == nil)
              let last = try #require(profile.lastMatch)
              #expect(last.matchId == room.matchId)
              #expect(last.outcome == .youWon)
              #expect(last.reason == .forfeitQuit)
              #expect(last.forfeitedBy == .opponent)
              #expect(last.opponentUsername == "Former Candidate")
              #expect(last.opponentLook == nil)
            })
        })
    }

    @Test("Queued user DELETE /v1/account evicts ticket cleanly and never pairs")
    func queuedUserDeletionEvictsTicket() async throws {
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
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false,
            appleRevoker: StubRevoker())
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
          let token1 = "qdel-token-1"
          for (user, name) in [(user1, "QueueDelOne"), (user2, "QueueStayTwo")] {
            try await sql.raw(
              """
              INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                                 created_at, updated_at)
              VALUES (\(bind: user), \(bind: name), \(bind: Int16(GameWire.currentConsentVersion)),
                      now(), now(), now())
              """
            ).run()
          }
          try await sql.raw(
            """
            INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
            VALUES (\(bind: UUID()), \(bind: user1), \(bind: SessionTokenHasher.hash(token1)),
                    now(), now() + interval '90 days')
            """
          ).run()

          let ch1 = FakeOutboundChannel()
          await runtime.matchmaker.joinQueue(
            userId: user1, channel: ch1, join: .valid, clientSeq: 1)
          #expect(try await ch1.next("queueStatus").type == "queueStatus")

          try await app.testing().test(
            .DELETE, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token1)
            },
            afterResponse: { res async in
              #expect(res.status == .noContent)
            })

          #expect(try await ch1.next("queueLeft") == .queueLeft(QueueLeft(reason: .requested)))

          // A second player joining must NOT pair with the deleted user.
          let ch2 = FakeOutboundChannel()
          await runtime.matchmaker.joinQueue(
            userId: user2, channel: ch2, join: .valid, clientSeq: 1)
          #expect(try await ch2.next("queueStatus").type == "queueStatus")
          #expect(try await runtime.store.findActiveMatch(for: user2) == nil)
          await runtime.matchmaker.leaveQueue(userId: user2, connectionId: ch2.id)
        })
    }

    @Test(
      "Direct store.deleteAccount while active match remains throws activeMatchInProgress and rolls back"
    )
    func activeMatchRaceThrowsAndRollsBack() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let cipher = try AppleTokenCipher(
          keyData: Data(SHA256.hash(data: Data("race-test-key".utf8))), keyVersion: 1)
        let enc = try cipher.encrypt("race-refresh-token")

        let u1Res = try await store.signInWithApple(
          appleSub: "race-sub-1",
          encryptedRefreshToken: enc.ciphertext,
          tokenKeyVersion: enc.keyVersion,
          sessionTokenHash: SessionTokenHasher.hash("race-tok-1"),
          sessionLifetimeDays: 90)
        let u2Res = try await store.signInWithApple(
          appleSub: "race-sub-2",
          encryptedRefreshToken: enc.ciphertext,
          tokenKeyVersion: enc.keyVersion,
          sessionTokenHash: SessionTokenHasher.hash("race-tok-2"),
          sessionLifetimeDays: 90)

        _ = try await store.updateUsername(userId: u1Res.userId, username: "RaceAlpha")
        _ = try await store.updateUsername(userId: u2Res.userId, username: "RaceBeta")
        _ = try await store.updateConsent(
          userId: u1Res.userId, version: GameWire.currentConsentVersion)
        _ = try await store.updateConsent(
          userId: u2Res.userId, version: GameWire.currentConsentVersion)

        let created = try await store.createMatch(Fixtures.input(u1Res.userId, u2Res.userId))

        await #expect(throws: MatchStoreError.activeMatchInProgress) {
          _ = try await store.deleteAccount(userId: u1Res.userId, enqueueRevocation: true)
        }

        // Everything rolled back cleanly: user, session, active match_players, zero revocations.
        let userExists =
          try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: u1Res.userId)").first() != nil
        #expect(userExists)

        let revCount = try #require(
          try await sql.raw("SELECT count(*)::int AS c FROM apple_revocations").first()
        ).decode(column: "c", as: Int.self)
        #expect(revCount == 0)

        let activeSeat = try #require(
          try await sql.raw(
            """
            SELECT is_active, bases IS NOT NULL AS has_bases, look IS NOT NULL AS has_look
            FROM match_players
            WHERE match_id = \(bind: created.matchId) AND user_id = \(bind: u1Res.userId)
            """
          ).first())
        #expect(try activeSeat.decode(column: "is_active", as: Bool.self) == true)
        #expect(try activeSeat.decode(column: "has_bases", as: Bool.self) == true)
        #expect(try activeSeat.decode(column: "has_look", as: Bool.self) == true)
      }
    }

    @Test(
      "Outbox retries failed Apple /auth/revoke with backoff and deletes row on 200"
    )
    func outboxRetryAndClearOnPostgres() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      let cipher = try AppleTokenCipher(
        keyData: Data(SHA256.hash(data: Data("outbox-pg-key".utf8))), keyVersion: 1)
      let revoker = StubRevoker(failFirst: 1)

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let appleConfig = AppleSignInConfig(
            bundleId: AppleSignInConfig.defaultBundleId,
            teamId: "TEAM123456",
            keyId: "KEY1234567",
            privateKey: ES256PrivateKey())
          let appleSignIn = AppleSignInService(
            store: store,
            cipher: cipher,
            config: appleConfig,
            clock: ContinuousClock(),
            fetchJWKS: { JWKS(keys: []) },
            exchangeCode: { _, _ in AppleTokenExchangeResponse(refreshToken: "unused") },
            logger: app.logger)
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false,
            appleSignIn: appleSignIn, appleRevoker: revoker)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          let enc = try cipher.encrypt("outbox-refresh-secret")
          let token = "outbox-tok-1"
          _ = try await runtime.store.signInWithApple(
            appleSub: "outbox-sub-1",
            encryptedRefreshToken: enc.ciphertext,
            tokenKeyVersion: enc.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash(token),
            sessionLifetimeDays: 90)

          // First attempt runs inline during DELETE /v1/account and fails.
          try await app.testing().test(
            .DELETE, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: token)
            },
            afterResponse: { res async in
              #expect(res.status == .noContent)
            })

          #expect(await revoker.calls.count == 1)

          // Row remains in apple_revocations with attempts == 1 and next_attempt_at > now().
          let row = try #require(
            try await sql.raw(
              """
              SELECT attempts, (next_attempt_at > now()) AS is_future
              FROM apple_revocations
              """
            ).first())
          #expect(try row.decode(column: "attempts", as: Int.self) == 1)
          #expect(try row.decode(column: "is_future", as: Bool.self) == true)

          // While next_attempt_at is in the future, processing due rows does nothing.
          let outbox = try #require(runtime.revocationOutbox)
          await outbox.processDueRevocations()
          #expect(await revoker.calls.count == 1)

          // Fast-forward next_attempt_at in Postgres; second attempt succeeds and deletes the row!
          try await sql.raw(
            "UPDATE apple_revocations SET next_attempt_at = now() - interval '1 second'"
          ).run()
          await outbox.processDueRevocations()

          let calls = await revoker.calls
          #expect(calls.count == 2)
          #expect(calls[1].refreshToken == "outbox-refresh-secret")
          #expect(!calls[1].clientSecret.isEmpty)

          let remaining = try #require(
            try await sql.raw("SELECT count(*)::int AS c FROM apple_revocations").first()
          ).decode(column: "c", as: Int.self)
          #expect(remaining == 0)
        })
    }

    @Test(
      "POST /v1/apple/notifications rejects invalid JWTs, handles consent-revoked, account-deleted, and unknown events"
    )
    func appleServerToServerNotifications() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      let goodKey = try S2SRSAKeypair(kid: "s2s-good-kid")
      let rogueKey = try S2SRSAKeypair(kid: "s2s-good-kid")
      let cipher = try AppleTokenCipher(
        keyData: Data(SHA256.hash(data: Data("s2s-pg-key".utf8))), keyVersion: 1)
      let revoker = StubRevoker()

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let appleConfig = AppleSignInConfig(
            bundleId: AppleSignInConfig.defaultBundleId,
            teamId: "TEAM123456",
            keyId: "KEY1234567",
            privateKey: ES256PrivateKey())
          let appleSignIn = AppleSignInService(
            store: store,
            cipher: cipher,
            config: appleConfig,
            clock: ContinuousClock(),
            fetchJWKS: { JWKS(keys: [goodKey.jwk]) },
            exchangeCode: { _, _ in AppleTokenExchangeResponse(refreshToken: "unused") },
            logger: app.logger)
          var config = ConnectionConfig()
          config.introMs = 0
          config.revealMs = 0
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(),
            config: config,
            startsBackgroundWork: false,
            appleSignIn: appleSignIn,
            appleRevoker: revoker)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          func sendNotification(_ jwt: String) async throws -> HTTPResponseStatus {
            let body = try JSONEncoder().encode(["payload": jwt])
            var status: HTTPResponseStatus = .internalServerError
            try await app.testing().test(
              .POST, "v1/apple/notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = .init(data: body)
              },
              afterResponse: { res async in
                status = res.status
              })
            return status
          }

          // 1. Invalid signature, wrong aud, wrong iss -> 401!
          let badSig = try await rogueKey.signNotification(
            type: "consent-revoked", sub: "sub-any")
          #expect(try await sendNotification(badSig) == .unauthorized)

          let badAud = try await goodKey.signNotification(
            type: "consent-revoked", sub: "sub-any", aud: "com.wrong.bundle")
          #expect(try await sendNotification(badAud) == .unauthorized)

          let badIss = try await goodKey.signNotification(
            type: "consent-revoked", sub: "sub-any", iss: "https://evil.example.com")
          #expect(try await sendNotification(badIss) == .unauthorized)

          // 2. Valid consent-revoked: revokes ALL sessions + closes socket 4004, keeps user!
          let enc = try cipher.encrypt("s2s-refresh-token")
          let revokeSub = "apple-sub-consent-revoked"
          let revokeToken = "s2s-revoke-tok"
          let revokeUser = try await runtime.store.signInWithApple(
            appleSub: revokeSub,
            encryptedRefreshToken: enc.ciphertext,
            tokenKeyVersion: enc.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash(revokeToken),
            sessionLifetimeDays: 90)
          let revokeCh = FakeOutboundChannel()
          _ = runtime.connections.start(userId: revokeUser.userId, channel: revokeCh) {
            _ = try? await revokeCh.waitForClose()
          }

          let consentRevokedJWT = try await goodKey.signNotification(
            type: "consent-revoked", sub: revokeSub)
          #expect(try await sendNotification(consentRevokedJWT) == .ok)

          // Live socket closed with 4004, session revoked, user row STILL exists!
          #expect(try await revokeCh.waitForClose() == .unauthorized)
          #expect(try await runtime.store.authenticateSession(bearerToken: revokeToken) == nil)
          #expect(try await runtime.store.loadAccountProfile(userId: revokeUser.userId) != nil)

          // 3. Valid account-deleted: forfeits active match, scrubs & deletes user, NO /auth/revoke!
          let delSub = "apple-sub-s2s-deleted"
          let delUser = try await runtime.store.signInWithApple(
            appleSub: delSub,
            encryptedRefreshToken: enc.ciphertext,
            tokenKeyVersion: enc.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash("s2s-del-tok"),
            sessionLifetimeDays: 90)
          let oppUser = try await runtime.store.signInWithApple(
            appleSub: "apple-sub-s2s-opp",
            encryptedRefreshToken: enc.ciphertext,
            tokenKeyVersion: enc.keyVersion,
            sessionTokenHash: SessionTokenHasher.hash("s2s-opp-tok"),
            sessionLifetimeDays: 90)

          _ = try await runtime.store.updateUsername(userId: delUser.userId, username: "S2SQuitter")
          _ = try await runtime.store.updateUsername(userId: oppUser.userId, username: "S2SOpp")
          _ = try await runtime.store.updateConsent(
            userId: delUser.userId, version: GameWire.currentConsentVersion)
          _ = try await runtime.store.updateConsent(
            userId: oppUser.userId, version: GameWire.currentConsentVersion)

          let delCh = FakeOutboundChannel()
          let oppCh = FakeOutboundChannel()
          _ = runtime.connections.start(userId: delUser.userId, channel: delCh) {
            _ = try? await delCh.waitForClose()
          }
          _ = runtime.connections.start(userId: oppUser.userId, channel: oppCh) {
            _ = try? await oppCh.waitForClose()
          }

          _ = try await runtime.registry.createRoom(
            schedule: Fixtures.schedule,
            playerOne: NewMatchPlayer(
              userId: delUser.userId, bases: .uniform(.moderate), look: .boarMagnate,
              eloBefore: 1_200, username: "S2SQuitter"),
            playerTwo: NewMatchPlayer(
              userId: oppUser.userId, bases: .uniform(.moderate), look: .vultureSenator,
              eloBefore: 1_200, username: "S2SOpp"),
            looks: (.boarMagnate, .vultureSenator),
            channels: (delCh, oppCh))
          #expect(try await delCh.next("matchFound").type == "matchFound")
          #expect(try await oppCh.next("matchFound").type == "matchFound")

          let accountDeletedJWT = try await goodKey.signNotification(
            type: "account-deleted", sub: delSub)
          #expect(try await sendNotification(accountDeletedJWT) == .ok)

          // Opponent received matchFinished; deleted user's socket closed 4004; user row gone!
          guard case .matchFinished(let finished) = try await oppCh.next("matchFinished") else {
            Issue.record("Expected matchFinished for opponent after S2S account-deleted")
            return
          }
          #expect(finished.outcome == .youWon)
          #expect(finished.reason == .forfeitQuit)
          #expect(finished.forfeitedBy == .opponent)
          #expect(try await delCh.waitForClose() == .unauthorized)
          #expect(try await runtime.store.loadAccountProfile(userId: delUser.userId) == nil)

          // Crucially, NO revocation was enqueued or sent to /auth/revoke!
          #expect(await revoker.calls.isEmpty)
          let revRows = try #require(
            try await sql.raw("SELECT count(*)::int AS c FROM apple_revocations").first()
          ).decode(column: "c", as: Int.self)
          #expect(revRows == 0)

          // 4. Unknown sub and unknown event type return 200 OK cleanly.
          let unknownSubJWT = try await goodKey.signNotification(
            type: "account-deleted", sub: "apple-sub-never-existed")
          #expect(try await sendNotification(unknownSubJWT) == .ok)

          let unknownTypeJWT = try await goodKey.signNotification(
            type: "email-disabled", sub: "apple-sub-s2s-opp")
          #expect(try await sendNotification(unknownTypeJWT) == .ok)
        })
    }
  }
}
