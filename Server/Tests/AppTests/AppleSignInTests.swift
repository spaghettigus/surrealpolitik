import Crypto
import CryptoExtras
import Fluent
import FluentPostgresDriver
import Foundation
import GameWire
import JWT
import Logging
import Synchronization
import Testing
import Vapor
import VaporTesting

@testable import App

private struct RSAStubKeypair: Sendable {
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

  func signIdentityToken(
    sub: String = "001234.abcdef.5678",
    iss: String = AppleSignInConfig.appleIssuer,
    aud: String = AppleSignInConfig.defaultBundleId,
    nonce: String?,
    expiresAt: Date = Date().addingTimeInterval(300),
    headerKid: String? = nil
  ) async throws -> String {
    let payload = AppleIdentityToken(
      issuer: IssuerClaim(value: iss),
      audience: AudienceClaim(value: [aud]),
      expires: ExpirationClaim(value: expiresAt),
      issuedAt: IssuedAtClaim(value: Date()),
      subject: SubjectClaim(value: sub),
      nonceSupported: BoolClaim(value: true),
      nonce: nonce)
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

private actor StubAppleEndpoints {
  var jwks: JWKS
  var jwksFetchCount = 0
  var failJWKSFetch = false
  var refreshTokenToReturn: String? = "apple-refresh-token-secret"
  var lastClientSecret: String?
  var lastAuthCode: String?

  init(jwks: JWKS) {
    self.jwks = jwks
  }

  func setJWKS(_ jwks: JWKS) { self.jwks = jwks }
  func setFailJWKSFetch(_ fail: Bool) { self.failJWKSFetch = fail }
  func setRefreshToken(_ token: String?) { self.refreshTokenToReturn = token }

  func fetchJWKS() throws -> JWKS {
    jwksFetchCount += 1
    if failJWKSFetch { throw AppleSignInError.jwksUnavailable }
    return jwks
  }

  func exchangeCode(_ code: String, _ clientSecret: String) -> AppleTokenExchangeResponse {
    lastAuthCode = code
    lastClientSecret = clientSecret
    return AppleTokenExchangeResponse(refreshToken: refreshTokenToReturn)
  }
}

@Suite("AppleTokenCipher")
struct AppleTokenCipherTests {
  @Test("Encrypts and decrypts across rotated key versions")
  func rotatedKeyring() throws {
    let key1 = SymmetricKey(size: .bits256)
    let key2 = SymmetricKey(size: .bits256)

    let cipherV1 = try AppleTokenCipher(keys: [1: key1], activeKeyVersion: 1)
    let encryptedV1 = try cipherV1.encrypt("refresh-token-one")
    #expect(encryptedV1.keyVersion == 1)

    let cipherV2 = try AppleTokenCipher(keys: [1: key1, 2: key2], activeKeyVersion: 2)
    let encryptedV2 = try cipherV2.encrypt("refresh-token-two")
    #expect(encryptedV2.keyVersion == 2)

    #expect(
      try cipherV2.decrypt(encryptedV1.ciphertext, keyVersion: encryptedV1.keyVersion)
        == "refresh-token-one")
    #expect(
      try cipherV2.decrypt(encryptedV2.ciphertext, keyVersion: encryptedV2.keyVersion)
        == "refresh-token-two")
    #expect(throws: AppleTokenCipherError.unknownKeyVersion(99)) {
      _ = try cipherV2.decrypt(encryptedV1.ciphertext, keyVersion: 99)
    }
  }

  @Test("Production fails closed when SURREALPOLITIK_APPLE_TOKEN_KEY is missing")
  func productionFailsClosed() {
    #expect(throws: AppleTokenCipherError.missingKeyInProduction) {
      _ = try AppleTokenCipher.fromEnvironment(for: .production, get: { _ in nil })
    }
  }
}

