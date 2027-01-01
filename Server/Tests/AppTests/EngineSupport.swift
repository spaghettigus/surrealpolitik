import Foundation
import GameCore
import GameWire
import Logging
import Synchronization
import Testing

@testable import App

/// Records what the server sends to one connection.
actor FakeOutboundChannel: OutboundChannel {
  nonisolated let id: UUID
  private(set) var sent: [WireEnvelope<ServerMessage>] = []
  private(set) var closeCodes: [WireCloseCode] = []
  private var read = 0
  private var waiters: [CheckedContinuation<Void, Never>] = []
  private let onClose: @Sendable () -> Void

  /// Runs inside `send`, so a test can act, or hold the sender, at the moment of delivery.
  private let onSend: @Sendable (ServerMessage) async -> Void

  init(
    id: UUID = UUID(), onClose: @escaping @Sendable () -> Void = {},
    onSend: @escaping @Sendable (ServerMessage) async -> Void = { _ in }
  ) {
    self.id = id
    self.onClose = onClose
    self.onSend = onSend
  }

  func send(_ envelope: WireEnvelope<ServerMessage>) async {
    sent.append(envelope)
    wake()
    await onSend(envelope.message)
  }

  func close(code: WireCloseCode) {
    closeCodes.append(code)
    onClose()
    wake()
  }

  func nextEnvelope() async throws -> WireEnvelope<ServerMessage> {
    while read == sent.count { try await change() }
    read += 1
    return sent[read - 1]
  }

  func next() async throws -> ServerMessage {
    try await nextEnvelope().message
  }

  /// Reads up to and including the next message of `type`.
  func next(_ type: String) async throws -> ServerMessage {
    while true {
      let message = try await next()
      if message.type == type { return message }
    }
  }

  func waitForClose() async throws -> WireCloseCode {
    while closeCodes.isEmpty { try await change() }
    return closeCodes[0]
  }

  /// The match the server last spoke of, which is what a client puts on its own match messages.
  var matchId: UUID? { sent.last { $0.matchId != nil }?.matchId }

  func count(_ type: String) -> Int {
    sent.count { $0.message.type == type }
  }

  private func change() async throws {
    await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        if Task.isCancelled { continuation.resume() } else { waiters.append(continuation) }
      }
    } onCancel: {
      Task { await self.wake() }
    }
    try Task.checkCancellation()
  }

  private func wake() {
    for waiter in waiters { waiter.resume() }
    waiters = []
  }
}

/// Holds callers, usually store writes, until the test lets them through, one by one or all at once.
actor WriteGate {
  private(set) var arrivals = 0
  private var held: [CheckedContinuation<Void, Never>] = []
  private var isOpen = false

  func pass() async {
    arrivals += 1
    guard !isOpen else { return }
    await withCheckedContinuation { held.append($0) }
  }

  func waitForArrivals(_ count: Int) async throws {
    try await eventually { self.arrivals >= count }
  }

  func releaseOne() {
    held.removeFirst().resume()
  }

  func open() {
    isOpen = true
    for write in held { write.resume() }
    held = []
  }
}

struct ConnectionDropped: Error {}

/// The in-memory store with failures that a test queues up for the next writes.
final class FlakyStore: MatchStore {
  let base: InMemoryMatchStore
  private let failures = Mutex<[any Error]>([])
  /// Runs before every session lookup, so a test can hold it.
  let beforeLookup = Mutex<(@Sendable () async -> Void)?>(nil)
  /// Runs before `verifySchemaReady()`, so a test can simulate a missing migration.
  let beforeSchemaCheck = Mutex<(@Sendable () async throws -> Void)?>(nil)
  /// Runs before `isUserSuspended(userId:)`, so a test can force concurrent actor interleaving.
  let beforeSuspensionCheck = Mutex<(@Sendable () async throws -> Void)?>(nil)

  init(_ base: InMemoryMatchStore) {
    self.base = base
  }

  func failNextWrites(_ errors: [any Error]) {
    failures.withLock { $0 = errors }
  }

