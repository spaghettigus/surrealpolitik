import AuthenticationServices
import Foundation
import GameClient
import GameUI
import Testing

private actor MockHTTPTransport: HTTPTransport {
  struct RecordedRequest: Sendable {
    let method: String
    let path: String
    let authorization: String?
  }

  private var handlers: [String: @Sendable (URLRequest) throws -> HTTPResponse] = [:]
  private(set) var requests: [RecordedRequest] = []

  func stub(
    method: String,
    path: String,
    handler: @escaping @Sendable (URLRequest) throws -> HTTPResponse
  ) {
    handlers["\(method) \(path)"] = handler
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    let method = request.httpMethod ?? "GET"
    let path = request.url?.path ?? ""
    requests.append(
      RecordedRequest(
        method: method,
        path: path,
        authorization: request.value(forHTTPHeaderField: "Authorization")
      )
    )
    guard let handler = handlers["\(method) \(path)"] else {
      return HTTPResponse(statusCode: 404, body: Data())
    }
    return try handler(request)
  }
}

private struct StubCredentialChecker: AppleCredentialStateChecking {
  let state: ASAuthorizationAppleIDProvider.CredentialState
  func credentialState(forUserID userID: String) async
    -> ASAuthorizationAppleIDProvider
    .CredentialState
  {
    state
  }
}

private nonisolated struct StubChallengePayload: Encodable, Sendable {
  let nonce: String
  let expiresAt: String
}

private nonisolated struct StubAccountPayload: Encodable, Sendable {
  let userId: String
  let username: String?
  let currentSeasonElo: Int
  let lifetimeBestElo: Int
  let consentVersion: Int?
  let requiredConsentVersion: Int
  let activeMatchId: String?

  init(
    userId: String = "00000000-0000-0000-0000-000000000001",
    username: String? = nil,
    consentVersion: Int? = nil,
    requiredConsentVersion: Int = 1,
    activeMatchId: String? = nil
  ) {
    self.userId = userId
    self.username = username
    self.currentSeasonElo = 1200
    self.lifetimeBestElo = 1240
    self.consentVersion = consentVersion
    self.requiredConsentVersion = requiredConsentVersion
    self.activeMatchId = activeMatchId
  }
}

private nonisolated struct StubAuthSessionPayload: Encodable, Sendable {
  let sessionToken: String
  let expiresAt: String
  let account: StubAccountPayload
}

private nonisolated struct StubErrorPayload: Encodable, Sendable {
  let code: String
  let message: String
}

private nonisolated func jsonResponse<T: Encodable>(
  _ payload: T,
  statusCode: Int = 200
) -> HTTPResponse {
  let data = (try? JSONEncoder().encode(payload)) ?? Data()
  return HTTPResponse(statusCode: statusCode, body: data)
}

@MainActor
@Suite("AccountSessionModel")
struct AccountSessionModelTests {
  private let baseURL = URL(string: "https://example.test")!

  @Test("Stage name validation enforces soft limit 12, hard limit 16, charset, and digit cap")
  func stageNameValidationLimits() {
    #expect(AccountSessionModel.validateStageName("") == .empty)
    #expect(AccountSessionModel.validateStageName("ab") == .tooShort(min: 3))
    #expect(AccountSessionModel.validateStageName("1Boar") == .invalidCharacters)
    #expect(AccountSessionModel.validateStageName("Boar-1") == .invalidCharacters)
    #expect(AccountSessionModel.validateStageName("Boar1234567") == .tooManyDigits)
    #expect(AccountSessionModel.validateStageName("GildedBoar") == .valid)
    #expect(AccountSessionModel.validateStageName("GildedBoar12") == .valid)

    let soft = AccountSessionModel.validateStageName("GildedBoar123")
    #expect(soft == .softWarning(count: 13, softLimit: 12, hardLimit: 16))
    #expect(soft.canSubmit == true)
    #expect(soft.guidanceMessage != nil)

    let hard = AccountSessionModel.validateStageName("GildedBoar1234567")
    #expect(hard == .tooLong(count: 17, hardLimit: 16))
    #expect(hard.canSubmit == false)
    #expect(hard.guidanceMessage?.contains("16") == true)
  }

  @Test("Play Online routes through Sign In -> Stage Name -> Consent -> Queue")
  func playOnlineOnboardingFlow() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore()
    let appleStore = InMemoryTokenStore()

