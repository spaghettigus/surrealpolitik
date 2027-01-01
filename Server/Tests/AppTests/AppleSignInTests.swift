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
  var jwksGate: WriteGate?
  var refreshTokenToReturn: String? = "apple-refresh-token-secret"
  var exchangeIDTokenToReturn: String?
  var exchangeErrorToThrow: (any Error)?
  var lastClientSecret: String?
  var lastAuthCode: String?

  init(jwks: JWKS) {
    self.jwks = jwks
  }

  func setJWKS(_ jwks: JWKS) { self.jwks = jwks }
  func setFailJWKSFetch(_ fail: Bool) { self.failJWKSFetch = fail }
  func setJWKSGate(_ gate: WriteGate?) { self.jwksGate = gate }
  func setRefreshToken(_ token: String?) { self.refreshTokenToReturn = token }
  func setExchangeIDToken(_ token: String?) { self.exchangeIDTokenToReturn = token }
  func setExchangeError(_ error: (any Error)?) { self.exchangeErrorToThrow = error }

  func fetchJWKS() async throws -> JWKS {
    jwksFetchCount += 1
    let gate = jwksGate
    if let gate {
      await gate.pass()
    }
    if failJWKSFetch { throw AppleSignInError.jwksUnavailable }
    return jwks
  }

  func exchangeCode(_ code: String, _ clientSecret: String) throws -> AppleTokenExchangeResponse {
    lastAuthCode = code
    lastClientSecret = clientSecret
    if let exchangeErrorToThrow {
      throw exchangeErrorToThrow
    }
    return AppleTokenExchangeResponse(
      refreshToken: refreshTokenToReturn, idToken: exchangeIDTokenToReturn)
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

  @Test("Production and staging fail closed when SURREALPOLITIK_APPLE_TOKEN_KEY is missing")
  func productionFailsClosed() {
    #expect(throws: AppleTokenCipherError.missingKeyInProduction) {
      _ = try AppleTokenCipher.fromEnvironment(for: .production, get: { _ in nil })
    }
    #expect(throws: AppleTokenCipherError.missingKeyInProduction) {
      _ = try AppleTokenCipher.fromEnvironment(for: .custom(name: "staging"), get: { _ in nil })
    }
  }

  @Test("fromEnvironment rotates activeKeyVersion and decrypts previous key versions")
  func fromEnvironmentKeyRotation() throws {
    let key1Data = Data((0..<32).map { UInt8($0 + 1) })
    let key2Data = Data((0..<32).map { UInt8($0 + 101) })
    let pepper = "prod-moderation-pepper-32-bytes-minimum!!"

    // Production fails closed if SURREALPOLITIK_MODERATION_PEPPER is missing.
    #expect(throws: AppleTokenCipherError.missingModerationPepperInProduction) {
      _ = try AppleTokenCipher.fromEnvironment(
        for: .production,
        get: { name in
          switch name {
          case "SURREALPOLITIK_APPLE_TOKEN_KEY": key1Data.base64EncodedString()
          default: nil
          }
        })
    }

    let v1Cipher = try AppleTokenCipher.fromEnvironment(
      for: .production,
      get: { name in
        switch name {
        case "SURREALPOLITIK_APPLE_TOKEN_KEY": key1Data.base64EncodedString()
        case "SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION": "1"
        case "SURREALPOLITIK_MODERATION_PEPPER": pepper
        default: nil
        }
      })
    let encryptedV1 = try v1Cipher.encrypt("historical-refresh-token")
    #expect(encryptedV1.keyVersion == 1)

    let rotatedCipher = try AppleTokenCipher.fromEnvironment(
      for: .production,
      get: { name in
        switch name {
        case "SURREALPOLITIK_APPLE_TOKEN_KEY": key2Data.base64EncodedString()
        case "SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION": "2"
        case "SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS": "1:\(key1Data.base64EncodedString())"
        case "SURREALPOLITIK_MODERATION_PEPPER": pepper
        default: nil
        }
      })
    #expect(rotatedCipher.activeKeyVersion == 2)
    #expect(
      try rotatedCipher.decrypt(encryptedV1.ciphertext, keyVersion: 1) == "historical-refresh-token"
    )
    // Subject HMAC stays identical even if v1 key is later retired because it uses the dedicated pepper.
    let v2OnlyCipher = try AppleTokenCipher.fromEnvironment(
      for: .production,
      get: { name in
        switch name {
        case "SURREALPOLITIK_APPLE_TOKEN_KEY": key2Data.base64EncodedString()
        case "SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION": "2"
        case "SURREALPOLITIK_MODERATION_PEPPER": pepper
        default: nil
        }
      })
    #expect(
      v1Cipher.subjectHMAC(for: "apple-sub-1") == v2OnlyCipher.subjectHMAC(for: "apple-sub-1"))
    let encryptedV2 = try rotatedCipher.encrypt("new-refresh-token")
    #expect(encryptedV2.keyVersion == 2)
    #expect(try rotatedCipher.decrypt(encryptedV2.ciphertext, keyVersion: 2) == "new-refresh-token")
  }
}

