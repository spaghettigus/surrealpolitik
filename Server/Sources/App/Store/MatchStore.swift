import Foundation
import GameCore
import GameWire

public enum MatchStoreError: Error, Equatable, Sendable {
  /// The `room_epoch` fence matched no row: another owner holds the match, or it has finished.
  case fencedOut
  case userAlreadyInActiveMatch(userId: UUID)
  case matchNotFound
  case matchNotInProgress
  case invalidRules(String)
  case turnStateConflict(String)
  case replayMismatch(turnIndex: Int, detail: String)
  case invalidStoredData(String)
  /// Written by a newer server than this one. The match is healthy; that server must run it.
  case unsupportedRulesVersion(Int)
  /// The match could not be rebuilt, so the store ended it without a result.
  case matchVoided
  case accountNotFound
  case usernameTaken
  case usernameCooldown(retryAfter: Date)
  case invalidConsentVersion
  case usernameRequired(userId: UUID)
  case consentRequired(userId: UUID)
  case activeMatchInProgress
  /// A quarter has ended and its ratings are not reset yet, so no match may start.
  case seasonRollingOver
  case invalidPassSeason
  case passNotOwned
  case passAlreadyCompleted
  case passClaimNotEligible
  case purchaseBoundToAnotherAccount
  case purchaseRevoked
  case playerNotFound
  case cannotReportSelf
  case reportAlreadySubmitted
  case invalidParty
  case challengeNotFound
  case challengeExpired
  case cannotChallengeSelf
  case partySwitchDenied(PartySwitchDecision)
  case queueCooldown(remainingSeconds: Int)
  case unownedItem([String: String])
  case accountSuspended
  case basesCooldown(retryAfter: Date)
  case schemaNotReady(String)
}

/// Durable match storage. No database types cross this boundary.
public protocol MatchStore: Sendable {
  /// W0: season, match, both seats and the open turn 0, in one transaction.
  func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord
  /// W1: the first pick of a turn, committed before it is acknowledged.
  func recordFirstPick(_ write: FirstPickWrite) async throws
  /// W2: resolves the open turn, then opens the next turn or finishes the match.
  func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt
  /// W3: deletes the open turn and finishes the match against the quitter.
  @discardableResult
  func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges?
  /// Bumps the room epoch, rebuilds the match and restarts the open turn's timer.
  ///
  /// A match this server should understand but cannot rebuild is ended as voided, which frees its
  /// players, and `matchVoided` is thrown. So a change to the shape of stored `rules` or `schedule`
  /// must raise `RuleSet.currentVersion`: an older server still running then throws
  /// `unsupportedRulesVersion` and leaves the match alone instead of voiding it.
  func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult

  func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle
  func findActiveMatch(for userId: UUID) async throws -> UUID?
  /// Takes the next server generation and announces it, so every older server drains.
  func claimDeployGeneration() async throws -> Int64
  /// The newest generation any server has claimed, or 0 before the first claim.
  func currentDeployGeneration() async throws -> Int64
  /// In-progress matches whose open turn is past its deadline by more than `slackSeconds`.
  func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID]
  /// Closes the oldest ended season in one transaction: Hall of Fame, badges and rating reset.
  /// Running it again changes nothing. `minimumMatches` is what a player needs to be ranked.
  func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome
  func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser?
  func isSessionActive(tokenHash: Data) async throws -> Bool
  func loadUserRating(userId: UUID) async throws -> Int?
  func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo?
  func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary
  func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary
  func claimPassRewards(
    userId: UUID,
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws -> UserPassLibrary
  func setPassSeasonOffer(
    seasonId: String,
    offerState: PassSeasonOfferState,
    specialStartsAt: Date?,
    specialEndsAt: Date?
  ) async throws
  func grantPassEntitlement(
    userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
  ) async throws -> UserPassLibrary
  func recordVerifiedPurchase(
    userId: UUID,
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UserPassLibrary
  @discardableResult
  func applyPurchaseRevocation(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind,
    revokedAt: Date
  ) async throws -> UUID?
  @discardableResult
  func applyPurchaseReversal(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UUID?

  func storeAuthNonce(hash: Data, ttlSeconds: Int) async throws -> Date
  func consumeAuthNonce(hash: Data) async throws -> Bool
  @discardableResult
  func purgeExpiredAuthNonces() async throws -> Int
  func signInWithApple(
    appleSub: String,
    appleSubHMAC: Data?,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    sessionTokenHash: Data,
    sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult
  func verifySchemaReady() async throws
  func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool
  func isUserSuspended(userId: UUID) async throws -> Bool
  @discardableResult
  func backfillMissingAppleSubHMACs(computeHMAC: @escaping @Sendable (String) -> Data) async throws
    -> Int
  func findSubjectHMAC(forUserId userId: UUID) async throws -> Data?
  func suspendSubject(subjectHMAC: Data, reason: String, expiresAt: Date?) async throws
  @discardableResult
  func unsuspendSubject(subjectHMAC: Data) async throws -> Bool
  func listPlayerReports(limit: Int) async throws -> [ModerationReportRecord]
  @discardableResult
  func purgeExpiredSessions() async throws -> Int
  func deadLetterAppleRevocation(id: UUID, reason: String) async throws
  func listDeadLetterAppleRevocations(limit: Int) async throws -> [DeadLetterRevocationRecord]
  @discardableResult
  func replayDeadLetterAppleRevocations(id: UUID?) async throws -> Int
  func updateAccountBases(userId: UUID, bases: CategoryBaseProfile) async throws -> AccountProfile
  func loadOrBindUserBases(userId: UUID, candidateBases: CategoryBaseProfile) async throws
    -> CategoryBaseProfile
  func revokeSession(bearerToken: String) async throws
  @discardableResult
  func revokeAllSessions(for userId: UUID, createdBefore: Date?) async throws -> Int
  func loadAccountProfile(userId: UUID) async throws -> AccountProfile?
  func updateUsername(userId: UUID, username: String) async throws -> AccountProfile
  func updateConsent(userId: UUID, version: Int) async throws -> AccountProfile
  func withdrawConsent(userId: UUID) async throws -> AccountProfile
  func findUserId(byAppleSub appleSub: String) async throws -> UUID?
  func deleteAccount(userId: UUID, enqueueRevocation: Bool) async throws -> UserDeletionOutcome
  func claimDueAppleRevocations(limit: Int, leaseSeconds: Int) async throws
    -> [AppleRevocationRecord]
  func claimAppleRevocation(id: UUID, leaseSeconds: Int) async throws -> AppleRevocationRecord?
  func deleteAppleRevocation(id: UUID) async throws
  func recordAppleRevocationFailure(
    id: UUID, nextAttemptDelaySeconds: Int, incrementAttempts: Bool) async throws

  func loadPlayerReportCard(userId: UUID) async throws -> PlayerReportCard
  func loadYourStats(userId: UUID) async throws -> WireYourStatsResponse
  func loadPlayerProfile(targetUserId: UUID, viewerUserId: UUID) async throws
    -> WirePlayerProfileResponse?
  func submitPlayerReport(
    reporterId: UUID, reportedId: UUID, reason: WireReportReason, details: String?
  ) async throws -> UUID
  func blockPlayer(blockerId: UUID, blockedId: UUID) async throws
  func unblockPlayer(blockerId: UUID, blockedId: UUID) async throws
  func loadBlockedPlayers(userId: UUID) async throws -> BlockedPlayersResponse
  func areUsersBlocked(_ a: UUID, _ b: UUID) async throws -> Bool
  func countPriorRatedSeriesLast24h(between a: UUID, and b: UUID, excludingSeriesId: UUID?)
    async throws -> Int

  func loadLatestPartyMultiplierRanks() async throws -> (snapshotId: Int64?, ranks: [String: Int])
  func loadElectionStandings(seasonId: String?, viewerUserId: UUID) async throws
    -> ElectionStandingsResponse
  func switchParty(userId: UUID, partyId: String, bases: CategoryBaseProfile) async throws
    -> SwitchPartyResponse
  func createFriendChallenge(
    challengerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async throws -> CreateFriendChallengeResponse
  func loadFriendChallengeStatus(code: String, viewerUserId: UUID) async throws
    -> (response: FriendChallengeStatusResponse, etag: String)
  func acceptFriendChallenge(
    code: String,
    redeemerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?,
    ownerInstance: UUID,
    rules: RuleSet,
    schedule: TopicSchedule,
    stageHostSeat: PlayerSeat?,
    introMs: Int,
    revealMs: Int,
    graceMs: Int
  ) async throws -> AcceptFriendChallengeResponse
  func cancelFriendChallenge(code: String, challengerId: UUID) async throws
  func markSeatJoined(matchId: UUID, roomEpoch: Int, seat: PlayerSeat) async throws
  @discardableResult
  func purgeExpiredFriendChallenges() async throws -> Int

  #if DEBUG
    func createDebugTestSession(
      handle: String,
      withConsent: Bool,
      sessionTokenHash: Data,
      sessionLifetimeDays: Int
    ) async throws -> AppleSignInResult
  #endif
}

extension MatchStore {
  public func runSeasonRollover() async throws -> SeasonRolloverOutcome {
    try await runSeasonRollover(minimumMatches: 5)
  }

  @discardableResult
  public func revokeAllSessions(for userId: UUID) async throws -> Int {
    try await revokeAllSessions(for: userId, createdBefore: nil)
  }

  public func isUserSuspended(userId: UUID) async throws -> Bool {
    guard let hmac = try await findSubjectHMAC(forUserId: userId) else { return false }
    return try await isSubjectSuspended(subjectHMAC: hmac)
  }

  @discardableResult
  public func backfillMissingAppleSubHMACs(
    computeHMAC: @escaping @Sendable (String) -> Data
  ) async throws -> Int {
    _ = computeHMAC
    return 0
  }

  public func signInWithApple(
    appleSub: String,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    sessionTokenHash: Data,
    sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult {
    try await signInWithApple(
      appleSub: appleSub,
      appleSubHMAC: nil,
      encryptedRefreshToken: encryptedRefreshToken,
      tokenKeyVersion: tokenKeyVersion,
      sessionTokenHash: sessionTokenHash,
      sessionLifetimeDays: sessionLifetimeDays
    )
  }
}