    await transport.stub(method: "POST", path: "/v1/auth/apple/challenge") { _ in
      jsonResponse(StubChallengePayload(nonce: "raw-nonce-123", expiresAt: "2026-12-28T23:00:00Z"))
    }
    await transport.stub(method: "POST", path: "/v1/auth/apple") { _ in
      jsonResponse(
        StubAuthSessionPayload(
          sessionToken: "tok-abc",
          expiresAt: "2027-03-28T23:00:00Z",
          account: StubAccountPayload(username: nil, consentVersion: nil)
        )
      )
    }
    await transport.stub(method: "PUT", path: "/v1/account/username") { _ in
      jsonResponse(StubAccountPayload(username: "GildedBoar", consentVersion: nil))
    }
    await transport.stub(method: "PUT", path: "/v1/account/consent") { _ in
      jsonResponse(StubAccountPayload(username: "GildedBoar", consentVersion: 1))
    }

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    var queuedCount = 0
    model.onReadyToQueueOnline = { queuedCount += 1 }

    // 1. Signed out -> opens Sign In
    model.requestPlayOnline()
    #expect(model.activeModal == .signIn)

    let hashedNonce = await model.prepareAppleSignInRequest()
    #expect(hashedNonce == AccountSessionModel.sha256Hex("raw-nonce-123"))

    await model.completeAppleSignIn(
      identityToken: "id-tok",
      authorizationCode: "auth-code",
      appleUserID: "apple-user-1"
    )
    #expect(model.isSignedIn == true)
    #expect(model.homeAccountPillTitle == "Account")
    #expect(model.activeModal == .username)

    // Apple Guideline 5.1.1(v): Account & Delete are reachable before claiming a stage name
    model.openAccountOrSignIn()
    #expect(model.activeModal == .account)
    model.openDeleteConfirmation()
    #expect(model.activeModal == .deleteConfirm)

    // Resume Play Online -> Stage Name -> Consent -> Queue
    model.requestPlayOnline()
    #expect(model.activeModal == .username)

    await model.claimUsername("GildedBoar")
    #expect(model.account?.username == "GildedBoar")
    #expect(model.homeAccountPillTitle == "GildedBoar")
    #expect(model.activeModal == .consent)

    await model.acceptConsent()
    #expect(model.hasCurrentConsent == true)
    #expect(model.activeModal == nil)
    #expect(queuedCount == 1)
    #expect(await tokenStore.loadToken() == "tok-abc")
  }

  @Test("Account deletion wipes Keychain on 204 and keeps Keychain intact on failure")
  func accountDeletionSuccessAndFailure() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(StubAccountPayload(username: "GildedBoar", consentVersion: 1))
    }
    await transport.stub(method: "DELETE", path: "/v1/account") { _ in
      HTTPResponse(statusCode: 500, body: Data())
    }

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    await model.refreshSessionOnForeground()
    #expect(model.isSignedIn == true)

    // Failure keeps Keychain intact and shows exact retry notice
    await model.deleteAccount()
    #expect(model.isSignedIn == true)
    #expect(model.activeModal == .deleteConfirm)
    #expect(
      model.modalErrorMessage
        == "Couldn't delete your account. Check your connection and try again."
    )
    #expect(await tokenStore.loadToken() == "tok-live")

    // 204 success wipes Keychain and shows Account Deleted receipt
    await transport.stub(method: "DELETE", path: "/v1/account") { _ in
      HTTPResponse(statusCode: 204, body: Data())
    }
    await model.deleteAccount()
    #expect(model.isSignedIn == false)
    #expect(model.activeModal == .deleteReceipt)
    #expect(await tokenStore.loadToken() == nil)
    #expect(await appleStore.loadToken() == nil)

    model.dismissDeleteReceipt()
    #expect(model.activeModal == nil)
  }

  @Test("401 on foreground refresh wipes Keychain and returns to signed-out Home")
  func unauthorized401WipesToken() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-expired")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(StubErrorPayload(code: "unauthorized", message: "Expired"), statusCode: 401)
    }

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    await model.refreshSessionOnForeground()
    #expect(model.isSignedIn == false)
    #expect(await tokenStore.loadToken() == nil)
    #expect(model.bannerNotice != nil)
  }

  @Test("Revoked Apple credential state on foreground signs out locally")
  func revokedAppleCredentialSignsOut() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-revoked")

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .revoked)
    )

    await model.refreshSessionOnForeground()
    #expect(model.isSignedIn == false)
    #expect(await tokenStore.loadToken() == nil)
    #expect(model.bannerNotice?.contains("revoked") == true)
  }

  @Test("4003 session moved opens read-only Session Moved notice dialog")
  func sessionMovedOpensNoticeDialog() {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore()
    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(accountClient: client, tokenStore: tokenStore)

    model.handleSessionMoved()
    #expect(model.activeModal == .sessionMoved)
    #expect(model.isBarrierDismissDisabled == true)

    model.dismissSessionMoved()
    #expect(model.activeModal == nil)
  }
}