  private func write<Value: Sendable>(
    _ body: () async throws -> Value
  ) async throws -> Value {
    if let failure = failures.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) { throw failure }
    return try await body()
  }

  func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
    try await write { try await base.createMatch(input) }
  }
  func recordFirstPick(_ write: FirstPickWrite) async throws {
    try await self.write { try await base.recordFirstPick(write) }
  }
  func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt {
    try await self.write { try await base.resolveTurn(write) }
  }
  @discardableResult
  func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges? {
    try await self.write { try await base.recordQuitForfeit(write) }
  }
  func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult {
    try await base.takeoverMatch(
      matchId: matchId, newOwnerInstance: newOwnerInstance, resumeWindowMs: resumeWindowMs)
  }
  func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
    try await base.loadMatch(matchId: matchId)
  }
  func findActiveMatch(for userId: UUID) async throws -> UUID? {
    try await base.findActiveMatch(for: userId)
  }
  func claimDeployGeneration() async throws -> Int64 {
    await base.claimDeployGeneration()
  }
  func currentDeployGeneration() async throws -> Int64 {
    await base.currentDeployGeneration()
  }
  func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID] {
    try await base.findOrphanedMatches(slackSeconds: slackSeconds, limit: limit)
  }
  func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome {
    try await base.runSeasonRollover(minimumMatches: minimumMatches)
  }
  func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
    await beforeLookup.withLock { $0 }?()
    return try await base.authenticateSession(bearerToken: bearerToken)
  }
  func isSessionActive(tokenHash: Data) async throws -> Bool {
    try await base.isSessionActive(tokenHash: tokenHash)
  }
  func loadUserRating(userId: UUID) async throws -> Int? {
    try await base.loadUserRating(userId: userId)
  }
  func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo? {
    try await base.loadUserQueueInfo(userId: userId)
  }
  func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
    try await base.loadUserPassLibrary(userId: userId)
  }
  func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary {
    try await base.setActivePass(userId: userId, seasonId: seasonId)
  }
  func claimPassRewards(
    userId: UUID, seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
  ) async throws -> UserPassLibrary {
    try await base.claimPassRewards(
      userId: userId, seasonId: seasonId, track: track, level: level, claimAll: claimAll)
  }
  func setPassSeasonOffer(
    seasonId: String, offerState: PassSeasonOfferState, specialStartsAt: Date?,
    specialEndsAt: Date?
  ) async throws {
    try await base.setPassSeasonOffer(
      seasonId: seasonId, offerState: offerState, specialStartsAt: specialStartsAt,
      specialEndsAt: specialEndsAt)
  }
  func grantPassEntitlement(
    userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
  ) async throws -> UserPassLibrary {
    try await base.grantPassEntitlement(
      userId: userId, seasonId: seasonId, ownsPass: ownsPass, ownsCompletion: ownsCompletion)
  }
  func recordVerifiedPurchase(
    userId: UUID, transaction: VerifiedAppStoreTransaction, seasonId: String, kind: PurchaseKind
  ) async throws -> UserPassLibrary {
    try await base.recordVerifiedPurchase(
      userId: userId, transaction: transaction, seasonId: seasonId, kind: kind)
  }
  @discardableResult
  func applyPurchaseRevocation(
    transaction: VerifiedAppStoreTransaction, seasonId: String, kind: PurchaseKind, revokedAt: Date
  ) async throws -> UUID? {
    try await base.applyPurchaseRevocation(
      transaction: transaction, seasonId: seasonId, kind: kind, revokedAt: revokedAt)
  }
  @discardableResult
  func applyPurchaseReversal(
    transaction: VerifiedAppStoreTransaction, seasonId: String, kind: PurchaseKind
  ) async throws -> UUID? {
    try await base.applyPurchaseReversal(transaction: transaction, seasonId: seasonId, kind: kind)
  }
  func storeAuthNonce(hash: Data, ttlSeconds: Int) async throws -> Date {
    try await base.storeAuthNonce(hash: hash, ttlSeconds: ttlSeconds)
  }
  func consumeAuthNonce(hash: Data) async throws -> Bool {
    try await base.consumeAuthNonce(hash: hash)
  }
  @discardableResult
  func purgeExpiredAuthNonces() async throws -> Int {
    try await base.purgeExpiredAuthNonces()
  }
  func signInWithApple(
    appleSub: String, appleSubHMAC: Data?, encryptedRefreshToken: Data, tokenKeyVersion: Int16,
    sessionTokenHash: Data, sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult {
    try await base.signInWithApple(
      appleSub: appleSub, appleSubHMAC: appleSubHMAC, encryptedRefreshToken: encryptedRefreshToken,
      tokenKeyVersion: tokenKeyVersion, sessionTokenHash: sessionTokenHash,
      sessionLifetimeDays: sessionLifetimeDays)
  }
  func verifySchemaReady() async throws {
    try await beforeSchemaCheck.withLock { $0 }?()
    try await base.verifySchemaReady()
  }
  func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool {
    try await base.isSubjectSuspended(subjectHMAC: subjectHMAC)
  }
  func isUserSuspended(userId: UUID) async throws -> Bool {
    try await beforeSuspensionCheck.withLock { $0 }?()
    return try await base.isUserSuspended(userId: userId)
  }
  func findSubjectHMAC(forUserId userId: UUID) async throws -> Data? {
    try await base.findSubjectHMAC(forUserId: userId)
  }
  func suspendSubject(subjectHMAC: Data, reason: String, expiresAt: Date?) async throws {
    try await base.suspendSubject(subjectHMAC: subjectHMAC, reason: reason, expiresAt: expiresAt)
  }
  func unsuspendSubject(subjectHMAC: Data) async throws -> Bool {
    try await base.unsuspendSubject(subjectHMAC: subjectHMAC)
  }
  func listPlayerReports(limit: Int) async throws -> [ModerationReportRecord] {
    try await base.listPlayerReports(limit: limit)
  }
  func purgeExpiredSessions() async throws -> Int { try await base.purgeExpiredSessions() }
  func deadLetterAppleRevocation(id: UUID, reason: String) async throws {
    try await base.deadLetterAppleRevocation(id: id, reason: reason)
  }
  func listDeadLetterAppleRevocations(limit: Int) async throws -> [DeadLetterRevocationRecord] {
    try await base.listDeadLetterAppleRevocations(limit: limit)
  }
  func replayDeadLetterAppleRevocations(id: UUID?) async throws -> Int {
    try await base.replayDeadLetterAppleRevocations(id: id)
  }
  func updateAccountBases(userId: UUID, bases: CategoryBaseProfile) async throws -> AccountProfile {
    try await base.updateAccountBases(userId: userId, bases: bases)
  }
  func loadOrBindUserBases(userId: UUID, candidateBases: CategoryBaseProfile) async throws
    -> CategoryBaseProfile
  {
    try await base.loadOrBindUserBases(userId: userId, candidateBases: candidateBases)
  }
  func revokeSession(bearerToken: String) async throws {
    try await base.revokeSession(bearerToken: bearerToken)
  }
  func revokeAllSessions(for userId: UUID, createdBefore: Date?) async throws -> Int {
    try await base.revokeAllSessions(for: userId, createdBefore: createdBefore)
  }
  func loadAccountProfile(userId: UUID) async throws -> AccountProfile? {
    try await base.loadAccountProfile(userId: userId)
  }
  func updateUsername(userId: UUID, username: String) async throws -> AccountProfile {
    try await base.updateUsername(userId: userId, username: username)
  }
  func updateConsent(userId: UUID, version: Int) async throws -> AccountProfile {
    try await base.updateConsent(userId: userId, version: version)
  }
  func withdrawConsent(userId: UUID) async throws -> AccountProfile {
    try await base.withdrawConsent(userId: userId)
  }
  func findUserId(byAppleSub appleSub: String) async throws -> UUID? {
    try await base.findUserId(byAppleSub: appleSub)
  }
  func deleteAccount(userId: UUID, enqueueRevocation: Bool) async throws -> UserDeletionOutcome {
    try await base.deleteAccount(userId: userId, enqueueRevocation: enqueueRevocation)
  }
  func claimDueAppleRevocations(limit: Int, leaseSeconds: Int) async throws
    -> [AppleRevocationRecord]
  {
    try await base.claimDueAppleRevocations(limit: limit, leaseSeconds: leaseSeconds)
  }
  func claimAppleRevocation(id: UUID, leaseSeconds: Int) async throws -> AppleRevocationRecord? {
    try await base.claimAppleRevocation(id: id, leaseSeconds: leaseSeconds)
  }
  func deleteAppleRevocation(id: UUID) async throws {
    try await base.deleteAppleRevocation(id: id)
  }
  func recordAppleRevocationFailure(
    id: UUID, nextAttemptDelaySeconds: Int, incrementAttempts: Bool
  ) async throws {
    try await base.recordAppleRevocationFailure(
      id: id, nextAttemptDelaySeconds: nextAttemptDelaySeconds,
      incrementAttempts: incrementAttempts)
  }
  func loadPlayerReportCard(userId: UUID) async throws -> PlayerReportCard {
    try await base.loadPlayerReportCard(userId: userId)
  }
  func loadYourStats(userId: UUID) async throws -> WireYourStatsResponse {
    try await base.loadYourStats(userId: userId)
  }
  func loadPlayerProfile(targetUserId: UUID, viewerUserId: UUID) async throws
    -> WirePlayerProfileResponse?
  {
    try await base.loadPlayerProfile(targetUserId: targetUserId, viewerUserId: viewerUserId)
  }
  func submitPlayerReport(
    reporterId: UUID, reportedId: UUID, reason: WireReportReason, details: String?
  ) async throws -> UUID {
    try await base.submitPlayerReport(
      reporterId: reporterId, reportedId: reportedId, reason: reason, details: details)
  }
  func blockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    try await base.blockPlayer(blockerId: blockerId, blockedId: blockedId)
  }
  func unblockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    try await base.unblockPlayer(blockerId: blockerId, blockedId: blockedId)
  }
  func loadBlockedPlayers(userId: UUID) async throws -> BlockedPlayersResponse {
    try await base.loadBlockedPlayers(userId: userId)
  }
  func areUsersBlocked(_ a: UUID, _ b: UUID) async throws -> Bool {
    try await base.areUsersBlocked(a, b)
  }
  func countPriorRatedSeriesLast24h(between a: UUID, and b: UUID, excludingSeriesId: UUID?)
    async throws -> Int
  {
    try await base.countPriorRatedSeriesLast24h(
      between: a, and: b, excludingSeriesId: excludingSeriesId)
  }
  func loadLatestPartyMultiplierRanks() async throws -> (snapshotId: Int64?, ranks: [String: Int]) {
    try await base.loadLatestPartyMultiplierRanks()
  }
  func loadElectionStandings(seasonId: String?, viewerUserId: UUID) async throws
    -> ElectionStandingsResponse
  {
    try await base.loadElectionStandings(seasonId: seasonId, viewerUserId: viewerUserId)
  }
  func switchParty(userId: UUID, partyId: String, bases: CategoryBaseProfile) async throws
    -> SwitchPartyResponse
  {
    try await base.switchParty(userId: userId, partyId: partyId, bases: bases)
  }
  func createFriendChallenge(
    challengerId: UUID, bases: CategoryBaseProfile, partyId: String, look: CandidateLook,
    stageLook: StageLook?
  ) async throws -> CreateFriendChallengeResponse {
    try await base.createFriendChallenge(
      challengerId: challengerId, bases: bases, partyId: partyId, look: look, stageLook: stageLook)
  }
  func loadFriendChallengeStatus(code: String, viewerUserId: UUID) async throws
    -> (response: FriendChallengeStatusResponse, etag: String)
  {
    try await base.loadFriendChallengeStatus(code: code, viewerUserId: viewerUserId)
  }
  func acceptFriendChallenge(
    code: String, redeemerId: UUID, bases: CategoryBaseProfile, partyId: String,
    look: CandidateLook, stageLook: StageLook?, ownerInstance: UUID, rules: RuleSet,
    schedule: TopicSchedule, stageHostSeat: PlayerSeat?, introMs: Int, revealMs: Int, graceMs: Int
  ) async throws -> AcceptFriendChallengeResponse {
    try await base.acceptFriendChallenge(
      code: code, redeemerId: redeemerId, bases: bases, partyId: partyId, look: look,
      stageLook: stageLook, ownerInstance: ownerInstance, rules: rules, schedule: schedule,
      stageHostSeat: stageHostSeat, introMs: introMs, revealMs: revealMs, graceMs: graceMs)
  }
  func cancelFriendChallenge(code: String, challengerId: UUID) async throws {
    try await base.cancelFriendChallenge(code: code, challengerId: challengerId)
  }
  func markSeatJoined(matchId: UUID, roomEpoch: Int, seat: PlayerSeat) async throws {
    try await base.markSeatJoined(matchId: matchId, roomEpoch: roomEpoch, seat: seat)
  }
  @discardableResult
  func purgeExpiredFriendChallenges() async throws -> Int {
    try await base.purgeExpiredFriendChallenges()
  }
  #if DEBUG
    func createDebugTestSession(
      handle: String, withConsent: Bool, sessionTokenHash: Data, sessionLifetimeDays: Int
    ) async throws -> AppleSignInResult {
      try await base.createDebugTestSession(
        handle: handle, withConsent: withConsent, sessionTokenHash: sessionTokenHash,
        sessionLifetimeDays: sessionLifetimeDays)
    }
  #endif
}

