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
    requiredConsentVersion: Int = AccountHTTPClient.currentConsentVersion,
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
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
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
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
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

    // HTTP 500 failure keeps Keychain intact and shows exact server-retry notice (not offline copy)
    await model.deleteAccount()
    #expect(model.isSignedIn == true)
    #expect(model.activeModal == .deleteConfirm)
    #expect(
      model.modalErrorMessage
        == "Couldn't delete your account right now. Please try again."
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

  @Test("M1: 401 during account deletion transitions to signed-out with expired session notice")
  func unauthorized401DuringDeletionSignsOutCleanly() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
    }
    await transport.stub(method: "DELETE", path: "/v1/account") { _ in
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
    #expect(model.isSignedIn == true)

    await model.deleteAccount()
    #expect(model.isSignedIn == false)
    #expect(model.activeModal == nil)
    #expect(model.bannerNotice == "Your session expired. Sign in again to manage your account.")
  }

  @Test(
    "M1: Keychain clear failure after 204 deletion still shows deleteReceipt with cleanup warning")
  func keychainClearErrorAfter204StillShowsReceipt() async {
    let transport = MockHTTPTransport()
    let tokenStore = FailingClearTokenStore(initialToken: "tok-live")
    let appleStore = FailingClearTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
    }
    await transport.stub(method: "DELETE", path: "/v1/account") { _ in
      HTTPResponse(statusCode: 204, body: Data())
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

    await model.deleteAccount()
    #expect(model.isSignedIn == false)
    #expect(model.activeModal == .deleteReceipt)
    #expect(model.bannerNotice != nil)
  }

  @Test(
    "M3: Offline launch refresh with Keychain token surfaces offline notice instead of silent Sign In"
  )
  func offlineLaunchRefreshSurfacesNotice() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      throw URLError(.notConnectedToInternet)
    }

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    await model.refreshSessionOnForeground()
    #expect(model.bannerNotice == "Offline: couldn't refresh your account.")
    #expect(model.homeAccountPillTitle == "Account")
  }

  @Test(
    "H1 & L3: Sign-in cancel/failure refreshes nonce for immediate retry without locking Cancel")
  func signInRetryAfterCancelRefreshesNonce() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore()
    let appleStore = InMemoryTokenStore()
    let counter = ChallengeCounter()

    await transport.stub(method: "POST", path: "/v1/auth/apple/challenge") { _ in
      let n = counter.next()
      return jsonResponse(
        StubChallengePayload(nonce: "nonce-\(n)", expiresAt: "2026-12-28T23:00:00Z")
      )
    }
    await transport.stub(method: "POST", path: "/v1/auth/apple") { _ in
      jsonResponse(
        StubAuthSessionPayload(
          sessionToken: "tok-retry-ok",
          expiresAt: "2027-03-28T23:00:00Z",
          account: StubAccountPayload(
            username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion)
        )
      )
    }

    let client = AccountHTTPClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    model.openAccountOrSignIn()
    await model.prepareSignInChallenge()
    let firstHashed = model.signInHashedNonce
    #expect(firstHashed == AccountSessionModel.sha256Hex("nonce-1"))
    #expect(model.isWorking == false)

    // User cancels Apple sign-in sheet -> nonce is refreshed automatically
    model.handleAppleSignInFailure(ASAuthorizationError(.canceled))
    let deadline = ContinuousClock.now + .seconds(1)
    while model.signInHashedNonce != AccountSessionModel.sha256Hex("nonce-2"),
      ContinuousClock.now < deadline
    {
      try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(model.signInHashedNonce == AccountSessionModel.sha256Hex("nonce-2"))

    // Second attempt succeeds immediately without closing and reopening SignInSheet
    await model.completeAppleSignIn(
      identityToken: "id-tok",
      authorizationCode: "auth-code",
      appleUserID: "apple-user-1"
    )
    #expect(model.isSignedIn == true)
    #expect(model.account?.username == "GildedBoar")
  }

  @Test(
    "M2 & L1: Keychain clear failure on sign-out surfaces error; clearModalError clears stale error"
  )
  func keychainClearErrorOnSignOutAndClearModalError() async {
    let transport = MockHTTPTransport()
    let tokenStore = FailingClearTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
    }
    await transport.stub(method: "POST", path: "/v1/auth/signout") { _ in
      HTTPResponse(statusCode: 204, body: Data())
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

    await model.signOut()
    #expect(model.isSignedIn == true)
    #expect(model.modalErrorMessage != nil)
    #expect(model.bannerNotice != nil)

    model.clearModalError()
    #expect(model.modalErrorMessage == nil)
  }

  @Test("Universal Link deep-link parser accepts allowed HTTPS challenge URLs and rejects others")
  func universalLinkChallengeParsing() async {
    let transport = MockHTTPTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-live")
    let appleStore = InMemoryTokenStore(initialToken: "apple-1")

    await transport.stub(method: "GET", path: "/v1/account") { _ in
      jsonResponse(
        StubAccountPayload(
          username: "GildedBoar", consentVersion: AccountHTTPClient.currentConsentVersion))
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

    // Rejects non-HTTPS, unallowed host, invalid path, and invalid invite characters (vowels).
    #expect(
      model.handleIncomingURL(URL(string: "http://api.surrealpolitik.surrealdente.com/c/K7M9PX")!)
        == false)
    #expect(model.handleIncomingURL(URL(string: "https://evil.example/c/K7M9PX")!) == false)
    #expect(
      model.handleIncomingURL(
        URL(string: "https://api.surrealpolitik.surrealdente.com/other/K7M9PX")!) == false)
    #expect(
      model.handleIncomingURL(URL(string: "https://api.surrealpolitik.surrealdente.com/c/AEIOUY")!)
        == false)
    #expect(model.prefilledFriendChallengeCode == nil)
    #expect(model.activeModal == nil)

    // Accepts api.surrealpolitik.surrealdente.com/c/<code> with lowercase + hyphen normalization.
    #expect(
      model.handleIncomingURL(URL(string: "https://api.surrealpolitik.surrealdente.com/c/k7m-9px")!)
        == true)
    #expect(model.activeModal == .friendChallenge)
    #expect(model.prefilledFriendChallengeCode == "K7M9PX")
    #expect(model.consumePrefilledFriendChallengeCode() == "K7M9PX")
    #expect(model.consumePrefilledFriendChallengeCode() == nil)

    // Accepts surrealpolitik.surrealdente.com/c/<code> (matches Surrealpolitik.entitlements),
    // and rejects surrealdente.com which is not in Associated Domains.
    #expect(
      model.handleIncomingURL(URL(string: "https://surrealdente.com/surrealpolitik/c/B4C6D8")!)
        == false)
    #expect(
      model.handleIncomingURL(URL(string: "https://surrealpolitik.surrealdente.com/c/B4C6D8")!)
        == true)
    #expect(model.prefilledFriendChallengeCode == "B4C6D8")

    // Active match guard: queues invite without interrupting an active debate.
    model.dismissModal()
    model.canPresentURLInteractively = { false }
    #expect(
      model.handleIncomingURL(URL(string: "https://api.surrealpolitik.surrealdente.com/c/M3N4P5")!)
        == true)
    #expect(model.activeModal == nil)
    #expect(model.prefilledFriendChallengeCode == "M3N4P5")
    #expect(model.bannerNotice?.contains("M3N4P5") == true)
  }

  @Test(
    "Cold-launch Universal Link waits for async in-flight session restore, suspended 403 surfaces banner, and suspended deletion succeeds"
  )
  func coldLaunchUniversalLinkAndSuspensionNotice() async throws {
    let tokenStore = InMemoryTokenStore(initialToken: "suspended-tok")
    let appleStore = InMemoryTokenStore(initialToken: "apple-user-susp")
    let restoreStarted = AsyncGate()
    let releaseRestore = AsyncGate()
    let transport = GatedAccountHTTPTransport(
      restoreStarted: restoreStarted, releaseRestore: releaseRestore)
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://api.example.com")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let model = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: appleStore,
      credentialChecker: StubCredentialChecker(state: .authorized)
    )

    // Cold-launch race: wait until refreshSessionOnForeground is GUARANTEED mid-flight!
    let restoreTask = Task { await model.refreshSessionOnForeground() }
    await restoreStarted.wait()
    #expect(model.isRestoringSession == true)
    #expect(
      model.handleIncomingURL(URL(string: "https://api.surrealpolitik.surrealdente.com/c/K7M9PX")!)
        == true)
    // Must NOT flash Sign In while restore is in flight.
    #expect(model.activeModal == nil)
    await releaseRestore.open()
    await restoreTask.value
    #expect(model.isSignedIn == true)
    #expect(model.activeModal == .friendChallenge)
    #expect(model.prefilledFriendChallengeCode == "K7M9PX")

    // Mid-debate arrival during foreground restore MUST surface saved-invite banner (never silent).
    model.dismissModal()
    model.canPresentURLInteractively = { false }
    let restore2 = Task { await model.refreshSessionOnForeground() }
    #expect(
      model.handleIncomingURL(URL(string: "https://api.surrealpolitik.surrealdente.com/c/B4C6D8")!)
        == true)
    await restore2.value
    #expect(model.bannerNotice?.contains("B4C6D8") == true)
    model.canPresentURLInteractively = { true }

    // Suspended 403 on foreground refresh sets isAccountSuspended instead of "Offline".
    await transport.setSuspendedMode(true)
    await model.refreshSessionOnForeground()
    #expect(model.isAccountSuspended == true)
    #expect(model.hasOfflineStoredSession == false)
    #expect(model.bannerNotice?.lowercased().contains("suspended") == true)

    // Suspended user can still complete Apple-reverified deletion (Guideline 5.1.1(v)).
    await model.prepareSignInChallenge()
    await model.completeSuspendedAccountDeletion(
      identityToken: "apple-id-tok",
      authorizationCode: "auth-code-susp"
    )
    #expect(model.isAccountSuspended == false)
    #expect(model.activeModal == .deleteReceipt)
  }

  @Test("deleteAccount maps HTTP 409 active debate and HTTP 503 restarting to specific copy")
  func deleteAccountSurfacesConflictAndUnavailableMessages() async throws {
    let baseURL = URL(string: "https://api.example.com")!
    let tokenStore = InMemoryTokenStore(initialToken: "tok-del")
    let appleStore = InMemoryTokenStore(initialToken: "apple-del")
    let statusBox = StatusCodeBox(statusCode: 409)
    let transport = ClosureHTTPTransport { req in
      if req.url?.path == "/v1/account" && req.httpMethod == "GET" {
        let body = """
          {"userId":"00000000-0000-0000-0000-000000000091","username":"Ada","currentSeasonElo":1250,"lifetimeBestElo":1250,"consentVersion":3,"requiredConsentVersion":3,"badges":[]}
          """
        return HTTPResponse(statusCode: 200, body: Data(body.utf8))
      }
      if req.url?.path == "/v1/account" && req.httpMethod == "DELETE" {
        let code = statusBox.value
        let body =
          code == 409
          ? Data(#"{"code":"activeMatch"}"#.utf8)
          : Data()
        return HTTPResponse(statusCode: code, body: body)
      }
      return HTTPResponse(statusCode: 404, body: Data())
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

    await model.deleteAccount()
    #expect(model.modalErrorMessage?.contains("active online debate") == true)

    statusBox.value = 503
    await model.deleteAccount()
    #expect(model.modalErrorMessage?.contains("restarting") == true)
  }
}

private actor ClosureHTTPTransport: HTTPTransport {
  private let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  init(_ handler: @escaping @Sendable (URLRequest) async throws -> HTTPResponse) {
    self.handler = handler
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

private nonisolated final class StatusCodeBox: @unchecked Sendable {
  private let lock = NSLock()
  private var _value: Int

  init(statusCode: Int) {
    self._value = statusCode
  }

  var value: Int {
    get {
      lock.lock()
      defer { lock.unlock() }
      return _value
    }
    set {
      lock.lock()
      defer { lock.unlock() }
      _value = newValue
    }
  }
}

private actor GatedAccountHTTPTransport: HTTPTransport {
  private let restoreStarted: AsyncGate
  private let releaseRestore: AsyncGate
  private var gatedFirstFetch = false
  private var suspendedMode = false

  init(restoreStarted: AsyncGate, releaseRestore: AsyncGate) {
    self.restoreStarted = restoreStarted
    self.releaseRestore = releaseRestore
  }

  func setSuspendedMode(_ enabled: Bool) {
    suspendedMode = enabled
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    let path = request.url?.path ?? ""
    if path == "/v1/account" {
      if !gatedFirstFetch {
        gatedFirstFetch = true
        await restoreStarted.open()
        await releaseRestore.wait()
      }
      if suspendedMode {
        let body = try JSONEncoder().encode(["code": "accountSuspended", "message": "Banned"])
        return HTTPResponse(statusCode: 403, body: body)
      }
      let body = """
        {"userId":"00000000-0000-0000-0000-000000000077","username":"Ada","currentSeasonElo":1250,"lifetimeBestElo":1250,"consentVersion":3,"requiredConsentVersion":3,"badges":[]}
        """
      return HTTPResponse(statusCode: 200, body: Data(body.utf8))
    }
    if path == "/v1/auth/apple/challenge" {
      let body = """
        {"nonce":"nonce-123","expiresAt":"2030-01-01T00:00:00Z"}
        """
      return HTTPResponse(statusCode: 200, body: Data(body.utf8))
    }
    if path == "/v1/auth/apple/delete-suspended" {
      return HTTPResponse(statusCode: 204, body: Data())
    }
    return HTTPResponse(statusCode: 404, body: Data())
  }
}

private actor AsyncGate {
  private var isOpen = false
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func open() {
    isOpen = true
    let list = waiters
    waiters.removeAll()
    for w in list { w.resume() }
  }

  func wait() async {
    if isOpen { return }
    await withCheckedContinuation { cont in
      waiters.append(cont)
    }
  }
}

private nonisolated final class ChallengeCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0

  func next() -> Int {
    lock.lock()
    defer { lock.unlock() }
    value += 1
    return value
  }
}

private actor FailingClearTokenStore: TokenStoring {
  struct ClearError: Error {}
  private var token: String?

  init(initialToken: String?) {
    self.token = initialToken
  }

  func loadToken() async throws -> String? { token }
  func saveToken(_ token: String) async throws { self.token = token }
  func clearToken() async throws { throw ClearError() }
}
