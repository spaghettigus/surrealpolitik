#if DEBUG
  import Foundation
  internal import GameWire

  /// Debug-only client for local simulator testing without Sign in with Apple.
  ///
  /// Wholly enclosed in `#if DEBUG` so Release builds contain zero references to the
  /// local test sign-in route.
  public struct DebugTestSignInClient: Sendable {
    private let accountClient: AccountHTTPClient
    private let tokenStore: any TokenStoring

    public init(
      baseURL: URL,
      transport: any HTTPTransport = URLSessionHTTPTransport(),
      tokenStore: any TokenStoring
    ) {
      self.accountClient = AccountHTTPClient(
        baseURL: baseURL,
        transport: transport,
        tokenStore: tokenStore
      )
      self.tokenStore = tokenStore
    }

    public func signInTestUser(
      handle: String,
      withConsent: Bool = true
    ) async throws(ClientHTTPError) -> ClientAuthSession {
      let body = try accountClient.encode(
        TestSignInLocalRequest(handle: handle, withConsent: withConsent)
      )
      let response = try await accountClient.perform(
        method: "POST",
        path: "/v1/auth/test-signin-local",
        body: body,
        requiresAuth: false
      )
      let wire: AuthSessionResponse = try accountClient.decode(response.body)
      let session = ClientAuthSession(wire: wire)
      try await accountClient.saveStoredToken(session.sessionToken)
      return session
    }
  }

  private struct TestSignInLocalRequest: Encodable {
    let handle: String
    let withConsent: Bool
  }
#endif
