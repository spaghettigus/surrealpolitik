import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Logging
import NIOHTTP1
import Synchronization
import Testing
import VaporTesting

@testable import App

// The Phase 5 gate, end to end against Postgres. Matchmaking, turn, forfeit and migration rules
// have their own suites; this one proves what only the assembled server can show.

// MARK: - The oracle

/// The same inputs replayed through `MatchReducer` alone, with no server code.
struct Reference {
  private(set) var state: MatchState

  init(
    p1: CategoryBaseProfile, p2: CategoryBaseProfile,
    rules: RuleSet = .legacyV3Online, schedule: TopicSchedule
  ) {
    let scheduled = schedule.blocks.map(\.category) + [schedule.suddenDeathCategory]
    func pruned(_ profile: CategoryBaseProfile) -> CategoryBaseProfile {
      CategoryBaseProfile(
        bases: Dictionary(
          scheduled.map { ($0, profile.base(for: $0)) }, uniquingKeysWith: { first, _ in first }))
    }
    let p1Party = PoliticalPartyCatalog.bestMatch(for: p1)
    let p2Party = PoliticalPartyCatalog.bestMatch(for: p2)
    state = MatchState(
      p1Bases: pruned(p1), p2Bases: pruned(p2), rules: rules, schedule: schedule,
      p1PartyId: p1Party.id, p2PartyId: p2Party.id,
      p1PartyBases: pruned(p1Party.platformProfile(for: p1)),
      p2PartyBases: pruned(p2Party.platformProfile(for: p2)))
  }

  @discardableResult
  mutating func apply(_ event: MatchEvent) throws -> TurnResolution? {
    let step = try MatchReducer.reduce(state: state, event: event)
    state = step.state
    return step.resolution
  }

  func options(_ seat: PlayerSeat) -> [Ideology] { state.availableOptions(for: seat) }

  var history: [TurnResolution] { state.history }
}

/// A resolved turn as one seat should receive it, mapped here rather than by `WireProjector`.
private func received(_ turn: TurnResolution, by seat: PlayerSeat) -> WireTurnResult {
  let first = seat == .playerOne
  let mine = first ? turn.p1DeltaHalfPoints : turn.p2DeltaHalfPoints
  let theirs = first ? turn.p2DeltaHalfPoints : turn.p1DeltaHalfPoints
  let winner: WireRelativeWinner =
    mine > theirs ? .you : theirs > mine ? .opponent : WireRelativeWinner.none
  let wireKind: TurnResolutionKind? =
    switch turn.resolutionKind {
    case .convictionClash, .authenticMirror:
      turn.resolutionKind
    case .standardWin, .deadlock, .timeout:
      nil
    }
  return WireTurnResult(
    turnIndex: turn.turnIndex, isSuddenDeath: turn.isSuddenDeath, category: turn.category,
    promptId: turn.prompt?.id,
    yourBase: first ? turn.p1Base : turn.p2Base,
    opponentBase: first ? turn.p2Base : turn.p1Base,
    yourPartyBase: first ? turn.p1PartyBase : turn.p2PartyBase,
    opponentPartyBase: first ? turn.p2PartyBase : turn.p1PartyBase,
    yourMove: first ? turn.p1Move : turn.p2Move,
    opponentMove: first ? turn.p2Move : turn.p1Move,
    yourAnchorAfter: first ? turn.p1AnchorAfter : turn.p2AnchorAfter,
    opponentAnchorAfter: first ? turn.p2AnchorAfter : turn.p1AnchorAfter,
    yourDeltaHalfPoints: mine, opponentDeltaHalfPoints: theirs,
    yourTotalHalfPoints: first ? turn.p1TotalHalfPoints : turn.p2TotalHalfPoints,
    opponentTotalHalfPoints: first ? turn.p2TotalHalfPoints : turn.p1TotalHalfPoints,
    winner: winner,
    yourMoveWasAutoPick: (first ? turn.p1IsAutoPick : turn.p2IsAutoPick) ? true : nil,
    opponentMoveWasAutoPick: (first ? turn.p2IsAutoPick : turn.p1IsAutoPick) ? true : nil,
    yourMoveWasFlipFlop: (first ? turn.p1WasFlipFlop : turn.p2WasFlipFlop) ? true : nil,
    opponentMoveWasFlipFlop: (first ? turn.p2WasFlipFlop : turn.p1WasFlipFlop) ? true : nil,
    resolutionKind: wireKind)
}

/// The ending one seat should receive.
private func ending(
  _ state: MatchState, for seat: PlayerSeat, p1Before: Int = 1_200, p2Before: Int = 1_200,
  series: WireRematchSeries? = nil, electionResult: WireMatchElectionResult? = nil
) throws -> MatchFinished {
  guard case .finished(let outcome) = state.phase else { throw UnexpectedMessage() }
  let visibleOutcome: WireMatchOutcome =
    switch outcome {
    case .draw: .draw
    case .winner(let winner): winner == seat ? .youWon : .opponentWon
    }
  let coreReason = try #require(state.endReason)
  let reason: WireEndReason =
    switch coreReason {
    case .completed: .completed
    case .forfeitQuit: .forfeitQuit
    case .forfeitMissedTurns: .forfeitMissedTurns
    case .doubleForfeit: .doubleForfeit
    }
  let resolved = RatingSystem.resolveHumanMatch(
    p1: RatingPlayerSnapshot(rating: p1Before),
    p2: RatingPlayerSnapshot(rating: p2Before),
    outcome: outcome,
    endReason: coreReason,
    p1HalfPoints: state.p1HalfPoints,
    p2HalfPoints: state.p2HalfPoints,
    p1Bases: state.p1Bases,
    p2Bases: state.p2Bases,
    categories: state.schedule.blocks.map(\.category),
    rules: state.rules
  )
  let change = seat == .playerOne ? resolved.playerOne : resolved.playerTwo
  let first = seat == .playerOne
  return MatchFinished(
    outcome: visibleOutcome, reason: reason,
    forfeitedBy: state.forfeitedBy.map { $0 == seat ? .you : .opponent },
    yourTotalHalfPoints: first ? state.p1HalfPoints : state.p2HalfPoints,
    opponentTotalHalfPoints: first ? state.p2HalfPoints : state.p1HalfPoints,
    yourRating: WireRatingChange(before: change.before, after: change.after),
    series: series, electionResult: electionResult)
}

/// Sorted-key JSON, so equal values are equal bytes.
private func canonical(_ value: some Encodable) throws -> Data {
  let encoder = JSONEncoder()
  encoder.outputFormatting = .sortedKeys
  return try encoder.encode(value)
}

// MARK: - Stored rows

/// The columns of `match_turns` that the reducer decides.
private struct TurnRow: Codable {
  var turnIndex: Int
  var isSuddenDeath: Bool
  var category: String
  var promptId: String?
  var p1Move: Int?
  var p2Move: Int?
  var p1Delta: Int?
  var p2Delta: Int?
  var p1Total: Int?
  var p2Total: Int?
  var p1Anchor: Int?
  var p2Anchor: Int?

  init(_ turn: TurnResolution) {
    turnIndex = turn.turnIndex
    isSuddenDeath = turn.isSuddenDeath
    category = turn.category.rawValue
    promptId = turn.prompt?.id
    p1Move = turn.p1Move?.rawValue
    p2Move = turn.p2Move?.rawValue
    p1Delta = turn.p1DeltaHalfPoints
    p2Delta = turn.p2DeltaHalfPoints
    p1Total = turn.p1TotalHalfPoints
    p2Total = turn.p2TotalHalfPoints
    p1Anchor = turn.p1AnchorAfter.rawValue
    p2Anchor = turn.p2AnchorAfter.rawValue
  }

