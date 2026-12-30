import Foundation
import GameCore
import GameWire

enum MatchStatsHelper {
  static func computerStageName(for difficulty: ComputerMatchDifficulty) -> String {
    "Clockwork Automaton (\(difficulty.displayName))"
  }

  /// Escalating repeat-leaver cooldown schedule:
  /// 1st drop -> nil (never punish a single disconnect), 2nd -> 60s, 3rd -> 300s, 4th+ -> 900s.
  static func cooldownSeconds(forAbandonStreak streak: Int) -> Int? {
    switch streak {
    case ...1: nil
    case 2: 60
    case 3: 300
    default: 900
    }
  }

  static func reportReasonSQL(_ reason: WireReportReason) -> String? {
    switch reason {
    case .inappropriateUsername: "inappropriate_username"
    case .abusiveBehavior: "abusive_behavior"
    case .cheating: "cheating"
    case .unknown: nil
    }
  }

  static func visibleOutcome(_ outcome: MatchOutcome, for seat: PlayerSeat) -> VisibleMatchOutcome {
    switch outcome {
    case .winner(let winner): winner == seat ? .youWon : .opponentWon
    case .draw: .draw
    }
  }

  static func buildCompletedHumanMatchRecord(
    seat: PlayerSeat,
    outcome: MatchOutcome,
    endReason: MatchEndReason,
    stakesMultiplier: Int,
    p1Bases: CategoryBaseProfile,
    p2Bases: CategoryBaseProfile,
    p1PartyBases: CategoryBaseProfile? = nil,
    p2PartyBases: CategoryBaseProfile? = nil,
    useDualPartyScoring: Bool = false,
    useHorseshoeRules: Bool = false,
    p1HalfPoints: Int,
    p2HalfPoints: Int,
    schedule: TopicSchedule,
    turns: [PersistedMatchTurn]
  ) -> CompletedHumanMatchRecord {
    let isP1 = seat == .playerOne
    let firstCategory = schedule.category(forTurn: 0)
    var p1Anchor = p1Bases.base(for: firstCategory)
    var p2Anchor = p2Bases.base(for: firstCategory)

    let sortedTurns = turns.filter { $0.result != nil }.sorted { $0.turnIndex < $1.turnIndex }
    var telemetry: [MatchTurnTelemetry] = []
    telemetry.reserveCapacity(sortedTurns.count)

    for turn in sortedTurns {
      guard let result = turn.result else { continue }
      let p1Base = p1Bases.base(for: turn.category)
      let p2Base = p2Bases.base(for: turn.category)
      let p1PartyBase = p1PartyBases?.base(for: turn.category)
      let p2PartyBase = p2PartyBases?.base(for: turn.category)
      telemetry.append(
        MatchTurnTelemetry(
          category: turn.category,
          yourBase: isP1 ? p1Base : p2Base,
          opponentBase: isP1 ? p2Base : p1Base,
          yourPartyBase: isP1 ? p1PartyBase : p2PartyBase,
          opponentPartyBase: isP1 ? p2PartyBase : p1PartyBase,
          useDualPartyScoring: useDualPartyScoring,
          useHorseshoeRules: useHorseshoeRules,
          yourMove: isP1 ? turn.p1Move : turn.p2Move,
          opponentMove: isP1 ? turn.p2Move : turn.p1Move,
          yourAnchorBefore: isP1 ? p1Anchor : p2Anchor,
          yourDeltaHalfPoints: isP1 ? result.p1DeltaHalfPoints : result.p2DeltaHalfPoints,
          opponentDeltaHalfPoints: isP1 ? result.p2DeltaHalfPoints : result.p1DeltaHalfPoints,
          isAutoPick: isP1 ? turn.p1IsAutoPick : turn.p2IsAutoPick,
          opponentIsAutoPick: isP1 ? turn.p2IsAutoPick : turn.p1IsAutoPick,
          latencyMilliseconds: isP1 ? turn.p1LatencyMs : turn.p2LatencyMs
        ))
      p1Anchor = result.p1AnchorAfter
      p2Anchor = result.p2AnchorAfter
    }

    return CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: visibleOutcome(outcome, for: seat),
      endReason: endReason,
      yourTotalHalfPoints: isP1 ? p1HalfPoints : p2HalfPoints,
      opponentTotalHalfPoints: isP1 ? p2HalfPoints : p1HalfPoints,
      stakesMultiplier: stakesMultiplier,
      turns: telemetry
    )
  }
}
