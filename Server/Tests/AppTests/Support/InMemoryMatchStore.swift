import Foundation
import GameCore
import GameWire

@testable import App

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
    public var partyId: String?
  }

  struct Season {
    var endsAt: Date
    var resetCompletedAt: Date?
    var winningPartyId: String?
  }

  private struct Session {
    var userId: UUID
    var createdAt: Date
    var expiresAt: Date
    var absoluteExpiresAt: Date
    var revoked: Bool
    var revokedAt: Date?
  }

  private struct SuspensionRow {
    var reason: String
    var suspendedAt: Date
    var expiresAt: Date?
    var liftedAt: Date?
  }

  struct UserRecord {
    var id: UUID
    var username: String?
    var usernameChangedAt: Date?
    var appleSub: String?
    var appleSubHMAC: Data? = nil
    var encryptedRefreshToken: Data?
    var tokenKeyVersion: Int16?
    var currentSeasonElo: Int
    var lifetimeBestElo: Int
    var consentVersion: Int?
    var consentAt: Date?
    var seasonComputerNetGain: Int = 0
    var seasonHumanMatches: Int = 0
    var seasonHumanWins: Int = 0
    var lifetimeHumanMatches: Int = 0
    var abandonStreak: Int = 0
    var queueCooldownUntil: Date? = nil
    var partyId: String? = nil
    var bases: CategoryBaseProfile? = nil
    var basesUpdatedAt: Date? = nil
  }

  private struct PlayerReportRow {
    var id: UUID
    var reporterId: UUID?
    var reportedId: UUID?
    var reportedSubjectHMAC: Data?
    var reportedUsernameSnapshot: String?
    var reason: String
    var details: String?
    var createdAt: Date
    var anonymizedAt: Date?
  }

  let now: @Sendable () -> Date
  let shareBaseURL: String
  private var beforeWrite: (@Sendable () async -> Void)?
  var matches: [UUID: PersistedMatchBundle] = [:]
  private var matchFinishedAt: [UUID: Date] = [:]
  var users: [UUID: UserRecord] = [:]
  private var sessions: [Data: Session] = [:]
  private var nonces: [Data: Date] = [:]
  private var appleRevocations: [UUID: AppleRevocationRecord] = [:]
  private var deadLetteredRevocations:
    [UUID: (record: AppleRevocationRecord, deadLetter: DeadLetterRevocationRecord)] = [:]
  private var suspensions: [Data: SuspensionRow] = [:]
  private var deployGeneration: Int64 = 0
  var seasons: [String: Season] = [:]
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

  private struct PassSeasonOfferRow {
    var offerState: PassSeasonOfferState
    var specialStartsAt: Date?
    var specialEndsAt: Date?
  }

  private var userPasses: [UUID: [String: UserPassRecord]] = [:]
  private var userActivePass: [UUID: String] = [:]
  private var passMatchCredits: Set<String> = []
  private var passClaimedFree: [UUID: [String: Set<Int>]] = [:]
  private var passClaimedFreeViaPass: [UUID: [String: Set<Int>]] = [:]
  private var passClaimedPaid: [UUID: [String: Set<Int>]] = [:]
  private var passDailyBonusDates: [UUID: Set<String>] = [:]
  private var passSeasonOffers: [String: PassSeasonOfferRow] = [:]
  private var userItemMastery: [UUID: [String: Int]] = [:]
  private var purchaseTransactions: [String: PurchaseRow] = [:]
  var reportCards: [UUID: PlayerStatsAccumulator] = [:]
  private var ratingHistory: [UUID: [WireRatingHistoryPoint]] = [:]
  private var playerReports: [PlayerReportRow] = []
  var playerBlocks: [UUID: [UUID: Date]] = [:]
  var partyAffiliations: [String: [UUID: InMemoryAffiliation]] = [:]
  var partySwitchHadPrior: [String: Set<UUID>] = [:]
  var partyTotals: [String: [UUID: [String: InMemoryPartyTotals]]] = [:]
  var anonRollups: [String: [String: PartyAnonRollup]] = [:]
  var electionSnapshots: [String: (id: Int64, computedAt: Date, result: SeasonElectionResult)] = [:]
  var nextSnapshotId: Int64 = 1
  var friendChallenges: [String: InMemoryFriendChallenge] = [:]
  var weeklyFriendUsage: [String: Int] = [:]

  public init(
    now: @escaping @Sendable () -> Date = { Date() },
    shareBaseURL: String = ServerPublicConfig.fromEnvironment().shareBaseURL
  ) {
    self.now = now
    self.shareBaseURL = ServerPublicConfig(shareBaseURL: shareBaseURL).shareBaseURL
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
    let created = createdAt ?? now()
    sessions[SessionTokenHasher.hash(token)] = Session(
      userId: userId,
      createdAt: created,
      expiresAt: expiresAt,
      absoluteExpiresAt: created.addingTimeInterval(
        Double(PostgresMatchStore.absoluteSessionLifetimeDays) * 86_400),
      revoked: revoked,
      revokedAt: revoked ? created : nil)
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
    let txnNow = now()
    let seasonId = Self.seasonId(for: txnNow)
    if seasons[seasonId] == nil {
      seasons[seasonId] = Season(endsAt: Self.quarterEnd(for: txnNow))
    }
    let isUnreset = seasons.values.contains { $0.resetCompletedAt == nil && $0.endsAt <= txnNow }
    guard seasons[seasonId]?.resetCompletedAt == nil, !isUnreset else {
      throw MatchStoreError.seasonRollingOver
    }
    for player in [input.playerOne, input.playerTwo] {
      if let userId = player.userId {
        guard player.computerDifficulty == nil else {
          throw MatchStoreError.invalidRules("seat cannot be both human and computer")
        }
        guard let user = users[userId] else {
          throw MatchStoreError.accountNotFound
        }
        if isUserSuspended(userId, at: txnNow) {
          throw MatchStoreError.accountSuspended
        }
        guard let username = user.username, !username.isEmpty else {
          throw MatchStoreError.usernameRequired(userId: userId)
        }
        guard user.consentVersion == GameWire.currentConsentVersion else {
          throw MatchStoreError.consentRequired(userId: userId)
        }
      } else {
        guard player.computerDifficulty != nil else {
          throw MatchStoreError.invalidRules("active seat must have userId or computerDifficulty")
        }
      }
    }
    if let first = input.playerOne.userId, activeMatch(for: first) != nil {
      throw MatchStoreError.userAlreadyInActiveMatch(userId: first)
    }
    if let second = input.playerTwo.userId {
      if input.playerOne.userId == second || activeMatch(for: second) != nil {
        throw MatchStoreError.userAlreadyInActiveMatch(userId: second)
      }
    }
    if input.matchOrigin != .friendMatch {
      for (player, partyId) in [
        (input.playerOne, plan.p1PartyId),
        (input.playerTwo, plan.p2PartyId),
      ] {
        if let userId = player.userId, let partyId {
          users[userId]?.partyId = partyId
        }
      }
    }
    let initialHalfPoints =
      input.rules.usePollTugOfWar ? input.rules.startingPollHalfPoints : 0
    let openedAt = txnNow.addingMilliseconds(input.introMs)
    let deadlineAt = openedAt.addingMilliseconds(plan.turn.windowMs)
    let players = [
      (PlayerSeat.playerOne, input.playerOne, plan.p1Bases, plan.p1PartyId, plan.p1PartyBases),
      (.playerTwo, input.playerTwo, plan.p2Bases, plan.p2PartyId, plan.p2PartyBases),
    ].map { seat, player, bases, partyId, partyBases in
      let resolvedName: String? =
        if let diff = player.computerDifficulty {
          MatchStatsHelper.computerStageName(for: diff)
        } else {
          player.username ?? player.userId.flatMap { users[$0]?.username }
        }
      return PersistedMatchPlayer(
        seat: seat, userId: player.userId, isActive: true, bases: bases, look: player.look,
        halfPoints: initialHalfPoints,
        eloBefore: player.userId.flatMap { users[$0]?.currentSeasonElo },
        username: resolvedName, stageLook: player.stageLook,
        computerDifficulty: player.computerDifficulty,
        partyId: partyId, partyBases: partyBases)
    }
    let resolvedElectionContext: PersistedElectionContext =
      if input.isComputerMatch || input.matchOrigin == .computerFallback {
        .computerFallback
      } else {
        input.electionContext
      }
    let p1Rank = input.p1PartyMultRank ?? 1
    let p2Rank = input.p2PartyMultRank ?? 1
    let p1Banner = PostgresMatchStore.buildElectionBanner(
      yourPartyId: plan.p1PartyId,
      opponentPartyId: plan.p2PartyId,
      yourPartyRank: p1Rank,
      opponentPartyRank: p2Rank,
      yourCaucusRank: nil,
      opponentCaucusRank: nil,
      origin: input.matchOrigin,
      context: resolvedElectionContext,
      seriesGame: input.seriesGame,
      friendEfficiencyBps: input.friendEfficiencyBps
    )
    let p2Banner = PostgresMatchStore.buildElectionBanner(
      yourPartyId: plan.p2PartyId,
      opponentPartyId: plan.p1PartyId,
      yourPartyRank: p2Rank,
      opponentPartyRank: p1Rank,
      yourCaucusRank: nil,
      opponentCaucusRank: nil,
      origin: input.matchOrigin,
      context: resolvedElectionContext,
      seriesGame: input.seriesGame,
      friendEfficiencyBps: input.friendEfficiencyBps
    )
    matches[input.matchId] = PersistedMatchBundle(
      matchId: input.matchId, seasonId: seasonId, status: .inProgress, roomEpoch: 1,
      ownerInstance: input.ownerInstance, rules: input.rules, schedule: input.schedule,
      revealMs: input.revealMs, graceMs: input.graceMs, stageHostSeat: input.stageHostSeat,
      seriesId: input.seriesId, seriesGame: input.seriesGame,
      stakesMultiplier: input.stakesMultiplier, isComputerMatch: input.isComputerMatch,
      matchOrigin: input.matchOrigin, electionContext: resolvedElectionContext,
      friendEfficiencyBps: input.friendEfficiencyBps,
      p1ElectionBanner: p1Banner, p2ElectionBanner: p2Banner,
      outcome: nil, endReason: nil, players: players,
      turns: [Self.openTurn(plan.turn, epoch: 1, openedAt: openedAt, deadlineAt: deadlineAt)],
      startedAt: txnNow)
    return CreatedMatchRecord(
      matchId: input.matchId, seasonId: seasonId, roomEpoch: 1, txnNow: txnNow,
      openedAt: openedAt, deadlineAt: deadlineAt, p1Bases: plan.p1Bases, p2Bases: plan.p2Bases,
      p1PartyId: plan.p1PartyId, p2PartyId: plan.p2PartyId,
      p1PartyBases: plan.p1PartyBases, p2PartyBases: plan.p2PartyBases,
      p1ElectionBanner: p1Banner, p2ElectionBanner: p2Banner)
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
    match.turns[index].p1IsAutoPick = turn.p1IsAutoPick
    match.turns[index].p2IsAutoPick = turn.p2IsAutoPick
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
      users[userId]?.seasonComputerNetGain = 0
      users[userId]?.seasonHumanMatches = 0
      users[userId]?.seasonHumanWins = 0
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
      .filter { $0.status == .finished && !$0.isComputerMatch && $0.endReason != .doubleForfeit }
      .compactMap { match in matchFinishedAt[match.matchId].map { (match, $0) } }
      .sorted {
        $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.matchId.uuidString < $1.0.matchId.uuidString
      }
    var played:
      [UUID: (matches: Int, look: CandidateLook?, stageLook: StageLook?, partyId: String?)] =
        [:]
    for (match, _) in counted {
      for player in match.players where player.eloAfter != nil && player.computerDifficulty == nil {
        guard let userId = player.userId else { continue }
        played[userId, default: (0, player.look, player.stageLook, player.partyId)].matches += 1
      }
    }
    let ranked =
      played
      .filter { $0.value.matches >= minimumMatches }
      .compactMap { userId, record in
        users[userId].map {
          (
            $0, record.look, record.stageLook,
            ($0.consentVersion ?? 0) >= GameWire.currentConsentVersion
              ? ($0.partyId ?? record.partyId) : nil
          )
        }
      }
      .sorted { first, second in
        let (a, b) = (first.0, second.0)
        if a.currentSeasonElo != b.currentSeasonElo {
          return a.currentSeasonElo > b.currentSeasonElo
        }
        if a.lifetimeBestElo != b.lifetimeBestElo { return a.lifetimeBestElo > b.lifetimeBestElo }
        return a.id.uuidString < b.id.uuidString
      }
      .prefix(100)

    for (index, (user, look, stageLook, partyId)) in ranked.enumerated() {
      let rank = index + 1
      hallOfFame.append(
        HallOfFamePlace(
          seasonId: seasonId, rank: rank, userId: user.id, finalElo: user.currentSeasonElo,
          look: look, stageLook: stageLook, partyId: partyId))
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
        match.players[player].partyId = nil
        match.players[player].partyBases = nil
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
    var loaded = match
    loaded.seriesState = reconstructedSeriesState(for: loaded)
    return TakeoverResult(
      bundle: loaded, newEpoch: match.roomEpoch, rebuiltState: state,
      openTurnOpenedAt: openedAt, openTurnDeadlineAt: deadlineAt, txnNow: txnNow)
  }

  public func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
    guard var match = matches[matchId] else { throw MatchStoreError.matchNotFound }
    for index in match.players.indices {
      if let userId = match.players[index].userId, let storedName = users[userId]?.username {
        match.players[index].username = storedName
      }
    }
    match.seriesState = reconstructedSeriesState(for: match)
    return match
  }

  private func reconstructedSeriesState(for match: PersistedMatchBundle) -> RematchSeriesState? {
    guard let effectiveSeriesId = match.seriesId ?? (match.seriesGame > 1 ? match.matchId : nil)
    else {
      return nil
    }
    let curP1 = match.players.first { $0.seat == .playerOne }?.userId
    let curP2 = match.players.first { $0.seat == .playerTwo }?.userId

    let priors = matches.values
      .filter { other in
        other.matchId != match.matchId
          && other.status == .finished
          && other.endReason != nil
          && (other.seriesId ?? other.matchId) == effectiveSeriesId
      }
      .sorted { lhs, rhs in
        if lhs.seriesGame != rhs.seriesGame { return lhs.seriesGame < rhs.seriesGame }
        let lDate = matchFinishedAt[lhs.matchId] ?? .distantPast
        let rDate = matchFinishedAt[rhs.matchId] ?? .distantPast
        if lDate != rDate { return lDate < rDate }
        return lhs.matchId.uuidString < rhs.matchId.uuidString
      }

    var p1Wins = 0
    var p2Wins = 0
    var draws = 0
    var usedPromptIds: [String] = []
    var seenPrompts = Set<String>()

    for prior in priors {
      let priorP1 = prior.players.first { $0.seat == .playerOne }?.userId
      let priorP2 = prior.players.first { $0.seat == .playerTwo }?.userId
      if let outcome = prior.outcome {
        switch outcome {
        case .winner(.playerOne):
          if let priorP1 {
            if priorP1 == curP1 { p1Wins += 1 } else if priorP1 == curP2 { p2Wins += 1 }
          }
        case .winner(.playerTwo):
          if let priorP2 {
            if priorP2 == curP1 { p1Wins += 1 } else if priorP2 == curP2 { p2Wins += 1 }
          }
        case .draw:
          draws += 1
        }
      }
      for turn in prior.turns.sorted(by: { $0.turnIndex < $1.turnIndex })
      where turn.result != nil {
        if let pid = turn.promptId, seenPrompts.insert(pid).inserted {
          usedPromptIds.append(pid)
        }
      }
    }

    return RematchSeriesState(
      seriesId: effectiveSeriesId.uuidString.lowercased(),
      gameNumber: match.seriesGame,
      p1Wins: p1Wins,
      p2Wins: p2Wins,
      draws: draws,
      usedPromptIds: usedPromptIds
    )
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

  private func isUserSuspended(_ userId: UUID, at current: Date) -> Bool {
    guard let hmac = users[userId]?.appleSubHMAC, let row = suspensions[hmac] else { return false }
    guard row.liftedAt == nil else { return false }
    if let expiresAt = row.expiresAt, expiresAt <= current { return false }
    return true
  }

  public func verifySchemaReady() async throws {}

  public func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
    let hash = SessionTokenHasher.hash(bearerToken)
    let current = now()
    guard var session = sessions[hash], !session.revoked,
      session.expiresAt > current, session.absoluteExpiresAt > current
    else {
      return nil
    }
    if isUserSuspended(session.userId, at: current) {
      throw MatchStoreError.accountSuspended
    }
    let maxAllowed = min(
      current.addingTimeInterval(90 * 86_400), session.absoluteExpiresAt)
    let slideThreshold = min(
      current.addingTimeInterval(89 * 86_400), session.absoluteExpiresAt)
    if session.expiresAt < slideThreshold {
      session.expiresAt = maxAllowed
      sessions[hash] = session
    }
    return AuthenticatedUser(userId: session.userId, sessionTokenHash: hash)
  }

  public func isSessionActive(tokenHash: Data) async throws -> Bool {
    let current = now()
    guard let session = sessions[tokenHash], !session.revoked,
      session.expiresAt > current, session.absoluteExpiresAt > current
    else { return false }
    return !isUserSuspended(session.userId, at: current)
  }

  public func loadUserRating(userId: UUID) async throws -> Int? {
    users[userId]?.currentSeasonElo
  }

  public func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo? {
    guard let user = users[userId] else { return nil }
    var blocked = Set((playerBlocks[userId] ?? [:]).keys)
    for (blockerId, map) in playerBlocks where map[userId] != nil {
      blocked.insert(blockerId)
    }
    let cooldownRemaining: Int? = user.queueCooldownUntil.flatMap { until in
      let remaining = until.timeIntervalSince(now())
      return remaining > 0 ? max(1, Int(ceil(remaining))) : nil
    }
    let seasonId = currentSeasonInfo().id
    let activeSeasonPartyId = partyAffiliations[seasonId]?[userId]?.currentPartyId
    let requiresExplicitParty =
      activeSeasonPartyId == nil && (partySwitchHadPrior[seasonId]?.contains(userId) ?? false)
    return UserQueueInfo(
      username: user.username,
      consentVersion: user.consentVersion,
      consentAt: user.consentAt,
      rating: user.currentSeasonElo,
      seasonComputerNetGain: user.seasonComputerNetGain,
      cooldownRemainingSeconds: cooldownRemaining,
      blockedUserIds: blocked,
      activeSeasonPartyId: activeSeasonPartyId,
      requiresExplicitPartySelection: requiresExplicitParty)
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
    appleSubHMAC: Data?,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    sessionTokenHash: Data,
    sessionLifetimeDays: Int
  ) async throws -> AppleSignInResult {
    let current = now()
    if let appleSubHMAC, let susp = suspensions[appleSubHMAC], susp.liftedAt == nil,
      susp.expiresAt.map({ $0 > current }) ?? true
    {
      throw MatchStoreError.accountSuspended
    }
    let userId: UUID
    if let existing = users.values.first(where: { $0.appleSub == appleSub }) {
      var updated = existing
      if let appleSubHMAC { updated.appleSubHMAC = appleSubHMAC }
      if let checkHMAC = updated.appleSubHMAC, let susp = suspensions[checkHMAC],
        susp.liftedAt == nil, susp.expiresAt.map({ $0 > current }) ?? true
      {
        throw MatchStoreError.accountSuspended
      }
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
        appleSubHMAC: appleSubHMAC,
        encryptedRefreshToken: encryptedRefreshToken,
        tokenKeyVersion: tokenKeyVersion,
        currentSeasonElo: 1_200,
        lifetimeBestElo: 1_200,
        consentVersion: nil,
        consentAt: nil)
    }
    let expiresAt = current.addingTimeInterval(Double(sessionLifetimeDays) * 86_400)
    let absoluteExpiresAt = current.addingTimeInterval(
      Double(PostgresMatchStore.absoluteSessionLifetimeDays) * 86_400)
    sessions[sessionTokenHash] = Session(
      userId: userId, createdAt: current, expiresAt: expiresAt,
      absoluteExpiresAt: absoluteExpiresAt, revoked: false, revokedAt: nil)

    // Cap active sessions per user to the 5 newest.
    let activeForUser =
      sessions
      .filter { $0.value.userId == userId && !$0.value.revoked && $0.value.expiresAt > current }
      .sorted { lhs, rhs in
        if lhs.value.createdAt != rhs.value.createdAt {
          return lhs.value.createdAt > rhs.value.createdAt
        }
        return lhs.key.lexicographicallyPrecedes(rhs.key)
      }
    if activeForUser.count > PostgresMatchStore.maxActiveSessionsPerUser {
      for (staleHash, var staleSession) in activeForUser.dropFirst(
        PostgresMatchStore.maxActiveSessionsPerUser)
      {
        staleSession.revoked = true
        staleSession.revokedAt = current
        sessions[staleHash] = staleSession
      }
    }
    return AppleSignInResult(userId: userId, expiresAt: expiresAt)
  }

  public func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool {
    guard let row = suspensions[subjectHMAC], row.liftedAt == nil else { return false }
    if let expiresAt = row.expiresAt, expiresAt <= now() { return false }
    return true
  }

  public func isUserSuspended(userId: UUID) async throws -> Bool {
    guard let hmac = users[userId]?.appleSubHMAC else { return false }
    return try await isSubjectSuspended(subjectHMAC: hmac)
  }

  @discardableResult
  public func backfillMissingAppleSubHMACs(
    computeHMAC: @escaping @Sendable (String) -> Data
  ) async throws -> Int {
    var updated = 0
    for (id, var user) in users where user.appleSub != nil && user.appleSubHMAC == nil {
      user.appleSubHMAC = computeHMAC(user.appleSub!)
      users[id] = user
      updated += 1
    }
    return updated
  }

  public func findSubjectHMAC(forUserId userId: UUID) async throws -> Data? {
    users[userId]?.appleSubHMAC
  }

  public func suspendSubject(subjectHMAC: Data, reason: String, expiresAt: Date?) async throws {
    let current = now()
    suspensions[subjectHMAC] = SuspensionRow(
      reason: reason, suspendedAt: current, expiresAt: expiresAt, liftedAt: nil)
    let affectedIds = Set(users.values.filter { $0.appleSubHMAC == subjectHMAC }.map(\.id))
    for (hash, var session) in sessions
    where affectedIds.contains(session.userId) && !session.revoked {
      session.revoked = true
      session.revokedAt = current
      sessions[hash] = session
    }
  }

  @discardableResult
  public func unsuspendSubject(subjectHMAC: Data) async throws -> Bool {
    guard var row = suspensions[subjectHMAC], row.liftedAt == nil else { return false }
    row.liftedAt = now()
    suspensions[subjectHMAC] = row
    return true
  }

  public func listPlayerReports(limit: Int) async throws -> [ModerationReportRecord] {
    let safeLimit = min(max(1, limit), 500)
    return
      playerReports
      .sorted { $0.createdAt > $1.createdAt }
      .prefix(safeLimit)
      .map { row in
        let user = row.reportedId.flatMap { users[$0] }
        let hmac = row.reportedSubjectHMAC ?? user?.appleSubHMAC
        return ModerationReportRecord(
          id: row.id,
          reporterUserId: row.reporterId,
          reportedUserId: row.reportedId,
          reportedUsernameSnapshot: row.reportedUsernameSnapshot ?? user?.username,
          reportedSubjectHMACHex: hmac?.map { String(format: "%02x", $0) }.joined(),
          reason: row.reason,
          details: row.details,
          createdAt: row.createdAt,
          anonymizedAt: row.anonymizedAt
        )
      }
  }

  @discardableResult
  public func purgeExpiredSessions() async throws -> Int {
    let current = now()
    let staleRevokeCutoff = current.addingTimeInterval(-7 * 86_400)
    let keys = sessions.compactMap { key, session -> Data? in
      let expired = session.expiresAt <= current || session.absoluteExpiresAt <= current
      let oldRevoked =
        session.revoked && (session.revokedAt ?? session.createdAt) < staleRevokeCutoff
      return (expired || oldRevoked) ? key : nil
    }
    for key in keys { sessions.removeValue(forKey: key) }
    let reportCutoff = current.addingTimeInterval(-90 * 86_400)
    playerReports.removeAll { row in
      if let anonAt = row.anonymizedAt, anonAt < reportCutoff { return true }
      return false
    }
    return keys.count
  }

  public func updateAccountBases(
    userId: UUID, bases: CategoryBaseProfile
  ) async throws -> AccountProfile {
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    guard user.consentVersion == GameWire.currentConsentVersion else {
      throw MatchStoreError.consentRequired(userId: userId)
    }
    if user.bases == bases {
      guard let profile = try await loadAccountProfile(userId: userId) else {
        throw MatchStoreError.accountNotFound
      }
      return profile
    }
    let current = now()
    if let updatedAt = user.basesUpdatedAt {
      let deadline = updatedAt.addingTimeInterval(
        Double(PostgresMatchStore.basesRetakeCooldownHours) * 3_600)
      if deadline > current {
        throw MatchStoreError.basesCooldown(retryAfter: deadline)
      }
    }
    user.bases = bases
    user.basesUpdatedAt = current
    users[userId] = user
    guard let profile = try await loadAccountProfile(userId: userId) else {
      throw MatchStoreError.accountNotFound
    }
    return profile
  }

  public func loadOrBindUserBases(
    userId: UUID, candidateBases: CategoryBaseProfile
  ) async throws -> CategoryBaseProfile {
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    guard user.consentVersion == GameWire.currentConsentVersion else {
      throw MatchStoreError.consentRequired(userId: userId)
    }
    if let existing = user.bases, TopicCategory.allCases.allSatisfy({ existing.bases[$0] != nil }) {
      return existing
    }
    let current = now()
    if let updatedAt = user.basesUpdatedAt {
      let deadline = updatedAt.addingTimeInterval(
        Double(PostgresMatchStore.basesRetakeCooldownHours) * 3_600)
      if deadline > current {
        throw MatchStoreError.basesCooldown(retryAfter: deadline)
      }
    }
    user.bases = candidateBases
    user.basesUpdatedAt = current
    users[userId] = user
    return candidateBases
  }

  public func revokeSession(bearerToken: String) async throws {
    let hash = SessionTokenHasher.hash(bearerToken)
    if var session = sessions[hash] {
      session.revoked = true
      session.revokedAt = now()
      sessions[hash] = session
    }
  }

  @discardableResult
  public func revokeAllSessions(for userId: UUID, createdBefore: Date? = nil) async throws -> Int {
    var count = 0
    let current = now()
    for (hash, var session) in sessions where session.userId == userId && !session.revoked {
      if let createdBefore, session.createdAt > createdBefore { continue }
      session.revoked = true
      session.revokedAt = current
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
      badges: userBadges,
      partyId: (user.consentVersion ?? 0) >= GameWire.currentConsentVersion ? user.partyId : nil)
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
    let hadWithdrawnOrOlderConsent =
      user.consentVersion == nil || (user.consentVersion ?? 0) < version
    if hadWithdrawnOrOlderConsent {
      user.partyId = nil
      for (matchId, var match) in matches where match.status == .finished || match.status == .voided
      {
        var changed = false
        for index in match.players.indices
        where match.players[index].userId == userId && !match.players[index].isActive {
          match.players[index].partyId = nil
          match.players[index].partyBases = nil
          changed = true
        }
        if changed { matches[matchId] = match }
      }
      for index in hallOfFame.indices where hallOfFame[index].userId == userId {
        hallOfFame[index].partyId = nil
      }
    }
    user.consentVersion = version
    let currentNow = now()
    if hadWithdrawnOrOlderConsent,
      let latestMatchStart = matches.values.compactMap(\.startedAt).max()
    {
      user.consentAt = max(currentNow, latestMatchStart.addingTimeInterval(0.001))
    } else {
      user.consentAt = currentNow
    }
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
    user.partyId = nil
    user.bases = nil
    // Preserve `basesUpdatedAt` so withdrawing & re-consenting cannot bypass the 24h cooldown.
    users[userId] = user
    for (matchId, var match) in matches where match.status == .finished || match.status == .voided {
      var changed = false
      for index in match.players.indices
      where match.players[index].userId == userId && !match.players[index].isActive {
        match.players[index].bases = nil
        match.players[index].partyId = nil
        match.players[index].partyBases = nil
        changed = true
      }
      if changed { matches[matchId] = match }
    }
    for index in hallOfFame.indices where hallOfFame[index].userId == userId {
      hallOfFame[index].partyId = nil
    }
    reportCards.removeValue(forKey: userId)
    friendChallenges = friendChallenges.filter { $0.value.challengerId != userId }
    for seasonKey in Array(partyAffiliations.keys) {
      partyAffiliations[seasonKey]?.removeValue(forKey: userId)
    }
    for seasonKey in Array(partyTotals.keys) {
      partyTotals[seasonKey]?.removeValue(forKey: userId)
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
        match.players[index].partyId = nil
        match.players[index].partyBases = nil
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
      hallOfFame[index].partyId = nil
    }
    badges.removeValue(forKey: userId)
    badgeAwardedAt.removeValue(forKey: userId)
    reportCards.removeValue(forKey: userId)
    friendChallenges = friendChallenges.filter { $0.value.challengerId != userId }
    for seasonKey in Array(partyAffiliations.keys) {
      partyAffiliations[seasonKey]?.removeValue(forKey: userId)
    }
    for seasonKey in Array(partyTotals.keys) {
      partyTotals[seasonKey]?.removeValue(forKey: userId)
    }
    ratingHistory.removeValue(forKey: userId)
    playerBlocks.removeValue(forKey: userId)
    for blockerId in Array(playerBlocks.keys) {
      playerBlocks[blockerId]?.removeValue(forKey: userId)
    }
    for idx in playerReports.indices where playerReports[idx].reportedId == userId {
      playerReports[idx].reportedId = nil
      playerReports[idx].reportedSubjectHMAC =
        playerReports[idx].reportedSubjectHMAC ?? user.appleSubHMAC
      playerReports[idx].reportedUsernameSnapshot = nil
      playerReports[idx].details = nil
      playerReports[idx].anonymizedAt = playerReports[idx].anonymizedAt ?? now()
    }
    for idx in playerReports.indices where playerReports[idx].reporterId == userId {
      playerReports[idx].reporterId = nil
    }
    userPasses.removeValue(forKey: userId)
    userActivePass.removeValue(forKey: userId)
    passClaimedFree.removeValue(forKey: userId)
    passClaimedFreeViaPass.removeValue(forKey: userId)
    passClaimedPaid.removeValue(forKey: userId)
    passDailyBonusDates.removeValue(forKey: userId)
    userItemMastery.removeValue(forKey: userId)
    let userPrefix = "\(userId.uuidString):"
    passMatchCredits = passMatchCredits.filter { !$0.hasPrefix(userPrefix) }
    for (origId, var row) in purchaseTransactions where row.userId == userId {
      row.userId = nil
      row.appAccountToken = nil
      purchaseTransactions[origId] = row
    }
    sessions = sessions.filter { $0.value.userId != userId }
    friendChallenges = friendChallenges.filter { $0.value.challengerId != userId }
    for seasonKey in Array(partyAffiliations.keys) {
      partyAffiliations[seasonKey]?.removeValue(forKey: userId)
      partySwitchHadPrior[seasonKey]?.remove(userId)
    }
    for seasonKey in Array(partyTotals.keys) {
      partyTotals[seasonKey]?.removeValue(forKey: userId)
    }
    users.removeValue(forKey: userId)
    return .deleted(revocationId: revocationId)
  }

  private func utcDateKey(for date: Date) -> String {
    let parts = Self.utcCalendar.dateComponents([.year, .month, .day], from: date)
    return String(
      format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 1, parts.day ?? 1)
  }

  private func effectiveOffer(for seasonId: String) -> (PassSeasonOfferState, Date?) {
    guard let offer = passSeasonOffers[seasonId] else { return (.active, nil) }
    if offer.offerState == .specialReoffer {
      let current = now()
      if let start = offer.specialStartsAt, let end = offer.specialEndsAt,
        current >= start && current < end
      {
        return (.specialReoffer, end)
      }
      return (.vaultClosed, nil)
    }
    return (offer.offerState, nil)
  }

  public func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }
    let todayKey = utcDateKey(for: now())
    let rawPasses = userPasses[userId] ?? [:]
    let freeMap = passClaimedFree[userId] ?? [:]
    let freeViaPassMap = passClaimedFreeViaPass[userId] ?? [:]
    let paidMap = passClaimedPaid[userId] ?? [:]
    let dailyClaimedToday = passDailyBonusDates[userId]?.contains(todayKey) == true
    let allSeasons = Set(rawPasses.keys)
      .union(freeMap.keys)
      .union(freeViaPassMap.keys)
      .union(paidMap.keys)
      .union(passSeasonOffers.keys)
      .sorted()
    let records: [UserPassRecord] = allSeasons.map { sid in
      let raw = rawPasses[sid]
      let ownsSeasonPass = raw?.ownsPass ?? false
      let offer = effectiveOffer(for: sid)
      var effectiveFree = freeMap[sid] ?? []
      if ownsSeasonPass, let reopened = freeViaPassMap[sid] {
        effectiveFree.formUnion(reopened)
      }
      return UserPassRecord(
        seasonId: sid,
        ownsPass: ownsSeasonPass,
        ownsCompletion: raw?.ownsCompletion ?? false,
        earnedPoints: raw?.earnedPoints ?? 0,
        purchasedAt: raw?.purchasedAt,
        completedAt: raw?.completedAt,
        claimedFreeLevels: effectiveFree,
        claimedPaidLevels: paidMap[sid] ?? [],
        offerState: offer.0,
        specialOfferEndsAt: offer.1,
        dailyBonusClaimedToday: dailyClaimedToday
      )
    }
    return UserPassLibrary(
      selectedActivePassId: userActivePass[userId],
      passes: records,
      itemMastery: userItemMastery[userId] ?? [:]
    )
  }

  public func claimPassRewards(
    userId: UUID,
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws -> UserPassLibrary {
    guard let season = PassCatalog.season(id: seasonId) else {
      throw MatchStoreError.invalidPassSeason
    }
    guard users[userId] != nil else { throw MatchStoreError.accountNotFound }
    let currentLib = try await loadUserPassLibrary(userId: userId)
    let entitlement =
      currentLib.entitlementsBySeason[seasonId] ?? PassEntitlement(seasonId: seasonId)

    func recordClaim(track: PassTrackKind, level: Int) {
      switch track {
      case .free:
        if entitlement.offerState != .active {
          if passClaimedFree[userId]?[seasonId]?.contains(level) != true {
            passClaimedFreeViaPass[userId, default: [:]][seasonId, default: []].insert(level)
          }
        } else {
          passClaimedFreeViaPass[userId]?[seasonId]?.remove(level)
          passClaimedFree[userId, default: [:]][seasonId, default: []].insert(level)
        }
      case .paid:
        passClaimedPaid[userId, default: [:]][seasonId, default: []].insert(level)
      }
    }

    if claimAll {
      for pair in PassProgressEngine.claimableRewards(for: entitlement, in: season) {
        recordClaim(track: pair.track, level: pair.level)
      }
      return try await loadUserPassLibrary(userId: userId)
    }

    guard let track, let level, level >= 1, level <= season.maxLevel else {
      throw MatchStoreError.passClaimNotEligible
    }
    if track == .paid && !entitlement.ownsPass {
      throw MatchStoreError.passNotOwned
    }
    if (track == .free && entitlement.claimedFreeLevels.contains(level))
      || (track == .paid && entitlement.ownsPass && entitlement.claimedPaidLevels.contains(level))
      || (entitlement.ownsPass && entitlement.ownsCompletion)
    {
      return currentLib
    }
    guard
      PassProgressEngine.canClaim(track: track, level: level, entitlement: entitlement, in: season)
    else {
      throw MatchStoreError.passClaimNotEligible
    }
    recordClaim(track: track, level: level)
    return try await loadUserPassLibrary(userId: userId)
  }

  public func setPassSeasonOffer(
    seasonId: String,
    offerState: PassSeasonOfferState,
    specialStartsAt: Date?,
    specialEndsAt: Date?
  ) async throws {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    if offerState == .specialReoffer {
      guard let start = specialStartsAt, let end = specialEndsAt, end > start else {
        throw MatchStoreError.invalidPassSeason
      }
    }
    passSeasonOffers[seasonId] = PassSeasonOfferRow(
      offerState: offerState,
      specialStartsAt: specialStartsAt,
      specialEndsAt: specialEndsAt
    )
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
    deadLetteredRevocations.removeValue(forKey: id)
  }

  public func deadLetterAppleRevocation(id: UUID, reason: String) async throws {
    guard let existing = appleRevocations.removeValue(forKey: id) else { return }
    let dl = DeadLetterRevocationRecord(
      id: id,
      attempts: max(existing.attempts, AppleRevocationOutbox<ContinuousClock>.maxAttempts),
      deadLetteredAt: now(),
      reason: String(reason.prefix(500)),
      createdAt: existing.nextAttemptAt
    )
    deadLetteredRevocations[id] = (record: existing, deadLetter: dl)
  }

  public func listDeadLetterAppleRevocations(limit: Int) async throws
    -> [DeadLetterRevocationRecord]
  {
    Array(
      deadLetteredRevocations.values
        .map(\.deadLetter)
        .sorted { $0.deadLetteredAt > $1.deadLetteredAt }
        .prefix(min(max(1, limit), 500))
    )
  }

  @discardableResult
  public func replayDeadLetterAppleRevocations(id: UUID?) async throws -> Int {
    let current = now()
    let targetIds: [UUID] = id.map { [$0] } ?? Array(deadLetteredRevocations.keys)
    var count = 0
    for target in targetIds {
      guard let entry = deadLetteredRevocations.removeValue(forKey: target) else { continue }
      appleRevocations[target] = AppleRevocationRecord(
        id: entry.record.id,
        encryptedRefreshToken: entry.record.encryptedRefreshToken,
        tokenKeyVersion: entry.record.tokenKeyVersion,
        attempts: 0,
        nextAttemptAt: current
      )
      count += 1
    }
    return count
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
      let absoluteExpiresAt = current.addingTimeInterval(
        Double(PostgresMatchStore.absoluteSessionLifetimeDays) * 86_400)
      sessions[sessionTokenHash] = Session(
        userId: userId, createdAt: current, expiresAt: expiresAt,
        absoluteExpiresAt: absoluteExpiresAt, revoked: false, revokedAt: nil)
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
      if let diff = opp.computerDifficulty {
        MatchStatsHelper.computerStageName(for: diff)
      } else if opp.userId == nil {
        "Former Candidate"
      } else {
        opp.userId.flatMap { users[$0]?.username } ?? opp.username
      }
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
    let current = now()

    let p1Seat = match.players.first { $0.seat == .playerOne }
    let p2Seat = match.players.first { $0.seat == .playerTwo }

    if match.isComputerMatch {
      let humanSeat: PlayerSeat
      let humanId: UUID
      let difficulty: ComputerMatchDifficulty
      if let uid = p1Seat?.userId, let diff = p2Seat?.computerDifficulty {
        humanSeat = .playerOne
        humanId = uid
        difficulty = diff
      } else if let uid = p2Seat?.userId, let diff = p1Seat?.computerDifficulty {
        humanSeat = .playerTwo
        humanId = uid
        difficulty = diff
      } else {
        for index in match.players.indices {
          match.players[index].isActive = false
        }
        return nil
      }

      guard var human = users[humanId] else { return nil }
      let snapshot = RatingPlayerSnapshot(
        rating: human.currentSeasonElo,
        seasonComputerNetGain: human.seasonComputerNetGain)
      let visibleOutcome = MatchStatsHelper.visibleOutcome(finish.outcome, for: humanSeat)
      let resolved = RatingSystem.resolveComputerMatch(
        human: snapshot,
        difficulty: difficulty,
        isQueueFallback: true,
        outcome: visibleOutcome,
        endReason: finish.endReason
      )
      human.currentSeasonElo = resolved.change.after
      human.seasonComputerNetGain = resolved.seasonComputerNetGainAfter
      users[humanId] = human

      if resolved.change.delta != 0 {
        ratingHistory[humanId, default: []].append(
          WireRatingHistoryPoint(
            recordedAt: current,
            rating: resolved.change.after,
            delta: resolved.change.delta,
            stakesMultiplier: 1))
      }

      for index in match.players.indices {
        match.players[index].isActive = false
        if match.players[index].seat == humanSeat {
          match.players[index].eloAfter = resolved.change.after
        }
        if let uid = match.players[index].userId, users[uid]?.consentVersion == nil {
          match.players[index].bases = nil
          match.players[index].partyId = nil
          match.players[index].partyBases = nil
        }
      }

      let humanWire = WireRatingChange(before: resolved.change.before, after: resolved.change.after)
      let zeroWire = WireRatingChange(before: 0, after: 0)
      return humanSeat == .playerOne
        ? MatchRatingChanges(playerOne: humanWire, playerTwo: zeroWire)
        : MatchRatingChanges(playerOne: zeroWire, playerTwo: humanWire)
    }

    let p1Id = p1Seat?.userId
    let p2Id = p2Seat?.userId
    var ratingChanges: MatchRatingChanges?
    if let p1Id, let p2Id, var p1 = users[p1Id], var p2 = users[p2Id] {
      let priorSeries = priorRatedSeriesCountLast24h(
        between: p1Id, and: p2Id, excludingSeriesId: match.seriesId,
        excludingMatchId: match.matchId)
      let resolved = RatingSystem.resolveHumanMatch(
        p1: RatingPlayerSnapshot(
          rating: p1.currentSeasonElo,
          completedHumanMatches: p1.lifetimeHumanMatches,
          seasonHumanMatches: p1.seasonHumanMatches,
          seasonHumanWins: p1.seasonHumanWins,
          seasonComputerNetGain: p1.seasonComputerNetGain),
        p2: RatingPlayerSnapshot(
          rating: p2.currentSeasonElo,
          completedHumanMatches: p2.lifetimeHumanMatches,
          seasonHumanMatches: p2.seasonHumanMatches,
          seasonHumanWins: p2.seasonHumanWins,
          seasonComputerNetGain: p2.seasonComputerNetGain),
        outcome: finish.outcome,
        endReason: finish.endReason,
        p1HalfPoints: p1Seat?.halfPoints ?? 0,
        p2HalfPoints: p2Seat?.halfPoints ?? 0,
        p1Bases: p1Seat?.bases,
        p2Bases: p2Seat?.bases,
        categories: match.schedule.blocks.map(\.category),
        stakesMultiplier: match.stakesMultiplier,
        priorRatedSeriesWithOpponentLast24h: priorSeries,
        rules: match.rules
      )

      let isRatedHumanMatch = (finish.endReason != .doubleForfeit && priorSeries == 0)
      p1.currentSeasonElo = resolved.playerOne.after
      p2.currentSeasonElo = resolved.playerTwo.after
      if isRatedHumanMatch {
        p1.lifetimeBestElo = max(
          p1.lifetimeBestElo, max(0, resolved.playerOne.after - max(0, p1.seasonComputerNetGain)))
        p2.lifetimeBestElo = max(
          p2.lifetimeBestElo, max(0, resolved.playerTwo.after - max(0, p2.seasonComputerNetGain)))
        p1.seasonHumanMatches += 1
        p1.lifetimeHumanMatches += 1
        p2.seasonHumanMatches += 1
        p2.lifetimeHumanMatches += 1
        if finish.outcome == .winner(.playerOne) { p1.seasonHumanWins += 1 }
        if finish.outcome == .winner(.playerTwo) { p2.seasonHumanWins += 1 }
      }

      func updateAbandon(_ user: inout UserRecord, seat: PlayerSeat) {
        switch finish.endReason {
        case .completed:
          user.abandonStreak = 0
          user.queueCooldownUntil = nil
        case .forfeitQuit, .forfeitMissedTurns:
          let isOffender: Bool =
            switch finish.outcome {
            case .winner(let winner): winner != seat
            case .draw: true
            }
          if isOffender {
            user.abandonStreak += 1
            if let sec = MatchStatsHelper.cooldownSeconds(forAbandonStreak: user.abandonStreak) {
              user.queueCooldownUntil = current.addingTimeInterval(Double(sec))
            }
          } else {
            user.abandonStreak = 0
            user.queueCooldownUntil = nil
          }
        case .doubleForfeit:
          user.abandonStreak += 1
          if let sec = MatchStatsHelper.cooldownSeconds(forAbandonStreak: user.abandonStreak) {
            user.queueCooldownUntil = current.addingTimeInterval(Double(sec))
          }
        }
      }

      updateAbandon(&p1, seat: .playerOne)
      updateAbandon(&p2, seat: .playerTwo)
      users[p1Id] = p1
      users[p2Id] = p2

      if isRatedHumanMatch {
        ratingHistory[p1Id, default: []].append(
          WireRatingHistoryPoint(
            recordedAt: current,
            rating: resolved.playerOne.after,
            delta: resolved.playerOne.delta,
            stakesMultiplier: match.stakesMultiplier))
        ratingHistory[p2Id, default: []].append(
          WireRatingHistoryPoint(
            recordedAt: current,
            rating: resolved.playerTwo.after,
            delta: resolved.playerTwo.delta,
            stakesMultiplier: match.stakesMultiplier))
      }

      if isRatedHumanMatch, finish.endReason == .completed,
        let p1Bases = p1Seat?.bases, let p2Bases = p2Seat?.bases
      {
        for (seat, uid) in [(PlayerSeat.playerOne, p1Id), (.playerTwo, p2Id)] {
          guard users[uid]?.consentVersion == GameWire.currentConsentVersion else { continue }
          let record = MatchStatsHelper.buildCompletedHumanMatchRecord(
            seat: seat,
            outcome: finish.outcome,
            endReason: finish.endReason,
            stakesMultiplier: match.stakesMultiplier,
            p1Bases: p1Bases,
            p2Bases: p2Bases,
            p1PartyBases: p1Seat?.partyBases,
            p2PartyBases: p2Seat?.partyBases,
            useDualPartyScoring: match.rules.useDualPartyScoring,
            useHorseshoeRules: match.rules.useHorseshoeRules,
            p1HalfPoints: p1Seat?.halfPoints ?? 0,
            p2HalfPoints: p2Seat?.halfPoints ?? 0,
            schedule: match.schedule,
            turns: match.turns
          )
          var acc = reportCards[uid] ?? PlayerStatsAccumulator()
          acc.record(record)
          reportCards[uid] = acc
        }
      }

      if isRatedHumanMatch, match.matchOrigin == .publicQueue,
        match.electionContext == .generalElection,
        let p1Party = p1Seat?.partyId, let p2Party = p2Seat?.partyId, p1Party != p2Party
      {
        let seasonId = currentSeasonInfo().id
        let snapshotRanks: [String: Int] =
          electionSnapshots[seasonId].map { snap in
            Dictionary(
              uniqueKeysWithValues: snap.result.standings.map { ($0.partyId, $0.multiplierRank) })
          } ?? [:]
        let p1Rank = match.p1ElectionBanner?.yourPartyRank ?? snapshotRanks[p1Party] ?? 1
        let p2Rank = match.p2ElectionBanner?.yourPartyRank ?? snapshotRanks[p2Party] ?? 1
        let winnerSeat: PlayerSeat? =
          switch finish.outcome {
          case .winner(let seat): seat
          case .draw: nil
          }
        for (seat, uid, pid, elo, myRank, oppRank) in [
          (PlayerSeat.playerOne, p1Id, p1Party, p1.currentSeasonElo, p1Rank, p2Rank),
          (PlayerSeat.playerTwo, p2Id, p2Party, p2.currentSeasonElo, p2Rank, p1Rank),
        ] {
          var tot =
            partyTotals[seasonId]?[uid]?[pid]
            ?? InMemoryPartyTotals(isActive: true, personalEloSnapshot: elo)
          tot.personalEloSnapshot = elo
          tot.publicGEMatches += 1
          if winnerSeat == seat {
            tot.crossPartyWinsTotal += 1
            tot.publicGEWins += 1
            if myRank > oppRank {
              tot.seasonUpsets += 1
            }
          }
          partyTotals[seasonId, default: [:]][uid, default: [:]][pid] = tot
        }
      }

      ratingChanges = MatchRatingChanges(
        playerOne: WireRatingChange(
          before: resolved.playerOne.before, after: resolved.playerOne.after),
        playerTwo: WireRatingChange(
          before: resolved.playerTwo.before, after: resolved.playerTwo.after))

      for player in match.players.indices {
        match.players[player].isActive = false
        if isRatedHumanMatch, let ratingChanges {
          match.players[player].eloAfter =
            ratingChanges.rating(for: match.players[player].seat)
            .after
        }
        if let userId = match.players[player].userId, users[userId]?.consentVersion == nil {
          match.players[player].bases = nil
          match.players[player].partyId = nil
          match.players[player].partyBases = nil
        }
      }
    } else {
      for player in match.players.indices {
        match.players[player].isActive = false
        if let userId = match.players[player].userId, users[userId]?.consentVersion == nil {
          match.players[player].bases = nil
          match.players[player].partyId = nil
          match.players[player].partyBases = nil
        }
      }
    }
    if let p1Id, let p2Id, !(match.matchOrigin == .friendMatch && match.friendEfficiencyBps <= 0) {
      creditPassProgress(match: match, p1Id: p1Id, p2Id: p2Id, finish: finish)
    }
    return ratingChanges
  }

  // MARK: - Stats, Report Cards & Moderation

  public func loadPlayerReportCard(userId: UUID) async throws -> PlayerReportCard {
    guard users[userId]?.consentVersion != nil else {
      return PlayerStatsAccumulator().reportCard()
    }
    return (reportCards[userId] ?? PlayerStatsAccumulator()).reportCard()
  }

  public func loadYourStats(userId: UUID) async throws -> WireYourStatsResponse {
    guard let user = users[userId] else { throw MatchStoreError.accountNotFound }
    let acc = reportCards[userId] ?? PlayerStatsAccumulator()
    let history = Array((ratingHistory[userId] ?? []).suffix(50))
    let latestStageLook = latestPlayerLookAndStage(for: userId).stageLook ?? .standardBroadsheet
    return WireYourStatsResponse(
      summary: acc.summary(),
      ratingHistory: history,
      seasonComputerNetGain: user.seasonComputerNetGain,
      seasonComputerNetGainCap: RatingSystem.computerSeasonNetGainCap,
      stageLook: latestStageLook)
  }

  public func loadPlayerProfile(
    targetUserId: UUID, viewerUserId: UUID
  ) async throws -> WirePlayerProfileResponse? {
    guard let user = users[targetUserId] else { return nil }
    if playerBlocks[targetUserId]?[viewerUserId] != nil {
      return nil
    }
    let current = now()
    let latest = latestPlayerLookAndStage(for: targetUserId)
    let userBadges = (badges[targetUserId] ?? [:]).keys.sorted(by: >).compactMap {
      seasonId -> WireSeasonBadge? in
      guard let raw = badges[targetUserId]?[seasonId] else { return nil }
      let awardedAt = badgeAwardedAt[targetUserId]?[seasonId] ?? current
      return WireSeasonBadge(
        seasonId: seasonId, badge: WireBadgeTier(rawValue: raw), awardedAt: awardedAt)
    }
    let acc =
      user.consentVersion != nil
      ? (reportCards[targetUserId] ?? PlayerStatsAccumulator())
      : PlayerStatsAccumulator()
    let isBlocked = playerBlocks[viewerUserId]?[targetUserId] != nil
    return WirePlayerProfileResponse(
      userId: user.id,
      username: user.username,
      currentSeasonElo: user.currentSeasonElo,
      lifetimeBestElo: user.lifetimeBestElo,
      look: latest.look ?? .boarMagnate,
      stageLook: latest.stageLook ?? .standardBroadsheet,
      badges: userBadges,
      reportCard: WirePlayerReportCard(from: acc.reportCard()),
      isBlocked: isBlocked,
      partyId: (user.consentVersion ?? 0) >= GameWire.currentConsentVersion ? user.partyId : nil)
  }

  public func submitPlayerReport(
    reporterId: UUID, reportedId: UUID, reason: WireReportReason, details: String?
  ) async throws -> UUID {
    guard reporterId != reportedId else { throw MatchStoreError.cannotReportSelf }
    guard let reasonSQL = MatchStatsHelper.reportReasonSQL(reason) else {
      throw MatchStoreError.invalidStoredData("unsupported report reason")
    }
    guard let target = users[reportedId] else { throw MatchStoreError.playerNotFound }
    if playerReports.contains(where: {
      $0.reporterId == reporterId && $0.reportedId == reportedId && $0.reason == reasonSQL
    }) {
      throw MatchStoreError.reportAlreadySubmitted
    }
    let id = UUID()
    playerReports.append(
      PlayerReportRow(
        id: id,
        reporterId: reporterId,
        reportedId: reportedId,
        reportedSubjectHMAC: target.appleSubHMAC,
        reportedUsernameSnapshot: target.username,
        reason: reasonSQL,
        details: details,
        createdAt: now(),
        anonymizedAt: nil))
    return id
  }

  public func blockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    guard blockerId != blockedId else { throw MatchStoreError.cannotReportSelf }
    guard users[blockedId] != nil else { throw MatchStoreError.playerNotFound }
    if playerBlocks[blockerId]?[blockedId] == nil {
      playerBlocks[blockerId, default: [:]][blockedId] = now()
    }
  }

  public func unblockPlayer(blockerId: UUID, blockedId: UUID) async throws {
    playerBlocks[blockerId]?.removeValue(forKey: blockedId)
  }

  public func loadBlockedPlayers(userId: UUID) async throws -> BlockedPlayersResponse {
    let entries = (playerBlocks[userId] ?? [:])
      .sorted { $0.value > $1.value }
      .compactMap { blockedId, blockedAt -> WireBlockedPlayer? in
        guard let target = users[blockedId] else { return nil }
        return WireBlockedPlayer(userId: blockedId, username: target.username, blockedAt: blockedAt)
      }
    return BlockedPlayersResponse(
      blockedUserIds: entries.map(\.userId), blockedPlayers: entries)
  }

  public func areUsersBlocked(_ a: UUID, _ b: UUID) async throws -> Bool {
    playerBlocks[a]?[b] != nil || playerBlocks[b]?[a] != nil
  }

  public func countPriorRatedSeriesLast24h(
    between a: UUID, and b: UUID, excludingSeriesId: UUID?
  ) async throws -> Int {
    priorRatedSeriesCountLast24h(
      between: a, and: b, excludingSeriesId: excludingSeriesId, excludingMatchId: nil)
  }

  private func priorRatedSeriesCountLast24h(
    between a: UUID, and b: UUID, excludingSeriesId: UUID?, excludingMatchId: UUID?
  ) -> Int {
    let cutoff = now().addingTimeInterval(-86_400)
    var seenSeries = Set<UUID>()
    for match in matches.values {
      guard match.status == .finished, !match.isComputerMatch,
        match.endReason != .doubleForfeit, match.endReason != nil,
        let finishedAt = matchFinishedAt[match.matchId], finishedAt >= cutoff
      else { continue }
      if let excludingMatchId, match.matchId == excludingMatchId { continue }
      if let excludingSeriesId, (match.seriesId ?? match.matchId) == excludingSeriesId { continue }
      let userIds = Set(match.players.compactMap(\.userId))
      guard userIds.contains(a) && userIds.contains(b) else { continue }
      seenSeries.insert(match.seriesId ?? match.matchId)
    }
    return seenSeries.count
  }

  private func latestPlayerLookAndStage(for userId: UUID) -> (
    look: CandidateLook?, stageLook: StageLook?
  ) {
    let candidate = matches.values
      .compactMap { match -> (PersistedMatchPlayer, Date)? in
        guard let player = match.players.first(where: { $0.userId == userId }),
          player.look != nil || player.stageLook != nil
        else { return nil }
        let ts = matchFinishedAt[match.matchId] ?? match.turns.first?.openedAt ?? .distantPast
        return (player, ts)
      }
      .max { $0.1 < $1.1 }
    return (candidate?.0.look, candidate?.0.stageLook)
  }

  private func creditPassProgress(
    match: PersistedMatchBundle, p1Id: UUID, p2Id: UUID, finish: MatchFinishInput
  ) {
    let resolvedTurns = match.turns.filter {
      $0.result != nil && $0.p1Move != nil && $0.p2Move != nil
        && !$0.p1IsAutoPick && !$0.p2IsAutoPick
    }.count
    let todayKey = utcDateKey(for: now())
    let effectiveSeriesGame = match.matchOrigin == .friendMatch ? 1 : match.seriesGame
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
      let eligible =
        passOutcome == .completedHumanMatch || passOutcome == .opponentForfeitedAfterOpening
      var claimedDailyBonus = false
      if eligible {
        claimedDailyBonus = passDailyBonusDates[userId, default: []].insert(todayKey).inserted
      }

      let points = PassProgressEngine.pointsAwarded(
        for: passOutcome,
        ownsPass: ownsPass,
        isDailyFirstMatch: claimedDailyBonus,
        seriesGame: effectiveSeriesGame,
        season: seasonDef
      )
      if points > 0 {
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

      if eligible, let seatPlayer = match.players.first(where: { $0.seat == seat }) {
        var masteryKeys: [String] = []
        if let look = seatPlayer.look {
          masteryKeys = ObjectMasteryEngine.equippedKeys(
            look: look, stageLook: seatPlayer.stageLook ?? .standardBroadsheet)
        } else if let stageLook = seatPlayer.stageLook,
          StageCatalog.theme(id: stageLook.themeId) != nil
        {
          masteryKeys = [ObjectMasteryEngine.stageThemeKey(themeId: stageLook.themeId)]
        }
        for key in Set(masteryKeys) {
          userItemMastery[userId, default: [:]][key, default: 0] += 1
        }
      }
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