@Suite("AppleSignInService")
struct AppleSignInServiceTests {
  private func makeFixture() throws -> (
    clock: TestClock,
    store: InMemoryMatchStore,
    cipher: AppleTokenCipher,
    es256Key: ES256PrivateKey,
    rsaKey: RSAStubKeypair,
    endpoints: StubAppleEndpoints,
    service: AppleSignInService<TestClock>
  ) {
    let clock = TestClock()
    let epoch = Date()
    let now: @Sendable () -> Date = {
      epoch.addingTimeInterval(Double(clock.now.offset.wholeMilliseconds) / 1_000)
    }
    let store = InMemoryMatchStore(now: now)
    let cipher = try AppleTokenCipher(keyData: Data(repeating: 0x42, count: 32), keyVersion: 1)
    let es256Key = ES256PrivateKey()
    let config = AppleSignInConfig(
      bundleId: AppleSignInConfig.defaultBundleId,
      teamId: "TEAM123456",
      keyId: "KEY1234567",
      privateKey: es256Key)
    let rsaKey = try RSAStubKeypair(kid: "apple-key-1")
    let endpoints = StubAppleEndpoints(jwks: JWKS(keys: [rsaKey.jwk]))
    let service = AppleSignInService(
      store: store,
      cipher: cipher,
      config: config,
      clock: clock,
      now: now,
      fetchJWKS: { try await endpoints.fetchJWKS() },
      exchangeCode: { code, secret in await endpoints.exchangeCode(code, secret) },
      logger: Logger(label: "apple-signin-tests"))
    return (clock, store, cipher, es256Key, rsaKey, endpoints, service)
  }

  @Test(
    "Valid sign-in issues session, encrypts refresh token, and mints verifiable ES256 client_secret"
  )
  func validSignIn() async throws {
    let f = try makeFixture()
    let challenge = try await f.service.issueChallenge()
    let token = try await f.rsaKey.signIdentityToken(
      sub: "apple-user-1", nonce: AppleSignInService<TestClock>.sha256Hex(challenge.nonce))

    let response = try await f.service.signIn(
      request: AppleSignInRequest(
        nonce: challenge.nonce, identityToken: token, authorizationCode: "auth-code-1"))

    #expect(!response.sessionToken.isEmpty)
    #expect(response.account.username == nil)
    #expect(response.account.consentVersion == nil)

    // Stored refresh token is encrypted and decrypts cleanly.
    let stored = try #require(
      await f.store.storedEncryptedRefreshToken(for: response.account.userId))
    #expect(stored.1 == 1)
    #expect(try f.cipher.decrypt(stored.0, keyVersion: stored.1) == "apple-refresh-token-secret")

    // Minted ES256 client_secret verifies against the public key.
    let secret = try #require(await f.endpoints.lastClientSecret)
    struct SecretClaims: JWTPayload {
      let iss: IssuerClaim
      let sub: SubjectClaim
      let aud: AudienceClaim
      let exp: ExpirationClaim
      func verify(using _: some JWTAlgorithm) throws { try exp.verifyNotExpired() }
    }
    let verifier = JWTKeyCollection()
    await verifier.add(ecdsa: f.es256Key.publicKey, kid: JWKIdentifier(string: "KEY1234567"))
    let claims = try await verifier.verify(secret, as: SecretClaims.self)
    #expect(claims.iss.value == "TEAM123456")
    #expect(claims.sub.value == AppleSignInConfig.defaultBundleId)
    #expect(claims.aud.value == [AppleSignInConfig.appleIssuer])

