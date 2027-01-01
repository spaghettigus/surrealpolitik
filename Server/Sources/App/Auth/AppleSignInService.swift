import Crypto
import Foundation
import GameWire
import JWT
import Logging
import NIOCore
import Vapor

public enum AppleSignInError: Error, Equatable, Sendable {
  case expiredNonce
  case invalidToken
  case tokenExchangeFailed
  case upstreamUnavailable
  case missingRefreshToken
  case jwksUnavailable
  case configurationMissing(String)
  case accountSuspended
}

public struct AppleTokenExchangeResponse: Codable, Equatable, Sendable {
  public let refreshToken: String?
  public let idToken: String?

  public init(refreshToken: String?, idToken: String? = nil) {
    self.refreshToken = refreshToken
    self.idToken = idToken
  }

  private enum CodingKeys: String, CodingKey {
    case refreshToken = "refresh_token"
    case idToken = "id_token"
  }
}

public struct VerifiedAppleServerNotification: Equatable, Sendable {
  public let event: AppleServerNotificationEvent
  public let issuedAt: Date

  public init(event: AppleServerNotificationEvent, issuedAt: Date) {
    self.event = event
    self.issuedAt = issuedAt
  }
}

public struct AppleServerNotificationEvent: Codable, Equatable, Sendable {
  public let type: String
  public let sub: String
  public let eventTime: Int64?
  public let isPrivateEmail: Bool?

  public init(type: String, sub: String, eventTime: Int64? = nil, isPrivateEmail: Bool? = nil) {
    self.type = type
    self.sub = sub
    self.eventTime = eventTime
    self.isPrivateEmail = isPrivateEmail
  }

  /// Converts Apple's `event_time` (milliseconds or seconds since epoch) to a `Date`.
  public var eventDate: Date? {
    guard let eventTime, eventTime > 0 else { return nil }
    if eventTime > 10_000_000_000 {
      return Date(timeIntervalSince1970: Double(eventTime) / 1_000.0)
    }
    return Date(timeIntervalSince1970: Double(eventTime))
  }

  private enum CodingKeys: String, CodingKey {
    case type
    case sub
    case eventTime = "event_time"
    case isPrivateEmail = "is_private_email"
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    type = try container.decode(String.self, forKey: .type)
    sub = try container.decode(String.self, forKey: .sub)
    if let intTime = try? container.decodeIfPresent(Int64.self, forKey: .eventTime) {
      eventTime = intTime
    } else if let strTime = try? container.decodeIfPresent(String.self, forKey: .eventTime),
      let parsed = Int64(strTime)
    {
      eventTime = parsed
    } else {
      eventTime = nil
    }
    if let boolVal = try? container.decodeIfPresent(Bool.self, forKey: .isPrivateEmail) {
      isPrivateEmail = boolVal
    } else if let strVal = try? container.decodeIfPresent(String.self, forKey: .isPrivateEmail) {
      isPrivateEmail = (strVal.lowercased() == "true")
    } else {
      isPrivateEmail = nil
    }
  }
}

public struct AppleSignInConfig: Sendable {
  public static let defaultBundleId = "com.surrealdente.surrealpolitik"
  public static let appleIssuer = "https://appleid.apple.com"
  public static let defaultJWKSURL: URI = "https://appleid.apple.com/auth/keys"
  public static let defaultTokenURL: URI = "https://appleid.apple.com/auth/token"
  public static let defaultRevokeURL: URI = "https://appleid.apple.com/auth/revoke"

  public let bundleId: String
  public let teamId: String
  public let keyId: String
  public let privateKey: ES256PrivateKey
  public let jwksURL: URI
  public let tokenURL: URI
  public let revokeURL: URI

  public init(
    bundleId: String = defaultBundleId,
    teamId: String,
    keyId: String,
    privateKey: ES256PrivateKey,
    jwksURL: URI = defaultJWKSURL,
    tokenURL: URI = defaultTokenURL,
    revokeURL: URI = defaultRevokeURL
  ) {
    self.bundleId = bundleId
    self.teamId = teamId
    self.keyId = keyId
    self.privateKey = privateKey
    self.jwksURL = jwksURL
    self.tokenURL = tokenURL
    self.revokeURL = revokeURL
  }

