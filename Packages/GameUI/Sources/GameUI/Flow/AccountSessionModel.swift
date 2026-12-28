import AuthenticationServices
import CryptoKit
import Foundation
import GameClient
import Observation

/// Signed-in account state for online play.
public nonisolated enum AccountSessionState: Equatable, Sendable {
  case signedOut
  case signedIn(ClientAccount)
}

/// Active modal surface presented by `AccountSessionModel`.
public nonisolated enum AccountModal: Equatable, Sendable {
  case signIn
  case username
  case consent
  case account
  case deleteConfirm
  case deleting
  case deleteReceipt
  case sessionMoved
}

/// Client-side validation state for the Stage Name form (`text-limits` rule).
public nonisolated enum StageNameValidation: Equatable, Sendable {
  case empty
  case tooShort(min: Int)
  case invalidCharacters
  case tooManyDigits
  case valid
  case softWarning(count: Int, softLimit: Int, hardLimit: Int)
  case tooLong(count: Int, hardLimit: Int)

  public var canSubmit: Bool {
    switch self {
    case .valid, .softWarning: true
    default: false
    }
  }

  public var guidanceMessage: String? {
    switch self {
    case .empty:
      return "Enter 3 to 16 characters (letters, digits, or underscore)."
    case .tooShort(let min):
      return "Use at least \(min) characters."
    case .invalidCharacters:
      return "Start with a letter and use only A-Z, 0-9, or _."
    case .tooManyDigits:
      return "Avoid 7 or more digits in a row."
    case .valid:
      return nil
    case .softWarning(let count, _, let hardLimit):
      return "\(count)/\(hardLimit) characters. Shorter names fit cleanly on stage."
    case .tooLong(let count, let hardLimit):
      return "Too long (\(count)/\(hardLimit)). Shorten to \(hardLimit) characters or fewer."
    }
  }
}

/// Abstraction for checking Sign in with Apple credential state on launch/foreground.
public nonisolated protocol AppleCredentialStateChecking: Sendable {
  func credentialState(forUserID userID: String) async
    -> ASAuthorizationAppleIDProvider
    .CredentialState
}

public nonisolated struct LiveAppleCredentialStateChecker: AppleCredentialStateChecking, Sendable {
  public init() {}

  public func credentialState(forUserID userID: String) async
    -> ASAuthorizationAppleIDProvider
    .CredentialState
  {
    await withCheckedContinuation { continuation in
      ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in
        continuation.resume(returning: state)
      }
    }
  }
}

/// Owns Sign in with Apple authentication, stage name claiming, consent, account management,
/// account deletion, and session-moved notices.
@MainActor
@Observable
public final class AccountSessionModel {
  public nonisolated static let usernameMinLength = 3
  public nonisolated static let usernameSoftLimit = 12
  public nonisolated static let usernameHardLimit = 16
  public nonisolated static let privacyPolicyURL = URL(
    string: "https://surrealdente.com/surrealpolitik/privacy"
  )!

  public private(set) var sessionState: AccountSessionState = .signedOut
  public private(set) var activeModal: AccountModal?
  public private(set) var isWorking: Bool = false
  public private(set) var modalErrorMessage: String?
  public private(set) var bannerNotice: String?
  public private(set) var pendingOnlinePlay: Bool = false

  private let accountClient: AccountHTTPClient
  private let tokenStore: any TokenStoring
  private let appleUserIDStore: any TokenStoring
  private let credentialChecker: any AppleCredentialStateChecking
  private let nowProvider: @MainActor () -> Date

  private var pendingNonce: String?

  public var onReadyToQueueOnline: (@MainActor () -> Void)?
  public var onActiveMatchDetected: (@MainActor (UUID) -> Void)?
  public var onSignedOut: (@MainActor () -> Void)?

  public init(
    accountClient: AccountHTTPClient,
    tokenStore: any TokenStoring,
    appleUserIDStore: any TokenStoring = KeychainTokenStore(account: "apple_user_id"),
    credentialChecker: any AppleCredentialStateChecking = LiveAppleCredentialStateChecker(),
    nowProvider: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.accountClient = accountClient
    self.tokenStore = tokenStore
    self.appleUserIDStore = appleUserIDStore
    self.credentialChecker = credentialChecker
    self.nowProvider = nowProvider
  }