private final class JoinPartyAlternator: Sendable {
  let state = Mutex<[UUID: JoinQueue]>([:])
}

/// The whole engine on a test clock and the in-memory store.
struct Engine {
  let clock = TestClock()
  let store: InMemoryMatchStore
  let flaky: FlakyStore
  let registry: RoomRegistry<TestClock>
  let rematchCoordinator: RematchCoordinatorActor<TestClock>
  let matchmaker: MatchmakerActor<TestClock>
  let config = ConnectionConfig()
  let logger = Logger(label: "engine-tests")
  let rules: RuleSet
  private let joinParties = JoinPartyAlternator()

  init(
    rules: RuleSet = .legacyV3Online,
    computerOfferDelay: Duration = .seconds(30),
    rematchWindowDuration: Duration = .seconds(30),
    drawSchedule: (@Sendable () -> TopicSchedule)? = nil
  ) {
    self.rules = rules
    let epoch = Date(timeIntervalSince1970: 1_800_000_000)
    let nowProvider: @Sendable () -> Date = { [clock] in
      epoch.addingTimeInterval(Double(clock.now.offset.wholeMilliseconds) / 1_000)
    }
    store = InMemoryMatchStore(now: nowProvider)
    flaky = FlakyStore(store)
    registry = RoomRegistry(
      store: flaky, clock: clock, config: config, instanceId: UUID(), logger: logger)
    rematchCoordinator = RematchCoordinatorActor(
      store: flaky, registry: registry, clock: clock, logger: logger,
      windowDuration: rematchWindowDuration)
    let resolvedDraw: @Sendable () -> TopicSchedule =
      drawSchedule ?? {
        rules.version >= 4 ? MatchmakerSchedule.random(rules: rules) : Fixtures.schedule
      }
    matchmaker = MatchmakerActor(
      store: flaky, registry: registry, clock: clock, logger: logger,
      matchRules: rules, computerOfferDelay: computerOfferDelay, wallNow: nowProvider,
      drawSchedule: resolvedDraw)
  }

