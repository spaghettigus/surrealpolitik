import Vapor

extension AuthenticatedUser: Authenticatable {}

/// Logs a request in from its `Authorization: Bearer` header. Routes decide whether that is required.
struct BearerSessionAuthenticator: AsyncBearerAuthenticator {
  /// Far longer than any token this server issues.
  static let maxTokenBytes = 512

  let sessions: SessionAuthenticator
  let lookups: SessionLookupLimiter

  func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
    guard (1...Self.maxTokenBytes).contains(bearer.token.utf8.count) else { return }
    let user = try await lookups.run { try await sessions.authenticate(bearerToken: bearer.token) }
    if let user { request.auth.login(user) }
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
