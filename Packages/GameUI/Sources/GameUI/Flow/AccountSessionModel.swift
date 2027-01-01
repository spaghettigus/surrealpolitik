import AuthenticationServices
import CryptoKit
import Foundation
import GameClient
import GameCore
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
  case friendChallenge
  case blockedPlayers
  case reportPlayer(userId: UUID, username: String?)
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
      ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, error in
        if state == .revoked {
          continuation.resume(returning: .revoked)
          return
        }
        if error != nil {
          continuation.resume(returning: .authorized)
          return
        }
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
    string: "https://surrealdente.com/surrealpolitik/privacy/"
  )!
  public nonisolated static let termsOfServiceURL = URL(
    string: "https://surrealdente.com/surrealpolitik/terms/"
  )!
  public nonisolated static let supportURL = URL(
    string: "https://surrealdente.com/surrealpolitik/support/"
  )!

  public private(set) var sessionState: AccountSessionState = .signedOut
  public private(set) var activeModal: AccountModal?
  public private(set) var isWorking: Bool = false
  public private(set) var isPreparingSignInChallenge: Bool = false
  public private(set) var signInHashedNonce: String?
  public private(set) var hasOfflineStoredSession: Bool = false
  public private(set) var isAccountSuspended: Bool = false
  public private(set) var isRestoringSession: Bool = false
  public private(set) var modalErrorMessage: String?
  public private(set) var bannerNotice: String?
  public private(set) var pendingOnlinePlay: Bool = false
  public private(set) var pendingLeagueOpen: Bool = false
  public private(set) var pendingFriendChallenge: Bool = false
  public private(set) var blockedPlayers: [ClientBlockedPlayer] = []
  public private(set) var activeFriendChallenge: ClientCreatedFriendChallenge?
  public private(set) var friendChallengeStatus: ClientFriendChallengeStatusSnapshot?
  public private(set) var isPollingFriendChallenge: Bool = false
  public private(set) var friendChallengeNotice: String?
  public private(set) var prefilledFriendChallengeCode: String?
  public private(set) var partySwitchStatus: ClientPartySwitchStatus?

  private let accountClient: AccountHTTPClient
  private let tokenStore: any TokenStoring
  private let appleUserIDStore: any TokenStoring
  private let credentialChecker: any AppleCredentialStateChecking
  private let nowProvider: @MainActor () -> Date

  private var pendingNonce: String?
  private var challengeGeneration: UInt64 = 0
  private var sessionGeneration: UInt64 = 0
  private var friendChallengeGeneration: UInt64 = 0
  private var friendChallengeETag: String?
  private var isAppInForeground: Bool = true
  private var challengeTask: Task<Void, Never>?
  private var friendChallengePollTask: Task<Void, Never>?
  private var postMatchRefreshTask: Task<Void, Never>?

  public var onReadyToQueueOnline: (@MainActor () -> Void)?
  public var onReadyToOpenLeague: (@MainActor () -> Void)?
  public var onActiveMatchDetected: (@MainActor (UUID) -> Void)?
  public var onPartySwitched: (@MainActor (String) -> Void)?
  public var onSignedIn: (@MainActor () -> Void)?
  public var onSignedOut: (@MainActor () -> Void)?
  /// Returns `false` while a live debate is on screen so Universal Links queue cleanly instead
  /// of covering an active timed turn.
  public var canPresentURLInteractively: (@MainActor () -> Bool)?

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
    if let account {
      if let username = account.username, !username.isEmpty {
        return username
      }
      return "Account"
    }
    if hasOfflineStoredSession {
      return "Account"
    }
    return "Sign In"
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
    pendingLeagueOpen = false
    pendingFriendChallenge = false
    advanceOnboardingOrQueue()
  }

  /// Routes `Challenge Friend` through Sign In -> Stage Name -> Consent if missing, then opens the sheet.
  public func requestFriendChallenge() {
    modalErrorMessage = nil
    friendChallengeNotice = nil
    pendingOnlinePlay = false
    pendingLeagueOpen = false
    pendingFriendChallenge = true
    advanceOnboardingOrQueue()
  }

  /// Parses an incoming Universal Link (`https://<allowed-host>/c/<code>`) and opens the
  /// Friend Challenge sheet in Redeem mode with the 6-character code prefilled.
  @discardableResult
  public func handleIncomingURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased(), scheme == "https",
      let host = url.host?.lowercased(),
      Self.allowedUniversalLinkHosts.contains(host)
    else {
      return false
    }
    let parts = url.pathComponents.filter { $0 != "/" }
    let rawCode: String?
    if parts.count == 2, parts[0].lowercased() == "c" {
      rawCode = parts[1]
    } else if parts.count == 3, parts[0].lowercased() == "surrealpolitik",
      parts[1].lowercased() == "c"
    {
      rawCode = parts[2]
    } else {
      rawCode = nil
    }
    guard let rawCode, let invite = FriendInviteCode(normalizing: rawCode) else {
      return false
    }
    prefilledFriendChallengeCode = invite.value
    // Hold deep links until startup session restore finishes so signed-in players are never
    // flashed a spurious Sign-In sheet on cold launch.
    if isRestoringSession {
      pendingFriendChallenge = true
      return true
    }
    // Never interrupt an active timed debate or a critical/non-dismissible account dialog.
    let interactiveAllowed = canPresentURLInteractively?() ?? true
    let criticalModalActive: Bool =
      switch activeModal {
      case .deleting, .deleteReceipt, .deleteConfirm, .sessionMoved: true
      default: false
      }
    if !interactiveAllowed || criticalModalActive {
      bannerNotice =
        "Friend invite \(invite.value) saved. Open Friend Challenge once you finish."
      return true
    }
    requestFriendChallenge()
    return true
  }

  /// Consumes and clears a pending deep-linked Friend Challenge code once loaded into the form.
  public func consumePrefilledFriendChallengeCode() -> String? {
    let pending = prefilledFriendChallengeCode
    prefilledFriendChallengeCode = nil
    return pending
  }

  private nonisolated static let allowedUniversalLinkHosts: Set<String> = [
    "api.surrealpolitik.surrealdente.com",
    "surrealpolitik.surrealdente.com",
  ]

  /// Opens League when signed in, or prompts Sign in with Apple with an inline notice when signed out.
  public func requestOpenLeague() {
    modalErrorMessage = nil
    pendingOnlinePlay = false
    pendingFriendChallenge = false
    if isSignedIn {
      pendingLeagueOpen = false
      onReadyToOpenLeague?()
    } else {
      pendingLeagueOpen = true
      bannerNotice =
        "Sign in with Apple to view Election standings, Hall of Fame, and season reports."
      activeModal = hasOfflineStoredSession ? .account : .signIn
    }
  }

  /// Opens Sign In if signed out, or Account sheet if signed in (even before claiming a stage name!).
  public func openAccountOrSignIn() {
    modalErrorMessage = nil
    pendingOnlinePlay = false
    pendingLeagueOpen = false
    pendingFriendChallenge = false
    if isSignedIn || hasOfflineStoredSession {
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

  public func openBlockedPlayers() {
    guard isSignedIn else { return }
    modalErrorMessage = nil
    activeModal = .blockedPlayers
    Task { [weak self] in
      await self?.loadBlockedPlayers()
    }
  }

  public func openReportPlayer(userId: UUID, username: String?) {
    guard isSignedIn else { return }
    modalErrorMessage = nil
    activeModal = .reportPlayer(userId: userId, username: username)
  }

  public func loadBlockedPlayers() async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      let fetched = try await accountClient.fetchBlockedPlayerProfiles()
      guard generation == sessionGeneration else { return }
      blockedPlayers = fetched
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
    }
  }

  public func unblockPlayer(userId: UUID) async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      try await accountClient.unblockPlayer(userId: userId)
      guard generation == sessionGeneration else { return }
      blockedPlayers.removeAll { $0.userId == userId }
      bannerNotice = "Candidate unblocked."
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
    }
  }

  public func blockPlayer(userId: UUID) async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      try await accountClient.blockPlayer(userId: userId)
      guard generation == sessionGeneration else { return }
      bannerNotice = "Candidate blocked."
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
      if activeModal == nil, let modalError = modalErrorMessage {
        bannerNotice = modalError
      }
    }
  }

  public func reportPlayer(
    userId: UUID,
    reason: ClientReportReason,
    details: String?
  ) async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      _ = try await accountClient.reportPlayer(
        userId: userId,
        reason: reason,
        details: details
      )
      guard generation == sessionGeneration else { return }
      activeModal = nil
      bannerNotice = "Report submitted. Thank you for keeping the chamber civil."
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
    }
  }

  // MARK: - Friend Challenges (Stateless HTTP + Foreground-Only Conditional Polling)

  public func createFriendChallenge(
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    friendChallengeNotice = nil
    stopFriendChallengePolling()
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      let created = try await accountClient.createFriendChallenge(
        bases: bases,
        partyId: partyId,
        look: look,
        stageLook: stageLook
      )
      guard generation == sessionGeneration else { return }
      activeFriendChallenge = created
      friendChallengeStatus = ClientFriendChallengeStatusSnapshot(
        code: created.code,
        status: .open,
        expiresAt: created.expiresAt,
        matchId: nil,
        efficiencyBps: created.starterEfficiencyBps,
        efficiencyTier: created.starterEfficiencyTier,
        challengerUsername: account?.username,
        challengerPartyId: partyId
      )
      friendChallengeETag = nil
      startForegroundChallengePolling()
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
    }
  }

  /// Performs one conditional `GET /v1/challenges/:code` poll (`If-None-Match` -> 304).
  /// Never runs in the background or when the sheet is closed (preserves Idle Zero-Socket Invariant).
  public func pollActiveFriendChallengeOnce() async {
    guard isSignedIn, activeModal == .friendChallenge, let active = activeFriendChallenge else {
      stopFriendChallengePolling()
      return
    }
    let sessionGen = sessionGeneration
    let pollGen = friendChallengeGeneration
    do {
      let result = try await accountClient.fetchFriendChallengeStatus(
        code: active.code,
        ifNoneMatch: friendChallengeETag
      )
      guard sessionGen == sessionGeneration, pollGen == friendChallengeGeneration else { return }
      switch result {
      case .notModified:
        return
      case .updated(let snapshot, let etag):
        friendChallengeStatus = snapshot
        if let etag { friendChallengeETag = etag }
        switch snapshot.status {
        case .accepted:
          stopFriendChallengePolling()
          activeFriendChallenge = nil
          activeModal = nil
          if let matchId = snapshot.matchId {
            onActiveMatchDetected?(matchId)
          }
        case .expired:
          stopFriendChallengePolling()
          activeFriendChallenge = nil
          friendChallengeNotice = "Your challenge code expired. Issue a fresh code to play."
        case .cancelled:
          stopFriendChallengePolling()
          activeFriendChallenge = nil
          friendChallengeNotice = "That challenge was cancelled."
        case .open, .unknown:
          break
        }
      }
    } catch {
      guard sessionGen == sessionGeneration, pollGen == friendChallengeGeneration else { return }
      if case .server(let statusCode, _, _, _) = error, statusCode == 401 {
        stopFriendChallengePolling()
        await clearLocalSession(
          notice: "Your session expired. Sign in again to play online."
        )
      } else if case .server(_, let code, _, _) = error, code == .challengeNotFound {
        stopFriendChallengePolling()
        activeFriendChallenge = nil
        friendChallengeNotice = "That challenge code is no longer active."
      }
    }
  }

  public func startForegroundChallengePolling(immediate: Bool = false) {
    guard isAppInForeground, activeFriendChallenge != nil, activeModal == .friendChallenge else {
      return
    }
    stopFriendChallengePolling()
    friendChallengeGeneration &+= 1
    let pollGen = friendChallengeGeneration
    isPollingFriendChallenge = true
    friendChallengePollTask = Task { [weak self] in
      if immediate, let self, !Task.isCancelled,
        self.friendChallengeGeneration == pollGen,
        self.isAppInForeground,
        self.activeModal == .friendChallenge,
        self.activeFriendChallenge != nil
      {
        await self.pollActiveFriendChallengeOnce()
      }
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(6))
        guard !Task.isCancelled, let self else { break }
        guard self.friendChallengeGeneration == pollGen,
          self.isAppInForeground,
          self.activeModal == .friendChallenge,
          self.activeFriendChallenge != nil
        else { break }
        await self.pollActiveFriendChallengeOnce()
      }
      if let self, self.friendChallengeGeneration == pollGen {
        self.isPollingFriendChallenge = false
      }
    }
  }

  public func stopFriendChallengePolling() {
    friendChallengeGeneration &+= 1
    friendChallengePollTask?.cancel()
    friendChallengePollTask = nil
    isPollingFriendChallenge = false
  }

  public func cancelActiveFriendChallenge() async {
    guard let code = activeFriendChallenge?.code else { return }
    stopFriendChallengePolling()
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      try await accountClient.cancelFriendChallenge(code: code)
      guard generation == sessionGeneration else { return }
      activeFriendChallenge = nil
      friendChallengeStatus = nil
      friendChallengeETag = nil
      friendChallengeNotice = "Challenge cancelled."
    } catch {
      guard generation == sessionGeneration else { return }
      if case .server(_, let serverCode, _, _) = error, serverCode == .challengeNotFound {
        if let matchedId = await probeAcceptedMatchAfterCancelMiss(
          code: code, generation: generation)
        {
          guard generation == sessionGeneration else { return }
          resetFriendChallengeState(closeModalIfOpen: true)
          onActiveMatchDetected?(matchedId)
          return
        }
        guard generation == sessionGeneration else { return }
        activeFriendChallenge = nil
        friendChallengeStatus = nil
        friendChallengeETag = nil
        friendChallengeNotice = "Challenge already closed."
      } else {
        await handleAccountMutationError(error)
        if generation == sessionGeneration,
          activeFriendChallenge != nil,
          activeModal == .friendChallenge
        {
          startForegroundChallengePolling()
        }
      }
    }
  }

  private func probeAcceptedMatchAfterCancelMiss(code: String, generation: UInt64) async -> UUID? {
    if let polled = try? await accountClient.fetchFriendChallengeStatus(
      code: code, ifNoneMatch: nil),
      generation == sessionGeneration,
      case .updated(let snapshot, _) = polled,
      snapshot.status == .accepted,
      let matchId = snapshot.matchId
    {
      return matchId
    }
    if let refreshed = try? await accountClient.fetchAccount(),
      generation == sessionGeneration
    {
      sessionState = .signedIn(refreshed)
      if let activeMatchId = refreshed.activeMatchId {
        return activeMatchId
      }
    }
    return nil
  }

  public func acceptFriendChallenge(
    rawCode: String,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async {
    guard isSignedIn else { return }
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value else {
      modalErrorMessage =
        "Enter a valid 6-character code (letters and digits 2-9, no vowels or 0/1)."
      return
    }
    stopFriendChallengePolling()
    let generation = sessionGeneration
    isWorking = true
    modalErrorMessage = nil
    friendChallengeNotice = nil
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      let accepted = try await accountClient.acceptFriendChallenge(
        code: normalized,
        bases: bases,
        partyId: partyId,
        look: look,
        stageLook: stageLook
      )
      guard generation == sessionGeneration else { return }
      resetFriendChallengeState(closeModalIfOpen: true)
      onActiveMatchDetected?(accepted.matchId)
    } catch {
      guard generation == sessionGeneration else { return }
      await handleAccountMutationError(error)
      if generation == sessionGeneration,
        activeFriendChallenge != nil,
        activeModal == .friendChallenge
      {
        startForegroundChallengePolling()
      }
    }
  }

  // MARK: - Server-Backed Anti-Carpetbagger Party Switch

  public func refreshPartySwitchStatusIfSignedIn() async {
    guard isSignedIn else { return }
    let generation = sessionGeneration
    do {
      let standings = try await accountClient.fetchElectionStandings(seasonId: nil)
      guard generation == sessionGeneration else { return }
      partySwitchStatus = standings.partySwitchStatus
    } catch {
      // Non-fatal preview hint; actual PUT /v1/account/party enforces server authority.
    }
  }

  public func switchPartyRemote(
    partyId: String,
    bases: CategoryBaseProfile
  ) async -> Result<ClientSwitchPartyResult, ClientHTTPError> {
    guard isSignedIn else { return .failure(.missingSessionToken) }
    let generation = sessionGeneration
    let priorPartyId = account?.partyId
    isWorking = true
    defer {
      if generation == sessionGeneration {
        isWorking = false
      }
    }
    do {
      let result = try await accountClient.switchParty(partyId: partyId, bases: bases)
      guard generation == sessionGeneration else { return .failure(.missingSessionToken) }
      partySwitchStatus = result.partySwitchStatus
      if case .signedIn(let current) = sessionState {
        sessionState = .signedIn(
          ClientAccount(
            userId: current.userId,
            username: current.username,
            usernameNextChangeAt: current.usernameNextChangeAt,
            currentSeasonElo: current.currentSeasonElo,
            lifetimeBestElo: current.lifetimeBestElo,
            consentVersion: current.consentVersion,
            requiredConsentVersion: current.requiredConsentVersion,
            activeMatchId: current.activeMatchId,
            lastMatch: current.lastMatch,
            badges: current.badges,
            partyId: result.partyId
          )
        )
      }
      if result.switchKind == "reinstated" {
        bannerNotice =
          "Party reinstated for online play. Personal Rating is active; Party Electoral Votes resume next quarter."
      }
      onPartySwitched?(result.partyId)
      return .success(result)
    } catch {
      guard generation == sessionGeneration else { return .failure(.missingSessionToken) }
      if case .server(let statusCode, let code, _, _) = error,
        statusCode == 401
          || code == .unauthorized || code == .invalidToken
      {
        await clearLocalSession(
          notice: "Your session expired. Sign in again to switch parties."
        )
        return .failure(error)
      }
      if case .server(_, let code, _, _) = error, code == .partySwitchDenied {
        // Server checks `currentPartyId == targetPartyId` first (`.deniedSameParty`), even during
        // the filing freeze or after the mid-season switch is spent. Keeping the same party lets
        // players refine their 7 personal category bases without consuming or blocking a switch.
        let fallbackStatus =
          partySwitchStatus
          ?? ClientPartySwitchStatus(
            canSwitch: false,
            denialReason: nil,
            graceSwitchUsed: false,
            midSeasonSwitchCount: 0,
            filingFreezeActive: false,
            daysUntilRollover: 0,
            frontrunnerPartyId: nil
          )
        if priorPartyId == partyId {
          // Persist updated personal quiz bases via `PUT /v1/account/bases` so retaking the quiz
          // while keeping the same party updates server-authoritative bases (or surfaces the 24h
          // retake cooldown honestly instead of silently ignoring changes).
          do {
            let updatedProfile = try await accountClient.updateAccountBases(bases)
            guard generation == sessionGeneration else { return .failure(.missingSessionToken) }
            sessionState = .signedIn(updatedProfile)
            return .success(
              ClientSwitchPartyResult(
                partyId: partyId,
                switchKind: "retained",
                partySwitchStatus: fallbackStatus
              )
            )
          } catch let basesError {
            guard generation == sessionGeneration else { return .failure(.missingSessionToken) }
            return .failure(basesError)
          }
        }
        // Cross-device safeguard: if another device already switched to `partyId`, confirm via
        // account fetch before reporting a switch denial.
        if let refreshed = try? await accountClient.fetchAccount(),
          generation == sessionGeneration,
          refreshed.partyId == partyId
        {
          sessionState = .signedIn(refreshed)
          return .success(
            ClientSwitchPartyResult(
              partyId: partyId,
              switchKind: "retained",
              partySwitchStatus: fallbackStatus
            )
          )
        }
      }
      return .failure(error)
    }
  }

  public func describePartySwitchError(_ error: ClientHTTPError) -> String {
    describe(error)
  }

  public func handleAppBackground() {
    isAppInForeground = false
    stopFriendChallengePolling()
  }

  public func handleAppForeground() {
    isAppInForeground = true
    if activeModal == .friendChallenge, activeFriendChallenge != nil {
      startForegroundChallengePolling(immediate: true)
    }
  }

  public func dismissModal() {
    guard !isBarrierDismissDisabled else { return }
    stopFriendChallengePolling()
    challengeGeneration &+= 1
    challengeTask?.cancel()
    challengeTask = nil
    isPreparingSignInChallenge = false
    pendingNonce = nil
    signInHashedNonce = nil
    modalErrorMessage = nil
    friendChallengeNotice = nil
    pendingOnlinePlay = false
    pendingLeagueOpen = false
    pendingFriendChallenge = false
    activeModal = nil
  }

  public func clearModalError() {
    modalErrorMessage = nil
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
    isRestoringSession = true
    defer {
      isRestoringSession = false
      if pendingFriendChallenge, let code = prefilledFriendChallengeCode {
        let interactiveAllowed = canPresentURLInteractively?() ?? true
        let criticalModalActive: Bool =
          switch activeModal {
          case .deleting, .deleteReceipt, .deleteConfirm, .sessionMoved: true
          default: false
          }
        if !interactiveAllowed || criticalModalActive {
          pendingFriendChallenge = false
          bannerNotice =
            "Friend invite \(code) saved. Open Friend Challenge once you finish."
        } else if activeModal == nil {
          requestFriendChallenge()
        }
      }
    }
    let existingToken: String?
    do {
      existingToken = try await tokenStore.loadToken()
    } catch {
      bannerNotice = "Could not read your saved session on this device."
      return
    }
    guard let existingToken, !existingToken.isEmpty else {
      hasOfflineStoredSession = false
      if isSignedIn {
        resetSessionScopedState()
        sessionState = .signedOut
        onSignedOut?()
      }
      return
    }

    let storedAppleUserID: String?
    do {
      storedAppleUserID = try await appleUserIDStore.loadToken()
    } catch {
      storedAppleUserID = nil
      bannerNotice = "Could not verify your Apple ID status on this device."
    }

    if let appleUserID = storedAppleUserID, !appleUserID.isEmpty {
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
      hasOfflineStoredSession = false
      isAccountSuspended = false
      sessionState = .signedIn(fetched)
      if activeModal == .signIn {
        activeModal = nil
      }
      if let activeMatchId = fetched.activeMatchId {
        resetFriendChallengeState(closeModalIfOpen: true)
        onActiveMatchDetected?(activeMatchId)
      }
    } catch let error {
      if case .server(let statusCode, let code, _, _) = error,
        statusCode == 403 && code == .accountSuspended
      {
        isAccountSuspended = true
        await clearLocalSession(
          notice:
            "This account has been suspended. Sign in to delete your account data, or contact support."
        )
      } else if case .server(let statusCode, _, _, _) = error, statusCode == 401 {
        await clearLocalSession(
          notice: "Your session expired. Sign in again to play online."
        )
      } else if case .missingSessionToken = error {
        resetSessionScopedState()
        hasOfflineStoredSession = false
        sessionState = .signedOut
        onSignedOut?()
      } else {
        hasOfflineStoredSession = true
        bannerNotice = "Offline: couldn't refresh your account."
      }
    }
  }

  // MARK: - Sign in with Apple

  /// Requests a single-use server nonce and updates `signInHashedNonce` for Apple's request.
  public func prepareSignInChallenge(preserveError: Bool = false) async {
    challengeGeneration &+= 1
    let generation = challengeGeneration
    isPreparingSignInChallenge = true
    pendingNonce = nil
    signInHashedNonce = nil
    if !preserveError {
      modalErrorMessage = nil
    }
    defer {
      if generation == challengeGeneration {
        isPreparingSignInChallenge = false
      }
    }

    do {
      let challenge = try await accountClient.requestChallenge()
      guard generation == challengeGeneration else { return }
      pendingNonce = challenge.nonce
      signInHashedNonce = Self.sha256Hex(challenge.nonce)
    } catch {
      guard generation == challengeGeneration else { return }
      if !preserveError || modalErrorMessage == nil {
        modalErrorMessage = describe(error)
      }
    }
  }

  /// Requests a single-use server nonce and returns its SHA-256 hex digest for Apple's request.
  public func prepareAppleSignInRequest() async -> String? {
    await prepareSignInChallenge()
    return signInHashedNonce
  }

  /// Completes Sign in with Apple by exchanging the credential with the server.
  public func completeAppleSignIn(
    identityToken: String,
    authorizationCode: String,
    appleUserID: String
  ) async {
    guard let nonce = pendingNonce else {
      modalErrorMessage = "Sign-in challenge expired. Please try again."
      await prepareSignInChallenge(preserveError: true)
      return
    }
    pendingNonce = nil
    signInHashedNonce = nil
    isWorking = true
    modalErrorMessage = nil

    do {
      let session = try await accountClient.signInWithApple(
        nonce: nonce,
        identityToken: identityToken,
        authorizationCode: authorizationCode
      )
      do {
        try await appleUserIDStore.saveToken(appleUserID)
      } catch {
        bannerNotice =
          "Signed in, but could not save Apple ID verification state on this device."
      }
      hasOfflineStoredSession = false
      isAccountSuspended = false
      sessionState = .signedIn(session.account)
      isWorking = false
      onSignedIn?()
      if pendingOnlinePlay || pendingFriendChallenge {
        advanceOnboardingOrQueue()
      } else if pendingLeagueOpen {
        pendingLeagueOpen = false
        activeModal = nil
        bannerNotice = nil
        onReadyToOpenLeague?()
      } else {
        activeModal = nil
      }
    } catch {
      isWorking = false
      if case .server(let statusCode, let code, _, _) = error,
        statusCode == 403 && code == .accountSuspended
      {
        isAccountSuspended = true
      }
      modalErrorMessage = describe(error)
      await prepareSignInChallenge(preserveError: true)
    }
  }

  /// Completes deletion-only re-verification for a suspended account (App Store Guideline 5.1.1(v)).
  public func completeSuspendedAccountDeletion(
    identityToken: String,
    authorizationCode: String
  ) async {
    guard let nonce = pendingNonce else {
      modalErrorMessage = "Verification challenge expired. Please try again."
      await prepareSignInChallenge(preserveError: true)
      return
    }
    pendingNonce = nil
    signInHashedNonce = nil
    isWorking = true
    modalErrorMessage = nil
    activeModal = .deleting

    do {
      try await accountClient.deleteSuspendedAccount(
        nonce: nonce,
        identityToken: identityToken,
        authorizationCode: authorizationCode
      )
      try? await appleUserIDStore.clearToken()
      resetSessionScopedState()
      hasOfflineStoredSession = false
      isAccountSuspended = false
      sessionState = .signedOut
      isWorking = false
      onSignedOut?()
      activeModal = .deleteReceipt
    } catch {
      isWorking = false
      activeModal = .signIn
      modalErrorMessage = describe(error)
      await prepareSignInChallenge(preserveError: true)
    }
  }

  public func handleAppleSignInFailure(_ error: any Error) {
    pendingNonce = nil
    signInHashedNonce = nil
    if let authError = error as? ASAuthorizationError, authError.code == .canceled {
      modalErrorMessage = nil
    } else {
      modalErrorMessage = "Sign in with Apple couldn't finish. Please try again."
    }
    challengeTask?.cancel()
    challengeTask = Task { [weak self] in
      await self?.prepareSignInChallenge(preserveError: true)
    }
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
      if pendingOnlinePlay || pendingFriendChallenge {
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
      if pendingOnlinePlay || pendingFriendChallenge {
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
    } catch ClientHTTPError.tokenStorageFailed {
      let message = "Could not clear your saved session from Keychain on this device."
      modalErrorMessage = message
      bannerNotice = message
      return
    } catch {
      // AccountHTTPClient already cleared the local session token on non-storage errors.
    }

    do {
      try await appleUserIDStore.clearToken()
    } catch {
      bannerNotice = "Signed out, but could not clear Apple ID verification state from Keychain."
    }

    resetSessionScopedState()
    hasOfflineStoredSession = false
    sessionState = .signedOut
    onSignedOut?()
  }

  public func deleteAccount() async {
    guard isSignedIn else { return }
    isWorking = true
    modalErrorMessage = nil
    activeModal = .deleting

    do {
      try await accountClient.deleteAccountRemote()
    } catch let error {
      isWorking = false
      if case .server(let statusCode, _, _, _) = error, statusCode == 401 {
        await clearLocalSession(
          notice: "Your session expired. Sign in again to manage your account."
        )
        return
      }
      if case .missingSessionToken = error {
        await clearLocalSession(
          notice: "Your session expired. Sign in again to manage your account."
        )
        return
      }
      switch error {
      case .server(let statusCode, _, _, let serverMessage):
        activeModal = .deleteConfirm
        let cleanedMessage =
          serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
          ? serverMessage : nil
        if statusCode == 409 {
          modalErrorMessage =
            cleanedMessage
            ?? "Finish or forfeit your active online debate before deleting your account."
        } else if statusCode == 503 {
          modalErrorMessage =
            cleanedMessage
            ?? "Server is restarting for an update. Please try again in a moment."
        } else {
          modalErrorMessage =
            cleanedMessage
            ?? "Couldn't delete your account right now. Please try again."
        }
        return
      case .unexpectedStatus(let statusCode, _):
        activeModal = .deleteConfirm
        if statusCode == 409 {
          modalErrorMessage =
            "Finish or forfeit your active online debate before deleting your account."
        } else if statusCode == 503 {
          modalErrorMessage =
            "Server is restarting for an update. Please try again in a moment."
        } else {
          modalErrorMessage = "Couldn't delete your account right now. Please try again."
        }
        return
      default:
        break
      }
      // Failure keeps Keychain intact and returns to confirmation with explicit error.
      activeModal = .deleteConfirm
      modalErrorMessage = "Couldn't delete your account. Check your connection and try again."
      return
    }

    // Server returned 204: deletion succeeded. Always advance to receipt even if Keychain fails.
    var cleanupFailed = false
    do {
      try await tokenStore.clearToken()
    } catch {
      cleanupFailed = true
    }
    do {
      try await appleUserIDStore.clearToken()
    } catch {
      cleanupFailed = true
    }
    if cleanupFailed {
      bannerNotice =
        "Your account was deleted, but this device's Keychain could not be cleared."
    }

    resetSessionScopedState()
    hasOfflineStoredSession = false
    sessionState = .signedOut
    activeModal = .deleteReceipt
    onSignedOut?()
  }

  // MARK: - Driver Session Events

  /// Immediately updates the signed-in account's rating after a finished online match and
  /// triggers a non-blocking background account refresh.
  public func applyFinishedMatchRating(_ change: ClientRatingChange) {
    guard case .signedIn(let current) = sessionState else { return }
    let updatedBest = max(current.lifetimeBestElo, change.after)
    let updated = ClientAccount(
      userId: current.userId,
      username: current.username,
      usernameNextChangeAt: current.usernameNextChangeAt,
      currentSeasonElo: change.after,
      lifetimeBestElo: updatedBest,
      consentVersion: current.consentVersion,
      requiredConsentVersion: current.requiredConsentVersion,
      activeMatchId: nil,
      lastMatch: current.lastMatch,
      badges: current.badges,
      partyId: current.partyId
    )
    sessionState = .signedIn(updated)

    let targetUserId = current.userId
    postMatchRefreshTask?.cancel()
    postMatchRefreshTask = Task { [weak self] in
      guard let self else { return }
      do {
        let fetched = try await self.accountClient.fetchAccount()
        guard !Task.isCancelled else { return }
        if case .signedIn(let latest) = self.sessionState, latest.userId == targetUserId {
          self.sessionState = .signedIn(fetched)
        }
      } catch {
        // Keep the optimistic post-match rating if the background refresh fails or is cancelled.
      }
    }
  }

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

    /// Deterministic debug-only visual stage setup for full-route simulator screenshot review.
    public func applyDebugVisualStage(_ stage: String) {
      let currentConsent = AccountHTTPClient.currentConsentVersion
      let sampleSignedInNoBadges = ClientAccount(
        userId: UUID(),
        username: "BaronessVex",
        usernameNextChangeAt: nil,
        currentSeasonElo: 1_284,
        lifetimeBestElo: 1_512,
        consentVersion: currentConsent,
        requiredConsentVersion: currentConsent,
        activeMatchId: nil,
        lastMatch: nil,
        badges: []
      )
      let sampleSignedIn = ClientAccount(
        userId: UUID(),
        username: "BaronessVex",
        usernameNextChangeAt: nil,
        currentSeasonElo: 1_284,
        lifetimeBestElo: 1_512,
        consentVersion: currentConsent,
        requiredConsentVersion: currentConsent,
        activeMatchId: nil,
        lastMatch: nil,
        badges: [
          ClientSeasonBadge(
            seasonId: "2026-Q3",
            badge: .seasonChampion,
            awardedAt: Date(timeIntervalSince1970: 1_790_812_800)
          ),
          ClientSeasonBadge(
            seasonId: "2026-Q2",
            badge: .seasonPodium,
            awardedAt: Date(timeIntervalSince1970: 1_782_864_000)
          ),
          ClientSeasonBadge(
            seasonId: "2026-Q1",
            badge: .seasonTopTen,
            awardedAt: Date(timeIntervalSince1970: 1_774_915_200)
          ),
        ]
      )
      let sampleNeedsName = ClientAccount(
        userId: UUID(),
        username: nil,
        usernameNextChangeAt: nil,
        currentSeasonElo: 1_200,
        lifetimeBestElo: 1_200,
        consentVersion: nil,
        requiredConsentVersion: currentConsent,
        activeMatchId: nil,
        lastMatch: nil
      )
      let sampleNeedsConsent = ClientAccount(
        userId: UUID(),
        username: "BaronessVex",
        usernameNextChangeAt: nil,
        currentSeasonElo: 1_240,
        lifetimeBestElo: 1_512,
        consentVersion: nil,
        requiredConsentVersion: currentConsent,
        activeMatchId: nil,
        lastMatch: nil
      )

      modalErrorMessage = nil
      bannerNotice = nil
      hasOfflineStoredSession = false

      switch stage {
      case "online-home", "online-queue", "online-queue-closing", "online-queue-computer",
        "online-debate", "online-reconnecting", "online-forfeit-confirm",
        "online-result-forfeit", "online-result-elo", "online-result-rematch",
        "debate-v4-stakes", "debate-rival-card", "debate-general-election",
        "debate-party-primary", "debate-grudge-banner", "result-election", "league-election",
        "league-standings", "league-unranked",
        "league-hall", "league-hall-closing", "league-matrix", "league-loyalty",
        "league-parts", "league-privacy-gate", "league-stats", "league-player-profile":
        sessionState = .signedIn(sampleSignedIn)
        activeModal = nil
      case "online-friend-challenge":
        sessionState = .signedIn(sampleSignedIn)
        activeFriendChallenge = ClientCreatedFriendChallenge(
          code: "K7M9PX",
          shareUrl: "https://surrealpolitik.app/c/K7M9PX",
          expiresAt: nowProvider().addingTimeInterval(14 * 60),
          starterEfficiencyBps: 10_000,
          starterEfficiencyTier: .full,
          weeklyFriendMatchesUsed: 4,
          weeklyFullCap: 10,
          weeklyHardCap: 22
        )
        friendChallengeStatus = ClientFriendChallengeStatusSnapshot(
          code: "K7M9PX",
          status: .open,
          expiresAt: nowProvider().addingTimeInterval(14 * 60),
          matchId: nil,
          efficiencyBps: 10_000,
          efficiencyTier: .full,
          challengerUsername: "BaronessVex",
          challengerPartyId: PoliticalPartyCatalog.hornedUpID
        )
        activeModal = .friendChallenge
      case "online-report-player":
        sessionState = .signedIn(sampleSignedIn)
        activeModal = .reportPlayer(
          userId: UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF")!,
          username: "LordOctavius"
        )
      case "online-blocked-players":
        sessionState = .signedIn(sampleSignedIn)
        blockedPlayers = [
          ClientBlockedPlayer(
            userId: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            username: "DukeHeckler",
            blockedAt: Date(timeIntervalSince1970: 1_795_000_000)
          ),
          ClientBlockedPlayer(
            userId: UUID(uuidString: "22222222-3333-4444-5555-666666666666")!,
            username: "SirFilibuster",
            blockedAt: Date(timeIntervalSince1970: 1_794_500_000)
          ),
        ]
        activeModal = .blockedPlayers
      case "online-signin":
        sessionState = .signedOut
        signInHashedNonce = "debug-preview-nonce"
        activeModal = .signIn
      case "online-username":
        sessionState = .signedIn(sampleNeedsName)
        activeModal = .username
      case "online-consent":
        sessionState = .signedIn(sampleNeedsConsent)
        activeModal = .consent
      case "online-account":
        sessionState = .signedIn(sampleSignedInNoBadges)
        activeModal = .account
      case "online-account-badges":
        sessionState = .signedIn(sampleSignedIn)
        activeModal = .account
      case "online-delete-confirm":
        sessionState = .signedIn(sampleSignedIn)
        activeModal = .deleteConfirm
      case "online-delete-receipt":
        sessionState = .signedOut
        activeModal = .deleteReceipt
      case "online-session-moved":
        sessionState = .signedIn(sampleSignedIn)
        activeModal = .sessionMoved
      default:
        break
      }
    }
  #endif

  // MARK: - Private Helpers

  private func advanceOnboardingOrQueue() {
    guard isSignedIn else {
      activeModal = hasOfflineStoredSession ? .account : .signIn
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
    if pendingFriendChallenge {
      pendingFriendChallenge = false
      activeModal = .friendChallenge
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

  private func resetFriendChallengeState(closeModalIfOpen: Bool) {
    stopFriendChallengePolling()
    activeFriendChallenge = nil
    friendChallengeStatus = nil
    friendChallengeETag = nil
    friendChallengeNotice = nil
    if closeModalIfOpen && activeModal == .friendChallenge {
      activeModal = nil
    }
  }

  private func resetSessionScopedState(preservePendingFriendInvite: Bool = false) {
    postMatchRefreshTask?.cancel()
    postMatchRefreshTask = nil
    stopFriendChallengePolling()
    sessionGeneration &+= 1
    isWorking = false
    blockedPlayers = []
    activeFriendChallenge = nil
    friendChallengeStatus = nil
    friendChallengeETag = nil
    friendChallengeNotice = nil
    partySwitchStatus = nil
    pendingOnlinePlay = false
    pendingLeagueOpen = false
    if !preservePendingFriendInvite {
      pendingFriendChallenge = false
    }
    activeModal = nil
  }

  private func clearLocalSession(notice: String) async {
    var tokenClearFailed = false
    var appleClearFailed = false
    do {
      try await tokenStore.clearToken()
    } catch {
      tokenClearFailed = true
    }
    do {
      try await appleUserIDStore.clearToken()
    } catch {
      appleClearFailed = true
    }

    resetSessionScopedState(preservePendingFriendInvite: true)
    if tokenClearFailed {
      hasOfflineStoredSession = true
      bannerNotice = "Could not clear your saved session from Keychain on this device."
      onSignedOut?()
      return
    }

    hasOfflineStoredSession = false
    sessionState = .signedOut
    bannerNotice =
      appleClearFailed
      ? "\(notice) Could not clear Apple ID state from Keychain."
      : notice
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
      case .invalidSeasonId:
        return "That season identifier is not valid."
      case .seasonNotFound:
        return "That season could not be found."
      case .invalidPassSeason:
        return "That Content Pass season is not valid."
      case .passNotOwned:
        return "Purchase that Content Pass first."
      case .passAlreadyCompleted:
        return "That Content Pass is already complete."
      case .purchasesDisabled:
        return "Content Pass purchases are not open yet."
      case .invalidPurchaseReceipt:
        return "Could not verify that App Store purchase."
      case .purchaseBoundToAnotherAccount:
        return "That App Store purchase is already linked to another Surrealpolitik account."
      case .purchaseRevoked:
        return "That App Store purchase was refunded or revoked."
      case .inappropriateUsername:
        return "That stage name isn't allowed. Pick a different name."
      case .playerNotFound:
        return "That candidate profile could not be found."
      case .cannotReportSelf:
        return "You cannot report your own account."
      case .reportAlreadySubmitted:
        return "You have already reported this candidate."
      case .userBlocked:
        return "You have blocked that candidate."
      case .challengeNotFound:
        return "Challenge code not found or no longer active."
      case .challengeExpired:
        return "That friend challenge code has expired."
      case .cannotChallengeSelf:
        return "You cannot accept your own challenge code."
      case .filingFreezeActive:
        return "Party switching is locked during the final 14 days of the season."
      case .frontrunnerEmbargo:
        return "You cannot switch into the leading #1 party after Day 7."
      case .partySwitchDenied:
        return "Your seasonal party switch is not available right now."
      case .accountSuspended:
        return "This account has been suspended. Contact support if you believe this is a mistake."
      case .basesCooldown:
        if let retryAfter {
          let formatted = retryAfter.formatted(date: .abbreviated, time: .shortened)
          return "You can update your online quiz stances again after \(formatted)."
        }
        return "You can update your online quiz stances once every 24 hours."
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