  func addUser(rating: Int = 1_200) async -> UUID {
    let user = UUID()
    await store.addUser(user, rating: rating)
    return user
  }

  func holdWrites() async -> WriteGate {
    let gate = WriteGate()
    await store.setBeforeWrite { await gate.pass() }
    return gate
  }

  func join(
    _ user: UUID, on channel: FakeOutboundChannel, seq: Int = 1, join: JoinQueue? = nil
  ) async {
    let resolved: JoinQueue
    if let join {
      resolved = join
    } else {
      resolved = joinParties.state.withLock { map in
        if let existing = map[user] { return existing }
        let pick: JoinQueue = map.count.isMultiple(of: 2) ? .valid : .validAlternate
        map[user] = pick
        return pick
      }
    }
    await matchmaker.joinQueue(userId: user, channel: channel, join: resolved, clientSeq: seq)
  }

  /// A running room whose players have both read `matchFound`. Every base is Moderate.
  func startMatch() async throws -> LiveMatch {
    let (p1, p2) = (FakeOutboundChannel(), FakeOutboundChannel())
    let (first, second) = (await addUser(), await addUser())
    func player(_ userId: UUID) -> NewMatchPlayer {
      NewMatchPlayer(
        userId: userId, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)
    }
    let room = try await registry.createRoom(
      rules: rules,
      schedule: rules.version >= 4 ? MatchmakerSchedule.random(rules: rules) : Fixtures.schedule,
      playerOne: player(first), playerTwo: player(second),
      looks: (.boarMagnate, .octopusDiva), channels: (p1, p2))
    for channel in [p1, p2] {
      guard case .matchFound = try await channel.next() else {
        throw UnexpectedMessage()
      }
    }
    return LiveMatch(room: room, p1: p1, p2: p2, p1User: first, p2User: second)
  }

  /// A match that exists only in the store, as after a server crash.
  func storedMatch(_ first: UUID, _ second: UUID) async throws -> UUID {
    try await store.createMatch(Fixtures.input(first, second)).matchId
  }
}

struct UnexpectedMessage: Error {}

struct LiveMatch {
  let room: MatchRoomActor<TestClock>
  let p1: FakeOutboundChannel
  let p2: FakeOutboundChannel
  let p1User: UUID
  let p2User: UUID
}

extension JoinQueue {
  static let valid = JoinQueue(
    bases: CategoryBaseProfile.uniform(.moderate).bases, look: .boarMagnate)
  static let validAlternate = JoinQueue(
    bases: CategoryBaseProfile.uniform(.conservative).bases, look: .vultureSenator)
}

extension ServerMessage {
  /// The match progress carried by any message that has one.
  var progress: WireMatchProgress? {
    switch self {
    case .matchFound(let payload): payload.progress
    case .matchSnapshot(let payload): payload.progress
    case .turnResolved(let payload): payload.progress
    default: nil
    }
  }
}