  // MARK: - Computed Projections

  public var account: ClientAccount? {
    if case .signedIn(let account) = sessionState {
      return account
    }
    return nil
  }

  public var isSignedIn: Bool {
    account != nil
  }

  public var hasUsername: Bool {
    guard let name = account?.username else { return false }
    return !name.isEmpty
  }

  public var hasCurrentConsent: Bool {
    guard let account else { return false }
    return (account.consentVersion ?? 0) >= account.requiredConsentVersion
  }

  public var homeAccountPillTitle: String {
    guard let account else { return "Sign In" }
    if let username = account.username, !username.isEmpty {
      return username
    }
    return "Account"
  }

  public var isBarrierDismissDisabled: Bool {
    isWorking || activeModal == .deleting || activeModal == .deleteReceipt
      || activeModal == .sessionMoved
  }

  public var usernameCooldownDate: Date? {
    guard let nextDate = account?.usernameNextChangeAt else { return nil }
    return nextDate > nowProvider() ? nextDate : nil
  }

  public var canEditUsername: Bool {
    usernameCooldownDate == nil
  }

  // MARK: - Stage Name Validation (Shared Single Source of Truth)

  public nonisolated static func validateStageName(_ raw: String) -> StageNameValidation {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      return .empty
    }
    if trimmed.count > usernameHardLimit {
      return .tooLong(count: trimmed.count, hardLimit: usernameHardLimit)
    }
    if trimmed.count < usernameMinLength {
      return .tooShort(min: usernameMinLength)
    }
    let scalars = Array(trimmed.unicodeScalars)
    guard let first = scalars.first,
      (first >= "A" && first <= "Z") || (first >= "a" && first <= "z")
    else {
      return .invalidCharacters
    }
    var consecutiveDigits = 0
    for scalar in scalars {
      let isLetter = (scalar >= "A" && scalar <= "Z") || (scalar >= "a" && scalar <= "z")
      let isDigit = scalar >= "0" && scalar <= "9"
      let isUnderscore = scalar == "_"
      guard isLetter || isDigit || isUnderscore else {
        return .invalidCharacters
      }
      if isDigit {
        consecutiveDigits += 1
        if consecutiveDigits >= 7 {
          return .tooManyDigits
        }
      } else {
        consecutiveDigits = 0
      }
    }
    if trimmed.count > usernameSoftLimit {
      return .softWarning(
        count: trimmed.count,
        softLimit: usernameSoftLimit,
        hardLimit: usernameHardLimit
      )
    }
    return .valid
  }

  // MARK: - Entry Points & Navigation

  /// Routes `Play Online ->` through Sign In -> Stage Name -> Consent if missing, then queues.
  public func requestPlayOnline() {
    modalErrorMessage = nil
    pendingOnlinePlay = true
    advanceOnboardingOrQueue()
  }

  /// Opens Sign In if signed out, or Account sheet if signed in (even before claiming a stage name!).
  public func openAccountOrSignIn() {
    modalErrorMessage = nil
    pendingOnlinePlay = false
    if isSignedIn {
      activeModal = .account
    } else {
      activeModal = .signIn
    }
  }

  public func openStageNameEditor() {
    guard isSignedIn, canEditUsername else { return }
    modalErrorMessage = nil
    activeModal = .username
  }

  public func openDeleteConfirmation() {
    guard isSignedIn else { return }
    modalErrorMessage = nil
    activeModal = .deleteConfirm
  }

  public func dismissModal() {
    guard !isBarrierDismissDisabled else { return }
    modalErrorMessage = nil
    pendingOnlinePlay = false
    activeModal = nil
  }

  public func dismissDeleteReceipt() {
    guard activeModal == .deleteReceipt else { return }
    modalErrorMessage = nil
    activeModal = nil
  }

  public func dismissSessionMoved() {
    guard activeModal == .sessionMoved else { return }
    modalErrorMessage = nil
    activeModal = nil
  }

  public func dismissBannerNotice() {
    bannerNotice = nil
  }

  public func reportNotice(_ message: String) {
    bannerNotice = message
  }

  // MARK: - Lifecycle & Foreground Checks

  /// Called on app launch and foreground: checks Sign in with Apple credential state and runs
  /// a single `GET /v1/account` if a session token is present (never polls).
  public func refreshSessionOnForeground() async {
    let existingToken: String?
    do {
      existingToken = try await tokenStore.loadToken()
    } catch {
      bannerNotice = "Could not read your saved session on this device."
      return
    }
    guard let existingToken, !existingToken.isEmpty else {
      if isSignedIn {
        sessionState = .signedOut
      }
      return
    }

    if let appleUserID = try? await appleUserIDStore.loadToken(), !appleUserID.isEmpty {
      let state = await credentialChecker.credentialState(forUserID: appleUserID)
      if state == .revoked || state == .notFound {
        await clearLocalSession(
          notice: "Your Apple ID session was revoked. Sign in again to play online."
        )
        return
      }
    }

    do {
      let fetched = try await accountClient.fetchAccount()
      sessionState = .signedIn(fetched)
      if let activeMatchId = fetched.activeMatchId {
        onActiveMatchDetected?(activeMatchId)
      }
    } catch let error {
      if case .server(let statusCode, _, _, _) = error, statusCode == 401 {
        await clearLocalSession(
          notice: "Your session expired. Sign in again to play online."
        )
      } else if case .missingSessionToken = error {
        sessionState = .signedOut
      }
    }
  }

  // MARK: - Sign in with Apple

  /// Requests a single-use server nonce and returns its SHA-256 hex digest for Apple's request.
  public func prepareAppleSignInRequest() async -> String? {
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      let challenge = try await accountClient.requestChallenge()
      pendingNonce = challenge.nonce
      return Self.sha256Hex(challenge.nonce)
    } catch {
      modalErrorMessage = describe(error)
      return nil
    }
  }

  /// Completes Sign in with Apple by exchanging the credential with the server.
  public func completeAppleSignIn(
    identityToken: String,
    authorizationCode: String,
    appleUserID: String
  ) async {
    guard let nonce = pendingNonce else {
      modalErrorMessage = "Sign-in challenge expired. Please try again."
      return
    }
    pendingNonce = nil
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      let session = try await accountClient.signInWithApple(
        nonce: nonce,
        identityToken: identityToken,
        authorizationCode: authorizationCode
      )
      try? await appleUserIDStore.saveToken(appleUserID)
      sessionState = .signedIn(session.account)
      if pendingOnlinePlay {
        advanceOnboardingOrQueue()
      } else {
        activeModal = nil
      }
    } catch {
      modalErrorMessage = describe(error)
    }
  }

  public func handleAppleSignInFailure(_ error: any Error) {
    pendingNonce = nil
    if let authError = error as? ASAuthorizationError, authError.code == .canceled {
      modalErrorMessage = nil
      return
    }
    modalErrorMessage = "Sign in with Apple couldn't finish. Please try again."
  }

  // MARK: - Stage Name

  public func claimUsername(_ raw: String) async {
    let validation = Self.validateStageName(raw)
    guard validation.canSubmit else {
      modalErrorMessage = validation.guidanceMessage
      return
    }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      let updated = try await accountClient.updateUsername(trimmed)
      sessionState = .signedIn(updated)
      if pendingOnlinePlay {
        advanceOnboardingOrQueue()
      } else {
        activeModal = .account
      }
    } catch {
      await handleAccountMutationError(error)
    }
  }

  // MARK: - Consent

  public func acceptConsent() async {
    guard let account else { return }
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      let updated = try await accountClient.acceptConsent(version: account.requiredConsentVersion)
      sessionState = .signedIn(updated)
      if pendingOnlinePlay {
        advanceOnboardingOrQueue()
      } else {
        activeModal = nil
      }
    } catch {
      await handleAccountMutationError(error)
    }
  }

  public func withdrawConsent() async {
    guard isSignedIn else { return }
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      let updated = try await accountClient.withdrawConsent()
      sessionState = .signedIn(updated)
      bannerNotice = "Online consent withdrawn. Saved stances were cleared and online play paused."
    } catch {
      await handleAccountMutationError(error)
    }
  }

  // MARK: - Sign Out & Account Deletion

  public func signOut() async {
    isWorking = true
    modalErrorMessage = nil
    defer { isWorking = false }

    do {
      try await accountClient.signOut()
    } catch {
      // AccountHTTPClient clears the local token even if the network request fails.
    }
    try? await appleUserIDStore.clearToken()
    pendingOnlinePlay = false
    sessionState = .signedOut
    activeModal = nil
    onSignedOut?()
  }

  public func deleteAccount() async {
    guard isSignedIn else { return }
    isWorking = true
    modalErrorMessage = nil
    activeModal = .deleting

    do {
      try await accountClient.deleteAccount()
      try? await appleUserIDStore.clearToken()
      pendingOnlinePlay = false
      sessionState = .signedOut
      isWorking = false
      activeModal = .deleteReceipt
      onSignedOut?()
    } catch {
      // Failure keeps Keychain intact and returns to confirmation with explicit error.
      isWorking = false
      activeModal = .deleteConfirm
      modalErrorMessage = "Couldn't delete your account. Check your connection and try again."
    }
  }

  // MARK: - Driver Session Events

  public func handleSessionMoved() {
    pendingOnlinePlay = false
    modalErrorMessage = nil
    activeModal = .sessionMoved
  }

  public func handleUnauthorized() async {
    await clearLocalSession(
      notice: "Your session expired. Sign in again to play online."
    )
  }

  #if DEBUG
    public func applyDebugSignedInSession(_ session: ClientAuthSession) {
      sessionState = .signedIn(session.account)
      activeModal = nil
      modalErrorMessage = nil
    }
  #endif

  // MARK: - Private Helpers

  private func advanceOnboardingOrQueue() {
    guard isSignedIn else {
      activeModal = .signIn
      return
    }
    guard hasUsername else {
      activeModal = .username
      return
    }
    guard hasCurrentConsent else {
      activeModal = .consent
      return
    }
    activeModal = nil
    pendingOnlinePlay = false
    onReadyToQueueOnline?()
  }

  private func handleAccountMutationError(_ error: ClientHTTPError) async {
    if case .server(let statusCode, _, _, _) = error, statusCode == 401 {
      await clearLocalSession(
        notice: "Your session expired. Sign in again to play online."
      )
      return
    }
    modalErrorMessage = describe(error)
  }

  private func clearLocalSession(notice: String) async {
    try? await tokenStore.clearToken()
    try? await appleUserIDStore.clearToken()
    pendingOnlinePlay = false
    sessionState = .signedOut
    activeModal = nil
    bannerNotice = notice
    onSignedOut?()
  }

  private func describe(_ error: ClientHTTPError) -> String {
    switch error {
    case .server(_, let code, let retryAfter, let message):
      switch code {
      case .usernameTaken:
        return "That stage name is already taken. Try another."
      case .reservedUsername:
        return "That stage name is reserved. Choose another."
      case .invalidUsername:
        return "Use 3 to 16 letters, digits, or underscores, starting with a letter."
      case .usernameCooldown:
        if let retryAfter {
          let formatted = retryAfter.formatted(date: .abbreviated, time: .omitted)
          return "You can change your stage name again on \(formatted)."
        }
        return "Stage names can be changed once every 30 days."
      case .expiredNonce:
        return "Sign-in expired. Please try again."
      case .invalidToken, .unauthorized:
        return "Your session expired. Please sign in again."
      case .invalidConsentVersion:
        return "Please review the latest online debate terms."
      case .activeMatchInProgress:
        return "Finish or forfeit your active debate first."
      case .accountNotFound:
        return "Account not found."
      case .internalError, .unknown:
        return message ?? "Something went wrong. Please try again."
      }
    case .missingSessionToken:
      return "Please sign in first."
    case .tokenStorageFailed:
      return "Could not access Keychain storage on this device."
    case .transportFailed:
      return "Check your connection and try again."
    case .invalidResponse, .decodingFailed, .unexpectedStatus:
      return "The server returned an unexpected response. Please try again."
    }
  }

  public nonisolated static func sha256Hex(_ input: String) -> String {
    let digest = SHA256.hash(data: Data(input.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }
}