  init(_ row: any SQLRow) throws {
    func number(_ column: String) throws -> Int? { try row.decode(column: column, as: Int?.self) }
    turnIndex = try row.decode(column: "turn_index", as: Int.self)
    isSuddenDeath = try row.decode(column: "is_sudden_death", as: Bool.self)
    category = try row.decode(column: "category", as: String.self)
    promptId = try row.decode(column: "prompt_id", as: String?.self)
    p1Move = try number("p1_move")
    p2Move = try number("p2_move")
    p1Delta = try number("p1_delta_half_points")
    p2Delta = try number("p2_delta_half_points")
    p1Total = try number("p1_total_half_points")
    p2Total = try number("p2_total_half_points")
    p1Anchor = try number("p1_anchor_after")
    p2Anchor = try number("p2_anchor_after")
  }
}

private func turnRows(_ matchId: UUID, _ sql: any SQLDatabase) async throws -> [TurnRow] {
  try await sql.raw(
    "SELECT * FROM match_turns WHERE match_id = \(bind: matchId) ORDER BY turn_index"
  ).all().map(TurnRow.init)
}

struct MatchRow: Equatable {
  var status: String
  var epoch: Int
  var owner: UUID
  var outcome: String?
  var endReason: String?
}

func matchRow(_ matchId: UUID, _ sql: any SQLDatabase) async throws -> MatchRow {
  let row = try #require(
    try await sql.raw(
      """
      SELECT status, room_epoch, owner_instance, outcome, end_reason
      FROM matches WHERE id = \(bind: matchId)
      """
    ).first())
  return MatchRow(
    status: try row.decode(column: "status", as: String.self),
    epoch: try row.decode(column: "room_epoch", as: Int.self),
    owner: try row.decode(column: "owner_instance", as: UUID.self),
    outcome: try row.decode(column: "outcome", as: String?.self),
    endReason: try row.decode(column: "end_reason", as: String?.self))
}

/// The finished match in Postgres is exactly what the reference produced.
private func expectStored(
  _ matchId: UUID, equals reference: Reference, _ sql: any SQLDatabase, _ label: Comment
) async throws {
  let rows = try await turnRows(matchId, sql)
  #expect(try canonical(rows) == canonical(reference.history.map(TurnRow.init)), label)

  let state = reference.state
  guard case .finished(let outcome) = state.phase else { throw UnexpectedMessage() }
  let storedOutcome =
    switch outcome {
    case .winner(.playerOne): "p1_win"
    case .winner(.playerTwo): "p2_win"
    case .draw: "draw"
    }
  let storedReason =
    switch try #require(state.endReason) {
    case .completed: "completed"
    case .forfeitQuit: "forfeit_quit"
    case .forfeitMissedTurns: "forfeit_missed_turns"
    case .doubleForfeit: "double_forfeit"
    }
  let match = try await matchRow(matchId, sql)
  #expect(match.status == "finished", label)
  #expect(match.outcome == storedOutcome, label)
  #expect(match.endReason == storedReason, label)

  let players = try await sql.raw(
    """
    SELECT half_points, is_active FROM match_players
    WHERE match_id = \(bind: matchId) ORDER BY seat
    """
  ).all()
  #expect(
    try players.map { try $0.decode(column: "half_points", as: Int.self) }
      == [state.p1HalfPoints, state.p2HalfPoints], label)
  #expect(
    try players.map { try $0.decode(column: "is_active", as: Bool.self) } == [false, false], label)
}

func addPlayer(
  _ sql: any SQLDatabase, rating: Int = 1_200, username: String? = nil
) async throws -> (user: UUID, token: String) {
  let (user, token) = (UUID(), UUID().uuidString)
  let name = username ?? "G\(user.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
  try await sql.raw(
    """
    INSERT INTO users (id, username, current_season_elo, bases_consent_version, bases_consent_at,
                       created_at, updated_at)
    VALUES (\(bind: user), \(bind: name), \(bind: rating), \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
    """
  ).run()
  try await addSession(sql, user: user, token: token)
  return (user, token)
}

private func addSession(
  _ sql: any SQLDatabase, user: UUID, token: String, lifetimeSeconds: Int = 3_600,
  revoked: Bool = false
) async throws {
  try await sql.raw(
    """
    INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at, revoked_at)
    VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)),
            now() - interval '1 day', now() + \(bind: lifetimeSeconds) * interval '1 second',
            CASE WHEN \(bind: revoked) THEN now() END)
    """
  ).run()
}

// MARK: - The engine on Postgres

private final class ScheduleBox: Sendable {
  private let value = Mutex(Fixtures.schedule)
  var schedule: TopicSchedule {
    get { value.withLock { $0 } }
    set { value.withLock { $0 = newValue } }
  }
}

/// The real matchmaker, registry and rooms over `PostgresMatchStore`, on a test clock.
private struct PostgresEngine: Sendable {
  let clock = TestClock()
  let next = ScheduleBox()
  let store: PostgresMatchStore
  let registry: RoomRegistry<TestClock>
  let matchmaker: MatchmakerActor<TestClock>
  let config = ConnectionConfig()
  let logger = Logger(label: "gate5")

  init(_ app: Application) {
    store = PostgresMatchStore(database: { app.db(.psql) })
    registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    matchmaker = MatchmakerActor(
      store: store, registry: registry, clock: clock, logger: logger,
      matchRules: .legacyV3Online,
      drawSchedule: { [next] in next.schedule })
  }

  /// Advances to the open turn's deadline. Only for a match without connection handlers, whose
  /// room timer is then the one thing asleep on the clock.
  func expireTurn() async throws {
    try await eventually { clock.deadlines.count == 1 }
    let deadline = try #require(clock.deadlines.first)
    clock.advance(by: deadline - clock.now.offset)
  }
}

/// One `ClientConnectionHandler` fed wire JSON.
private struct Wire: Sendable {
  let channel: FakeOutboundChannel
  let input: AsyncStream<String>.Continuation
  let task: Task<Void, Never>

  /// `closeEndsInput: false` keeps frames coming after a close, as a socket with buffered data does.
  init(_ engine: PostgresEngine, user: UUID, closeEndsInput: Bool = true) {
    let (incoming, input) = AsyncStream.makeStream(of: String.self)
    self.input = input
    let channel = FakeOutboundChannel(onClose: { if closeEndsInput { input.finish() } })
    self.channel = channel
    let handler = ClientConnectionHandler(
      user: AuthenticatedUser(userId: user),
      transport: channel, heartbeat: Heartbeat(ping: {}, pongs: PongTracker()), store: engine.store,
      matchmaker: engine.matchmaker, registry: engine.registry, clock: engine.clock,
      config: engine.config, logger: engine.logger)
    task = Task { await handler.run(incoming: incoming) }
  }

  func send(_ message: ClientMessage, seq: Int) async throws {
    let envelope = WireEnvelope(matchId: await channel.matchId, seq: seq, message: message)
    input.yield(String(decoding: try canonical(envelope), as: UTF8.self))
  }

  func pick(_ ideology: Ideology, turn: Int, seq: Int) async throws {
    try await send(.submitMove(SubmitMove(turnIndex: turn, ideology: ideology)), seq: seq)
  }

  func disconnect() async {
    input.finish()
    await task.value
  }
}

/// Two queued connections that have both read `matchFound`. Every base is Moderate.
private struct WiredMatch {
  let matchId: UUID
  let p1: Wire
  let p2: Wire
  let p1User: UUID
  let p2User: UUID
  let stageHostSeat: PlayerSeat
  var reference: Reference

  static let p1Look = CandidateLook.boarMagnate
  static let p2Look = CandidateLook.octopusDiva
  static let p1Username = "WiredPlayerOne"
  static let p2Username = "WiredPlayerTwo"

