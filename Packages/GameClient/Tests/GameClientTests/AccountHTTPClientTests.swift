import Foundation
import GameCore
import GameWire
import Testing

@testable import GameClient

@Suite("AccountHTTPClient")
struct AccountHTTPClientTests {
  @Test("Sign-in flow requests challenge, exchanges Apple credentials, and stores bearer token")
  func signInStoresTokenAndDecodesAccount() async throws {
    let tokenStore = InMemoryTokenStore()
    let userId = UUID()
    let expiresAt = Date(timeIntervalSince1970: 1_800_000_000)

    let transport = MockHTTPTransport { request in
      switch (request.httpMethod, request.url?.path) {
      case ("POST", "/v1/auth/apple/challenge"):
        let data = try WireJSON.makeEncoder().encode(
          AuthChallengeResponse(nonce: "nonce-123", expiresAt: expiresAt)
        )
        return HTTPResponse(statusCode: 200, body: data)

      case ("POST", "/v1/auth/apple"):
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try WireJSON.makeDecoder().decode(
          AppleSignInRequest.self,
          from: try #require(request.httpBody)
        )
        #expect(body.nonce == "nonce-123")
        #expect(body.identityToken == "id-tok")
        #expect(body.authorizationCode == "auth-code")
        let response = AuthSessionResponse(
          sessionToken: "sess-xyz",
          expiresAt: expiresAt,
          account: AccountProfile(
            userId: userId,
            username: nil,
            currentSeasonElo: 1200,
            lifetimeBestElo: 1200
          )
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(response))

      default:
        Issue.record("Unexpected request: \(request.httpMethod ?? "") \(request.url?.path ?? "")")
        return HTTPResponse(statusCode: 404, body: Data())
      }
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let challenge = try await client.requestChallenge()
    #expect(challenge.nonce == "nonce-123")

    let session = try await client.signInWithApple(
      nonce: challenge.nonce,
      identityToken: "id-tok",
      authorizationCode: "auth-code"
    )
    #expect(session.sessionToken == "sess-xyz")
    #expect(session.account.userId == userId)
    #expect(await tokenStore.loadToken() == "sess-xyz")
  }

  @Test(
    "Authenticated endpoints attach Bearer token and handle username, consent, signOut, deleteAccount"
  )
  func authenticatedEndpointsAndMutations() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "live-token")
    let userId = UUID()
    let transport = MockHTTPTransport { request in
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer live-token")
      switch (request.httpMethod, request.url?.path) {
      case ("GET", "/v1/account"):
        let profile = AccountProfile(
          userId: userId,
          username: "Ada",
          currentSeasonElo: 1250,
          lifetimeBestElo: 1300,
          consentVersion: 1
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))

      case ("PUT", "/v1/account/username"):
        let req = try WireJSON.makeDecoder().decode(
          UpdateUsernameRequest.self,
          from: try #require(request.httpBody)
        )
        let profile = AccountProfile(
          userId: userId,
          username: req.username,
          currentSeasonElo: 1250,
          lifetimeBestElo: 1300,
          consentVersion: 1
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))