@Suite("AppleSignInConfig & Production Fail-Closed")
struct AppleSignInConfigTests {
  @Test("Production ignores spoofed JWKS, token URL, and bundle ID env overrides")
  func productionPinsAppleTrustRoot() throws {
    let pem = ES256PrivateKey().pemRepresentation
    let config = try AppleSignInConfig.fromEnvironment(
      for: .production,
      get: { name in
        switch name {
        case "SURREALPOLITIK_APPLE_TEAM_ID": "TEAMPROD01"
        case "SURREALPOLITIK_APPLE_KEY_ID": "KEYPROD001"
        case "SURREALPOLITIK_APPLE_PRIVATE_KEY": pem
        case "SURREALPOLITIK_APPLE_JWKS_URL": "http://evil.example.com/keys"
        case "SURREALPOLITIK_APPLE_TOKEN_URL": "http://evil.example.com/token"
        case "SURREALPOLITIK_APPLE_BUNDLE_ID": "com.evil.spoofed"
        default: nil
        }
      })
    #expect(config.jwksURL == AppleSignInConfig.defaultJWKSURL)
    #expect(config.tokenURL == AppleSignInConfig.defaultTokenURL)
    #expect(config.bundleId == AppleSignInConfig.defaultBundleId)
    #expect(config.jwksURL.scheme == "https")
    #expect(config.tokenURL.scheme == "https")
  }