  init(
    _ engine: PostgresEngine, _ sql: any SQLDatabase, p1Base: Ideology = .moderate
  ) async throws {
    (p1User, p2User) = (
      try await addPlayer(sql, username: Self.p1Username).user,
      try await addPlayer(sql, username: Self.p2Username).user
    )
    p1 = Wire(engine, user: p1User)
    p2 = Wire(engine, user: p2User)
    _ = try await p1.channel.next("hello")
    _ = try await p2.channel.next("hello")
    try await p1.send(
      .joinQueue(JoinQueue(bases: CategoryBaseProfile.uniform(p1Base).bases, look: Self.p1Look)),
      seq: 1)
    // The first ticket takes seat 1, so it has to be queued before the second joins.
    _ = try await p1.channel.next("queueStatus")
    let p2Base: Ideology = p1Base == .conservative ? .moderate : .conservative
    try await p2.send(
      .joinQueue(
        JoinQueue(bases: CategoryBaseProfile.uniform(p2Base).bases, look: Self.p2Look)),
      seq: 1)
    guard case .matchFound(let found) = try await p1.channel.next("matchFound") else {
      throw UnexpectedMessage()
    }
    _ = try await p2.channel.next("matchFound")
    stageHostSeat = found.setup.stage?.host == .opponent ? .playerTwo : .playerOne
    matchId = try #require(try await engine.store.findActiveMatch(for: p1User))
    reference = Reference(
      p1: .uniform(p1Base), p2: .uniform(p2Base), schedule: engine.next.schedule)
  }

  /// Both pick and both read the result.
  mutating func play(_ first: Ideology, _ second: Ideology, seq: Int) async throws {
    let turn = try #require(reference.state.currentTurnIndex)
    try await p1.pick(first, turn: turn, seq: seq)
    _ = try await p1.channel.next("moveAccepted")
    try await p2.pick(second, turn: turn, seq: seq)
    _ = try await p1.channel.next("turnResolved")
    _ = try await p2.channel.next("turnResolved")
    try reference.apply(.submitMove(seat: .playerOne, turnIndex: turn, ideology: first))
    try reference.apply(.submitMove(seat: .playerTwo, turnIndex: turn, ideology: second))
  }

  func disconnect() async {
    await p1.disconnect()
    await p2.disconnect()
  }
}

// MARK: - Scripted matches

private enum Script: Int, CaseIterable {
  /// Both always pick the same, so nothing scores: a draw after sudden death.
  case mirror
  /// Tied through the standard turns, then free picks in sudden death.
  case mirrorThenFree
  /// Free picks with scattered misses that never come twice in a row, plus refused inputs.
  case free
  case missedForfeit
  case doubleForfeit
  case quit
}

private struct Tally: Sendable {
  var matches = 0
  var suddenDeath = 0
  var completedDraws = 0
  var doubleForfeits = 0
  var missedTurns = 0
  var quits = 0
  var missForfeits = 0
  var refused = 0
  var dialMoves = 0
}

private func playScript(
  _ index: Int, _ engine: PostgresEngine, _ sql: any SQLDatabase, _ tally: inout Tally
) async throws {
  var rng = SeededRandomNumberGenerator(seed: 1_920 + UInt64(index))
  let script = try #require(Script(rawValue: index % Script.allCases.count))
  let label: Comment = "match \(index), \(script)"

  func ideology() -> Ideology { Ideology.allCases.randomElement(using: &rng) ?? .moderate }
  func profile() -> CategoryBaseProfile {
    CategoryBaseProfile(
      bases: Dictionary(uniqueKeysWithValues: TopicCategory.allCases.map { ($0, ideology()) }))
  }
  let bases1 = profile()
  var bases2 = profile()
  while PoliticalPartyCatalog.bestMatch(for: bases2).id
    == PoliticalPartyCatalog.bestMatch(for: bases1).id
  {
    bases2 = profile()
  }
  let schedule = DebatePrompts.drawSchedule(using: &rng)
  engine.next.schedule = schedule
  var reference = Reference(p1: bases1, p2: bases2, schedule: schedule)

  let users = [try await addPlayer(sql).user, try await addPlayer(sql).user]
  let channels = [FakeOutboundChannel(), FakeOutboundChannel()]
  for (user, (channel, bases)) in zip(users, zip(channels, [bases1, bases2])) {
    await engine.matchmaker.joinQueue(
      userId: user, channel: channel, join: JoinQueue(bases: bases.bases, look: .boarMagnate),
      clientSeq: 1)
  }
  let found = try await channels[0].next("matchFound")
  #expect(found.progress?.currentCategory == reference.state.currentCategory, label)
  _ = try await channels[1].next("matchFound")
  try await eventually { await engine.registry.seat(of: users[0]) != nil }
  let (room, seat) = try #require(await engine.registry.seat(of: users[0]))
  #expect(seat == .playerOne, label)
  let matchId = room.matchId

  var refused = [0, 0]
  var seq = 1
  /// Submits one input the reducer must refuse, and leaves the match as it was.
  func refuse(_ seat: PlayerSeat, _ turn: Int, _ pick: Ideology) async throws {
    var copy = reference
    #expect(throws: MatchError.self, label) {
      try copy.apply(.submitMove(seat: seat, turnIndex: turn, ideology: pick))
    }
    seq += 1
    await room.submitMove(seat: seat, turnIndex: turn, ideology: pick, clientSeq: seq)
    refused[seat == .playerOne ? 0 : 1] += 1
    tally.refused += 1
  }

  let eventTurn = Int.random(in: 0..<8, using: &rng)
  let victim: PlayerSeat = Bool.random(using: &rng) ? .playerOne : .playerTwo

  while let turn = reference.state.currentTurnIndex {
    guard case .awaitingMoves(_, let isSuddenDeath) = reference.state.phase else { break }

    if script == .quit && turn == eventTurn {
      // Sometimes with a pick already stored for the turn that is about to be thrown away.
      let first: PlayerSeat? = [nil, victim, victim.opponent].randomElement(using: &rng) ?? nil
      if let first {
        let pick = try #require(reference.options(first).randomElement(using: &rng))
        seq += 1
        await room.submitMove(seat: first, turnIndex: turn, ideology: pick, clientSeq: seq)
        try reference.apply(.submitMove(seat: first, turnIndex: turn, ideology: pick))
      }
      await room.quitMatch(seat: victim)
      try reference.apply(.forfeit(seat: victim, turnIndex: turn))
      break
    }

    var picks: [PlayerSeat: Ideology] = [:]
    for seat in PlayerSeat.allCases {
      picks[seat] = reference.options(seat).randomElement(using: &rng)
    }
    switch script {
    case .mirror, .mirrorThenFree:
      if script == .mirror || !isSuddenDeath {
        // Two three-wide windows on a circle of five always overlap.
        let shared = reference.options(.playerOne).filter(reference.options(.playerTwo).contains)
        let pick = try #require(shared.randomElement(using: &rng))
        picks = [.playerOne: pick, .playerTwo: pick]
      }
    case .free:
      for seat in PlayerSeat.allCases
      where reference.state.consecutiveMisses(for: seat) == 0
        && Int.random(in: 0..<6, using: &rng) == 0
      {
        picks[seat] = nil
      }
    case .missedForfeit:
      if turn == eventTurn || turn == eventTurn + 1 { picks[victim] = nil }
    case .doubleForfeit:
      if turn == eventTurn || turn == eventTurn + 1 { picks = [:] }
    case .quit:
      break
    }

    var order = PlayerSeat.allCases.filter { picks[$0] != nil }
    if Bool.random(using: &rng) { order.reverse() }
    for (position, seat) in order.enumerated() {
      let pick = try #require(picks[seat])
      let anchor = reference.state.anchor(for: seat)
      if script == .free, Int.random(in: 0..<8, using: &rng) == 0 {
        try await refuse(seat, turn, anchor.shifted(by: 2))
      }
      if pick != anchor { tally.dialMoves += 1 }
      seq += 1
      await room.submitMove(seat: seat, turnIndex: turn, ideology: pick, clientSeq: seq)
      try reference.apply(.submitMove(seat: seat, turnIndex: turn, ideology: pick))
      // A repeat is only a repeat while the turn is still open.
      if script == .free, position == 0, order.count == 2, Int.random(in: 0..<8, using: &rng) == 0 {
        try await refuse(seat, turn, anchor)
      }
    }
    if order.count < 2 {
      try await engine.expireTurn()
      try reference.apply(.turnTimedOut(turnIndex: turn))
    }

    let resolved = try #require(reference.history.last)
    for (seat, channel) in zip(PlayerSeat.allCases, channels) {
      guard case .turnResolved(let message) = try await channel.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      #expect(try canonical(message.result) == canonical(received(resolved, by: seat)), label)
    }
  }

  for (seat, channel) in zip(PlayerSeat.allCases, channels) {
    guard case .matchFinished(let actual) = try await channel.next("matchFinished") else {
      throw UnexpectedMessage()
    }
    let expected = try ending(
      reference.state, for: seat, series: actual.series, electionResult: actual.electionResult)
    #expect(actual == expected, label)
    #expect(actual.electionResult?.context == .generalElection, label)
  }
  // The finished room still holds its state. Ask it for snapshots, then read the private `state`
  // by reflection, which is safe now that the room is idle.
  for (seat, channel) in zip(PlayerSeat.allCases, channels) {
    await room.requestSnapshot(seat: seat)
    guard case .matchSnapshot(let snapshot) = try await channel.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    #expect(
      try canonical(snapshot.history)
        == canonical(reference.history.map { received($0, by: seat) }), label)
  }
  let live = try #require(Mirror(reflecting: room).descendant("state") as? MatchState)
  #expect(try canonical(live) == canonical(reference.state), label)
  let rebuilt = try MatchRebuilder.rebuild(from: try await engine.store.loadMatch(matchId: matchId))
  #expect(try canonical(rebuilt) == canonical(reference.state), label)
  try await expectStored(matchId, equals: reference, sql, label)

  for (position, channel) in channels.enumerated() {
    #expect(await channel.count("turnResolved") == reference.history.count, label)
    #expect(await channel.count("moveRejected") == refused[position], label)
    #expect(await channel.closeCodes.isEmpty, label)
  }
  try await eventually { await engine.registry.seat(of: users[0]) == nil }

  tally.matches += 1
  if reference.history.contains(where: \.isSuddenDeath) {
    tally.suddenDeath += 1
    if reference.state.endReason == .completed, reference.state.phase == .finished(.draw) {
      tally.completedDraws += 1
    }
  }
  tally.missedTurns += reference.history.flatMap { [$0.p1Move, $0.p2Move] }.count { $0 == nil }
  switch reference.state.endReason {
  case .forfeitQuit: tally.quits += 1
  case .forfeitMissedTurns: tally.missForfeits += 1
  case .doubleForfeit: tally.doubleForfeits += 1
  case .completed, nil: break
  }
}