  public static func fromEnvironment(
    for environment: Environment,
    get: (String) -> String? = { Environment.get($0) }
  ) throws -> AppleSignInConfig {
    let isDevOrTest = environment == .development || environment == .testing
    let teamId = nonEmpty(get("SURREALPOLITIK_APPLE_TEAM_ID"))
    let keyId = nonEmpty(get("SURREALPOLITIK_APPLE_KEY_ID"))
    let rawPEM = nonEmpty(get("SURREALPOLITIK_APPLE_PRIVATE_KEY"))

    if !isDevOrTest {
      guard let teamId else {
        throw AppleSignInError.configurationMissing("SURREALPOLITIK_APPLE_TEAM_ID")
      }
      guard let keyId else {
        throw AppleSignInError.configurationMissing("SURREALPOLITIK_APPLE_KEY_ID")
      }
      guard let rawPEM else {
        throw AppleSignInError.configurationMissing("SURREALPOLITIK_APPLE_PRIVATE_KEY")
      }
      let normalizedPEM = rawPEM.replacingOccurrences(of: "\\n", with: "\n")
      let privateKey = try ES256PrivateKey(pem: normalizedPEM)
      // Non-dev/test environments ignore URL and bundle overrides and pin Apple's HTTPS endpoints.
      return AppleSignInConfig(
        bundleId: Self.defaultBundleId, teamId: teamId, keyId: keyId, privateKey: privateKey,
        jwksURL: Self.defaultJWKSURL, tokenURL: Self.defaultTokenURL,
        revokeURL: Self.defaultRevokeURL)
    }

    let bundleId =
      nonEmpty(get("SURREALPOLITIK_APPLE_BUNDLE_ID")) ?? Self.defaultBundleId
    let jwksURL =
      nonEmpty(get("SURREALPOLITIK_APPLE_JWKS_URL")).map { URI(string: $0) }
      ?? Self.defaultJWKSURL
    let tokenURL =
      nonEmpty(get("SURREALPOLITIK_APPLE_TOKEN_URL")).map { URI(string: $0) }
      ?? Self.defaultTokenURL
    let revokeURL =
      nonEmpty(get("SURREALPOLITIK_APPLE_REVOKE_URL")).map { URI(string: $0) }
      ?? Self.defaultRevokeURL

    let privateKey: ES256PrivateKey
    if let rawPEM {
      let normalizedPEM = rawPEM.replacingOccurrences(of: "\\n", with: "\n")
      privateKey = try ES256PrivateKey(pem: normalizedPEM)
    } else {
      privateKey = ES256PrivateKey()
    }
    return AppleSignInConfig(
      bundleId: bundleId,
      teamId: teamId ?? "DEVTEAM000",
      keyId: keyId ?? "DEVKEY0000",
      privateKey: privateKey,
      jwksURL: jwksURL,
      tokenURL: tokenURL,
      revokeURL: revokeURL)
  }

  private static func nonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty
    else { return nil }
    return trimmed
  }
}

