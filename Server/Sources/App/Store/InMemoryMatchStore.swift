import Foundation
import GameCore

/// The `MatchStore` fake for actor tests. It keeps the same refusals as Postgres for the store's
/// write paths; it does not model foreign keys.
public actor InMemoryMatchStore: MatchStore {
  private struct Session {
    var userId: UUID
    var expiresAt: Date
    var revoked: Bool
  }

  private let now: @Sendable () -> Date
  private var beforeWrite: (@Sendable () async -> Void)?
  private var matches: [UUID: PersistedMatchBundle] = [:]
  /// Ratings by user.
  private var users: [UUID: Int] = [:]
  private var sessions: [Data: Session] = [:]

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

  public func addUser(_ userId: UUID, rating: Int) {
    users[userId] = rating
  }

  public func addSession(token: String, userId: UUID, expiresAt: Date, revoked: Bool = false) {
    sessions[SessionTokenHasher.hash(token)] = Session(
      userId: userId, expiresAt: expiresAt, revoked: revoked)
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
    if activeMatch(for: first) != nil {
      throw MatchStoreError.userAlreadyInActiveMatch(userId: first)
    }
    if first == second || activeMatch(for: second) != nil {
      throw MatchStoreError.userAlreadyInActiveMatch(userId: second)
    }
    let txnNow = now()
    let seasonId = Self.seasonId(for: txnNow)
    let openedAt = txnNow.addingMilliseconds(input.introMs)
    let deadlineAt = openedAt.addingMilliseconds(plan.turn.windowMs)
    let players = [
      (PlayerSeat.playerOne, input.playerOne, plan.p1Bases),
      (.playerTwo, input.playerTwo, plan.p2Bases),
    ].map { seat, player, bases in
      PersistedMatchPlayer(
        seat: seat, userId: player.userId, isActive: true, bases: bases, look: player.look,
        halfPoints: 0, eloBefore: player.eloBefore)
    }
    matches[input.matchId] = PersistedMatchBundle(
      matchId: input.matchId, seasonId: seasonId, status: .inProgress, roomEpoch: 1,
      ownerInstance: input.ownerInstance, rules: input.rules, schedule: input.schedule,
      revealMs: input.revealMs, graceMs: input.graceMs, outcome: nil, endReason: nil,
      players: players,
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
    switch write.continuation {
    case .nextTurn(let next):
      let opened = txnNow.addingMilliseconds(next.revealMs)
      let deadline = opened.addingMilliseconds(next.windowMs)
      match.turns.append(
        Self.openTurn(next, epoch: write.roomEpoch, openedAt: opened, deadlineAt: deadline))
      openedAt = opened
      deadlineAt = deadline
    case .finish(let finish):
      Self.finish(&match, finish)
    }
    matches[write.matchId] = match
    return TurnResolutionReceipt(txnNow: txnNow, nextOpenedAt: openedAt, nextDeadlineAt: deadlineAt)
  }

  public func recordQuitForfeit(_ write: QuitForfeitWrite) async throws {
    await beforeWrite?()
    var match = try fenced(write.matchId, epoch: write.roomEpoch)
    match.turns.removeAll { $0.result == nil }
    Self.finish(
      &match,
      MatchFinishInput(outcome: .winner(write.quitter.opponent), endReason: .forfeitQuit))
    matches[write.matchId] = match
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
    for player in match.players.indices { match.players[player].isActive = false }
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
    guard let match = matches[matchId] else { throw MatchStoreError.matchNotFound }
    return match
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
    guard let session = sessions[SessionTokenHasher.hash(bearerToken)], !session.revoked,
      session.expiresAt > now()
    else { return nil }
    return AuthenticatedUser(userId: session.userId)
  }

  public func loadUserRating(userId: UUID) async throws -> Int? {
    users[userId]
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

  private static func finish(_ match: inout PersistedMatchBundle, _ finish: MatchFinishInput) {
    match.status = .finished
    match.outcome = finish.outcome
    match.endReason = finish.endReason
    for player in match.players.indices { match.players[player].isActive = false }
  }

  private static func seasonId(for date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
    let parts = calendar.dateComponents([.year, .month], from: date)
    return "\(parts.year ?? 0)-Q\(((parts.month ?? 1) - 1) / 3 + 1)"
  }
}

extension Date {
  fileprivate func addingMilliseconds(_ milliseconds: Int) -> Date {
    addingTimeInterval(Double(milliseconds) / 1_000)
  }
}
