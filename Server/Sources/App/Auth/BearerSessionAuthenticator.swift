import Vapor

extension AuthenticatedUser: Authenticatable {}

/// Logs a request in from its `Authorization: Bearer` header. Routes decide whether that is required.
struct BearerSessionAuthenticator: AsyncBearerAuthenticator {
  let sessions: SessionAuthenticator

  func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
    if let user = try await sessions.authenticate(bearerToken: bearer.token) {
      request.auth.login(user)
    }
  }
}