// MARK: - Whole servers

/// One server process: its own `Application`, clock, database pool and LISTEN connection.
struct ServerInstance: Sendable {
  let app: Application
  let runtime: ServerRuntime<TestClock>
  let clock: TestClock
  let port: Int

  /// `background: false` boots as `migrate` does: no listener loop, sweeps or deploy claim.
  static func boot(
    listening: Bool, background: Bool, store wrap: @Sendable (PostgresMatchStore) -> any MatchStore
  ) async throws -> ServerInstance {
    let settings = try DatabaseSettings.fromEnvironment(
      for: .testing, defaultName: "surrealpolitik_test")
    let app = try await Application.make(.testing)
    do {
      try settings.register(on: app)
      let clock = TestClock()
      let runtime = try configure(
        app, store: wrap(PostgresMatchStore(database: { app.db(.psql) })), clock: clock,
        notifications: listening ? try settings.makePostgresConnectionConfiguration() : nil,
        startsBackgroundWork: background)
      try await app.asyncBoot()
      app.http.server.configuration.shutdownTimeout = .seconds(1)
      try await app.server.start(address: .hostname("127.0.0.1", port: 0))
      let port = try #require(app.http.server.shared.localAddress?.port)
      return ServerInstance(app: app, runtime: runtime, clock: clock, port: port)
    } catch {
      try await app.asyncShutdown()
      throw error
    }
  }

  /// In the order a SIGTERM takes: drain first, while the database pool is still up.
  func stop() async throws {
    guard !app.didShutdown else { return }
    await runtime.shutdownAsync(app)
    await app.server.shutdown()
    try await app.asyncShutdown()
  }
}

func withInstance(
  listening: Bool = true, background: Bool = true,
  store wrap: @Sendable (PostgresMatchStore) -> any MatchStore = { $0 },
  _ body: (ServerInstance) async throws -> Void
) async throws {
  let instance = try await ServerInstance.boot(
    listening: listening, background: background, store: wrap)
  do {
    try await body(instance)
  } catch {
    try await instance.stop()
    throw error
  }
  try await instance.stop()
}

/// A client over a real socket.
struct RemotePlayer: Sendable {
  let inbox: FakeOutboundChannel
  let socket: WebSocket

  static func connect(_ port: Int, token: String?, query: String = "") async throws -> RemotePlayer
  {
    var headers = HTTPHeaders()
    if let token { headers.bearerAuthorization = BearerAuthorization(token: token) }
    let inbox = FakeOutboundChannel()
    let (messages, continuation) = AsyncStream.makeStream(of: String.self)
    let opened = MultiThreadedEventLoopGroup.singleton.any().makePromise(of: WebSocket.self)
    let connected: EventLoopFuture<Void> = WebSocket.connect(
      to: "ws://127.0.0.1:\(port)/v1/ws\(query)", headers: headers,
      on: MultiThreadedEventLoopGroup.singleton
    ) { (socket: WebSocket) -> Void in
      socket.onText { _, text in continuation.yield(text) }
      socket.onClose.whenComplete { _ in continuation.finish() }
      opened.succeed(socket)
    }
    connected.cascadeFailure(to: opened)
    let socket = try await opened.futureResult.get()
    Task {
      for await text in messages {
        do {
          await inbox.send(
            try JSONDecoder().decode(WireEnvelope<ServerMessage>.self, from: Data(text.utf8)))
        } catch {
          Issue.record(error)
        }
      }
      if let code = socket.closeCode,
        let wireCode = WireCloseCode(rawValue: UInt16(webSocketErrorCode: code))
      {
        await inbox.close(code: wireCode)
      }
    }
    return RemotePlayer(inbox: inbox, socket: socket)
  }

  func send(_ message: ClientMessage, seq: Int) async throws {
    let envelope = WireEnvelope(matchId: await inbox.matchId, seq: seq, message: message)
    try await socket.send(String(decoding: try canonical(envelope), as: UTF8.self))
  }

  func pick(_ ideology: Ideology, turn: Int, seq: Int) async throws {
    try await send(.submitMove(SubmitMove(turnIndex: turn, ideology: ideology)), seq: seq)
  }

  func next(_ type: String) async throws -> ServerMessage { try await inbox.next(type) }
}

/// A match where seat 1 has picked in the open turn and seat 2 has not.
struct Interrupted {
  let matchId: UUID
  let tokens: [String]
  /// The turn holding seat 1's pick: 0, or 1 after turn 0 was played out.
  let turn: Int
  let stageHostSeat: PlayerSeat
  var reference: Reference
  var pick: Ideology { turn == 0 ? .liberal : .radical }

  static let p1Username = "TakeoverOne"
  static let p2Username = "TakeoverTwo"

