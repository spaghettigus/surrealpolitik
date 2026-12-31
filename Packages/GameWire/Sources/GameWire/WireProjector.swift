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
    opponentUsername: String? = nil,
    opponentUserId: UUID? = nil,
    stage: WireMatchStage? = nil,
    opponentIsComputer: Bool? = nil,
    opponentComputerDifficulty: WireComputerDifficulty? = nil,
    series: WireRematchSeries? = nil,
    opponentReportCard: WirePlayerReportCard? = nil,
    opponentStageLook: StageLook? = nil,
    electionBanner: WireMatchElectionBanner? = nil
  ) -> WireMatchSetup {
    let yourProfile = seat == .playerOne ? state.p1Bases : state.p2Bases
    let opponentProfile = seat == .playerOne ? state.p2Bases : state.p1Bases
    let yourPartyId = seat == .playerOne ? state.p1PartyId : state.p2PartyId
    let opponentPartyId = seat == .playerOne ? state.p2PartyId : state.p1PartyId
    let yourPartyProfile = seat == .playerOne ? state.p1PartyBases : state.p2PartyBases
    let opponentPartyProfile = seat == .playerOne ? state.p2PartyBases : state.p1PartyBases
    let sanitizedReportCard: WirePlayerReportCard? =
      if opponentIsComputer == true {
        nil
      } else if let card = opponentReportCard {
        WirePlayerReportCard(from: card.coreReportCard)
      } else {
        nil
      }
    return WireMatchSetup(
      rules: WireRules(from: state.rules),
      schedule: state.schedule,
      yourLook: yourLook,
      opponentLook: opponentLook,
      yourBases: prunedBases(yourProfile, for: state.schedule),
      opponentBases: prunedBases(opponentProfile, for: state.schedule),
      yourUsername: yourUsername,
      opponentUsername: opponentUsername,
      opponentUserId: opponentIsComputer == true ? nil : opponentUserId,
      stage: stage,
      opponentIsComputer: opponentIsComputer,
      opponentComputerDifficulty: opponentComputerDifficulty,
      series: series,
      opponentReportCard: sanitizedReportCard,
      opponentStageLook: opponentStageLook,
      yourPartyId: yourPartyId,
      opponentPartyId: opponentPartyId,
      yourPartyBases: yourPartyProfile.map { prunedBases($0, for: state.schedule) },
      opponentPartyBases: opponentPartyProfile.map { prunedBases($0, for: state.schedule) },
      electionBanner: electionBanner
    )
  }

  /// Projects the active player's own Stage & UI/UX presentation plus the opponent's personal podium.
  /// Every player sees 100% of their own equipped theater, lighting, UI chrome, and pinwheel finish
  /// while each candidate still stands behind their own podium.
  public static func stage(
    p1Stage: StageLook,
    p2Stage: StageLook,
    viewer: PlayerSeat
  ) -> WireMatchStage {
    let yourStage = viewer == .playerOne ? p1Stage : p2Stage
    let opponentStage = viewer == .playerOne ? p2Stage : p1Stage
    return WireMatchStage(
      host: .you,
      activeThemeId: yourStage.themeId,
      activeLightingId: yourStage.lightingId,
      activeChromeId: yourStage.chromeId,
      activePinwheelId: yourStage.pinwheelId,
      yourPodiumId: yourStage.podiumId,
      opponentPodiumId: opponentStage.podiumId
    )
  }

  /// Compatibility overload preserving call sites that still pass a historical `hostSeat`.
  /// Always projects the active viewer's own stage & UI presentation plus opponent's podium.
  public static func stage(
    hostSeat _: PlayerSeat,
    p1Stage: StageLook,
    p2Stage: StageLook,
    viewer: PlayerSeat
  ) -> WireMatchStage {
    stage(p1Stage: p1Stage, p2Stage: p2Stage, viewer: viewer)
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

    let includeAutoPickTelemetry = state.rules.autoPickOnTimeout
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
      timer: timer,
      yourConsecutiveAutoPicks: includeAutoPickTelemetry
        ? state.consecutiveAutoPicks(for: seat) : nil,
      opponentConsecutiveAutoPicks: includeAutoPickTelemetry
        ? state.consecutiveAutoPicks(for: seat.opponent) : nil,
      yourFastForwardActive: includeAutoPickTelemetry
        ? state.isFastForwardAutoPick(for: seat) : nil,
      opponentFastForwardActive: includeAutoPickTelemetry
        ? state.isFastForwardAutoPick(for: seat.opponent) : nil
    )
  }

  public static func turnResult(
    _ resolution: TurnResolution,
    for seat: PlayerSeat
  ) -> WireTurnResult {
    let visible = resolution.visible(for: seat)
    let wireResolutionKind: TurnResolutionKind? =
      switch visible.resolutionKind {
      case .convictionClash, .authenticMirror:
        visible.resolutionKind
      case .standardWin, .deadlock, .timeout:
        nil
      }
    return WireTurnResult(
      turnIndex: visible.turnIndex,
      isSuddenDeath: visible.isSuddenDeath,
      category: visible.category,
      promptId: visible.prompt?.id,
      yourBase: visible.yourBase,
      opponentBase: visible.opponentBase,
      yourPartyBase: visible.yourPartyBase,
      opponentPartyBase: visible.opponentPartyBase,
      yourMove: visible.yourMove,
      opponentMove: visible.opponentMove,
      yourAnchorAfter: visible.yourAnchorAfter,
      opponentAnchorAfter: visible.opponentAnchorAfter,
      yourDeltaHalfPoints: visible.yourDeltaHalfPoints,
      opponentDeltaHalfPoints: visible.opponentDeltaHalfPoints,
      yourTotalHalfPoints: visible.yourTotalHalfPoints,
      opponentTotalHalfPoints: visible.opponentTotalHalfPoints,
      winner: wireRelativeWinner(visible.winner),
      yourMoveWasAutoPick: visible.yourMoveWasAutoPick ? true : nil,
      opponentMoveWasAutoPick: visible.opponentMoveWasAutoPick ? true : nil,
      yourMoveWasFlipFlop: visible.yourMoveWasFlipFlop ? true : nil,
      opponentMoveWasFlipFlop: visible.opponentMoveWasFlipFlop ? true : nil,
      resolutionKind: wireResolutionKind
    )
  }

  public static func matchFinished(
    state: MatchState,
    seat: PlayerSeat,
    yourRating: WireRatingChange? = nil,
    series: WireRematchSeries? = nil,
    rematchWindowMs: Int? = nil,
    opponentIsComputer: Bool? = nil,
    electionResult: WireMatchElectionResult? = nil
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
      yourRating: yourRating,
      series: series,
      rematchWindowMs: rematchWindowMs,
      opponentIsComputer: opponentIsComputer,
      electionResult: electionResult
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
  case valid(CategoryBaseProfile, CandidateLook, StageLook, PoliticalParty)
  case incompleteBases
  case invalidLook(unknownParts: [String: String])
  case invalidParty
}