      case ("PUT", "/v1/account/consent"):
        let req = try WireJSON.makeDecoder().decode(
          UpdateConsentRequest.self,
          from: try #require(request.httpBody)
        )
        let profile = AccountProfile(
          userId: userId,
          username: "Ada",
          currentSeasonElo: 1250,
          lifetimeBestElo: 1300,
          consentVersion: req.version
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))

      case ("DELETE", "/v1/account/consent"):
        let profile = AccountProfile(
          userId: userId,
          username: "Ada",
          currentSeasonElo: 1250,
          lifetimeBestElo: 1300,
          consentVersion: nil
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))

      case ("POST", "/v1/auth/signout"), ("DELETE", "/v1/account"):
        return HTTPResponse(statusCode: 204, body: Data())

      default:
        return HTTPResponse(statusCode: 404, body: Data())
      }
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let fetched = try await client.fetchAccount()
    #expect(fetched.username == "Ada")

    let renamed = try await client.updateUsername("Babbage")
    #expect(renamed.username == "Babbage")

    let consented = try await client.acceptConsent()
    #expect(consented.consentVersion == AccountHTTPClient.currentConsentVersion)

    let withdrawn = try await client.withdrawConsent()
    #expect(withdrawn.consentVersion == nil)

    try await client.signOut()
    #expect(await tokenStore.loadToken() == nil)

    await tokenStore.saveToken("live-token")
    try await client.deleteAccount()
    #expect(await tokenStore.loadToken() == nil)
  }

  @Test("HTTP 401 wipes stored token and maps structured wire error to ClientHTTPError")
  func unauthorizedWipesTokenAndMapsErrors() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "expired-token")
    let retryDate = Date(timeIntervalSince1970: 1_800_000_500)

    let transport = MockHTTPTransport { request in
      if request.url?.path == "/v1/account" {
        let err = HTTPErrorResponse(code: .unauthorized, message: "Session expired")
        return HTTPResponse(statusCode: 401, body: try WireJSON.makeEncoder().encode(err))
      }
      let err = HTTPErrorResponse(
        code: .usernameCooldown,
        retryAfter: retryDate,
        message: "Wait 30 days"
      )
      return HTTPResponse(statusCode: 429, body: try WireJSON.makeEncoder().encode(err))
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    do {
      _ = try await client.fetchAccount()
      Issue.record("Expected 401 error")
    } catch {
      #expect(
        error
          == ClientHTTPError.server(
            statusCode: 401,
            code: .unauthorized,
            retryAfter: nil,
            message: "Session expired"
          )
      )
    }
    #expect(await tokenStore.loadToken() == nil)

    await tokenStore.saveToken("valid-token")
    do {
      _ = try await client.updateUsername("NewName")
      Issue.record("Expected 429 error")
    } catch {
      #expect(
        error
          == ClientHTTPError.server(
            statusCode: 429,
            code: .usernameCooldown,
            retryAfter: retryDate,
            message: "Wait 30 days"
          )
      )
    }
    #expect(await tokenStore.loadToken() == "valid-token")
  }

  @Test("Unparseable 401 body still throws unauthorized and wipes matching token")
  func unparseable401ThrowsUnauthorizedAndWipesToken() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "expired-token")
    let transport = MockHTTPTransport { _ in
      HTTPResponse(statusCode: 401, body: Data("<html>Unauthorized</html>".utf8))
    }
    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    do {
      _ = try await client.fetchAccount()
      Issue.record("Expected 401 error")
    } catch {
      #expect(
        error
          == ClientHTTPError.server(
            statusCode: 401,
            code: .unauthorized,
            retryAfter: nil,
            message: "<html>Unauthorized</html>"
          )
      )
    }
    #expect(await tokenStore.loadToken() == nil)
  }

  @Test("401 on unauthenticated request or stale token does not wipe newer stored token")
  func unauthorizedDoesNotWipeUnrelatedToken() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "fresh-token")
    let transport = MockHTTPTransport { request in
      if request.url?.path == "/v1/auth/apple" {
        return HTTPResponse(statusCode: 401, body: Data())
      }
      // Simulate token refresh happening in-flight while an older request was sent.
      await tokenStore.saveToken("newer-token")
      return HTTPResponse(statusCode: 401, body: Data())
    }
    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    do {
      _ = try await client.signInWithApple(
        nonce: "n", identityToken: "bad", authorizationCode: "bad")
      Issue.record("Expected 401 error")
    } catch {
      #expect(
        error == .server(statusCode: 401, code: .unauthorized, retryAfter: nil, message: "")
      )
    }
    #expect(await tokenStore.loadToken() == "fresh-token")

    do {
      _ = try await client.fetchAccount()
      Issue.record("Expected 401 error")
    } catch {
      #expect(
        error == .server(statusCode: 401, code: .unauthorized, retryAfter: nil, message: "")
      )
    }
    #expect(await tokenStore.loadToken() == "newer-token")
  }

  @Test("signOut clears local token even when network request fails")
  func signOutClearsTokenOnNetworkFailure() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "live-token")
    let transport = MockHTTPTransport { _ in
      throw URLError(.notConnectedToInternet)
    }
    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    do {
      try await client.signOut()
      Issue.record("Expected transport error")
    } catch ClientHTTPError.transportFailed {
      // Expected
    } catch {
      Issue.record("Unexpected error: \(error)")
    }
    #expect(await tokenStore.loadToken() == nil)
  }

  @Test("Token storage read failure throws tokenStorageFailed without wiping")
  func tokenStorageFailureSurfacesTypedError() async throws {
    let tokenStore = FailingTokenStore()
    let transport = MockHTTPTransport { _ in
      HTTPResponse(statusCode: 200, body: Data())
    }
    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    do {
      _ = try await client.fetchAccount()
      Issue.record("Expected tokenStorageFailed")
    } catch ClientHTTPError.tokenStorageFailed {
      // Expected
    } catch {
      Issue.record("Unexpected error: \(error)")
    }
  }

  #if DEBUG
    @Test("DebugTestSignInClient calls local test sign-in endpoint and saves token")
    func debugTestSignInSavesToken() async throws {
      let tokenStore = InMemoryTokenStore()
      let userId = UUID()
      let transport = MockHTTPTransport { request in
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1/auth/test-signin-local")
        let response = AuthSessionResponse(
          sessionToken: "debug-token-1",
          expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
          account: AccountProfile(
            userId: userId,
            username: "TestBot",
            currentSeasonElo: 1200,
            lifetimeBestElo: 1200,
            consentVersion: 1
          )
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(response))
      }

      let debugClient = DebugTestSignInClient(
        baseURL: try #require(URL(string: "http://127.0.0.1:8080")),
        transport: transport,
        tokenStore: tokenStore
      )
      let session = try await debugClient.signInTestUser(handle: "TestBot", withConsent: true)
      #expect(session.account.username == "TestBot")
      #expect(await tokenStore.loadToken() == "debug-token-1")
    }
  #endif

  @Test(
    "claimPassRewards posts to /v1/passes/:seasonId/claim and decodes claimed levels + itemMastery")
  func claimPassRewardsAndMastery() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "pass-token")
    let transport = MockHTTPTransport { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path == "/v1/passes/2027-s1/claim")
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer pass-token")
      let req = try WireJSON.makeDecoder().decode(
        ClaimPassRewardsRequest.self, from: try #require(request.httpBody))
      #expect(req.track == .free)
      #expect(req.level == 1)
      #expect(!req.claimAll)
      let response = PassStatusResponse(
        activeSeasonId: PassCatalog.season1Id,
        selectedActivePassId: PassCatalog.season1Id,
        purchasesEnabled: true,
        entitlements: [
          WirePassEntitlement(
            seasonId: PassCatalog.season1Id,
            ownsPass: false,
            ownsCompletion: false,
            earnedPoints: 250,
            claimedFreeLevels: [1],
            dailyBonusClaimedToday: true
          )
        ],
        itemMastery: ["hat:press_fedora": 4]
      )
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(response))
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )
    let status = try await client.claimPassRewards(
      seasonId: PassCatalog.season1Id, track: .free, level: 1)
    #expect(status.entitlements[PassCatalog.season1Id]?.claimedFreeLevels == [1])
    #expect(status.entitlements[PassCatalog.season1Id]?.dailyBonusClaimedToday == true)
    #expect(status.itemMastery["hat:press_fedora"] == 4)
  }
}

private struct MockHTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

private struct FailingTokenStore: TokenStoring {
  struct StorageError: Error {}

  func loadToken() async throws -> String? {
    throw StorageError()
  }

  func saveToken(_ token: String) async throws {
    throw StorageError()
  }

  func clearToken() async throws {
    throw StorageError()
  }
}