  static func play(
    on server: ServerInstance, _ sql: any SQLDatabase, pickingIn turn: Int = 1
  ) async throws -> (Interrupted, RemotePlayer, RemotePlayer) {
    let tokens = [
      try await addPlayer(sql, username: Self.p1Username).token,
      try await addPlayer(sql, username: Self.p2Username).token,
    ]
    let a = try await RemotePlayer.connect(server.port, token: tokens[0])
    _ = try await a.next("hello")
    let b = try await RemotePlayer.connect(server.port, token: tokens[1])
    _ = try await b.next("hello")
    let p1Bases = CategoryBaseProfile.uniform(.moderate)
    let p2Bases = CategoryBaseProfile.uniform(.conservative)
    let join1 = ClientMessage.joinQueue(JoinQueue(bases: p1Bases.bases, look: .boarMagnate))
    let join2 = ClientMessage.joinQueue(JoinQueue(bases: p2Bases.bases, look: .boarMagnate))
    try await a.send(join1, seq: 1)
    _ = try await a.next("queueStatus")
    try await b.send(join2, seq: 1)
    let envelope = try await a.inbox.nextEnvelope()
    guard case .matchFound(let found) = envelope.message else { throw UnexpectedMessage() }
    _ = try await b.next("matchFound")
    var reference = Reference(
      p1: p1Bases, p2: p2Bases, rules: found.setup.rules.ruleSet, schedule: found.setup.schedule)

    if turn == 1 {
      try await a.pick(.liberal, turn: 0, seq: 2)
      _ = try await a.next("moveAccepted")
      try await b.pick(.conservative, turn: 0, seq: 2)
      _ = try await a.next("turnResolved")
      _ = try await b.next("turnResolved")
      try reference.apply(.submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
      try reference.apply(.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .conservative))
    }

    let matchId = try #require(envelope.matchId)
    let stageHostSeat: PlayerSeat =
      found.setup.stage?.host == .opponent ? .playerTwo : .playerOne
    var interrupted = Interrupted(
      matchId: matchId, tokens: tokens, turn: turn, stageHostSeat: stageHostSeat,
      reference: reference)
    try await a.pick(interrupted.pick, turn: turn, seq: 3)
    _ = try await a.next("moveAccepted")
    try interrupted.reference.apply(
      .submitMove(seat: .playerOne, turnIndex: turn, ideology: interrupted.pick))

    // Committed before the acknowledgment arrived, so nothing later has to save it.
    #expect(try await turnRows(matchId, sql).last?.p1Move == interrupted.pick.rawValue)
    return (interrupted, a, b)
  }

  /// What `seat` should see on the server that took over: the whole match and a fresh timer.
  func snapshot(for seat: PlayerSeat) -> MatchSnapshot {
    let state = reference.state
    let yourName = seat == .playerOne ? Self.p1Username : Self.p2Username
    let opponentName = seat == .playerOne ? Self.p2Username : Self.p1Username
    let limitMs = state.rules.turnTimeLimitMilliseconds ?? 20_000
    return MatchSnapshot(
      setup: WireProjector.setup(
        state: state, seat: seat, yourLook: .boarMagnate, opponentLook: .boarMagnate,
        yourUsername: yourName, opponentUsername: opponentName,
        stage: WireProjector.stage(
          hostSeat: stageHostSeat, p1Stage: .standardBroadsheet, p2Stage: .standardBroadsheet,
          viewer: seat)),
      progress: WireProjector.progress(
        state: state, seat: seat,
        timer: WireTurnTimer(
          turnIndex: turn, opensInMs: 5_000, remainingMs: limitMs, limitMs: limitMs)),
      history: state.history.map { received($0, by: seat) })
  }

  /// Reconnects both players at once and checks what each is shown.
  func resume(on server: ServerInstance) async throws -> (RemotePlayer, RemotePlayer) {
    async let first = RemotePlayer.connect(server.port, token: tokens[0])
    async let second = RemotePlayer.connect(server.port, token: tokens[1])
    let clients = try await (first, second)
    for (seat, client) in [(PlayerSeat.playerOne, clients.0), (.playerTwo, clients.1)] {
      guard case .hello(let hello) = try await client.inbox.next(),
        case .matchSnapshot(let snapshot) = try await client.next("matchSnapshot")
      else { throw UnexpectedMessage() }
      #expect(hello.hasActiveMatch)
      let expected = self.snapshot(for: seat)
      #expect(try canonical(snapshot.progress) == canonical(expected.progress))
      #expect(try canonical(snapshot.history) == canonical(expected.history))
      #expect(snapshot.setup.rules == expected.setup.rules)
      #expect(snapshot.setup.schedule == expected.setup.schedule)
      #expect(snapshot.setup.yourBases == expected.setup.yourBases)
      #expect(snapshot.setup.opponentBases == expected.setup.opponentBases)
      #expect(snapshot.setup.yourUsername == expected.setup.yourUsername)
      #expect(snapshot.setup.opponentUsername == expected.setup.opponentUsername)
      #expect(snapshot.setup.stage == expected.setup.stage)
    }
    #expect(self.snapshot(for: .playerOne).progress.yourPendingMove == pick)
    #expect(self.snapshot(for: .playerTwo).progress.opponentHasLocked)
    return clients
  }

  /// Plays the match out over `a` and `b` and compares Postgres with the reference.
  mutating func finish(
    _ a: RemotePlayer, _ b: RemotePlayer, on server: ServerInstance, _ sql: any SQLDatabase
  ) async throws {
    var rng = SeededRandomNumberGenerator(seed: 1_923)
    var seq = 10
    while let turn = reference.state.currentTurnIndex {
      seq += 1
      // Seat 1's pick for the interrupted turn was made on the first server.
      if turn > self.turn {
        let pick = try #require(reference.options(.playerOne).randomElement(using: &rng))
        try await a.pick(pick, turn: turn, seq: seq)
        _ = try await a.next("moveAccepted")
        try reference.apply(.submitMove(seat: .playerOne, turnIndex: turn, ideology: pick))
      }
      let pick = try #require(reference.options(.playerTwo).randomElement(using: &rng))
      try await b.pick(pick, turn: turn, seq: seq)
      try reference.apply(.submitMove(seat: .playerTwo, turnIndex: turn, ideology: pick))
      _ = try await a.next("turnResolved")
      _ = try await b.next("turnResolved")
    }
    for (seat, client) in [(PlayerSeat.playerOne, a), (.playerTwo, b)] {
      guard case .matchFinished(let actual) = try await client.next("matchFinished") else {
        throw UnexpectedMessage()
      }
      let expected = try ending(reference.state, for: seat, series: actual.series)
      #expect(actual.outcome == expected.outcome)
      #expect(actual.reason == expected.reason)
      #expect(actual.forfeitedBy == expected.forfeitedBy)
      #expect(actual.yourTotalHalfPoints == expected.yourTotalHalfPoints)
      #expect(actual.opponentTotalHalfPoints == expected.opponentTotalHalfPoints)
      #expect(actual.yourRating == expected.yourRating)
      #expect(actual.series?.nextAvailableStage == .doubleDown)
      #expect(actual.rematchWindowMs == 30_000)
    }
    try await expectStored(matchId, equals: reference, sql, "after the takeover")
    let app = server.app
    let store = PostgresMatchStore(database: { app.db(.psql) })
    let replayed = try MatchRebuilder.rebuild(from: try await store.loadMatch(matchId: matchId))
    #expect(try canonical(replayed) == canonical(reference.state))
  }
}

/// Holds a takeover until both reconnecting players have looked their match up, so that the two
/// really do ask for the room at the same time.
private final class SlowTakeoverStore: MatchStore {
  private let base: PostgresMatchStore
  private let lookups = Atomic(0)

  init(_ base: PostgresMatchStore) {
    self.base = base
  }

  func findActiveMatch(for userId: UUID) async throws -> UUID? {
    let match = try await base.findActiveMatch(for: userId)
    lookups.add(1, ordering: .relaxed)
    return match
  }

  func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult {
    try await eventually { lookups.load(ordering: .relaxed) >= 2 }
    for _ in 0..<2_000 { await Task.yield() }
    return try await base.takeoverMatch(
      matchId: matchId, newOwnerInstance: newOwnerInstance, resumeWindowMs: resumeWindowMs)
  }