  @Test(
    "Production configure fails closed without secrets, while migrate mode succeeds without them")
  func productionConfigureAndMigrate() async throws {
    let prodApp = try await Application.make(.production)
    do {
      #expect(throws: (any Error).self) {
        _ = try configure(prodApp, store: InMemoryMatchStore(), clock: ContinuousClock())
      }
      // Migrate mode (`startsBackgroundWork: false`) does not require Apple runtime secrets.
      let dbSettings = DatabaseSettings(
        endpoint: .unixDomainSocket(path: "/tmp/unused.sock"),
        user: "surrealpolitik", password: "secret", name: "surrealpolitik_prod")
      _ = try configure(prodApp, database: dbSettings, startsBackgroundWork: false)
      try await prodApp.asyncShutdown()
    } catch {
      try? await prodApp.asyncShutdown()
      throw error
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
      exchangeCode: { code, secret in try await endpoints.exchangeCode(code, secret) },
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
    "POST /v1/auth/apple/delete-suspended deletes a suspended account while preserving the ban, and /v1/apple/notifications guards invalid floods"
  )
  func suspendedAccountDeletionRouteAndAppleWebhookGuard() async throws {
    let f = try makeFixture()
    let sub = "apple-suspended-delete-sub"
    let c1 = try await f.service.issueChallenge()
    let idTok1 = try await f.rsaKey.signIdentityToken(
      sub: sub, nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    let signedIn = try await f.service.signIn(
      request: AppleSignInRequest(
        nonce: c1.nonce, identityToken: idTok1, authorizationCode: "auth-code-susp"))
    let userId = signedIn.account.userId

    // Suspend the user's subject HMAC.
    let hmac = f.cipher.subjectHMAC(for: sub)
    try await f.store.suspendSubject(subjectHMAC: hmac, reason: "Abuse", expiresAt: nil)

    try await withApp { app in
      try configure(app, store: f.store, clock: f.clock, appleSignIn: f.service, authRateLimit: 3)

      // 1. Suspended user calls POST /v1/auth/apple/delete-suspended with fresh challenge + Apple ID token -> 204!
      let c2 = try await f.service.issueChallenge()
      let idTok2 = try await f.rsaKey.signIdentityToken(
        sub: sub, nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce))
      let deleteBody = try WireJSON.makeEncoder().encode(
        AppleSignInRequest(nonce: c2.nonce, identityToken: idTok2, authorizationCode: ""))
      try await app.testing().test(
        .POST, "v1/auth/apple/delete-suspended",
        headers: ["Content-Type": "application/json"],
        body: ByteBuffer(data: deleteBody)
      ) { res async in
        #expect(res.status == .noContent)
      }
      // Account row is gone, yet suspension stays active against re-sign-in!
      #expect(try await f.store.loadAccountProfile(userId: userId) == nil)
      let c3 = try await f.service.issueChallenge()
      let idTok3 = try await f.rsaKey.signIdentityToken(
        sub: sub, nonce: AppleSignInService<TestClock>.sha256Hex(c3.nonce))
      let reSignInBody = try WireJSON.makeEncoder().encode(
        AppleSignInRequest(
          nonce: c3.nonce, identityToken: idTok3, authorizationCode: "auth-code-re"))
      try await app.testing().test(
        .POST, "v1/auth/apple",
        headers: ["Content-Type": "application/json"],
        body: ByteBuffer(data: reSignInBody)
      ) { res async throws in
        #expect(res.status == .forbidden)
        let err = try WireJSON.makeDecoder().decode(
          HTTPErrorResponse.self, from: Data(buffer: res.body))
        #expect(err.code == .accountSuspended)
      }

      // 2. /v1/apple/notifications blocks attacker IP after 120 invalid payloads with 429 before verification.
      let badWebhook = ByteBuffer(string: #"{"payload":"not.a.valid.jwt"}"#)
      for _ in 1...120 {
        try await app.testing().test(
          .POST, "v1/apple/notifications",
          headers: [
            "Content-Type": "application/json",
            "X-Forwarded-For": "198.51.100.55",
          ],
          body: badWebhook
        ) { res async in
          #expect(res.status == .unauthorized || res.status == .tooManyRequests)
        }
      }
      try await app.testing().test(
        .POST, "v1/apple/notifications",
        headers: [
          "Content-Type": "application/json",
          "X-Forwarded-For": "198.51.100.55",
        ],
        body: badWebhook
      ) { res async in
        #expect(res.status == .tooManyRequests)
      }
      // Genuine Apple IP is NOT starved by attacker IP.
      try await app.testing().test(
        .POST, "v1/apple/notifications",
        headers: [
          "Content-Type": "application/json",
          "X-Forwarded-For": "17.253.144.10",
        ],
        body: badWebhook
      ) { res async in
        #expect(res.status == .unauthorized)
      }
    }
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

  @Test("Concurrent requests with a newly rotated kid coalesce into a single JWKS fetch")
  func concurrentJWKSFetchCoalescing() async throws {
    let f = try makeFixture()

    // Warm the cache with apple-key-1.
    let c0 = try await f.service.issueChallenge()
    let t0 = try await f.rsaKey.signIdentityToken(
      nonce: AppleSignInService<TestClock>.sha256Hex(c0.nonce))
    _ = try await f.service.signIn(
      request: AppleSignInRequest(nonce: c0.nonce, identityToken: t0, authorizationCode: "c0"))
    #expect(await f.endpoints.jwksFetchCount == 1)

    // Rotate Apple's JWKS to apple-key-2 and gate the fetch so two concurrent requests collide.
    let rotatedKey = try RSAStubKeypair(kid: "apple-key-2")
    let gate = WriteGate()
    await f.endpoints.setJWKS(JWKS(keys: [rotatedKey.jwk]))
    await f.endpoints.setJWKSGate(gate)

    let c1 = try await f.service.issueChallenge()
    let c2 = try await f.service.issueChallenge()
    let t1 = try await rotatedKey.signIdentityToken(
      sub: "user-a", nonce: AppleSignInService<TestClock>.sha256Hex(c1.nonce))
    let t2 = try await rotatedKey.signIdentityToken(
      sub: "user-b", nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce))

    let req1 = Task {
      try await f.service.signIn(
        request: AppleSignInRequest(nonce: c1.nonce, identityToken: t1, authorizationCode: "a"))
    }
    let req2 = Task {
      try await f.service.signIn(
        request: AppleSignInRequest(nonce: c2.nonce, identityToken: t2, authorizationCode: "b"))
    }

    try await gate.waitForArrivals(1)
    // Let the second task enter resolveJWK and attach to inFlightJWKSFetch.
    try await Task.sleep(for: .milliseconds(20))
    await gate.open()

    let res1 = try await req1.value
    let res2 = try await req2.value
    #expect(!res1.sessionToken.isEmpty)
    #expect(!res2.sessionToken.isEmpty)
    // Total fetches: 1 initial + 1 coalesced rotation fetch = 2.
    #expect(await f.endpoints.jwksFetchCount == 2)
  }

  @Test("id_token subject mismatch from /auth/token fails closed")
  func exchangeIDTokenSubjectMismatchFailsClosed() async throws {
    let f = try makeFixture()
    let otherSubToken = try await f.rsaKey.signIdentityToken(
      sub: "different-apple-user", nonce: nil)
    await f.endpoints.setExchangeIDToken(otherSubToken)

    let challenge = try await f.service.issueChallenge()
    let identityToken = try await f.rsaKey.signIdentityToken(
      sub: "expected-apple-user",
      nonce: AppleSignInService<TestClock>.sha256Hex(challenge.nonce))

    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: challenge.nonce, identityToken: identityToken, authorizationCode: "code"))
    }
  }

  @Test("Rejects alg=none, alg=HS256, and non-RS256 JWK algorithm confusion")
  func rejectsAlgorithmConfusion() async throws {
    let f = try makeFixture()

    func base64URL(_ data: Data) -> String {
      data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    }

    // 1. alg: "none" with valid kid and empty signature
    let c1 = try await f.service.issueChallenge()
    let payload1 = Data(
      """
      {"iss":"https://appleid.apple.com","aud":"\(AppleSignInConfig.defaultBundleId)","sub":"u1",\
      "exp":\(Int(Date().addingTimeInterval(300).timeIntervalSince1970)),\
      "nonce":"\(AppleSignInService<TestClock>.sha256Hex(c1.nonce))"}
      """.utf8)
    let noneHeader = Data(#"{"alg":"none","typ":"JWT","kid":"apple-key-1"}"#.utf8)
    let algNoneToken = "\(base64URL(noneHeader)).\(base64URL(payload1))."
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c1.nonce, identityToken: algNoneToken, authorizationCode: "c"))
    }

    // 2. alg: "HS256" signed with HMAC using a 32+ byte secret
    let c2 = try await f.service.issueChallenge()
    let hs256Keys = JWTKeyCollection()
    await hs256Keys.add(
      hmac: "fake-hmac-secret-at-least-32-bytes-long!", digestAlgorithm: .sha256, kid: "apple-key-1"
    )
    let hsPayload = AppleIdentityToken(
      issuer: IssuerClaim(value: AppleSignInConfig.appleIssuer),
      audience: AudienceClaim(value: [AppleSignInConfig.defaultBundleId]),
      expires: ExpirationClaim(value: Date().addingTimeInterval(300)),
      issuedAt: IssuedAtClaim(value: Date()),
      subject: SubjectClaim(value: "u2"),
      nonceSupported: BoolClaim(value: true),
      nonce: AppleSignInService<TestClock>.sha256Hex(c2.nonce))
    let hs256Token = try await hs256Keys.sign(hsPayload, kid: "apple-key-1")
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c2.nonce, identityToken: hs256Token, authorizationCode: "c"))
    }

    // 3. Non-RS256 RSA JWK ("alg": "RS384" with valid RSA n/e) is rejected by jwk.algorithm == .rs256
    let rs384Raw = try _RSA.Signing.PrivateKey(keySize: .bits2048)
    let rs384Priv = try JWTKit.Insecure.RSA.PrivateKey(backing: rs384Raw)
    let rs384Primitives = try rs384Priv.publicKey.getKeyPrimitives()
    let rs384JWK = JWK.rsa(
      .rs384,
      identifier: JWKIdentifier(string: "rsa-rs384-1"),
      modulus: base64URL(rs384Primitives.modulus),
      exponent: base64URL(rs384Primitives.publicExponent))
    await f.endpoints.setJWKS(JWKS(keys: [rs384JWK]))
    f.clock.advance(by: .seconds(61))

    let c3 = try await f.service.issueChallenge()
    let rs384Keys = JWTKeyCollection()
    await rs384Keys.add(
      rsa: rs384Priv, digestAlgorithm: .sha256, kid: JWKIdentifier(string: "rsa-rs384-1"))
    let rs384Payload = AppleIdentityToken(
      issuer: IssuerClaim(value: AppleSignInConfig.appleIssuer),
      audience: AudienceClaim(value: [AppleSignInConfig.defaultBundleId]),
      expires: ExpirationClaim(value: Date().addingTimeInterval(300)),
      issuedAt: IssuedAtClaim(value: Date()),
      subject: SubjectClaim(value: "u3"),
      nonceSupported: BoolClaim(value: true),
      nonce: AppleSignInService<TestClock>.sha256Hex(c3.nonce))
    let rs384Token = try await rs384Keys.sign(
      rs384Payload, kid: JWKIdentifier(string: "rsa-rs384-1"))
    await #expect(throws: AppleSignInError.invalidToken) {
      _ = try await f.service.signIn(
        request: AppleSignInRequest(
          nonce: c3.nonce, identityToken: rs384Token, authorizationCode: "c"))
    }
  }

  @Test("Public auth routes return 429 on flood and 503 on upstream Apple outage")
  func rateLimitAndUpstream503() async throws {
    let f = try makeFixture()
    try await withApp(
      configure: { app in
        try configure(
          app, store: f.store, clock: f.clock, startsBackgroundWork: false,
          appleSignIn: f.service, authRateLimit: 3, authRateWindow: .seconds(60))
      },
      { app in
        // 1. Upstream 5xx outage maps to 503 internalError (not 401 invalidToken).
        await f.endpoints.setExchangeError(AppleSignInError.upstreamUnavailable)
        var nonce = ""
        try await app.testing().test(.POST, "v1/auth/apple/challenge") { res async throws in
          #expect(res.status == .ok)
          nonce = try WireJSON.makeDecoder().decode(
            AuthChallengeResponse.self, from: Data(buffer: res.body)
          ).nonce
        }
        let idToken = try await f.rsaKey.signIdentityToken(
          nonce: AppleSignInService<TestClock>.sha256Hex(nonce))
        let bodyData = try WireJSON.makeEncoder().encode(
          AppleSignInRequest(nonce: nonce, identityToken: idToken, authorizationCode: "code"))
        try await app.testing().test(
          .POST, "v1/auth/apple",
          beforeRequest: { req in
            req.headers.contentType = .json
            req.body = .init(data: bodyData)
          },
          afterResponse: { res async throws in
            #expect(res.status == .serviceUnavailable)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: res.body))
            #expect(err.code == .internalError)
          })

        // 2. Challenge endpoint has its own budget of 3 (1 used above + 2 more ok, 4th returns 429).
        try await app.testing().test(.POST, "v1/auth/apple/challenge") { res async in
          #expect(res.status == .ok)
        }
        try await app.testing().test(.POST, "v1/auth/apple/challenge") { res async in
          #expect(res.status == .ok)
        }
        try await app.testing().test(.POST, "v1/auth/apple/challenge") { res async in
          #expect(res.status == .tooManyRequests)
        }
        // Sign-in endpoint keeps its own independent budget (1 used above, so 2nd still hits serviceUnavailable, not 429).
        try await app.testing().test(
          .POST, "v1/auth/apple",
          beforeRequest: { req in
            req.headers.contentType = .json
            req.body = .init(data: bodyData)
          },
          afterResponse: { res async in
            #expect(res.status != .tooManyRequests)
          })
      })
  }

  @Test(
    "AuthRateLimiter keys on right-most valid IP in X-Forwarded-For and ignores invalid headers")
  func rateLimiterRightMostIPAndInvalidHeaders() async throws {
    let f = try makeFixture()
    try await withApp(
      configure: { app in
        try configure(
          app, store: f.store, clock: f.clock, startsBackgroundWork: false,
          appleSignIn: f.service, authRateLimit: 2, authRateWindow: .seconds(60))
      },
      { app in
        // Rotating spoofed left-side X-Forwarded-For entries must still throttle the right-most IP.
        for (attempt, spoofed) in ["10.0.0.1", "10.0.0.2", "10.0.0.3"].enumerated() {
          try await app.testing().test(
            .POST, "v1/auth/apple/challenge",
            beforeRequest: { req in
              req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "\(spoofed), 198.51.100.7")
            },
            afterResponse: { res async in
              let expected: HTTPStatus = attempt < 2 ? .ok : .tooManyRequests
              #expect(res.status == expected)
            })
        }

        // Invalid or oversized X-Forwarded-For values are ignored and fall back to remoteAddress/"unknown".
        let oversized = String(repeating: "a", count: 500)
        for (attempt, header) in ["not-an-ip", oversized, "198.51.100.7, garbage"].enumerated() {
          try await app.testing().test(
            .POST, "v1/auth/apple/challenge",
            beforeRequest: { req in
              req.headers.replaceOrAdd(name: "X-Forwarded-For", value: header)
            },
            afterResponse: { res async in
              let expected: HTTPStatus = attempt < 2 ? .ok : .tooManyRequests
              #expect(res.status == expected)
            })
        }
      })
  }

  @Test(
    "AuthRateLimiter isolates keys without global lockout, evicts oldest buckets, and normalizes IPv6 /64"
  )
  func rateLimiterBucketEvictionAndIPv6Prefix() async throws {
    let clock = TestClock()
    let limiter = AuthRateLimiter(
      limit: 2,
      window: .seconds(60),
      maxBuckets: 2,
      pruneInterval: .seconds(5),
      clock: clock)

    // IP1 exhausts its per-key budget (2); IP2 is unaffected (no shared global cap lockout).
    #expect(await limiter.allow(key: "198.51.100.1") == true)
    #expect(await limiter.allow(key: "198.51.100.1") == true)
    #expect(await limiter.allow(key: "198.51.100.1") == false)

    clock.advance(by: .seconds(1))
    #expect(await limiter.allow(key: "198.51.100.2") == true)
    #expect(await limiter.allow(key: "198.51.100.2") == true)
    #expect(await limiter.allow(key: "198.51.100.2") == false)

    // New legitimate IP3 at maxBuckets evicts the oldest bucket instead of being refused.
    clock.advance(by: .seconds(1))
    #expect(await limiter.allow(key: "198.51.100.3") == true)

    // IPv6 host rotation inside the same /64 normalizes to one shared prefix bucket.
    let v6a = AuthRateLimiter<TestClock>.normalizeBucketAddress("2001:db8:abcd:1234::1")
    let v6b = AuthRateLimiter<TestClock>.normalizeBucketAddress("2001:db8:abcd:1234:feed:beef::99")
    let v6other = AuthRateLimiter<TestClock>.normalizeBucketAddress("2001:db8:abcd:1235::1")
    #expect(v6a == "2001:db8:abcd:1234::/64")
    #expect(v6a == v6b)
    #expect(v6a != v6other)
    #expect(
      AuthRateLimiter<TestClock>.normalizeBucketAddress("::ffff:203.0.113.5") == "203.0.113.5")
  }

  @Test("Apple /auth/token 400 invalid_client maps to upstreamUnavailable (503)")
  func appleTokenInvalidClientMapsToUpstreamUnavailable() async throws {
    struct StubHTTPClient: Client {
      let eventLoop: any EventLoop
      let jwksBody: ByteBuffer
      let tokenStatus: HTTPResponseStatus
      let tokenBody: ByteBuffer

      func delegating(to eventLoop: any EventLoop) -> any Client {
        StubHTTPClient(
          eventLoop: eventLoop, jwksBody: jwksBody, tokenStatus: tokenStatus, tokenBody: tokenBody)
      }

      func send(_ request: ClientRequest) -> EventLoopFuture<ClientResponse> {
        if request.url.string.contains("/auth/keys") {
          return eventLoop.makeSucceededFuture(ClientResponse(status: .ok, body: jwksBody))
        }
        return eventLoop.makeSucceededFuture(
          ClientResponse(status: tokenStatus, body: tokenBody))
      }
    }

    let rsaKey = try RSAStubKeypair(kid: "apple-key-client")
    let jwksData = try JSONEncoder().encode(JWKS(keys: [rsaKey.jwk]))
    let clock = TestClock()
    let store = InMemoryMatchStore()
    let cipher = try AppleTokenCipher(keyData: Data(repeating: 0x33, count: 32), keyVersion: 1)
    let config = AppleSignInConfig(
      bundleId: AppleSignInConfig.defaultBundleId,
      teamId: "TEAM123456",
      keyId: "KEY1234567",
      privateKey: ES256PrivateKey())

    let app = try await Application.make(.testing)
    do {
      let stubClient = StubHTTPClient(
        eventLoop: app.eventLoopGroup.next(),
        jwksBody: ByteBuffer(data: jwksData),
        tokenStatus: .badRequest,
        tokenBody: ByteBuffer(string: #"{"error":"invalid_client"}"#))
      let service = AppleSignInService(
        store: store,
        cipher: cipher,
        config: config,
        clock: clock,
        client: stubClient,
        logger: app.logger)

      let challenge = try await service.issueChallenge()
      let idToken = try await rsaKey.signIdentityToken(
        nonce: AppleSignInService<TestClock>.sha256Hex(challenge.nonce))

      await #expect(throws: AppleSignInError.upstreamUnavailable) {
        _ = try await service.signIn(
          request: AppleSignInRequest(
            nonce: challenge.nonce, identityToken: idToken, authorizationCode: "auth-code"))
      }
      try await app.asyncShutdown()
    } catch {
      try? await app.asyncShutdown()
      throw error
    }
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
            exchangeCode: { code, secret in try await endpoints.exchangeCode(code, secret) },
            logger: app.logger)
          try configure(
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

    @Test("Postgres enforces nonce single-use, expires_at > now(), and purges expired nonces")
    func postgresNonceRulesAndPurge() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })

        // Single-use unexpired nonce
        let liveHash = Data(SHA256.hash(data: Data("pg-live-nonce".utf8)))
        _ = try await store.storeAuthNonce(hash: liveHash, ttlSeconds: 300)
        #expect(try await store.consumeAuthNonce(hash: liveHash) == true)
        #expect(try await store.consumeAuthNonce(hash: liveHash) == false)

        // Expired nonce cannot be consumed
        let expiredHash = Data(SHA256.hash(data: Data("pg-expired-nonce".utf8)))
        try await sql.raw(
          """
          INSERT INTO auth_nonces (nonce_hash, expires_at, created_at)
          VALUES (\(bind: expiredHash), now() - interval '10 seconds', now() - interval '6 minutes')
          """
        ).run()
        #expect(try await store.consumeAuthNonce(hash: expiredHash) == false)

        // Add one still-valid nonce alongside the expired one, then purge.
        let keepHash = Data(SHA256.hash(data: Data("pg-keep-nonce".utf8)))
        _ = try await store.storeAuthNonce(hash: keepHash, ttlSeconds: 300)
        let purged = try await store.purgeExpiredAuthNonces()
        #expect(purged == 1)

        let remainingRow = try #require(
          try await sql.raw("SELECT count(*) AS n FROM auth_nonces").first())
        #expect(try remainingRow.decode(column: "n", as: Int.self) == 1)
      }
    }

    @Test("Postgres slides 89/90-day sessions and upserts repeat Apple sign-in on apple_sub")
    func postgresSlidingSessionAndRepeatSignIn() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })

        // 1. Repeat Apple sign-in (ON CONFLICT) reuses userId and updates encrypted refresh token.
        let rawToken1 = "pg-slide-token-1"
        let first = try await store.signInWithApple(
          appleSub: "apple-repeat-sub",
          encryptedRefreshToken: Data([0x01, 0x02]),
          tokenKeyVersion: 1,
          sessionTokenHash: SessionTokenHasher.hash(rawToken1),
          sessionLifetimeDays: 90)
        let rawToken2 = "pg-slide-token-2"
        let second = try await store.signInWithApple(
          appleSub: "apple-repeat-sub",
          encryptedRefreshToken: Data([0x03, 0x04]),
          tokenKeyVersion: 2,
          sessionTokenHash: SessionTokenHasher.hash(rawToken2),
          sessionLifetimeDays: 90)
        #expect(second.userId == first.userId)
        let tokenRow = try #require(
          try await sql.raw(
            "SELECT apple_refresh_token_enc, apple_token_key_version FROM users WHERE id = \(bind: first.userId)"
          ).first())
        #expect(
          try tokenRow.decode(column: "apple_refresh_token_enc", as: Data.self)
            == Data([0x03, 0x04]))
        #expect(try tokenRow.decode(column: "apple_token_key_version", as: Int16.self) == 2)

        // 2. Session with > 89 days remaining does NOT slide.
        let hash1 = SessionTokenHasher.hash(rawToken1)
        let beforeNoSlide = try #require(
          try await sql.raw(
            "SELECT expires_at FROM user_sessions WHERE token_hash = \(bind: hash1)"
          ).first()
        ).decode(column: "expires_at", as: Date.self)
        #expect(try await store.authenticateSession(bearerToken: rawToken1)?.userId == first.userId)
        let afterNoSlide = try #require(
          try await sql.raw(
            "SELECT expires_at FROM user_sessions WHERE token_hash = \(bind: hash1)"
          ).first()
        ).decode(column: "expires_at", as: Date.self)
        #expect(abs(afterNoSlide.timeIntervalSince(beforeNoSlide)) < 0.01)

        // 3. Session with < 89 days remaining (88 days left) slides forward to ~90 days!
        try await sql.raw(
          """
          UPDATE user_sessions
          SET expires_at = now() + interval '88 days'
          WHERE token_hash = \(bind: hash1)
          """
        ).run()
        #expect(try await store.authenticateSession(bearerToken: rawToken1)?.userId == first.userId)
        let afterSlide = try #require(
          try await sql.raw(
            "SELECT expires_at FROM user_sessions WHERE token_hash = \(bind: hash1)"
          ).first()
        ).decode(column: "expires_at", as: Date.self)
        #expect(afterSlide.timeIntervalSinceNow > 89.5 * 86_400)
      }
    }
  }
}