    // Re-signing in with the same apple_sub reuses the existing userId.
    let challenge2 = try await f.service.issueChallenge()
    let token2 = try await f.rsaKey.signIdentityToken(
      sub: "apple-user-1", nonce: AppleSignInService<TestClock>.sha256Hex(challenge2.nonce))
    let response2 = try await f.service.signIn(
      request: AppleSignInRequest(
        nonce: challenge2.nonce, identityToken: token2, authorizationCode: "auth-code-2"))
    #expect(response2.account.userId == response.account.userId)
  }

  @Test(
    "Rejects bad signature, wrong aud, wrong iss, expired token, missing nonce, wrong nonce, and reused nonce"
  )
  func rejectsInvalidCredentials() async throws {
    let f = try makeFixture()
    let otherKey = try RSAStubKeypair(kid: "apple-key-1")

    // Bad signature (signed with a different RSA key claiming the same kid)
    let c1 = try await f.service.issueChallenge()
    let badSig = try await otherKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(nonce: c1.nonce, identityToken: badSig, authorizationCode: "c"))
    }

    // Reused nonce (c1 was already consumed!)
    let goodForC1 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    await #expect(throws: AppleSignInError.expiredNonce) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c1.nonce, identityToken: goodForC1, authorizationCode: "c"))
    }

    // Wrong aud
    let c2 = try await f.service.issueChallenge()
    let wrongAud = try await f.rsaKey.signIdentityToken(
      aud: "com.evil.otherapp", nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c2.nonce, identityToken: wrongAud, authorizationCode: "c"))
    }

    // Wrong iss
    let c3 = try await f.service.issueChallenge()
    let wrongIss = try await f.rsaKey.signIdentityToken(
      iss: "https://evil.example.com", nonce: AppleSignInService<TestClock>.sha256Hex(c3.nonce))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c3.nonce, identityToken: wrongIss, authorizationCode: "c"))
    }

    // Expired token
    let c4 = try await f.service.issueChallenge()
    let expired = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c4.nonce),
      expiresAt: Date().addingTimeInterval(-60))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(nonce: c4.nonce, identityToken: expired, authorizationCode: "c")
      )
    }

    // Missing nonce claim
    let c5 = try await f.service.issueChallenge()
    let missingNonce = try await f.rsaKey.signIdentityToken(nonce: nil)
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c5.nonce, identityToken: missingNonce, authorizationCode: "c"))
    }

    // Wrong nonce claim
    let c6 = try await f.service.issueChallenge()
    let wrongNonce = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex("not-the-right-nonce"))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c6.nonce, identityToken: wrongNonce, authorizationCode: "c"))
    }

    // Expired nonce (advance past 5-minute nonce TTL)
    let c7 = try await f.service.issueChallenge()
    f.clock.advance(by: .seconds(301))
    let validForC7 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c7.nonce),
      expiresAt: Date().addingTimeInterval(600))
    await #expect(throws: AppleSignInError.expiredNonce) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c7.nonce, identityToken: validForC7, authorizationCode: "c"))
    }
  }

  @Test("Unknown kid triggers one rate-limited forced JWKS refetch and picks up key rotation")
  func keyRotationAndRateLimitedRefetch() async throws {
    let f = try makeFixture()

    // Warm the cache with apple-key-1.
    let c1 = try await f.service.issueChallenge()
    let t1 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    _ = try await f.service.signIn(
      request: AppleSignInRequest(nonce: c1.nonce, identityToken: t1, authorizationCode: "c1"))
    #expect(await f.endpoints.jwksFetchCount == 1)

    // Unknown kid while still not on server triggers 1 forced refetch (count -> 2).
    let rogueKey = try RSAStubKeypair(kid: "unknown-key")
    let c2 = try await f.service.issueChallenge()
    let t2 = try await rogueKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(nonce: c2.nonce, identityToken: t2, authorizationCode: "c2"))
    }
    #expect(await f.endpoints.jwksFetchCount == 2)

    // Another unknown kid within 60 seconds is rate-limited (count stays 2).
    let c3 = try await f.service.issueChallenge()
    let t3 = try await rogueKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c3.nonce))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(nonce: c3.nonce, identityToken: t3, authorizationCode: "c3"))
    }
    #expect(await f.endpoints.jwksFetchCount == 2)

    // Rotate Apple's JWKS to apple-key-2 and advance 61 seconds.
    let rotatedKey = try RSAStubKeypair(kid: "apple-key-2")
    await f.endpoints.setJWKS(JWKS(keys: [rotatedKey.jwk]))
    f.clock.advance(by: .seconds(61))

    let c4 = try await f.service.issueChallenge()
    let t4 = try await rotatedKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c4.nonce),
      expiresAt: Date().addingTimeInterval(600))
    let res = try await f.service.signIn(
      request: AppleSignInRequest(nonce: c4.nonce, identityToken: t4, authorizationCode: "c4"))
    #expect(!res.sessionToken.isEmpty)
    #expect(await f.endpoints.jwksFetchCount == 3)
  }

  @Test("Serves stale JWKS cache when refresh fails after 24-hour TTL")
  func staleJWKSFallback() async throws {
    let f = try makeFixture()

    let c1 = try await f.service.issueChallenge()
    let t1 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    _ = try await f.service.signIn(
      request: AppleSignInRequest(nonce: c1.nonce, identityToken: t1, authorizationCode: "c1"))
    #expect(await f.endpoints.jwksFetchCount == 1)

    // Advance past 24-hour TTL and fail the upstream JWKS fetch.
    f.clock.advance(by: .seconds(24 * 60 * 60 + 10))
    await f.endpoints.setFailJWKSFetch(true)

    let c2 = try await f.service.issueChallenge()
    let t2 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce),
      expiresAt: Date().addingTimeInterval(25 * 60 * 60))
    let res = try await f.service.signIn(
      request: AppleSignInRequest(nonce: c2.nonce, identityToken: t2, authorizationCode: "c2"))
    #expect(!res.sessionToken.isEmpty)
    #expect(await f.endpoints.jwksFetchCount == 2)
  }

  @Test("Missing refresh_token from Apple token exchange fails closed")
  func missingRefreshTokenFailsClosed() async throws {
    let f = try makeFixture()
    await f.endpoints.setRefreshToken(nil)

    let challenge = try await f.service.issueChallenge()
    let token = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(challenge.nonce))
    await #expect(throws: AppleSignInError.missingRefreshToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: challenge.nonce, identityToken: token, authorizationCode: "code"))
    }
  }

  @Test("90-day sliding session extends only when fewer than 89 days remain")
  func slidingSessionLifetime() async throws {
    let clock = TestClock()
    let epoch = Date(timeIntervalSince1970: 1_800_000_000)
    let store = InMemoryMatchStore(now: {
      epoch.addingTimeInterval(Double(clock.now.offset.wholeMilliseconds) / 1_000)
    })
    let userId = UUID()
    await store.addUser(userId, rating: 1_200)
    let initialExpiry = epoch.addingTimeInterval(90 * 86_400)
    await store.addSession(token: "tok-slide", userId: userId, expiresAt: initialExpiry)

    // 12 hours later (> 89 days remaining): does NOT slide.
    clock.advance(by: .seconds(12 * 3_600))
    #expect(try await store.authenticateSession(bearerToken: "tok-slide")?.userId == userId)
    #expect(await store.storedSessionExpiry(for: "tok-slide") == initialExpiry)

    // 36 hours after creation (< 89 days remaining): slides forward to now + 90 days!
    clock.advance(by: .seconds(24 * 3_600))
    #expect(try await store.authenticateSession(bearerToken: "tok-slide")?.userId == userId)
    let slidExpiry = try #require(await store.storedSessionExpiry(for: "tok-slide"))
    let expectedSlid = epoch.addingTimeInterval(36 * 3_600 + 90 * 86_400)
    #expect(abs(slidExpiry.timeIntervalSince(expectedSlid)) < 1)
  }
}

