import Foundation
import GameWire
import Vapor

extension AuthenticatedUser: Authenticatable {}

/// Logs a request in from its `Authorization: Bearer` header. Routes decide whether that is required.
///
/// Enforces a per-IP invalid-token guard and short negative cache ahead of `SessionLookupLimiter`
/// so floods of forged tokens return `429` without exhausting Postgres connections.
/// Suspended accounts are rejected immediately with `403 accountSuspended`.
struct BearerSessionAuthenticator: AsyncBearerAuthenticator {
  /// Far longer than any token this server issues.
  static let maxTokenBytes = 512

  let sessions: SessionAuthenticator
  let lookups: SessionLookupLimiter
  let ipConfig: ClientIPConfig
  let isKnownGoodToken: (@Sendable (Data) async -> Bool)?
  let recordKnownGoodToken: (@Sendable (Data, UUID) async -> Void)?
  let invalidateToken: (@Sendable (Data) async -> Void)?
  let invalidateUser: (@Sendable (UUID) async -> Void)?
  let isIPRateLimited: (@Sendable (String) async -> Bool)?
  let isKnownInvalid: (@Sendable (Data) async -> Bool)?
  let recordInvalidAttempt: (@Sendable (String, Data) async -> Bool)?

  init(
    sessions: SessionAuthenticator,
    lookups: SessionLookupLimiter,
    ipConfig: ClientIPConfig = .fromEnvironment(),
    isKnownGoodToken: (@Sendable (Data) async -> Bool)? = nil,
    recordKnownGoodToken: (@Sendable (Data, UUID) async -> Void)? = nil,
    invalidateToken: (@Sendable (Data) async -> Void)? = nil,
    invalidateUser: (@Sendable (UUID) async -> Void)? = nil,
    isIPRateLimited: (@Sendable (String) async -> Bool)? = nil,
    isKnownInvalid: (@Sendable (Data) async -> Bool)? = nil,
    recordInvalidAttempt: (@Sendable (String, Data) async -> Bool)? = nil
  ) {
    self.sessions = sessions
    self.lookups = lookups
    self.ipConfig = ipConfig
    self.isKnownGoodToken = isKnownGoodToken
    self.recordKnownGoodToken = recordKnownGoodToken
    self.invalidateToken = invalidateToken
    self.invalidateUser = invalidateUser
    self.isIPRateLimited = isIPRateLimited
    self.isKnownInvalid = isKnownInvalid
    self.recordInvalidAttempt = recordInvalidAttempt
  }

  func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
    let clientKey = AuthRateLimiter<ContinuousClock>.clientKey(for: request, ipConfig: ipConfig)
    guard (1...Self.maxTokenBytes).contains(bearer.token.utf8.count) else {
      if let isIPRateLimited, await isIPRateLimited(clientKey) {
        throw Abort(.tooManyRequests, reason: "Too many invalid authentication attempts.")
      }
      if let recordInvalidAttempt {
        let allowed = await recordInvalidAttempt(
          clientKey, SessionTokenHasher.hash(bearer.token))
        if !allowed {
          throw Abort(.tooManyRequests, reason: "Too many invalid authentication attempts.")
        }
      }
      return
    }
    let tokenHash = SessionTokenHasher.hash(bearer.token)
    // When an IP is under a forged-token flood, immediately shed unknown tokens with 429 before
    // touching Postgres, while allowing recently verified known-good token hashes through to live
    // Postgres validation so legitimate NAT players stay authenticated across long floods AND
    // revoked/expired/suspended tokens are always rejected immediately with zero cache lag.
    if let isIPRateLimited, await isIPRateLimited(clientKey) {
      let knownGood =
        if let isKnownGoodToken {
          await isKnownGoodToken(tokenHash)
        } else {
          false
        }
      if !knownGood {
        throw Abort(.tooManyRequests, reason: "Too many invalid authentication attempts.")
      }
    }
    if let isKnownInvalid, await isKnownInvalid(tokenHash) {
      if let recordInvalidAttempt {
        let allowed = await recordInvalidAttempt(clientKey, tokenHash)
        if !allowed {
          throw Abort(.tooManyRequests, reason: "Too many invalid authentication attempts.")
        }
      }
      return
    }

    let user: AuthenticatedUser?
    do {
      user = try await lookups.run { try await sessions.authenticate(bearerToken: bearer.token) }
    } catch MatchStoreError.accountSuspended {
      await invalidateToken?(tokenHash)
      throw AccountSuspendedAbortError()
    }
    if let user {
      await recordKnownGoodToken?(tokenHash, user.userId)
      request.auth.login(user)
    } else if let recordInvalidAttempt {
      let allowed = await recordInvalidAttempt(clientKey, tokenHash)
      if !allowed {
        throw Abort(.tooManyRequests, reason: "Too many invalid authentication attempts.")
      }
    }
  }
}

/// Abort error turned into a structured `403 accountSuspended` JSON wire response by Vapor.
struct AccountSuspendedAbortError: AbortError, DebuggableError, Sendable {
  var status: HTTPResponseStatus { .forbidden }
  var reason: String { "This account has been suspended." }
  var identifier: String { "accountSuspended" }
}

/// Middleware converting `AccountSuspendedAbortError` into the standard `HTTPErrorResponse` JSON.
struct AccountSuspendedErrorMiddleware: AsyncMiddleware {
  func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
    do {
      return try await next.respond(to: request)
    } catch is AccountSuspendedAbortError {
      return try AuthRoutes.errorResponse(
        .forbidden,
        code: .accountSuspended,
        message:
          "This account has been suspended. Contact support if you believe this is a mistake."
      )
    }
  }
}

/// Caps the session lookups in progress. Anyone can send a made-up token, and without a cap a flood
/// of them would fill the queue for the database connections that running matches write through.
actor SessionLookupLimiter {
  private let limit: Int
  private var inProgress = 0

  init(limit: Int) {
    self.limit = limit
  }

  /// Refuses at once with `503` when full: the client retries, and nothing piles up here.
  func run<Value: Sendable>(_ lookup: @Sendable () async throws -> Value) async throws -> Value {
    guard inProgress < limit else { throw Abort(.serviceUnavailable) }
    inProgress += 1
    defer { inProgress -= 1 }
    return try await lookup()
  }
}
