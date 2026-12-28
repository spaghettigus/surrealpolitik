/// Resolves a bearer token to its user. A session counts only while unexpired and unrevoked.
public struct SessionAuthenticator: Sendable {
  private let store: any MatchStore

  public init(store: any MatchStore) {
    self.store = store
  }

  public func authenticate(bearerToken: String) async throws -> AuthenticatedUser? {
    try await store.authenticateSession(bearerToken: bearerToken)
  }
}