extension PostgresSuite {
  @Suite("Apple Sign-In & Sessions on Postgres")
  struct PostgresAppleSignInTests {
    @Test(
      "Raw session token is absent from Postgres, and expired/revoked tokens fail on HTTP and /v1/ws"
    )
    func rawTokenAbsentAndInvalidTokensRejected() async throws {
      let rsaKey = try RSAStubKeypair(kid: "pg-key-1")
      let endpoints = StubAppleEndpoints(jwks: JWKS(keys: [rsaKey.jwk]))
      let cipher = try AppleTokenCipher(keyData: Data(repeating: 0x11, count: 32), keyVersion: 1)
      let config = AppleSignInConfig(
        bundleId: AppleSignInConfig.defaultBundleId,
        teamId: "TEAMPG",
        keyId: "KEYPG",
        privateKey: ES256PrivateKey())

      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          let appleSignIn = AppleSignInService(
            store: store,
            cipher: cipher,
            config: config,
            clock: ContinuousClock(),
            fetchJWKS: { try await endpoints.fetchJWKS() },
            exchangeCode: { code, secret in await endpoints.exchangeCode(code, secret) },
            logger: app.logger)
          configure(
            app, store: store, clock: ContinuousClock(),
            startsBackgroundWork: false, appleSignIn: appleSignIn)
        },
        { app in
          try await migrateTestSchema(app)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          // 1. POST /v1/auth/apple/challenge
          var challengeNonce = ""
          try await app.testing().test(.POST, "v1/auth/apple/challenge") { res async throws in
            #expect(res.status == .ok)
            let body = try WireJSON.makeDecoder().decode(
              AuthChallengeResponse.self, from: Data(buffer: res.body))
            challengeNonce = body.nonce
          }

          // 2. POST /v1/auth/apple
          let identityToken = try await rsaKey.signIdentityToken(
            sub: "pg-apple-sub",
            nonce: AppleSignInService<ContinuousClock>.sha256Hex(challengeNonce))
          let reqData = try WireJSON.makeEncoder().encode(
            AppleSignInRequest(
              nonce: challengeNonce, identityToken: identityToken, authorizationCode: "pg-code"))

          var sessionToken = ""
          try await app.testing().test(
            .POST, "v1/auth/apple",
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: reqData)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let body = try WireJSON.makeDecoder().decode(
                AuthSessionResponse.self, from: Data(buffer: res.body))
              sessionToken = body.sessionToken
              #expect(body.account.username == nil)
            })

