import GameCore

/// Rebuilds a `MatchState` from stored rows by replaying them through `MatchReducer`.
public enum MatchRebuilder {
  public static func rebuild(from bundle: PersistedMatchBundle) throws -> MatchState {
    guard bundle.rules.version <= RuleSet.currentVersion else {
      throw MatchStoreError.unsupportedRulesVersion(bundle.rules.version)
    }
    let p1Player = bundle.players.first(where: { $0.seat == .playerOne })
    let p2Player = bundle.players.first(where: { $0.seat == .playerTwo })
    var state = MatchState(
      p1Bases: try bases(.playerOne, in: bundle),
      p2Bases: try bases(.playerTwo, in: bundle),
      rules: bundle.rules,
      schedule: bundle.schedule,
      p1PartyId: p1Player?.partyId,
      p2PartyId: p2Player?.partyId,
      p1PartyBases: p1Player?.partyBases,
      p2PartyBases: p2Player?.partyBases
    )

    var hasOpenTurn = false
    for (index, turn) in bundle.turns.sorted(by: { $0.turnIndex < $1.turnIndex }).enumerated() {
      guard turn.turnIndex == index else {
        throw mismatch(index, "expected turn \(index), found \(turn.turnIndex)")
      }
      guard state.currentTurnIndex == index else {
        throw mismatch(index, "the replayed match is not waiting on this turn")
      }
      if let result = turn.result {
        try replay(turn, result: result, into: &state)
      } else {
        hasOpenTurn = true
        guard turn.p1Move == nil || turn.p2Move == nil else {
          throw mismatch(index, "the open turn holds both picks")
        }
        if let move = turn.p1Move {
          try apply(.submitMove(seat: .playerOne, turnIndex: index, ideology: move), to: &state)
        }
        if let move = turn.p2Move {
          try apply(.submitMove(seat: .playerTwo, turnIndex: index, ideology: move), to: &state)
        }
      }
    }

    switch bundle.status {
    case .inProgress:
      guard hasOpenTurn else {
        throw mismatch(state.history.count, "an in-progress match has no open turn")
      }
    case .finished:
      guard !hasOpenTurn else { throw mismatch(state.history.count, "a finished match is open") }
      // A quit leaves no turn row behind, so it is replayed from the match row.
      if bundle.endReason == .forfeitQuit, case .winner(let winner) = bundle.outcome,
        let turnIndex = state.currentTurnIndex
      {
        try apply(.forfeit(seat: winner.opponent, turnIndex: turnIndex), to: &state)
      }
      guard state.phase == bundle.outcome.map(MatchPhase.finished),
        state.endReason == bundle.endReason
      else {
        throw mismatch(state.history.count, "the stored ending differs from the replay")
      }
    case .voided:
      throw MatchStoreError.invalidStoredData("a voided match has no state to rebuild")
    }
    return state
  }

  /// Whether `error` means the stored match itself is unusable, rather than the database.
  static func isUnrebuildable(_ error: any Error) -> Bool {
    switch error as? MatchStoreError {
    case .replayMismatch, .invalidStoredData: true
    default: false
    }
  }

  private static func bases(
    _ seat: PlayerSeat, in bundle: PersistedMatchBundle
  ) throws -> CategoryBaseProfile {
    guard let bases = bundle.players.first(where: { $0.seat == seat })?.bases else {
      throw MatchStoreError.invalidStoredData("no bases for \(seat)")
    }
    return bases
  }

  private static func replay(
    _ turn: PersistedMatchTurn, result: PersistedTurnResult, into state: inout MatchState
  ) throws {
    let index = turn.turnIndex
    var resolution: TurnResolution?
    if !turn.p1IsAutoPick, let move = turn.p1Move {
      resolution = try apply(
        .submitMove(seat: .playerOne, turnIndex: index, ideology: move), to: &state)
    }
    if !turn.p2IsAutoPick, let move = turn.p2Move {
      resolution = try apply(
        .submitMove(seat: .playerTwo, turnIndex: index, ideology: move), to: &state)
    }
    if turn.p1Move == nil || turn.p2Move == nil || turn.p1IsAutoPick || turn.p2IsAutoPick {
      resolution = try apply(.turnTimedOut(turnIndex: index), to: &state)
    }
    guard let resolution else { throw mismatch(index, "the turn did not resolve") }

    func check<Value: Equatable>(_ name: String, _ replayed: Value, _ stored: Value) throws {
      guard replayed == stored else {
        throw mismatch(index, "\(name): replayed \(replayed), stored \(stored)")
      }
    }
    try check("p1 delta", resolution.p1DeltaHalfPoints, result.p1DeltaHalfPoints)
    try check("p2 delta", resolution.p2DeltaHalfPoints, result.p2DeltaHalfPoints)
    try check("p1 total", resolution.p1TotalHalfPoints, result.p1TotalHalfPoints)
    try check("p2 total", resolution.p2TotalHalfPoints, result.p2TotalHalfPoints)
    try check("p1 anchor", resolution.p1AnchorAfter, result.p1AnchorAfter)
    try check("p2 anchor", resolution.p2AnchorAfter, result.p2AnchorAfter)
    try check("p1 auto pick", resolution.p1IsAutoPick, turn.p1IsAutoPick)
    try check("p2 auto pick", resolution.p2IsAutoPick, turn.p2IsAutoPick)
  }

  @discardableResult
  private static func apply(
    _ event: MatchEvent, to state: inout MatchState
  ) throws -> TurnResolution? {
    let turnIndex = state.currentTurnIndex ?? state.history.count
    do {
      let step = try MatchReducer.reduce(state: state, event: event)
      state = step.state
      return step.resolution
    } catch {
      throw mismatch(turnIndex, "the reducer refused a stored event: \(error)")
    }
  }

  private static func mismatch(_ turnIndex: Int, _ detail: String) -> MatchStoreError {
    .replayMismatch(turnIndex: turnIndex, detail: detail)
  }
}
