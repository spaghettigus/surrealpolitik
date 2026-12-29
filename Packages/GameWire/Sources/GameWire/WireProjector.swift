import Foundation
import GameCore

public enum WireProjector {
  public static func scheduledCategories(in schedule: TopicSchedule) -> Set<TopicCategory> {
    var categories = Set(schedule.blocks.map(\.category))
    categories.insert(schedule.suddenDeathCategory)
    return categories
  }

  public static func prunedBases(
    _ profile: CategoryBaseProfile,
    for schedule: TopicSchedule
  ) -> [TopicCategory: Ideology] {
    var pruned: [TopicCategory: Ideology] = [:]
    for category in scheduledCategories(in: schedule) {
      pruned[category] = profile.base(for: category)
    }
    return pruned
  }

  public static func setup(
    state: MatchState,
    seat: PlayerSeat,
    yourLook: CandidateLook,
    opponentLook: CandidateLook,
    yourUsername: String? = nil,
    opponentUsername: String? = nil
  ) -> WireMatchSetup {
    let yourProfile = seat == .playerOne ? state.p1Bases : state.p2Bases
    let opponentProfile = seat == .playerOne ? state.p2Bases : state.p1Bases
    return WireMatchSetup(
      rules: WireRules(from: state.rules),
      schedule: state.schedule,
      yourLook: yourLook,
      opponentLook: opponentLook,
      yourBases: prunedBases(yourProfile, for: state.schedule),
      opponentBases: prunedBases(opponentProfile, for: state.schedule),
      yourUsername: yourUsername,
      opponentUsername: opponentUsername
    )
  }

  public static func progress(
    state: MatchState,
    seat: PlayerSeat,
    timer: WireTurnTimer? = nil
  ) -> WireMatchProgress {
    let isPlayerOne = seat == .playerOne
    let phase: WirePhase =
      switch state.phase {
      case .awaitingMoves(let turnIndex, let isSuddenDeath):
        .awaitingMoves(turnIndex: turnIndex, isSuddenDeath: isSuddenDeath)
      case .finished(let outcome):
        .finished(
          outcome: wireOutcome(outcome, for: seat),
          reason: wireEndReason(state.endReason ?? .completed)
        )
      }

    return WireMatchProgress(
      phase: phase,
      currentCategory: state.currentCategory,
      currentPromptId: state.currentPrompt?.id,
      yourAnchor: state.anchor(for: seat),
      opponentAnchor: state.anchor(for: seat.opponent),
      yourOptions: state.availableOptions(for: seat),
      opponentOptions: state.availableOptions(for: seat.opponent),
      yourTotalHalfPoints: isPlayerOne ? state.p1HalfPoints : state.p2HalfPoints,
      opponentTotalHalfPoints: isPlayerOne ? state.p2HalfPoints : state.p1HalfPoints,
      yourPendingMove: isPlayerOne ? state.pendingP1Move : state.pendingP2Move,
      opponentHasLocked: (isPlayerOne ? state.pendingP2Move : state.pendingP1Move) != nil,
      yourConsecutiveMisses: state.consecutiveMisses(for: seat),
      opponentConsecutiveMisses: state.consecutiveMisses(for: seat.opponent),
      timer: timer
    )
  }

  public static func turnResult(
    _ resolution: TurnResolution,
    for seat: PlayerSeat
  ) -> WireTurnResult {
    let visible = resolution.visible(for: seat)
    return WireTurnResult(
      turnIndex: visible.turnIndex,
      isSuddenDeath: visible.isSuddenDeath,
      category: visible.category,
      promptId: visible.prompt?.id,
      yourBase: visible.yourBase,
      opponentBase: visible.opponentBase,
      yourMove: visible.yourMove,
      opponentMove: visible.opponentMove,
      yourAnchorAfter: visible.yourAnchorAfter,
      opponentAnchorAfter: visible.opponentAnchorAfter,
      yourDeltaHalfPoints: visible.yourDeltaHalfPoints,
      opponentDeltaHalfPoints: visible.opponentDeltaHalfPoints,
      yourTotalHalfPoints: visible.yourTotalHalfPoints,
      opponentTotalHalfPoints: visible.opponentTotalHalfPoints,
      winner: wireRelativeWinner(visible.winner)
    )
  }

  public static func matchFinished(
    state: MatchState,
    seat: PlayerSeat,
    yourRating: WireRatingChange? = nil
  ) -> MatchFinished? {
    guard case .finished(let outcome) = state.phase else {
      return nil
    }
    let isPlayerOne = seat == .playerOne
    let forfeitedBy: WireForfeitSide? = state.forfeitedBy.map { forfeitedSeat in
      forfeitedSeat == seat ? .you : .opponent
    }
    return MatchFinished(
      outcome: wireOutcome(outcome, for: seat),
      reason: wireEndReason(state.endReason ?? .completed),
      forfeitedBy: forfeitedBy,
      yourTotalHalfPoints: isPlayerOne ? state.p1HalfPoints : state.p2HalfPoints,
      opponentTotalHalfPoints: isPlayerOne ? state.p2HalfPoints : state.p1HalfPoints,
      yourRating: yourRating
    )
  }

  private static func wireOutcome(_ outcome: MatchOutcome, for seat: PlayerSeat) -> WireMatchOutcome
  {
    switch outcome {
    case .winner(let winner):
      winner == seat ? .youWon : .opponentWon
    case .draw:
      .draw
    }
  }

  private static func wireEndReason(_ reason: MatchEndReason) -> WireEndReason {
    switch reason {
    case .completed: .completed
    case .forfeitQuit: .forfeitQuit
    case .forfeitMissedTurns: .forfeitMissedTurns
    case .doubleForfeit: .doubleForfeit
    }
  }

  private static func wireRelativeWinner(_ winner: RelativeWinner) -> WireRelativeWinner {
    switch winner {
    case .you: .you
    case .opponent: .opponent
    case .none: .none
    }
  }
}

public enum JoinQueueValidationResult: Equatable, Hashable, Sendable {
  case valid(CategoryBaseProfile, CandidateLook)
  case incompleteBases
  case invalidLook(unknownParts: [String: String])
}

public enum JoinQueueValidator {
  public static func validate(_ join: JoinQueue) -> JoinQueueValidationResult {
    let hasAllCategories = TopicCategory.allCases.allSatisfy { join.bases[$0] != nil }
    guard hasAllCategories else {
      return .incompleteBases
    }

    let unknown = join.look.unknownParts
    if !unknown.isEmpty {
      let mapped = Dictionary(
        uniqueKeysWithValues: unknown.map { ($0.key.rawValue, $0.value) }
      )
      return .invalidLook(unknownParts: mapped)
    }

    return .valid(CategoryBaseProfile(bases: join.bases), join.look)
  }
}