          // 3. Raw session token is absent from user_sessions; only 32-byte SHA-256 digest is stored.
          let rawCheck = try await sql.raw(
            "SELECT count(*) AS n FROM user_sessions WHERE token_hash = \(bind: Data(sessionToken.utf8))"
          ).first()
          #expect(try #require(rawCheck).decode(column: "n", as: Int.self) == 0)

          let hashCheck = try await sql.raw(
            "SELECT count(*) AS n FROM user_sessions WHERE token_hash = \(bind: SessionTokenHasher.hash(sessionToken))"
          ).first()
          #expect(try #require(hashCheck).decode(column: "n", as: Int.self) == 1)

          // 4. Valid token succeeds on GET /v1/account.
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: sessionToken)
            },
            afterResponse: { res async in
              #expect(res.status == .ok)
            })

          // 5. Revoked token fails on both HTTP and /v1/ws.
          try await sql.raw(
            "UPDATE user_sessions SET revoked_at = now() WHERE token_hash = \(bind: SessionTokenHasher.hash(sessionToken))"
          ).run()
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: sessionToken)
            },
            afterResponse: { res async throws in
              #expect(res.status == .unauthorized)
              let err = try WireJSON.makeDecoder().decode(
                HTTPErrorResponse.self, from: Data(buffer: res.body))
              #expect(err.code == .unauthorized)
            })
          try await app.testing().test(
            .GET, "v1/ws",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: sessionToken)
            },
            afterResponse: { res async in
              #expect(res.status == .unauthorized)
            })

          // 6. Expired token fails on both HTTP and /v1/ws.
          let expiredToken = "expired-session-token"
          let userRow = try #require(
            try await sql.raw("SELECT id FROM users WHERE apple_sub = 'pg-apple-sub'").first())
          let userId = try userRow.decode(column: "id", as: UUID.self)
          try await sql.raw(
            """
            INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
            VALUES (\(bind: UUID()), \(bind: userId), \(bind: SessionTokenHasher.hash(expiredToken)),
                    now() - interval '2 days', now() - interval '1 hour')
            """
          ).run()
          try await app.testing().test(
            .GET, "v1/account",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: expiredToken)
            },
            afterResponse: { res async in
              #expect(res.status == .unauthorized)
            })
          try await app.testing().test(
            .GET, "v1/ws",
            beforeRequest: { req in
              req.headers.bearerAuthorization = .init(token: expiredToken)
            },
            afterResponse: { res async in
              #expect(res.status == .unauthorized)
            })
        })
    }
  }
}