  func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
    try await base.createMatch(input)
  }
  func recordFirstPick(_ write: FirstPickWrite) async throws {
    try await base.recordFirstPick(write)
  }
  func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt {
    try await base.resolveTurn(write)
  }
  @discardableResult
  func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges? {
    try await base.recordQuitForfeit(write)
  }
  func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
    try await base.loadMatch(matchId: matchId)
  }
  func claimDeployGeneration() async throws -> Int64 {
    try await base.claimDeployGeneration()
  }
  func currentDeployGeneration() async throws -> Int64 {
    try await base.currentDeployGeneration()
  }
  func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID] {
    try await base.findOrphanedMatches(slackSeconds: slackSeconds, limit: limit)
  }
  func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome {
    try await base.runSeasonRollover(minimumMatches: minimumMatches)
  }
  func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
    try await base.authenticateSession(bearerToken: bearerToken)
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
  func verifySchemaReady() async throws { try await base.verifySchemaReady() }
  func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool {
    try await base.isSubjectSuspended(subjectHMAC: subjectHMAC)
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

// MARK: - Tests

extension PostgresSuite {
  @Suite("Gate 5", .timeLimit(.minutes(2)))
  struct Gate5Tests {
    @Test("100 scripted matches equal a local reducer run: state, every result and every row")
    func hundredMatches() async throws {
      try await withPostgres { app, sql in
        let engine = PostgresEngine(app)
        var tally = Tally()
        for index in 0..<100 {
          try await playScript(index, engine, sql, &tally)
        }
        await engine.registry.drain()
        #expect(tally.matches == 100)
        #expect(tally.suddenDeath > 0)
        #expect(tally.completedDraws > 0)
        #expect(tally.doubleForfeits > 0)
        #expect(tally.missedTurns > 0)
        #expect(tally.quits > 0)
        #expect(tally.missForfeits > 0)
        #expect(tally.refused > 0)
        #expect(tally.dialMoves > 0)
        print("Gate 5 scripted matches: \(tally)")
      }
    }

    @Test("Nothing the opponent receives before the reveal depends on the early pick")
    func earlyPickLeak() async throws {
      try await withPostgres { app, sql in
        func transcript(_ pick: Ideology) async throws -> (before: [Data], reveal: Data) {
          let engine = PostgresEngine(app)
          // Liberal's window holds both picks under test.
          let match = try await WiredMatch(engine, sql, p1Base: .liberal)
          engine.clock.advance(by: .seconds(7))
          try await match.p1.pick(pick, turn: 0, seq: 2)
          _ = try await match.p1.channel.next("moveAccepted")
          _ = try await match.p2.channel.next("opponentLocked")
          engine.clock.advance(by: .milliseconds(1_500))
          try await match.p2.send(.requestSnapshot, seq: 2)
          _ = try await match.p2.channel.next("matchSnapshot")
          let id = match.matchId.uuidString
          let p1IdStr = match.p1User.uuidString
          let p2IdStr = match.p2User.uuidString
          let storedSeriesId = try await engine.store.loadMatch(matchId: match.matchId).seriesId?
            .uuidString.lowercased()
          /// The frame as sent, normalizing per-match / per-user random UUIDs.
          func frame(_ envelope: WireEnvelope<ServerMessage>) throws -> Data {
            var text = String(decoding: try canonical(envelope), as: UTF8.self)
              .replacingOccurrences(of: id, with: "00000000-0000-0000-0000-000000000000")
              .replacingOccurrences(of: p1IdStr, with: "11111111-1111-1111-1111-111111111111")
              .replacingOccurrences(of: p2IdStr, with: "22222222-2222-2222-2222-222222222222")
            if let storedSeriesId {
              text = text.replacingOccurrences(
                of: storedSeriesId, with: "33333333-3333-3333-3333-333333333333")
            }
            return Data(text.utf8)
          }
          let before = try await match.p2.channel.sent.map(frame)
          try await match.p2.pick(.moderate, turn: 0, seq: 3)
          _ = try await match.p2.channel.next("turnResolved")
          let reveal = await match.p2.channel.sent.filter { $0.message.type == "turnResolved" }
          let result = try frame(try #require(reveal.first))
          await match.disconnect()
          await engine.registry.drain()
          try await sql.raw("TRUNCATE users, seasons, matches CASCADE").run()
          return (before, result)
        }

        let radical = try await transcript(.radical)
        let liberal = try await transcript(.liberal)
        let types = try radical.before.map {
          try JSONDecoder().decode(WireEnvelope<ServerMessage>.self, from: $0).message.type
        }
        #expect(
          types == ["hello", "queueStatus", "matchFound", "opponentLocked", "matchSnapshot"])
        #expect(radical.before == liberal.before)
        // Positive control: the same comparison does see the pick once it is revealed.
        #expect(radical.reveal != liberal.reveal)
      }
    }

    @Test("Every acknowledgment is already committed in Postgres when it is sent")
    func writeAhead() async throws {
      try await withPostgres { app, sql in
        let engine = PostgresEngine(app)
        let log = CommitLog(sql)
        let (p1, p2) = (FakeOutboundChannel(), FakeOutboundChannel())
        let (first, second) = (try await addPlayer(sql).user, try await addPlayer(sql).user)
        func player(_ user: UUID) -> NewMatchPlayer {
          NewMatchPlayer(
            userId: user, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)
        }
        let room = try await engine.registry.createRoom(
          schedule: Fixtures.schedule, playerOne: player(first), playerTwo: player(second),
          looks: (.boarMagnate, .boarMagnate),
          channels: (
            CommitProbe(seat: .playerOne, inner: p1, log: log),
            CommitProbe(seat: .playerTwo, inner: p2, log: log)
          ))
        for turn in 0..<2 {
          // Turn 1 starts with the other seat.
          let order: [PlayerSeat] =
            turn == 0 ? [.playerOne, .playerTwo] : [.playerTwo, .playerOne]
          for seat in order {
            await room.submitMove(seat: seat, turnIndex: turn, ideology: .moderate, clientSeq: turn)
          }
          _ = try await p1.next("turnResolved")
          _ = try await p2.next("turnResolved")
        }
        let checks = await log.checks
        #expect(checks.count { $0.type == "matchFound" } == 2)
        #expect(checks.count { $0.type == "moveAccepted" } == 4)
        #expect(checks.count { $0.type == "opponentLocked" } == 2)
        #expect(checks.count { $0.type == "turnResolved" } == 4)
        #expect(checks.filter { !$0.wasCommitted }.map(\.type) == [])
        await engine.registry.drain()
      }
    }

    @Test(
      "A player reconnecting mid-turn gets a snapshot equal to the reducer's projection",
      arguments: [true, false])
    func reconnectSnapshot(pickedFirst: Bool) async throws {
      try await withPostgres { app, sql in
        let engine = PostgresEngine(app)
        var match = try await WiredMatch(engine, sql)
        try await match.play(.liberal, .conservative, seq: 2)
        // Turn 1 opens after the 4 s reveal, so it has now been open for 2 s.
        engine.clock.advance(by: .seconds(6))
        if pickedFirst {
          try await match.p1.pick(.radical, turn: 1, seq: 3)
          _ = try await match.p1.channel.next("moveAccepted")
          try match.reference.apply(
            .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical))
        } else {
          try await match.p2.pick(.reactionary, turn: 1, seq: 3)
          _ = try await match.p1.channel.next("opponentLocked")
          try match.reference.apply(
            .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .reactionary))
        }
        await match.p1.disconnect()
        #expect(
          try await match.p2.channel.next("opponentPresence")
            == .opponentPresence(Presence(isConnected: false)))

        let back = Wire(engine, user: match.p1User)
        guard case .hello(let hello) = try await back.channel.next() else {
          throw UnexpectedMessage()
        }
        #expect(hello.hasActiveMatch)
        let envelope = try await back.channel.nextEnvelope()
        #expect(envelope.seq == 2)
        #expect(envelope.matchId == match.matchId)
        guard case .matchSnapshot(let snapshot) = envelope.message else {
          throw UnexpectedMessage()
        }
        let state = match.reference.state
        let expected = MatchSnapshot(
          setup: WireProjector.setup(
            state: state, seat: .playerOne, yourLook: WiredMatch.p1Look,
            opponentLook: WiredMatch.p2Look, yourUsername: WiredMatch.p1Username,
            opponentUsername: WiredMatch.p2Username,
            opponentUserId: match.p2User,
            stage: WireProjector.stage(
              hostSeat: match.stageHostSeat, p1Stage: .standardBroadsheet,
              p2Stage: .standardBroadsheet, viewer: .playerOne),
            series: snapshot.setup.series,
            opponentReportCard: snapshot.setup.opponentReportCard,
            opponentStageLook: .standardBroadsheet,
            electionBanner: snapshot.setup.electionBanner),
          progress: WireProjector.progress(
            state: state, seat: .playerOne,
            timer: WireTurnTimer(
              turnIndex: 1, opensInMs: 0, remainingMs: 13_000, limitMs: 15_000)),
          history: state.history.map { WireProjector.turnResult($0, for: .playerOne) })
        #expect(try canonical(snapshot) == canonical(expected))
        #expect(snapshot.setup.electionBanner?.context == .generalElection)
        #expect(snapshot.progress.yourPendingMove == (pickedFirst ? .radical : nil))
        #expect(snapshot.progress.opponentHasLocked == !pickedFirst)
        #expect(snapshot.history.map(\.yourMove) == [.liberal])
        await back.disconnect()
        await match.p2.disconnect()
        await engine.registry.drain()
      }
    }

    @Test("One seat on two sockets and the other seat picking at once resolve the turn once")
    func twoSockets() async throws {
      try await withPostgres { app, sql in
        let engine = PostgresEngine(app)
        let (first, second) = (try await addPlayer(sql).user, try await addPlayer(sql).user)
        let old = Wire(engine, user: first, closeEndsInput: false)
        let other = Wire(engine, user: second)
        try await old.send(.joinQueue(.valid), seq: 1)
        _ = try await old.channel.next("queueStatus")
        try await other.send(.joinQueue(.validAlternate), seq: 1)
        _ = try await old.channel.next("matchFound")
        _ = try await other.channel.next("matchFound")
        let current = Wire(engine, user: first)
        _ = try await current.channel.next("matchSnapshot")
        #expect(try await old.channel.waitForClose() == .sessionReplaced)

        try await old.pick(.liberal, turn: 0, seq: 2)
        try await current.pick(.moderate, turn: 0, seq: 2)
        try await other.pick(.conservative, turn: 0, seq: 2)
        old.input.finish()
        await old.task.value
        _ = try await current.channel.next("turnResolved")
        _ = try await other.channel.next("turnResolved")

        let matchId = try #require(try await engine.store.findActiveMatch(for: first))
        let rows = try await turnRows(matchId, sql)
        #expect(rows.map(\.p1Move) == [2, nil])
        #expect(rows.map(\.p2Move) == [3, nil])
        #expect(await current.channel.count("turnResolved") == 1)
        #expect(await current.channel.count("moveRejected") == 0)
        // Seat 1 is acknowledged once, on the socket that holds it.
        #expect(await current.channel.count("moveAccepted") == 1)
        await current.disconnect()
        await other.disconnect()
        await engine.registry.drain()
      }
    }

    @Test("A corrupted row voids the match: the player is told, no epoch is taken, both are freed")
    func corruptedRow() async throws {
      try await withPostgres { app, sql in
        let engine = PostgresEngine(app)
        var match = try await WiredMatch(engine, sql)
        try await match.play(.liberal, .conservative, seq: 2)
        await match.disconnect()
        await engine.registry.drain()
        try await sql.raw(
          "UPDATE match_turns SET p2_delta_half_points = p2_delta_half_points + 1 WHERE turn_index = 0"
        ).run()

        let restarted = PostgresEngine(app)
        let back = Wire(restarted, user: match.p1User)
        #expect(try await back.channel.next("error") == .error(WireError(code: .notInMatch)))
        #expect(await back.channel.closeCodes.isEmpty)
        #expect(await back.channel.count("matchSnapshot") == 0)
        let row = try await matchRow(match.matchId, sql)
        #expect(row.status == "finished")
        #expect(row.endReason == "voided")
        #expect(row.outcome == nil)
        #expect(row.epoch == 1)
        #expect(try await turnRows(match.matchId, sql).map(\.turnIndex) == [0])
        for user in [match.p1User, match.p2User] {
          #expect(try await restarted.store.findActiveMatch(for: user) == nil)
        }
        try await back.send(.joinQueue(.valid), seq: 1)
        #expect(try await back.channel.next().type == "queueStatus")
        await back.disconnect()
      }
    }

    @Test("A second server rebuilds the match after the first shuts down mid-turn")
    func restart() async throws {
      try await withPostgres { _, sql in
        try await withInstance { first in
          let (interrupted, a, b) = try await Interrupted.play(on: first, sql)
          var match = interrupted
          try await first.stop()
          #expect(try await a.inbox.waitForClose() == .roomMoved)
          #expect(try await b.inbox.waitForClose() == .roomMoved)

          try await withInstance(store: { SlowTakeoverStore($0) }) { second in
            let (c, d) = try await match.resume(on: second)
            let row = try await matchRow(match.matchId, sql)
            #expect(row.epoch == 2)
            #expect(row.owner == second.runtime.instanceId)
            try await match.finish(c, d, on: second, sql)
          }
        }
      }
    }

    @Test(
      "A takeover while the first server lives closes its sockets, by NOTIFY or by the fence",
      arguments: [true, false])
    func handoff(listening: Bool) async throws {
      try await withPostgres { _, sql in
        try await withInstance(listening: listening) { first in
          if listening {
            try await eventually {
              try await sql.raw(
                """
                SELECT 1 FROM pg_stat_activity
                WHERE datname = current_database() AND query LIKE 'LISTEN%'
                """
              ).first() != nil
            }
          }
          let (interrupted, a, b) = try await Interrupted.play(on: first, sql)
          var match = interrupted
          // No deploy claim: the first server must learn of the takeover itself, not drain.
          try await withInstance(background: false, store: { SlowTakeoverStore($0) }) { second in
            let (c, d) = try await match.resume(on: second)
            #expect(try await matchRow(match.matchId, sql).epoch == 2)
            #expect(!first.runtime.isDraining)
            if !listening {
              // The old server has heard nothing, and finds out when its write is refused.
              #expect(await a.inbox.closeCodes.isEmpty)
              #expect(await b.inbox.closeCodes.isEmpty)
              try await b.pick(.moderate, turn: 1, seq: 4)
            }
            #expect(try await a.inbox.waitForClose() == .roomMoved)
            #expect(try await b.inbox.waitForClose() == .roomMoved)
            #expect(await b.inbox.count("moveAccepted") == 1)
            let rows = try await turnRows(match.matchId, sql)
            #expect(rows.map(\.p2Move) == [3, nil])
            #expect(rows.map(\.p1Delta).last == .some(nil))
            #expect(try await matchRow(match.matchId, sql).epoch == 2)
            try await match.finish(c, d, on: second, sql)
          }
        }
      }
    }

    @Test("The boot sweep takes over only overdue matches, and the miss rules end them")
    func orphanSweep() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        var users: [UUID] = []
        for _ in 0..<4 { users.append(try await addPlayer(sql).user) }
        let abandoned = try await store.createMatch(Fixtures.input(users[0], users[1])).matchId
        let recent = try await store.createMatch(Fixtures.input(users[2], users[3])).matchId
        // A minute overdue against 30 s of slack, and one second overdue within it.
        for (match, seconds) in [(abandoned, 60), (recent, 1)] {
          try await sql.raw(
            """
            UPDATE match_turns SET opened_at = now() - interval '1 hour',
              deadline_at = now() - \(bind: seconds) * interval '1 second'
            WHERE match_id = \(bind: match)
            """
          ).run()
        }

        try await withInstance { server in
          // Turn 0 restarts with 5 s to reconnect, then 15 s and 0.75 s of grace.
          try await server.clock.waitForSleeper(at: .milliseconds(20_750))
          server.clock.advance(by: .milliseconds(20_750))
          // Turn 1 opens 4 s later.
          try await server.clock.waitForSleeper(at: .milliseconds(40_500))
          server.clock.advance(by: .milliseconds(19_750))
          try await eventually { try await matchRow(abandoned, sql).status == "finished" }

          let row = try await matchRow(abandoned, sql)
          #expect(row.endReason == "double_forfeit")
          #expect(row.outcome == "draw")
          #expect(row.epoch == 2)
          #expect(row.owner == server.runtime.instanceId)
          let turns = try await turnRows(abandoned, sql)
          #expect(turns.map(\.turnIndex) == [0, 1])
          #expect(turns.map(\.p1Move) == [nil, nil])
          #expect(try await store.findActiveMatch(for: users[0]) == nil)
          #expect(try await store.findActiveMatch(for: users[1]) == nil)
          let untouched = try await matchRow(recent, sql)
          #expect(untouched.status == "in_progress")
          #expect(untouched.epoch == 1)
        }
      }
    }

    @Test("Only a live bearer session upgrades; every other request gets 401")
    func upgradeAuthentication() async throws {
      try await withPostgres { _, sql in
        let player = try await addPlayer(sql)
        try await addSession(sql, user: player.user, token: "expired", lifetimeSeconds: -60)
        try await addSession(sql, user: player.user, token: "revoked", revoked: true)
        try await withInstance { server in
          let attempts: [(token: String?, query: String)] = [
            (nil, ""), ("unknown", ""), ("expired", ""), ("revoked", ""),
            (nil, "?token=\(player.token)"),
          ]
          for attempt in attempts {
            do {
              _ = try await RemotePlayer.connect(
                server.port, token: attempt.token, query: attempt.query)
              Issue.record("upgraded with \(attempt)")
            } catch WebSocketClient.Error.invalidResponseStatus(let head) {
              #expect(head.status == .unauthorized)
            }
          }
          let client = try await RemotePlayer.connect(server.port, token: player.token)
          #expect(
            try await client.next("hello")
              == .hello(
                Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false))
          )
        }
      }
    }

    @Test("Identity and rating come from the session, whatever the client claims")
    func identity() async throws {
      try await withPostgres { _, sql in
        let cheat = try await addPlayer(sql, rating: 1_337)
        let other = try await addPlayer(sql, rating: 1_340)
        try await withInstance { server in
          let a = try await RemotePlayer.connect(server.port, token: cheat.token)
          let b = try await RemotePlayer.connect(server.port, token: other.token)
          let join = String(
            decoding: try canonical(WireEnvelope(seq: 1, message: ClientMessage.joinQueue(.valid))),
            as: UTF8.self)
          let forged = join.replacingOccurrences(
            of: #""payload":{"#,
            with: #""payload":{"userId":"\#(other.user)","rating":9999,"eloBefore":9999,"seed":1,"#)
          #expect(forged != join)
          try await a.socket.send(forged)
          _ = try await a.next("queueStatus")
          let otherJoin = String(
            decoding: try canonical(
              WireEnvelope(seq: 1, message: ClientMessage.joinQueue(.validAlternate))),
            as: UTF8.self)
          try await b.socket.send(otherJoin)
          _ = try await a.next("matchFound")

          let players = try await sql.raw(
            "SELECT user_id, elo_before FROM match_players ORDER BY seat"
          ).all()
          #expect(
            try players.map { try $0.decode(column: "user_id", as: UUID.self) }
              == [cheat.user, other.user])
          #expect(
            try players.map { try $0.decode(column: "elo_before", as: Int.self) }
              == [1_337, 1_340])
        }
      }
    }

    @Test("A fragmented message over the cap is never delivered; one under it is")
    func fragmentedMessages() async throws {
      try await withPostgres { _, sql in
        let players = [try await addPlayer(sql), try await addPlayer(sql)]
        try await withInstance { server in
          let cap = server.runtime.config.maxFrameSize
          /// A valid `joinQueue` padded with whitespace to `bytes`, sent in 4,000-byte frames.
          func send(_ client: RemotePlayer, bytes: Int) async throws {
            var data = try canonical(
              WireEnvelope(seq: 1, message: ClientMessage.joinQueue(.valid)))
            data.append(Data(repeating: 32, count: bytes - data.count))
            var offset = 0
            while offset < data.count {
              let end = min(offset + 4_000, data.count)
              do {
                try await client.socket.send(
                  raw: data[offset..<end], opcode: offset == 0 ? .text : .continuation,
                  fin: end == data.count)
              } catch {
                // The server hangs up part way through an oversized message.
                return
              }
              offset = end
            }
          }
          let within = try await RemotePlayer.connect(server.port, token: players[0].token)
          _ = try await within.next("hello")
          try await send(within, bytes: cap)
          try await eventually {
            let delivered = await within.inbox.count("queueStatus") > 0
            return within.socket.isClosed || delivered
          }
          #expect(await within.inbox.count("queueStatus") == 1)

          let over = try await RemotePlayer.connect(server.port, token: players[1].token)
          _ = try await over.next("hello")
          try await send(over, bytes: cap + 1)
          try await eventually {
            let delivered = await over.inbox.count("queueStatus") > 0
            return over.socket.isClosed || delivered
          }
          #expect(over.socket.isClosed)
          #expect(await over.inbox.count("queueStatus") == 0)
          #expect(await over.inbox.count("matchFound") == 0)
        }
      }
    }

    @Test("The message over the rate limit closes the socket with 4005")
    func rateLimit() async throws {
      try await withPostgres { _, sql in
        let player = try await addPlayer(sql)
        try await withInstance { server in
          let limit = server.runtime.config.rateLimit
          let client = try await RemotePlayer.connect(server.port, token: player.token)
          _ = try await client.next("hello")
          // The test clock never moves, so all of these fall in one window.
          for seq in 1...limit {
            try await client.send(.requestSnapshot, seq: seq)
            #expect(
              try await client.next("error")
                == .error(WireError(code: .notInMatch, clientSeq: seq)))
          }
          try await client.send(.requestSnapshot, seq: limit + 1)
          try await eventually {
            let answered = await client.inbox.count("error") > limit
            let closed = await !client.inbox.closeCodes.isEmpty
            return answered || closed
          }
          #expect(await client.inbox.count("error") == limit)
          #expect(await client.inbox.closeCodes == [.protocolError])
        }
      }
    }
  }
}

