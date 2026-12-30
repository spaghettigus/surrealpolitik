import Foundation
import GameCore
import GameWire

/// The `MatchStore` fake for actor tests. It keeps the same refusals as Postgres for the store's
/// write paths; it does not model foreign keys.
public actor InMemoryMatchStore: MatchStore {
  /// A Hall of Fame row. A scrubbed one keeps only its season and rank.
  public struct HallOfFamePlace: Sendable, Equatable {
    public var seasonId: String
    public var rank: Int
    public var userId: UUID?
    public var finalElo: Int?
    public var look: CandidateLook?
    public var stageLook: StageLook?
  }

  private struct Season {
    var endsAt: Date
    var resetCompletedAt: Date?
  }

  private struct Session {
    var userId: UUID
    var createdAt: Date
    var expiresAt: Date
    var revoked: Bool
  }

  private struct UserRecord {
    var id: UUID
    var username: String?
    var usernameChangedAt: Date?
    var appleSub: String?
    var encryptedRefreshToken: Data?
    var tokenKeyVersion: Int16?
    var currentSeasonElo: Int
    var lifetimeBestElo: Int
    var consentVersion: Int?
    var consentAt: Date?
  }

  private let now: @Sendable () -> Date
  private var beforeWrite: (@Sendable () async -> Void)?
  private var matches: [UUID: PersistedMatchBundle] = [:]
  private var matchFinishedAt: [UUID: Date] = [:]
  private var users: [UUID: UserRecord] = [:]
  private var sessions: [Data: Session] = [:]
  private var nonces: [Data: Date] = [:]
  private var appleRevocations: [UUID: AppleRevocationRecord] = [:]
  private var deployGeneration: Int64 = 0
  private var seasons: [String: Season] = [:]
  private var hallOfFame: [HallOfFamePlace] = []
  /// Badge names by user, then season.
  private var badges: [UUID: [String: String]] = [:]
  private var badgeAwardedAt: [UUID: [String: Date]] = [:]
  private struct PurchaseRow {
    var originalTransactionId: String
    var transactionId: String
    var userId: UUID?
    var productId: String
    var seasonId: String
    var kind: PurchaseKind
    var environment: AppStoreEnvironment
    var status: String
    var appAccountToken: UUID?
    var purchasedAt: Date
    var revokedAt: Date?
    var signedAt: Date
  }

  private var userPasses: [UUID: [String: UserPassRecord]] = [:]
  private var userActivePass: [UUID: String] = [:]
  private var passMatchCredits: Set<String> = []
  private var purchaseTransactions: [String: PurchaseRow] = [:]

  public init(now: @escaping @Sendable () -> Date = { Date() }) {
    self.now = now
  }

  /// Runs before every write, so a test can suspend a caller mid-write.
  public func setBeforeWrite(_ hook: (@Sendable () async -> Void)?) {
    beforeWrite = hook
  }

  /// Alters a stored match behind the store's back, as a bad row or another server would.
  func edit(_ matchId: UUID, _ change: @Sendable (inout PersistedMatchBundle) -> Void) {
    if var match = matches[matchId] {
      change(&match)
      matches[matchId] = match
    }
  }

  public func addUser(
    _ userId: UUID,
    rating: Int,
    username: String? = nil,
    consentVersion: Int? = GameWire.currentConsentVersion
  ) {
    let defaultName = "P\(userId.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
    let resolvedName = username ?? defaultName
    users[userId] = UserRecord(
      id: userId,
      username: resolvedName,
      usernameChangedAt: nil,
      appleSub: nil,
      encryptedRefreshToken: nil,
      tokenKeyVersion: nil,
      currentSeasonElo: rating,
      lifetimeBestElo: rating,
      consentVersion: consentVersion,
      consentAt: consentVersion == nil ? nil : now())
  }

  public func addRawUser(
    _ userId: UUID,
    rating: Int = 1_200,
    username: String? = nil,
    usernameChangedAt: Date? = nil,
    consentVersion: Int? = nil
  ) {
    users[userId] = UserRecord(
      id: userId,
      username: username,
      usernameChangedAt: usernameChangedAt,
      appleSub: nil,
      encryptedRefreshToken: nil,
      tokenKeyVersion: nil,
      currentSeasonElo: rating,
      lifetimeBestElo: rating,
      consentVersion: consentVersion,
      consentAt: consentVersion == nil ? nil : now())
  }

  /// Records a season that no match here created, such as one a test needs to have ended.
  public func addSeason(_ seasonId: String, endsAt: Date, resetCompletedAt: Date? = nil) {
    seasons[seasonId] = Season(endsAt: endsAt, resetCompletedAt: resetCompletedAt)
  }

  public func setRating(_ userId: UUID, current: Int, best: Int) {
    users[userId]?.currentSeasonElo = current
    users[userId]?.lifetimeBestElo = best
  }

  public func hallOfFame(seasonId: String) -> [HallOfFamePlace] {
    hallOfFame.filter { $0.seasonId == seasonId }.sorted { $0.rank < $1.rank }
  }

  public func badges(for userId: UUID) -> [String: String] {
    badges[userId] ?? [:]
  }

  public func addSession(
    token: String, userId: UUID, expiresAt: Date, revoked: Bool = false, createdAt: Date? = nil
  ) {
    sessions[SessionTokenHasher.hash(token)] = Session(
      userId: userId, createdAt: createdAt ?? now(), expiresAt: expiresAt, revoked: revoked)
  }

  public func storedSessionExpiry(for token: String) -> Date? {
    sessions[SessionTokenHasher.hash(token)]?.expiresAt
  }

  public func storedEncryptedRefreshToken(for userId: UUID) -> (Data, Int16)? {
    guard let user = users[userId], let enc = user.encryptedRefreshToken,
      let ver = user.tokenKeyVersion
    else { return nil }
    return (enc, ver)
  }

  // Each write awaits the hook first, then validates and mutates without suspending again.

  public func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
    await beforeWrite?()
    let plan = try MatchValidation.plan(input)
    guard matches[input.matchId] == nil else {
      throw MatchStoreError.turnStateConflict("match \(input.matchId) already exists")
    }
    let first = input.playerOne.userId
    let second = input.playerTwo.userId
    let txnNow = now()
    let seasonId = Self.seasonId(for: txnNow)
    if seasons[seasonId] == nil {
      seasons[seasonId] = Season(endsAt: Self.quarterEnd(for: txnNow))
    }
    let isUnreset = seasons.values.contains { $0.resetCompletedAt == nil && $0.endsAt <= txnNow }
    guard seasons[seasonId]?.resetCompletedAt == nil, !isUnreset else {
      throw MatchStoreError.seasonRollingOver
    }
    for userId in [first, second] {
      guard let user = users[userId] else {
        throw MatchStoreError.accountNotFound
      }
      guard let username = user.username, !username.isEmpty else {
        throw MatchStoreError.usernameRequired(userId: userId)
      }
      guard user.consentVersion == GameWire.currentConsentVersion else {
        throw MatchStoreError.consentRequired(userId: userId)
      }
    }
    if activeMatch(for: first) != nil {
      throw MatchStoreError.userAlreadyInActiveMatch(userId: first)
    }
    if first == second || activeMatch(for: second) != nil {
      throw MatchStoreError.userAlreadyInActiveMatch(userId: second)
    }
    let openedAt = txnNow.addingMilliseconds(input.introMs)
    let deadlineAt = openedAt.addingMilliseconds(plan.turn.windowMs)
    let players = [
      (PlayerSeat.playerOne, input.playerOne, plan.p1Bases),
      (.playerTwo, input.playerTwo, plan.p2Bases),
    ].map { seat, player, bases in
      PersistedMatchPlayer(
        seat: seat, userId: player.userId, isActive: true, bases: bases, look: player.look,
        halfPoints: 0, eloBefore: users[player.userId]?.currentSeasonElo,
        username: player.username ?? users[player.userId]?.username,
        stageLook: player.stageLook)
    }
    matches[input.matchId] = PersistedMatchBundle(
      matchId: input.matchId, seasonId: seasonId, status: .inProgress, roomEpoch: 1,
      ownerInstance: input.ownerInstance, rules: input.rules, schedule: input.schedule,
      revealMs: input.revealMs, graceMs: input.graceMs, stageHostSeat: input.stageHostSeat,
      outcome: nil, endReason: nil, players: players,
      turns: [Self.openTurn(plan.turn, epoch: 1, openedAt: openedAt, deadlineAt: deadlineAt)])
    return CreatedMatchRecord(
      matchId: input.matchId, seasonId: seasonId, roomEpoch: 1, txnNow: txnNow,
      openedAt: openedAt, deadlineAt: deadlineAt, p1Bases: plan.p1Bases, p2Bases: plan.p2Bases)
  }

  public func recordFirstPick(_ write: FirstPickWrite) async throws {
    await beforeWrite?()
    var match = try fenced(write.matchId, epoch: write.roomEpoch)
    guard let index = openTurnIndex(in: match), match.turns[index].turnIndex == write.turnIndex,
      match.turns[index].p1Move == nil, match.turns[index].p2Move == nil
    else {
      throw MatchStoreError.turnStateConflict(
        "turn \(write.turnIndex) is not open and waiting for its first pick")
    }
    switch write.seat {
    case .playerOne:
      match.turns[index].p1Move = write.move
      match.turns[index].p1LatencyMs = write.latencyMs
    case .playerTwo:
      match.turns[index].p2Move = write.move
      match.turns[index].p2LatencyMs = write.latencyMs
    }
    matches[write.matchId] = match
  }

  public func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt {
    await beforeWrite?()
    try MatchValidation.checkContinuation(write)
    var match = try fenced(write.matchId, epoch: write.roomEpoch)
    let turn = write.resolution
    guard let index = openTurnIndex(in: match), match.turns[index].turnIndex == turn.turnIndex,
      match.turns[index].p1Move == nil || match.turns[index].p1Move == turn.p1Move,
      match.turns[index].p2Move == nil || match.turns[index].p2Move == turn.p2Move
    else {
      throw MatchStoreError.turnStateConflict("turn \(turn.turnIndex) is not open with these picks")
    }
    let txnNow = now()
    match.turns[index].p1Move = turn.p1Move
    match.turns[index].p2Move = turn.p2Move
    match.turns[index].p1LatencyMs = write.p1LatencyMs ?? match.turns[index].p1LatencyMs
    match.turns[index].p2LatencyMs = write.p2LatencyMs ?? match.turns[index].p2LatencyMs
    match.turns[index].result = PersistedTurnResult(
      resolvedAt: txnNow,
      p1DeltaHalfPoints: turn.p1DeltaHalfPoints, p2DeltaHalfPoints: turn.p2DeltaHalfPoints,
      p1TotalHalfPoints: turn.p1TotalHalfPoints, p2TotalHalfPoints: turn.p2TotalHalfPoints,
      p1AnchorAfter: turn.p1AnchorAfter, p2AnchorAfter: turn.p2AnchorAfter)
    for player in match.players.indices {
      match.players[player].halfPoints =
        match.players[player].seat == .playerOne ? turn.p1TotalHalfPoints : turn.p2TotalHalfPoints
    }

    var openedAt: Date?
    var deadlineAt: Date?
    var ratingChanges: MatchRatingChanges?
    switch write.continuation {
    case .nextTurn(let next):
      let opened = txnNow.addingMilliseconds(next.revealMs)
      let deadline = opened.addingMilliseconds(next.windowMs)
      match.turns.append(
        Self.openTurn(next, epoch: write.roomEpoch, openedAt: opened, deadlineAt: deadline))
      openedAt = opened
      deadlineAt = deadline
    case .finish(let finish):
      ratingChanges = self.finish(&match, finish)
      matchFinishedAt[write.matchId] = txnNow
    }
    matches[write.matchId] = match
    return TurnResolutionReceipt(
      txnNow: txnNow, nextOpenedAt: openedAt, nextDeadlineAt: deadlineAt,
      ratingChanges: ratingChanges)
  }

  @discardableResult
  public func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges? {
    await beforeWrite?()
    var match = try fenced(write.matchId, epoch: write.roomEpoch)
    match.turns.removeAll { $0.result == nil }
    let ratingChanges = self.finish(
      &match,
      MatchFinishInput(outcome: .winner(write.quitter.opponent), endReason: .forfeitQuit))
    matchFinishedAt[write.matchId] = now()
    matches[write.matchId] = match
    return ratingChanges
  }

  public func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome {
    await beforeWrite?()
    let current = now()
    let ended = seasons.filter { $0.value.resetCompletedAt == nil && $0.value.endsAt <= current }
    guard let seasonId = ended.min(by: { $0.value.endsAt < $1.value.endsAt })?.key else {
      return .nothingToDo
    }
    let inSeason = matches.values.filter { $0.seasonId == seasonId }
    let remaining = inSeason.count { $0.status == .inProgress }
    guard remaining == 0 else {
      return .waitingOnMatches(seasonId: seasonId, remaining: remaining)
    }

    let rankedCount = snapshot(seasonId: seasonId, of: inSeason, minimumMatches: minimumMatches)
    for userId in users.keys {
      if let rating = users[userId]?.currentSeasonElo {
        users[userId]?.currentSeasonElo = Elo.compress(rating)
      }
    }
    seasons[seasonId]?.resetCompletedAt = current
    return .completed(seasonId: seasonId, rankedCount: rankedCount)
  }

  /// Writes the season's Hall of Fame and badges, and returns how many players are ranked.
  private func snapshot(
    seasonId: String, of inSeason: [PersistedMatchBundle], minimumMatches: Int
  ) -> Int {
    // Newest first, so the first look seen for a player is the one from their latest match.
    let counted =
      inSeason
      .filter { $0.status == .finished && $0.endReason != .doubleForfeit }
      .compactMap { match in matchFinishedAt[match.matchId].map { (match, $0) } }
      .sorted {
        $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.matchId.uuidString < $1.0.matchId.uuidString
      }
    var played: [UUID: (matches: Int, look: CandidateLook?, stageLook: StageLook?)] = [:]
    for (match, _) in counted {
      for player in match.players where player.eloAfter != nil {
        guard let userId = player.userId else { continue }
        played[userId, default: (0, player.look, player.stageLook)].matches += 1
      }
    }
    let ranked =
      played
      .filter { $0.value.matches >= minimumMatches }
      .compactMap { userId, record in users[userId].map { ($0, record.look, record.stageLook) } }
      .sorted { first, second in
        let (a, b) = (first.0, second.0)
        if a.currentSeasonElo != b.currentSeasonElo {
          return a.currentSeasonElo > b.currentSeasonElo
        }
        if a.lifetimeBestElo != b.lifetimeBestElo { return a.lifetimeBestElo > b.lifetimeBestElo }
        return a.id.uuidString < b.id.uuidString
      }
      .prefix(100)

    for (index, (user, look, stageLook)) in ranked.enumerated() {
      let rank = index + 1
      hallOfFame.append(
        HallOfFamePlace(
          seasonId: seasonId, rank: rank, userId: user.id, finalElo: user.currentSeasonElo,
          look: look, stageLook: stageLook))
      guard rank <= 10 else { continue }
      badges[user.id, default: [:]][seasonId] =
        rank == 1 ? "season_champion" : rank <= 3 ? "season_podium" : "season_top_ten"
      badgeAwardedAt[user.id, default: [:]][seasonId] = now()
    }
    return ranked.count
  }

  public func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult {
    await beforeWrite?()
    guard let match = matches[matchId] else { throw MatchStoreError.matchNotFound }
    guard match.status == .inProgress else { throw MatchStoreError.matchNotInProgress }
    guard match.rules.version <= RuleSet.currentVersion else {
      throw MatchStoreError.unsupportedRulesVersion(match.rules.version)
    }
    do {
      return try rebuildAsOwner(
        match, newOwnerInstance: newOwnerInstance, resumeWindowMs: resumeWindowMs)
    } catch  where MatchRebuilder.isUnrebuildable(error) {
      try voidMatch(matchId: matchId, epoch: match.roomEpoch)
      throw MatchStoreError.matchVoided
    }
  }

  func voidMatch(matchId: UUID, epoch: Int) throws {
    var match = try fenced(matchId, epoch: epoch)
    match.turns.removeAll { $0.result == nil }
    match.status = .voided
    for player in match.players.indices {
      match.players[player].isActive = false
      if let userId = match.players[player].userId, users[userId]?.consentVersion == nil {
        match.players[player].bases = nil
      }
    }
    matches[matchId] = match
  }

  private func rebuildAsOwner(
    _ stored: PersistedMatchBundle, newOwnerInstance: UUID, resumeWindowMs: Int
  ) throws -> TakeoverResult {
    var match = stored
    guard let limitMs = match.rules.turnTimeLimitMilliseconds,
      let index = openTurnIndex(in: match)
    else {
      throw MatchStoreError.invalidStoredData("an in-progress match has no open turn or limit")
    }
    let txnNow = now()
    let openedAt = txnNow.addingMilliseconds(resumeWindowMs)
    let deadlineAt = openedAt.addingMilliseconds(limitMs + match.graceMs)
    match.roomEpoch += 1
    match.ownerInstance = newOwnerInstance
    match.turns[index].openedEpoch = match.roomEpoch
    match.turns[index].openedAt = openedAt
    match.turns[index].deadlineAt = deadlineAt
    // Rebuild before saving: a mismatch must leave the match untouched.
    let state = try MatchRebuilder.rebuild(from: match)
    matches[match.matchId] = match
    return TakeoverResult(
      bundle: match, newEpoch: match.roomEpoch, rebuiltState: state,
      openTurnOpenedAt: openedAt, openTurnDeadlineAt: deadlineAt, txnNow: txnNow)
  }

  public func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
    guard var match = matches[matchId] else { throw MatchStoreError.matchNotFound }
    for index in match.players.indices {
      if let userId = match.players[index].userId, let storedName = users[userId]?.username {
        match.players[index].username = storedName
      }
    }
    return match
  }

  public func claimDeployGeneration() -> Int64 {
    deployGeneration += 1
    return deployGeneration
  }

  public func currentDeployGeneration() -> Int64 {
    deployGeneration
  }

  public func findActiveMatch(for userId: UUID) async throws -> UUID? {
    activeMatch(for: userId)
  }

  public func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID] {
    let cutoff = now().addingTimeInterval(-Double(slackSeconds))
    return matches.values
      .compactMap { match -> (UUID, Date)? in
        guard match.status == .inProgress, let index = openTurnIndex(in: match),
          match.turns[index].deadlineAt < cutoff
        else { return nil }
        return (match.matchId, match.turns[index].deadlineAt)
      }
      .sorted { $0.1 < $1.1 }
      .prefix(limit)
      .map(\.0)
  }

  public func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
    let hash = SessionTokenHasher.hash(bearerToken)
    let current = now()
    guard var session = sessions[hash], !session.revoked, session.expiresAt > current else {
      return nil
    }
    let slideThreshold = current.addingTimeInterval(89 * 86_400)
    if session.expiresAt < slideThreshold {
      session.expiresAt = current.addingTimeInterval(90 * 86_400)
      sessions[hash] = session
    }
    return AuthenticatedUser(userId: session.userId, sessionTokenHash: hash)
  }

  public func isSessionActive(tokenHash: Data) async throws -> Bool {
    guard let session = sessions[tokenHash] else { return false }
    return !session.revoked && session.expiresAt > now()
  }

  public func loadUserRating(userId: UUID) async throws -> Int? {
    users[userId]?.currentSeasonElo
  }

  public func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo? {
    guard let user = users[userId] else { return nil }
    return UserQueueInfo(
      username: user.username, consentVersion: user.consentVersion, rating: user.currentSeasonElo)
  }

  public func storeAuthNonce(hash: Data, ttlSeconds: Int) async throws -> Date {
    let expiresAt = now().addingTimeInterval(Double(ttlSeconds))
    nonces[hash] = expiresAt
    return expiresAt
  }

  public func consumeAuthNonce(hash: Data) async throws -> Bool {
    guard let expiresAt = nonces.removeValue(forKey: hash), expiresAt > now() else {
      return false
    }
    return true
  }

  @discardableResult
  public func purgeExpiredAuthNonces() async throws -> Int {
    let current = now()
    let expiredKeys = nonces.compactMap { key, expiresAt in
      expiresAt <= current ? key : nil
    }
    for key in expiredKeys {
      nonces.removeValue(forKey: key)
    }
    return expiredKeys.count
  }

  public func signInWithApple(
    appleSub: String,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    sessionTokenHash: Data,
    sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult {
    let userId: UUID
    if let existing = users.values.first(where: { $0.appleSub == appleSub }) {
      var updated = existing
      updated.encryptedRefreshToken = encryptedRefreshToken
      updated.tokenKeyVersion = tokenKeyVersion
      users[existing.id] = updated
      userId = existing.id
    } else {
      userId = UUID()
      users[userId] = UserRecord(
        id: userId,
        username: nil,
        usernameChangedAt: nil,
        appleSub: appleSub,
        encryptedRefreshToken: encryptedRefreshToken,
        tokenKeyVersion: tokenKeyVersion,
        currentSeasonElo: 1_200,
        lifetimeBestElo: 1_200,
        consentVersion: nil,
        consentAt: nil)
    }
    let current = now()
    let expiresAt = current.addingTimeInterval(Double(sessionLifetimeDays) * 86_400)
    sessions[sessionTokenHash] = Session(
      userId: userId, createdAt: current, expiresAt: expiresAt, revoked: false)
    return AppleSignInResult(userId: userId, expiresAt: expiresAt)
  }

  public func revokeSession(bearerToken: String) async throws {
    let hash = SessionTokenHasher.hash(bearerToken)
    if var session = sessions[hash] {
      session.revoked = true
      sessions[hash] = session
    }
  }

  @discardableResult
  public func revokeAllSessions(for userId: UUID, createdBefore: Date? = nil) async throws -> Int {
    var count = 0
    for (hash, var session) in sessions where session.userId == userId && !session.revoked {
      if let createdBefore, session.createdAt > createdBefore { continue }
      session.revoked = true
      sessions[hash] = session
      count += 1
    }
    return count
  }

  public func loadAccountProfile(userId: UUID) async throws -> AccountProfile? {
    guard let user = users[userId] else { return nil }
    let current = now()
    let nextChangeAt: Date? = user.usernameChangedAt.flatMap { changedAt in
      let deadline = changedAt.addingTimeInterval(
        Double(UsernamePolicy.changeCooldownDays) * 86_400)
      return deadline > current ? deadline : nil
    }
    let lastMatch = lastMatchSummary(for: userId)
    let userBadges = (badges[userId] ?? [:]).keys.sorted(by: >).compactMap {
      seasonId -> WireSeasonBadge? in
      guard let raw = badges[userId]?[seasonId] else { return nil }
      let awardedAt = badgeAwardedAt[userId]?[seasonId] ?? current
      return WireSeasonBadge(
        seasonId: seasonId,
        badge: WireBadgeTier(rawValue: raw),
        awardedAt: awardedAt)
    }
    return AccountProfile(
      userId: user.id,
      username: user.username,
      usernameNextChangeAt: nextChangeAt,
      currentSeasonElo: user.currentSeasonElo,
      lifetimeBestElo: user.lifetimeBestElo,
      consentVersion: user.consentVersion,
      requiredConsentVersion: GameWire.currentConsentVersion,
      activeMatchId: activeMatch(for: userId),
      lastMatch: lastMatch,
      badges: userBadges)
  }

  public func updateUsername(userId: UUID, username: String) async throws -> AccountProfile {
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    let current = now()
    let isFirstClaim = user.username == nil && user.usernameChangedAt == nil
    if !isFirstClaim, let changedAt = user.usernameChangedAt {
      let deadline = changedAt.addingTimeInterval(
        Double(UsernamePolicy.changeCooldownDays) * 86_400)
      if deadline > current {
        throw MatchStoreError.usernameCooldown(retryAfter: deadline)
      }
    }
    let lowered = username.lowercased()
    if users.values.contains(where: { $0.id != userId && $0.username?.lowercased() == lowered }) {
      throw MatchStoreError.usernameTaken
    }
    user.username = username
    user.usernameChangedAt = current
    users[userId] = user
    guard let profile = try await loadAccountProfile(userId: userId) else {
      throw MatchStoreError.accountNotFound
    }
    return profile
  }

  public func updateConsent(userId: UUID, version: Int) async throws -> AccountProfile {
    guard version == GameWire.currentConsentVersion else {
      throw MatchStoreError.invalidConsentVersion
    }
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    user.consentVersion = version
    user.consentAt = now()
    users[userId] = user
    guard let profile = try await loadAccountProfile(userId: userId) else {
      throw MatchStoreError.accountNotFound
    }
    return profile
  }

  public func withdrawConsent(userId: UUID) async throws -> AccountProfile {
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    user.consentVersion = nil
    user.consentAt = nil
    users[userId] = user
    for (matchId, var match) in matches where match.status == .finished {
      var changed = false
      for index in match.players.indices
      where match.players[index].userId == userId && !match.players[index].isActive {
        match.players[index].bases = nil
        changed = true
      }
      if changed { matches[matchId] = match }
    }
    guard let profile = try await loadAccountProfile(userId: userId) else {
      throw MatchStoreError.accountNotFound
    }
    return profile
  }

  public func findUserId(byAppleSub appleSub: String) async throws -> UUID? {
    users.values.first { $0.appleSub == appleSub }?.id
  }

  public func deleteAccount(userId: UUID, enqueueRevocation: Bool) async throws
    -> UserDeletionOutcome
  {
    await beforeWrite?()
    guard let user = users[userId] else { return .notFound }
    if activeMatch(for: userId) != nil {
      throw MatchStoreError.activeMatchInProgress
    }

    var revocationId: UUID?
    if enqueueRevocation, let enc = user.encryptedRefreshToken, let ver = user.tokenKeyVersion {
      let record = AppleRevocationRecord(
        id: UUID(),
        encryptedRefreshToken: enc,
        tokenKeyVersion: ver,
        attempts: 0,
        nextAttemptAt: now())
      appleRevocations[record.id] = record
      revocationId = record.id
    }

    for (matchId, var match) in matches {
      var changed = false
      for index in match.players.indices where match.players[index].userId == userId {
        let seat = match.players[index].seat
        match.players[index].userId = nil
        match.players[index].bases = nil
        match.players[index].look = nil
        match.players[index].stageLook = nil
        match.players[index].eloBefore = nil
        match.players[index].eloAfter = nil
        match.players[index].username = nil
        for turnIndex in match.turns.indices {
          if seat == .playerOne {
            match.turns[turnIndex].p1LatencyMs = nil
          } else {
            match.turns[turnIndex].p2LatencyMs = nil
          }
        }
        changed = true
      }
      if changed { matches[matchId] = match }
    }

    for index in hallOfFame.indices where hallOfFame[index].userId == userId {
      hallOfFame[index].userId = nil
      hallOfFame[index].finalElo = nil
      hallOfFame[index].look = nil
      hallOfFame[index].stageLook = nil
    }
    badges.removeValue(forKey: userId)
    badgeAwardedAt.removeValue(forKey: userId)
    userPasses.removeValue(forKey: userId)
    userActivePass.removeValue(forKey: userId)
    let userPrefix = "\(userId.uuidString):"
    passMatchCredits = passMatchCredits.filter { !$0.hasPrefix(userPrefix) }
    for (origId, var row) in purchaseTransactions where row.userId == userId {
      row.userId = nil
      row.appAccountToken = nil
      purchaseTransactions[origId] = row
    }
    sessions = sessions.filter { $0.value.userId != userId }
    users.removeValue(forKey: userId)
    return .deleted(revocationId: revocationId)
  }

  public func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }
    let passes = (userPasses[userId] ?? [:]).values.sorted { $0.seasonId < $1.seasonId }
    return UserPassLibrary(selectedActivePassId: userActivePass[userId], passes: passes)
  }

  public func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }
    if seasonId != PassCatalog.activeSeasonId {
      let ownsPass = userPasses[userId]?[seasonId]?.ownsPass ?? false
      if !ownsPass {
        if PassCatalog.season(id: seasonId) != nil {
          throw MatchStoreError.passNotOwned
        }
        throw MatchStoreError.invalidPassSeason
      }
    }
    userActivePass[userId] = seasonId
    return try await loadUserPassLibrary(userId: userId)
  }

  public func grantPassEntitlement(
    userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    guard !ownsCompletion || ownsPass else {
      throw MatchStoreError.passNotOwned
    }
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }
    let current = now()
    let seasonDef = PassCatalog.season(id: seasonId)
    if ownsPass,
      !purchaseTransactions.values.contains(where: {
        $0.userId == userId && $0.seasonId == seasonId && $0.kind == .pass && $0.status == "active"
      })
    {
      let grantId = "grant:\(UUID().uuidString.lowercased()):pass"
      purchaseTransactions[grantId] = PurchaseRow(
        originalTransactionId: grantId,
        transactionId: grantId,
        userId: userId,
        productId: seasonDef?.passProductId ?? "grant.pass.\(seasonId)",
        seasonId: seasonId,
        kind: .pass,
        environment: .production,
        status: "active",
        appAccountToken: userId,
        purchasedAt: current,
        revokedAt: nil,
        signedAt: current
      )
    }
    if ownsCompletion,
      !purchaseTransactions.values.contains(where: {
        $0.userId == userId && $0.seasonId == seasonId && $0.kind == .completion
          && $0.status == "active"
      })
    {
      let grantId = "grant:\(UUID().uuidString.lowercased()):completion"
      purchaseTransactions[grantId] = PurchaseRow(
        originalTransactionId: grantId,
        transactionId: grantId,
        userId: userId,
        productId: seasonDef?.completionProductId ?? "grant.completion.\(seasonId)",
        seasonId: seasonId,
        kind: .completion,
        environment: .production,
        status: "active",
        appAccountToken: userId,
        purchasedAt: current,
        revokedAt: nil,
        signedAt: current
      )
    }
    recomputePassFromTransactions(userId: userId, seasonId: seasonId)
    return try await loadUserPassLibrary(userId: userId)
  }

  public func recordVerifiedPurchase(
    userId: UUID,
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    if let revokedAt = transaction.revocationDate {
      _ = try await applyPurchaseRevocation(
        transaction: transaction,
        seasonId: seasonId,
        kind: kind,
        revokedAt: revokedAt
      )
      throw MatchStoreError.purchaseRevoked
    }
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }

    if let token = transaction.appAccountToken, token != userId, users[token] != nil {
      throw MatchStoreError.purchaseBoundToAnotherAccount
    }
    let safeToken: UUID? = (transaction.appAccountToken == userId) ? userId : nil

    if let existing = purchaseTransactions[transaction.originalTransactionId] {
      if let owner = existing.userId, owner != userId {
        throw MatchStoreError.purchaseBoundToAnotherAccount
      }
      if existing.status == "revoked" && transaction.signedDate <= existing.signedAt {
        throw MatchStoreError.purchaseRevoked
      }
    }

    if kind == .completion {
      guard userPasses[userId]?[seasonId]?.ownsPass == true else {
        throw MatchStoreError.passNotOwned
      }
    }

    let existing = purchaseTransactions[transaction.originalTransactionId]
    let nextSignedAt = max(existing?.signedAt ?? transaction.signedDate, transaction.signedDate)
    purchaseTransactions[transaction.originalTransactionId] = PurchaseRow(
      originalTransactionId: transaction.originalTransactionId,
      transactionId: transaction.signedDate >= (existing?.signedAt ?? .distantPast)
        ? transaction.transactionId : (existing?.transactionId ?? transaction.transactionId),
      userId: userId,
      productId: transaction.productId,
      seasonId: seasonId,
      kind: kind,
      environment: transaction.environment,
      status: "active",
      appAccountToken: safeToken ?? existing?.appAccountToken,
      purchasedAt: existing?.purchasedAt ?? transaction.purchaseDate,
      revokedAt: nil,
      signedAt: nextSignedAt
    )
    recomputePassFromTransactions(userId: userId, seasonId: seasonId)
    return try await loadUserPassLibrary(userId: userId)
  }

  @discardableResult
  public func applyPurchaseRevocation(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind,
    revokedAt: Date
  ) async throws -> UUID? {
    if var existing = purchaseTransactions[transaction.originalTransactionId] {
      guard transaction.signedDate >= existing.signedAt else {
        return existing.userId
      }
      existing.transactionId = transaction.transactionId
      existing.status = "revoked"
      existing.revokedAt = revokedAt
      existing.signedAt = max(existing.signedAt, transaction.signedDate)
      purchaseTransactions[transaction.originalTransactionId] = existing
      if let ownerId = existing.userId {
        recomputePassFromTransactions(userId: ownerId, seasonId: existing.seasonId)
      }
      return existing.userId
    }
    purchaseTransactions[transaction.originalTransactionId] = PurchaseRow(
      originalTransactionId: transaction.originalTransactionId,
      transactionId: transaction.transactionId,
      userId: nil,
      productId: transaction.productId,
      seasonId: seasonId,
      kind: kind,
      environment: transaction.environment,
      status: "revoked",
      appAccountToken: nil,
      purchasedAt: transaction.purchaseDate,
      revokedAt: revokedAt,
      signedAt: transaction.signedDate
    )
    return nil
  }

  @discardableResult
  public func applyPurchaseReversal(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UUID? {
    guard var existing = purchaseTransactions[transaction.originalTransactionId] else {
      return nil
    }
    guard transaction.signedDate >= existing.signedAt else {
      return existing.userId
    }
    existing.transactionId = transaction.transactionId
    existing.status = "active"
    existing.revokedAt = nil
    existing.signedAt = max(existing.signedAt, transaction.signedDate)
    purchaseTransactions[transaction.originalTransactionId] = existing
    if let ownerId = existing.userId {
      recomputePassFromTransactions(userId: ownerId, seasonId: existing.seasonId)
    }
    return existing.userId
  }

  private func recomputePassFromTransactions(userId: UUID, seasonId: String) {
    let active = purchaseTransactions.values.filter {
      $0.userId == userId && $0.seasonId == seasonId && $0.status == "active"
    }
    let hasPass = active.contains { $0.kind == .pass }
    let hasCompletion = hasPass && active.contains { $0.kind == .completion }
    let passDate = active.filter { $0.kind == .pass }.map(\.purchasedAt).min()
    let compDate = active.filter { $0.kind == .completion }.map(\.purchasedAt).min()
    let existing = userPasses[userId]?[seasonId]
    userPasses[userId, default: [:]][seasonId] = UserPassRecord(
      seasonId: seasonId,
      ownsPass: hasPass,
      ownsCompletion: hasCompletion,
      earnedPoints: existing?.earnedPoints ?? 0,
      purchasedAt: hasPass ? (existing?.purchasedAt ?? passDate ?? now()) : nil,
      completedAt: hasCompletion ? (existing?.completedAt ?? compDate ?? now()) : nil
    )
  }

  public func claimDueAppleRevocations(limit: Int, leaseSeconds: Int) async throws
    -> [AppleRevocationRecord]
  {
    let current = now()
    let leaseUntil = current.addingTimeInterval(Double(leaseSeconds))
    let due = appleRevocations.values
      .filter { $0.nextAttemptAt <= current }
      .sorted { $0.nextAttemptAt < $1.nextAttemptAt }
      .prefix(limit)
    var claimed: [AppleRevocationRecord] = []
    for record in due {
      let updated = AppleRevocationRecord(
        id: record.id,
        encryptedRefreshToken: record.encryptedRefreshToken,
        tokenKeyVersion: record.tokenKeyVersion,
        attempts: record.attempts,
        nextAttemptAt: leaseUntil)
      appleRevocations[record.id] = updated
      claimed.append(updated)
    }
    return claimed
  }

  public func claimAppleRevocation(id: UUID, leaseSeconds: Int) async throws
    -> AppleRevocationRecord?
  {
    let current = now()
    guard let record = appleRevocations[id], record.nextAttemptAt <= current else {
      return nil
    }
    let updated = AppleRevocationRecord(
      id: record.id,
      encryptedRefreshToken: record.encryptedRefreshToken,
      tokenKeyVersion: record.tokenKeyVersion,
      attempts: record.attempts,
      nextAttemptAt: current.addingTimeInterval(Double(leaseSeconds)))
    appleRevocations[id] = updated
    return updated
  }

  public func deleteAppleRevocation(id: UUID) async throws {
    appleRevocations.removeValue(forKey: id)
  }

  public func recordAppleRevocationFailure(
    id: UUID, nextAttemptDelaySeconds: Int, incrementAttempts: Bool
  ) async throws {
    guard let existing = appleRevocations[id] else { return }
    appleRevocations[id] = AppleRevocationRecord(
      id: existing.id,
      encryptedRefreshToken: existing.encryptedRefreshToken,
      tokenKeyVersion: existing.tokenKeyVersion,
      attempts: existing.attempts + (incrementAttempts ? 1 : 0),
      nextAttemptAt: now().addingTimeInterval(Double(nextAttemptDelaySeconds)))
  }

  public func allAppleRevocations() -> [AppleRevocationRecord] {
    Array(appleRevocations.values)
  }

  #if DEBUG
    public func createDebugTestSession(
      handle: String,
      withConsent: Bool,
      sessionTokenHash: Data,
      sessionLifetimeDays: Int
    ) async throws -> AppleSignInResult {
      let sub = "debug-local:\(handle.lowercased())"
      let current = now()
      let userId: UUID
      if var existing = users.values.first(where: { $0.appleSub == sub }) {
        if existing.username == nil { existing.username = handle }
        if withConsent {
          existing.consentVersion = GameWire.currentConsentVersion
          existing.consentAt = existing.consentAt ?? current
        }
        users[existing.id] = existing
        userId = existing.id
      } else {
        userId = UUID()
        users[userId] = UserRecord(
          id: userId,
          username: handle,
          usernameChangedAt: nil,
          appleSub: sub,
          encryptedRefreshToken: nil,
          tokenKeyVersion: nil,
          currentSeasonElo: 1_200,
          lifetimeBestElo: 1_200,
          consentVersion: withConsent ? GameWire.currentConsentVersion : nil,
          consentAt: withConsent ? current : nil)
      }
      let expiresAt = current.addingTimeInterval(Double(sessionLifetimeDays) * 86_400)
      sessions[sessionTokenHash] = Session(
        userId: userId, createdAt: current, expiresAt: expiresAt, revoked: false)
      return AppleSignInResult(userId: userId, expiresAt: expiresAt)
    }
  #endif

  private func lastMatchSummary(for userId: UUID) -> LastMatchSummary? {
    let finished = matches.values.compactMap { match -> (PersistedMatchBundle, Date)? in
      guard match.status == .finished, match.outcome != nil, match.endReason != nil,
        match.players.contains(where: { $0.userId == userId }),
        let finishedAt = matchFinishedAt[match.matchId]
      else { return nil }
      return (match, finishedAt)
    }.max { $0.1 < $1.1 }

    guard let (match, finishedAt) = finished,
      let me = match.players.first(where: { $0.userId == userId }),
      let opp = match.players.first(where: { $0.seat != me.seat }),
      let outcome = match.outcome,
      let reason = match.endReason
    else { return nil }

    let wireOutcome: WireMatchOutcome =
      switch outcome {
      case .winner(let winner): winner == me.seat ? .youWon : .opponentWon
      case .draw: .draw
      }
    let wireReason: WireEndReason =
      switch reason {
      case .completed: .completed
      case .forfeitQuit: .forfeitQuit
      case .forfeitMissedTurns: .forfeitMissedTurns
      case .doubleForfeit: .doubleForfeit
      }
    let forfeitedBy: WireForfeitSide? =
      switch reason {
      case .forfeitQuit, .forfeitMissedTurns:
        switch wireOutcome {
        case .youWon: .opponent
        case .opponentWon: .you
        default: nil
        }
      case .completed, .doubleForfeit:
        nil
      }
    let oppUsername: String? =
      opp.userId == nil
      ? "Former Candidate"
      : (opp.userId.flatMap { users[$0]?.username } ?? opp.username)
    return LastMatchSummary(
      matchId: match.matchId,
      outcome: wireOutcome,
      reason: wireReason,
      forfeitedBy: forfeitedBy,
      opponentUsername: oppUsername,
      opponentLook: opp.look,
      yourTotalHalfPoints: me.halfPoints,
      opponentTotalHalfPoints: opp.halfPoints,
      finishedAt: finishedAt)
  }

  private func activeMatch(for userId: UUID) -> UUID? {
    matches.values.first { match in
      match.players.contains { $0.isActive && $0.userId == userId }
    }?.matchId
  }

  private func fenced(_ matchId: UUID, epoch: Int) throws -> PersistedMatchBundle {
    guard let match = matches[matchId], match.roomEpoch == epoch, match.status == .inProgress
    else { throw MatchStoreError.fencedOut }
    return match
  }

  private func openTurnIndex(in match: PersistedMatchBundle) -> Int? {
    match.turns.firstIndex { $0.result == nil }
  }

  private static func openTurn(
    _ turn: NextTurnInput, epoch: Int, openedAt: Date, deadlineAt: Date
  ) -> PersistedMatchTurn {
    PersistedMatchTurn(
      turnIndex: turn.turnIndex, isSuddenDeath: turn.isSuddenDeath, category: turn.category,
      promptId: turn.promptId, openedEpoch: epoch, openedAt: openedAt, deadlineAt: deadlineAt,
      p1Move: nil, p2Move: nil, p1LatencyMs: nil, p2LatencyMs: nil, result: nil)
  }

  private func finish(
    _ match: inout PersistedMatchBundle, _ finish: MatchFinishInput
  ) -> MatchRatingChanges? {
    match.status = .finished
    match.outcome = finish.outcome
    match.endReason = finish.endReason

    let p1Id = match.players.first { $0.seat == .playerOne }?.userId
    let p2Id = match.players.first { $0.seat == .playerTwo }?.userId
    var ratingChanges: MatchRatingChanges?
    if let p1Id, let p2Id, var p1 = users[p1Id], var p2 = users[p2Id] {
      let changes = Elo.resolve(
        p1Before: p1.currentSeasonElo, p2Before: p2.currentSeasonElo,
        outcome: finish.outcome, reason: finish.endReason)
      p1.currentSeasonElo = changes.playerOne.after
      p1.lifetimeBestElo = max(p1.lifetimeBestElo, changes.playerOne.after)
      p2.currentSeasonElo = changes.playerTwo.after
      p2.lifetimeBestElo = max(p2.lifetimeBestElo, changes.playerTwo.after)
      users[p1Id] = p1
      users[p2Id] = p2
      ratingChanges = changes
    }

    for player in match.players.indices {
      match.players[player].isActive = false
      if let ratingChanges {
        match.players[player].eloAfter = ratingChanges.rating(for: match.players[player].seat).after
      }
      if let userId = match.players[player].userId, users[userId]?.consentVersion == nil {
        match.players[player].bases = nil
      }
    }
    if let p1Id, let p2Id {
      creditPassProgress(match: match, p1Id: p1Id, p2Id: p2Id, finish: finish)
    }
    return ratingChanges
  }

  private func creditPassProgress(
    match: PersistedMatchBundle, p1Id: UUID, p2Id: UUID, finish: MatchFinishInput
  ) {
    let resolvedTurns = match.turns.filter {
      $0.result != nil && $0.p1Move != nil && $0.p2Move != nil
    }.count
    for (seat, userId) in [(PlayerSeat.playerOne, p1Id), (PlayerSeat.playerTwo, p2Id)] {
      let creditKey = "\(userId.uuidString):\(match.matchId.uuidString)"
      guard passMatchCredits.insert(creditKey).inserted else { continue }
      let passOutcome = PassCreditClassifier.outcome(
        for: seat,
        matchOutcome: finish.outcome,
        endReason: finish.endReason,
        resolvedTurns: resolvedTurns
      )

      let targetSeasonId: String
      let ownsPass: Bool
      if let selected = userActivePass[userId],
        userPasses[userId]?[selected]?.ownsPass == true
      {
        targetSeasonId = selected
        ownsPass = true
      } else {
        targetSeasonId = PassCatalog.activeSeasonId
        ownsPass = userPasses[userId]?[targetSeasonId]?.ownsPass ?? false
      }

      let seasonDef = PassCatalog.season(id: targetSeasonId) ?? PassCatalog.season1
      let points = PassProgressEngine.pointsAwarded(
        for: passOutcome, ownsPass: ownsPass, season: seasonDef)
      guard points > 0 else { continue }

      let existing = userPasses[userId]?[targetSeasonId]
      let updated = UserPassRecord(
        seasonId: targetSeasonId,
        ownsPass: existing?.ownsPass ?? false,
        ownsCompletion: existing?.ownsCompletion ?? false,
        earnedPoints: (existing?.earnedPoints ?? 0) + points,
        purchasedAt: existing?.purchasedAt,
        completedAt: existing?.completedAt
      )
      userPasses[userId, default: [:]][targetSeasonId] = updated
    }
  }

  private static var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
    return calendar
  }

  private static func seasonId(for date: Date) -> String {
    let parts = utcCalendar.dateComponents([.year, .month], from: date)
    return "\(parts.year ?? 0)-Q\(((parts.month ?? 1) - 1) / 3 + 1)"
  }

  /// The first instant of the next calendar quarter.
  private static func quarterEnd(for date: Date) -> Date {
    let calendar = utcCalendar
    let parts = calendar.dateComponents([.year, .month], from: date)
    let endMonth = ((parts.month ?? 1) - 1) / 3 * 3 + 4
    // Month 13 rolls over into January of the next year.
    return calendar.date(from: DateComponents(year: parts.year, month: endMonth, day: 1)) ?? date
  }
}

extension Date {
  fileprivate func addingMilliseconds(_ milliseconds: Int) -> Date {
    addingTimeInterval(Double(milliseconds) / 1_000)
  }
}