public enum JoinQueueValidator {
  public static func validate(_ join: JoinQueue) -> JoinQueueValidationResult {
    let hasAllCategories = TopicCategory.allCases.allSatisfy { join.bases[$0] != nil }
    guard hasAllCategories else {
      return .incompleteBases
    }

    let issues = join.look.validationIssues
    if !issues.isEmpty {
      return .invalidLook(unknownParts: issues)
    }

    let profile = CategoryBaseProfile(bases: join.bases)
    let party: PoliticalParty
    if let requestedId = join.partyId {
      guard let resolved = PoliticalPartyCatalog.strictResolve(partyId: requestedId, for: profile)
      else {
        return .invalidParty
      }
      party = resolved
    } else {
      party = PoliticalPartyCatalog.bestMatch(for: profile)
    }

    // Substitute free defaults for any unknown future stage IDs so newer clients are never
    // blocked from queuing on an older server, while preserving known Pass IDs for ownership checks.
    let stageLook = (join.stageLook ?? .standardBroadsheet).sanitizedForUnknownParts()
    return .valid(profile, join.look, stageLook, party)
  }
}

/// Validates custom friend challenges: all seven categories, a valid look, and ANY known
/// political party (friend matches allow trying any of the 8 parties for that round only without
/// changing the player's seasonal campaign affiliation).
public enum FriendChallengeRequestValidator {
  public static func validate(_ request: CreateFriendChallengeRequest) -> JoinQueueValidationResult
  {
    validateCustomMatch(
      bases: request.bases, look: request.look, stageLook: request.stageLook,
      partyId: request.partyId)
  }

  public static func validate(_ request: AcceptFriendChallengeRequest) -> JoinQueueValidationResult
  {
    validateCustomMatch(
      bases: request.bases, look: request.look, stageLook: request.stageLook,
      partyId: request.partyId)
  }

  private static func validateCustomMatch(
    bases: [TopicCategory: Ideology],
    look: CandidateLook,
    stageLook: StageLook?,
    partyId: String?
  ) -> JoinQueueValidationResult {
    let hasAllCategories = TopicCategory.allCases.allSatisfy { bases[$0] != nil }
    guard hasAllCategories else {
      return .incompleteBases
    }

    let issues = look.validationIssues
    if !issues.isEmpty {
      return .invalidLook(unknownParts: issues)
    }

    let profile = CategoryBaseProfile(bases: bases)
    let party: PoliticalParty
    if let requestedId = partyId {
      guard let resolved = PoliticalPartyCatalog.party(id: requestedId) else {
        return .invalidParty
      }
      party = resolved
    } else {
      party = PoliticalPartyCatalog.bestMatch(for: profile)
    }

    let sanitizedStage = (stageLook ?? .standardBroadsheet).sanitizedForUnknownParts()
    return .valid(profile, look, sanitizedStage, party)
  }
}