// MARK: - Commit probe

/// Reads Postgres at the moment each message is handed to a transport.
private actor CommitLog {
  struct Check: Sendable {
    let type: String
    let wasCommitted: Bool
  }

  private let sql: any SQLDatabase
  private(set) var checks: [Check] = []

  init(_ sql: any SQLDatabase) {
    self.sql = sql
  }

  func observe(_ envelope: WireEnvelope<ServerMessage>, to seat: PlayerSeat) async {
    guard let matchId = envelope.matchId else { return }
    func holds(_ turn: Int, _ condition: (TurnRow) -> Bool) async -> Bool {
      do {
        return try await turnRows(matchId, sql).contains { $0.turnIndex == turn && condition($0) }
      } catch {
        Issue.record(error)
        return false
      }
    }
    let committed: Bool
    switch envelope.message {
    case .matchFound:
      committed = await holds(0) { _ in true }
    case .moveAccepted(let ack):
      committed = await holds(ack.turnIndex) { (seat == .playerOne ? $0.p1Move : $0.p2Move) != nil }
    case .opponentLocked(let turn):
      committed = await holds(turn.turnIndex) {
        (seat == .playerOne ? $0.p2Move : $0.p1Move) != nil
      }
    case .turnResolved(let resolved):
      let turn = resolved.result.turnIndex
      let scored = await holds(turn) { $0.p1Delta != nil }
      let opened = await holds(turn + 1) { _ in true }
      committed = scored && opened
    default:
      return
    }
    checks.append(Check(type: envelope.message.type, wasCommitted: committed))
  }
}

private struct CommitProbe: OutboundChannel {
  let seat: PlayerSeat
  let inner: FakeOutboundChannel
  let log: CommitLog
  var id: UUID { inner.id }

  func send(_ envelope: WireEnvelope<ServerMessage>) async {
    await log.observe(envelope, to: seat)
    await inner.send(envelope)
  }

  func close(code: WireCloseCode) async { await inner.close(code: code) }
}