/// Handles Sign in with Apple challenges, identity token verification, JWKS caching,
/// ES256 client-secret minting, authorization code exchange, and session issuance.
public actor AppleSignInService<C: Clock> where C.Duration == Duration {
  public static var nonceTTLSeconds: Int { 300 }
  public static var sessionLifetimeDays: Int { 90 }
  public static var jwksTTL: Duration { .seconds(24 * 60 * 60) }
  public static var forcedRefetchCooldown: Duration { .seconds(60) }
  public static var noncePurgeInterval: Duration { .seconds(60) }
  public static var appleRequestTimeout: TimeAmount { .seconds(10) }
  public static var clientSecretTTLSeconds: TimeInterval { 300 }

  private struct ClientSecretPayload: JWTPayload {
    let iss: IssuerClaim
    let iat: IssuedAtClaim
    let exp: ExpirationClaim
    let aud: AudienceClaim
    let sub: SubjectClaim

    func verify(using _: some JWTAlgorithm) throws {
      try exp.verifyNotExpired()
    }
  }

  private struct TokenExchangeForm: Content {
    let clientId: String
    let clientSecret: String
    let code: String
    let grantType: String

    private enum CodingKeys: String, CodingKey {
      case clientId = "client_id"
      case clientSecret = "client_secret"
      case code
      case grantType = "grant_type"
    }
  }

  private struct TokenExchangeErrorBody: Decodable {
    let error: String?
  }

  private struct ServerNotificationPayload: JWTPayload {
    let iss: IssuerClaim
    let aud: AudienceClaim
    let iat: IssuedAtClaim
    let exp: ExpirationClaim?
    let jti: String?
    let events: AppleServerNotificationEvent

    private enum CodingKeys: String, CodingKey {
      case iss
      case aud
      case iat
      case exp
      case jti
      case events
    }

    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      iss = try container.decode(IssuerClaim.self, forKey: .iss)
      aud = try container.decode(AudienceClaim.self, forKey: .aud)
      iat = try container.decode(IssuedAtClaim.self, forKey: .iat)
      exp = try container.decodeIfPresent(ExpirationClaim.self, forKey: .exp)
      jti = try container.decodeIfPresent(String.self, forKey: .jti)
      if let rawJSON = try? container.decode(String.self, forKey: .events) {
        events = try JSONDecoder().decode(
          AppleServerNotificationEvent.self, from: Data(rawJSON.utf8))
      } else {
        events = try container.decode(AppleServerNotificationEvent.self, forKey: .events)
      }
    }

    func verify(using _: some JWTAlgorithm) throws {
      // Time bounds are checked against the injected `now()` clock in `verifyServerNotification`.
    }
  }

  public static var maxNotificationAgeSeconds: TimeInterval { 86_400 }
  public static var maxNotificationFutureSkewSeconds: TimeInterval { 300 }

  private let store: any MatchStore
  public nonisolated let cipher: AppleTokenCipher
  public nonisolated let config: AppleSignInConfig
  private let clock: C
  private let now: @Sendable () -> Date
  private let fetchJWKS: @Sendable () async throws -> JWKS
  private let exchangeCode:
    @Sendable (_ authorizationCode: String, _ clientSecret: String) async throws ->
      AppleTokenExchangeResponse
  private let logger: Logger

  private var cachedJWKS: JWKS?
  private var cachedAt: C.Instant?
  private var lastForcedRefetchAt: C.Instant?
  private var lastForcedRefetchFailed = false
  private var lastFailedRefreshAt: C.Instant?
  private var lastNoncePurgeAt: C.Instant?
  private var inFlightJWKSFetch: Task<JWKS, any Error>?

  public init(
    store: any MatchStore,
    cipher: AppleTokenCipher,
    config: AppleSignInConfig,
    clock: C,
    now: @escaping @Sendable () -> Date = { Date() },
    fetchJWKS: @escaping @Sendable () async throws -> JWKS,
    exchangeCode:
      @escaping @Sendable (_ authorizationCode: String, _ clientSecret: String) async throws ->
      AppleTokenExchangeResponse,
    logger: Logger
  ) {
    self.store = store
    self.cipher = cipher
    self.config = config
    self.clock = clock
    self.now = now
    self.fetchJWKS = fetchJWKS
    self.exchangeCode = exchangeCode
    self.logger = logger
  }

  public init(
    store: any MatchStore,
    cipher: AppleTokenCipher,
    config: AppleSignInConfig,
    clock: C,
    client: any Client,
    logger: Logger
  ) {
    let jwksURL = config.jwksURL
    let tokenURL = config.tokenURL
    let bundleId = config.bundleId
    let timeout = Self.appleRequestTimeout
    self.init(
      store: store,
      cipher: cipher,
      config: config,
      clock: clock,
      fetchJWKS: {
        let response = try await client.get(jwksURL) { req in
          req.timeout = timeout
        }
        guard response.status == .ok, let body = response.body else {
          logger.warning("Apple JWKS fetch returned HTTP \(response.status.code)")
          throw AppleSignInError.jwksUnavailable
        }
        return try JSONDecoder().decode(JWKS.self, from: Data(buffer: body))
      },
      exchangeCode: { authorizationCode, clientSecret in
        let response: ClientResponse
        do {
          response = try await client.post(tokenURL) { req in
            req.timeout = timeout
            try req.content.encode(
              TokenExchangeForm(
                clientId: bundleId,
                clientSecret: clientSecret,
                code: authorizationCode,
                grantType: "authorization_code"
              ),
              as: .urlEncodedForm
            )
          }
        } catch {
          logger.warning("Apple /auth/token transport error: \(String(reflecting: error))")
          throw AppleSignInError.upstreamUnavailable
        }
        guard response.status == .ok, let body = response.body else {
          let errorCode = response.body.flatMap { buffer in
            (try? JSONDecoder().decode(TokenExchangeErrorBody.self, from: Data(buffer: buffer)))?
              .error
          }
          if let errorCode {
            logger.warning(
              "Apple /auth/token returned HTTP \(response.status.code) (error=\(errorCode))")
          } else {
            logger.warning("Apple /auth/token returned HTTP \(response.status.code)")
          }
          if response.status.code >= 500 || errorCode == "invalid_client" {
            throw AppleSignInError.upstreamUnavailable
          }
          throw AppleSignInError.tokenExchangeFailed
        }
        return try JSONDecoder().decode(
          AppleTokenExchangeResponse.self, from: Data(buffer: body))
      },
      logger: logger
    )
  }

  // MARK: - Challenge

  public func issueChallenge() async throws -> AuthChallengeResponse {
    let currentInstant = clock.now
    if lastNoncePurgeAt == nil
      || lastNoncePurgeAt!.duration(to: currentInstant) >= Self.noncePurgeInterval
    {
      lastNoncePurgeAt = currentInstant
      do {
        _ = try await store.purgeExpiredAuthNonces()
        _ = try await store.purgeExpiredSessions()
      } catch {
        logger.warning("Opportunistic auth purge failed: \(String(reflecting: error))")
      }
    }
    let nonce = Self.generateOpaqueToken()
    let hash = Data(SHA256.hash(data: Data(nonce.utf8)))
    let expiresAt = try await store.storeAuthNonce(hash: hash, ttlSeconds: Self.nonceTTLSeconds)
    return AuthChallengeResponse(nonce: nonce, expiresAt: expiresAt)
  }

  // MARK: - Sign In

  public func signIn(request: AppleSignInRequest) async throws -> AuthSessionResponse {
    // Step 1: Consume the server-issued nonce atomically before any external calls.
    let nonceHash = Data(SHA256.hash(data: Data(request.nonce.utf8)))
    let consumed = try await store.consumeAuthNonce(hash: nonceHash)
    guard consumed else {
      throw AppleSignInError.expiredNonce
    }

    // Step 2 & 3: Verify RS256 identity token signature against the matched JWKS key,
    // checking iss, aud, and exp. Algorithm always comes from the matched key.
    let kid = try Self.extractKeyIdentifier(from: request.identityToken)
    let jwk = try await resolveJWK(kid: kid)
    let identityToken = try await verifyIdentityToken(
      request.identityToken, kid: kid, jwk: jwk)

    // Step 4: Verify the nonce claim matches lowercase hex SHA-256(request.nonce) in constant time.
    guard let tokenNonce = identityToken.nonce, !tokenNonce.isEmpty else {
      throw AppleSignInError.invalidToken
    }
    let expectedNonce = Self.sha256Hex(request.nonce)
    guard Self.constantTimeEquals(tokenNonce, expectedNonce) else {
      throw AppleSignInError.invalidToken
    }

    // Step 4b: Reject suspended Apple subjects BEFORE minting a client secret or session.
    let subjectHMAC = cipher.subjectHMAC(for: identityToken.subject.value)
    if try await store.isSubjectSuspended(subjectHMAC: subjectHMAC) {
      throw AppleSignInError.accountSuspended
    }

    // Step 5: Mint a short-lived ES256 client_secret and exchange the authorization code.
    let clientSecret = try await mintClientSecret()
    let exchange: AppleTokenExchangeResponse
    do {
      exchange = try await exchangeCode(request.authorizationCode, clientSecret)
    } catch let error as AppleSignInError {
      throw error
    } catch {
      logger.warning("Apple token exchange failed: \(String(reflecting: error))")
      throw AppleSignInError.tokenExchangeFailed
    }
    guard let refreshToken = exchange.refreshToken, !refreshToken.isEmpty else {
      throw AppleSignInError.missingRefreshToken
    }
    if let exchangeIDToken = exchange.idToken {
      let exchangeKid = try Self.extractKeyIdentifier(from: exchangeIDToken)
      let exchangeJWK = try await resolveJWK(kid: exchangeKid)
      let verifiedExchangeToken = try await verifyIdentityToken(
        exchangeIDToken, kid: exchangeKid, jwk: exchangeJWK)
      guard verifiedExchangeToken.subject.value == identityToken.subject.value else {
        throw AppleSignInError.invalidToken
      }
    }

    // Step 6: Encrypt refresh token, upsert user on apple_sub, and create a 90-day session.
    let encrypted = try cipher.encrypt(refreshToken)
    let rawSessionToken = Self.generateOpaqueToken()
    let sessionHash = SessionTokenHasher.hash(rawSessionToken)
    let result: AppleSignInResult
    do {
      result = try await store.signInWithApple(
        appleSub: identityToken.subject.value,
        appleSubHMAC: subjectHMAC,
        encryptedRefreshToken: encrypted.ciphertext,
        tokenKeyVersion: encrypted.keyVersion,
        sessionTokenHash: sessionHash,
        sessionLifetimeDays: Self.sessionLifetimeDays)
    } catch MatchStoreError.accountSuspended {
      throw AppleSignInError.accountSuspended
    }
    guard let profile = try await store.loadAccountProfile(userId: result.userId) else {
      throw MatchStoreError.accountNotFound
    }
    return AuthSessionResponse(
      sessionToken: rawSessionToken, expiresAt: result.expiresAt, account: profile)
  }

  /// Verifies fresh Sign in with Apple identity proof specifically for the deletion-only path
  /// (`POST /v1/auth/apple/delete-suspended`) so a suspended user can still delete their account
  /// and personal data per App Store Guideline 5.1.1(v) while their `user_suspensions` ban persists.
  public func verifyIdentityForSuspendedDeletion(request: AppleSignInRequest) async throws -> UUID?
  {
    let nonceHash = Data(SHA256.hash(data: Data(request.nonce.utf8)))
    let consumed = try await store.consumeAuthNonce(hash: nonceHash)
    guard consumed else {
      throw AppleSignInError.expiredNonce
    }
    let kid = try Self.extractKeyIdentifier(from: request.identityToken)
    let jwk = try await resolveJWK(kid: kid)
    let identityToken = try await verifyIdentityToken(request.identityToken, kid: kid, jwk: jwk)
    guard let tokenNonce = identityToken.nonce, !tokenNonce.isEmpty else {
      throw AppleSignInError.invalidToken
    }
    let expectedNonce = Self.sha256Hex(request.nonce)
    guard Self.constantTimeEquals(tokenNonce, expectedNonce) else {
      throw AppleSignInError.invalidToken
    }
    return try await store.findUserId(byAppleSub: identityToken.subject.value)
  }

  /// Mints a 5-minute ES256 `client_secret` JWT for Apple's REST endpoints.
  public func mintClientSecret() async throws -> String {
    let issuedAt = now()
    let expiresAt = issuedAt.addingTimeInterval(Self.clientSecretTTLSeconds)
    let payload = ClientSecretPayload(
      iss: IssuerClaim(value: config.teamId),
      iat: IssuedAtClaim(value: issuedAt),
      exp: ExpirationClaim(value: expiresAt),
      aud: AudienceClaim(value: [AppleSignInConfig.appleIssuer]),
      sub: SubjectClaim(value: config.bundleId))
    let keys = JWTKeyCollection()
    await keys.add(ecdsa: config.privateKey, kid: JWKIdentifier(string: config.keyId))
    return try await keys.sign(payload, kid: JWKIdentifier(string: config.keyId))
  }

  /// Verifies an Apple Server-to-Server notification JWT against the cached RS256 JWKS,
  /// validates `iss`, `aud`, `exp`, and `iat` freshness against the injected clock, and decodes
  /// `events` whether encoded as a JSON string or nested JSON object.
  public func verifyServerNotification(
    _ signedPayload: String
  ) async throws -> VerifiedAppleServerNotification {
    let kid = try Self.extractKeyIdentifier(from: signedPayload)
    let jwk = try await resolveJWK(kid: kid)

    guard jwk.keyType == .rsa,
      jwk.algorithm == .rs256,
      let modulus = jwk.modulus,
      let exponent = jwk.exponent
    else {
      throw AppleSignInError.invalidToken
    }

    let publicKey: JWTKit.Insecure.RSA.PublicKey
    do {
      publicKey = try JWTKit.Insecure.RSA.PublicKey(modulus: modulus, exponent: exponent)
    } catch {
      throw AppleSignInError.invalidToken
    }

    let keys = JWTKeyCollection()
    let keyId = JWKIdentifier(string: kid)
    await keys.add(rsa: publicKey, digestAlgorithm: .sha256, kid: keyId)
    await keys.clearDefault()

    let verified: ServerNotificationPayload
    do {
      verified = try await keys.verify(
        signedPayload, as: ServerNotificationPayload.self)
      try verified.aud.verifyIntendedAudience(includes: config.bundleId)
    } catch {
      throw AppleSignInError.invalidToken
    }

    guard verified.iss.value == AppleSignInConfig.appleIssuer else {
      throw AppleSignInError.invalidToken
    }
    let currentTime = now()
    if let exp = verified.exp, exp.value <= currentTime {
      throw AppleSignInError.invalidToken
    }
    let issuedAt = verified.iat.value
    guard issuedAt <= currentTime.addingTimeInterval(Self.maxNotificationFutureSkewSeconds),
      issuedAt >= currentTime.addingTimeInterval(-Self.maxNotificationAgeSeconds)
    else {
      throw AppleSignInError.invalidToken
    }

    let event = verified.events
    guard !event.type.isEmpty, !event.sub.isEmpty else {
      throw AppleSignInError.invalidToken
    }
    return VerifiedAppleServerNotification(event: event, issuedAt: issuedAt)
  }

  // MARK: - JWKS Cache & Verification

  private func resolveJWK(kid: String) async throws -> JWK {
    let jwks = try await currentJWKS()
    if let matched = Self.findKey(kid: kid, in: jwks) {
      return matched
    }

    // If another request already started a JWKS fetch, await the same fetch.
    if let existingFetch = inFlightJWKSFetch {
      do {
        let refreshed = try await existingFetch.value
        if let matched = Self.findKey(kid: kid, in: refreshed) {
          return matched
        }
        throw AppleSignInError.invalidToken
      } catch let error as AppleSignInError {
        throw error
      } catch {
        throw AppleSignInError.jwksUnavailable
      }
    }

    // Unknown kid: perform at most one forced refetch per 60 seconds.
    let currentInstant = clock.now
    let canForceRefetch: Bool
    if let lastForcedRefetchAt {
      canForceRefetch =
        lastForcedRefetchAt.duration(to: currentInstant) >= Self.forcedRefetchCooldown
    } else {
      canForceRefetch = true
    }

    if canForceRefetch {
      lastForcedRefetchAt = currentInstant
      do {
        let refreshed = try await coalescedJWKSFetch()
        lastForcedRefetchFailed = false
        if let matched = Self.findKey(kid: kid, in: refreshed) {
          return matched
        }
      } catch {
        lastForcedRefetchFailed = true
        logger.warning(
          "Forced Apple JWKS refetch failed: \(String(reflecting: type(of: error)))")
        throw AppleSignInError.jwksUnavailable
      }
    } else if lastForcedRefetchFailed {
      throw AppleSignInError.jwksUnavailable
    }

    throw AppleSignInError.invalidToken
  }

  private func currentJWKS() async throws -> JWKS {
    let currentInstant = clock.now
    if let cachedJWKS, let cachedAt, cachedAt.duration(to: currentInstant) < Self.jwksTTL {
      return cachedJWKS
    }
    if let stale = cachedJWKS, let lastFailedRefreshAt,
      lastFailedRefreshAt.duration(to: currentInstant) < Self.forcedRefetchCooldown
    {
      return stale
    }
    do {
      return try await coalescedJWKSFetch()
    } catch {
      lastFailedRefreshAt = clock.now
      if let stale = cachedJWKS {
        logger.warning(
          "Apple JWKS refresh failed; serving stale cache: \(String(reflecting: error))")
        return stale
      }
      logger.error("Apple JWKS fetch failed with no cache: \(String(reflecting: error))")
      throw AppleSignInError.jwksUnavailable
    }
  }

  private func coalescedJWKSFetch() async throws -> JWKS {
    if let existing = inFlightJWKSFetch {
      return try await existing.value
    }
    let fetcher = fetchJWKS
    let task = Task<JWKS, any Error> {
      try await fetcher()
    }
    inFlightJWKSFetch = task
    defer {
      inFlightJWKSFetch = nil
    }
    let fresh = try await task.value
    cachedJWKS = fresh
    cachedAt = clock.now
    lastFailedRefreshAt = nil
    lastForcedRefetchFailed = false
    return fresh
  }

  private func verifyIdentityToken(
    _ token: String, kid: String, jwk: JWK
  ) async throws -> AppleIdentityToken {
    // Take the algorithm strictly from the matched JWK, never blindly from the token header.
    guard jwk.keyType == .rsa,
      jwk.algorithm == .rs256,
      let modulus = jwk.modulus,
      let exponent = jwk.exponent
    else {
      throw AppleSignInError.invalidToken
    }

    let publicKey: JWTKit.Insecure.RSA.PublicKey
    do {
      publicKey = try JWTKit.Insecure.RSA.PublicKey(modulus: modulus, exponent: exponent)
    } catch {
      throw AppleSignInError.invalidToken
    }

    let keys = JWTKeyCollection()
    let keyId = JWKIdentifier(string: kid)
    await keys.add(rsa: publicKey, digestAlgorithm: .sha256, kid: keyId)
    await keys.clearDefault()

    let verified: AppleIdentityToken
    do {
      verified = try await keys.verify(
        token, as: AppleIdentityToken.self, expectedAudience: config.bundleId)
    } catch {
      throw AppleSignInError.invalidToken
    }

    guard verified.issuer.value == AppleSignInConfig.appleIssuer,
      verified.expires.value > now(),
      !verified.subject.value.isEmpty
    else {
      throw AppleSignInError.invalidToken
    }
    return verified
  }

  private static func findKey(kid: String, in jwks: JWKS) -> JWK? {
    jwks.keys.first { $0.keyIdentifier?.string == kid }
  }

  private static func extractKeyIdentifier(from token: String) throws -> String {
    let parts = token.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3 else { throw AppleSignInError.invalidToken }
    guard let headerData = decodeBase64URL(String(parts[0])),
      let header = try? JSONDecoder().decode(JWTHeader.self, from: headerData),
      let kid = header.kid, !kid.isEmpty
    else {
      throw AppleSignInError.invalidToken
    }
    return kid
  }

  // MARK: - Helpers

  public static func generateOpaqueToken() -> String {
    let key = SymmetricKey(size: .bits256)
    let data = key.withUnsafeBytes { Data($0) }
    return encodeBase64URL(data)
  }

  public static func sha256Hex(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { byte in
      let hex = String(byte, radix: 16, uppercase: false)
      return hex.count == 1 ? "0\(hex)" : hex
    }.joined()
  }

  public static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
    let lhsBytes = Array(lhs.utf8)
    let rhsBytes = Array(rhs.utf8)
    let maxCount = max(lhsBytes.count, rhsBytes.count)
    var diff: UInt8 = lhsBytes.count == rhsBytes.count ? 0 : 1
    for index in 0..<maxCount {
      let a: UInt8 = index < lhsBytes.count ? lhsBytes[index] : 0
      let b: UInt8 = index < rhsBytes.count ? rhsBytes[index] : 0
      diff |= a ^ b
    }
    return diff == 0
  }

  private static func encodeBase64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  private static func decodeBase64URL(_ string: String) -> Data? {
    var base64 =
      string
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    let remainder = base64.count % 4
    if remainder > 0 {
      base64.append(String(repeating: "=", count: 4 - remainder))
    }
    return Data(base64Encoded: base64)
  }
}
