import Foundation
import GameCore
internal import GameWire

/// Reconstructs `GameCore.PlayerVisibleMatchState` and `ClientMatchBoard` losslessly from
/// wire setup, progress, snapshot history, and incremental turn/finish events.
internal struct WireStateAssembler: Sendable {
  private var setup: WireMatchSetup?
  private var currentBoard: ClientMatchBoard?
  private var opponentConnected: Bool = true

  internal init() {}

  internal var board: ClientMatchBoard? {
    currentBoard
  }

  internal mutating func reset() {
    setup = nil
    currentBoard = nil
    opponentConnected = true
  }

  internal mutating func assemble(
    setup: WireMatchSetup,
    progress: WireMatchProgress,
    history: [WireTurnResult],
    receivedAt: ContinuousClock.Instant
  ) -> ClientMatchBoard {
    self.setup = setup
    self.opponentConnected = true
    let assembledHistory = history.map {
      Self.visibleTurnResolution(from: $0, schedule: setup.schedule)
    }
    let visible = Self.visibleState(
      setup: setup,
      progress: progress,
      history: assembledHistory
    )
    let deadline = progress.timer.map {
      TurnDeadlineAnchor.anchor(timer: $0, receivedAt: receivedAt)
    }
    let clientStage: ClientMatchStage =
      if let wireStage = setup.stage {
        ClientMatchStage(
          host: {
            switch wireStage.host {
            case .you: return .you
            case .opponent: return .opponent
            case .unknown: return nil
            }
          }(),
          activeThemeId: wireStage.activeThemeId,
          activeLightingId: wireStage.activeLightingId,
          activeChromeId: wireStage.activeChromeId ?? StageCatalog.fineCottonChromeId,
          activePinwheelId: wireStage.activePinwheelId ?? StageCatalog.classicVellumPinwheelId,
          yourPodiumId: wireStage.yourPodiumId,
          opponentPodiumId: wireStage.opponentPodiumId
        )
      } else {
        ClientMatchStage(host: nil)
      }
    let board = ClientMatchBoard(
      visibleState: visible,
      rules: setup.rules.ruleSet,
      opponentLook: setup.opponentLook,
      yourUsername: setup.yourUsername,
      opponentUsername: setup.opponentUsername,
      opponentUserId: setup.opponentUserId,
      deadline: deadline,
      opponentConnected: opponentConnected,
      opponentHasLocked: progress.opponentHasLocked,
      stage: clientStage,
      opponentIsComputer: setup.opponentIsComputer ?? false,
      opponentComputerDifficulty: setup.opponentComputerDifficulty?.coreDifficulty,
      series: setup.series.map(ClientRematchSeries.init(wire:)),
      opponentReportCard: setup.opponentReportCard?.coreReportCard,
      opponentStageLook: setup.opponentStageLook,
      electionBanner: setup.electionBanner.map(ClientMatchElectionBanner.init(wire:))
    )
    self.currentBoard = board
    return board
  }

  internal mutating func apply(
    turnResolved: TurnResolved,
    receivedAt: ContinuousClock.Instant
  ) -> (VisibleTurnResolution, ClientMatchBoard)? {
    guard let setup, let existing = currentBoard else { return nil }
    let resolution = Self.visibleTurnResolution(
      from: turnResolved.result,
      schedule: setup.schedule
    )
    var updatedHistory = existing.visibleState.history
    if let existingIndex = updatedHistory.firstIndex(where: { $0.turnIndex == resolution.turnIndex }
    ) {
      updatedHistory[existingIndex] = resolution
    } else {
      updatedHistory.append(resolution)
    }
    let visible = Self.visibleState(
      setup: setup,
      progress: turnResolved.progress,
      history: updatedHistory
    )
    let deadline = turnResolved.progress.timer.map {
      TurnDeadlineAnchor.anchor(timer: $0, receivedAt: receivedAt)
    }
    let board = ClientMatchBoard(
      visibleState: visible,
      rules: setup.rules.ruleSet,
      opponentLook: setup.opponentLook,
      yourUsername: setup.yourUsername,
      opponentUsername: setup.opponentUsername,
      opponentUserId: setup.opponentUserId,
      deadline: deadline,
      opponentConnected: opponentConnected,
      opponentHasLocked: turnResolved.progress.opponentHasLocked,
      stage: existing.stage,
      opponentIsComputer: existing.opponentIsComputer,
      opponentComputerDifficulty: existing.opponentComputerDifficulty,
      series: existing.series,
      opponentReportCard: existing.opponentReportCard,
      opponentStageLook: existing.opponentStageLook,
      electionBanner: existing.electionBanner
    )
    self.currentBoard = board
    return (resolution, board)
  }

  internal mutating func apply(matchFinished: MatchFinished) -> ClientMatchBoard? {
    guard let existing = currentBoard else { return nil }
    guard let visibleOutcome = ClientMatchOutcome(wire: matchFinished.outcome).visibleOutcome else {
      return nil
    }
    let state = existing.visibleState
    // Match GameCore.MatchState.currentCategory for finished matches: last resolved turn's category,
    // or turn 0's category if the match ended before any turn resolved.
    let finishedCategory =
      state.history.last?.category ?? state.schedule.category(forTurn: 0, isSuddenDeath: false)
    let visible = PlayerVisibleMatchState(
      myBase: state.myBases.base(for: finishedCategory),
      opponentBase: state.opponentBases.base(for: finishedCategory),
      myBases: state.myBases,
      opponentBases: state.opponentBases,
      myAnchor: state.myAnchor,
      opponentAnchor: state.opponentAnchor,
      myAvailableOptions: state.myAvailableOptions,
      opponentAvailableOptions: state.opponentAvailableOptions,
      currentCategory: finishedCategory,
      schedule: state.schedule,
      myHalfPoints: matchFinished.yourTotalHalfPoints,
      opponentHalfPoints: matchFinished.opponentTotalHalfPoints,
      phase: .finished(visibleOutcome),
      currentPrompt: nil,
      myPendingMove: nil,
      opponentHasSubmitted: false,
      history: state.history,
      myConsecutiveMisses: state.myConsecutiveMisses,
      opponentConsecutiveMisses: state.opponentConsecutiveMisses,
      myConsecutiveAutoPicks: state.myConsecutiveAutoPicks,
      opponentConsecutiveAutoPicks: state.opponentConsecutiveAutoPicks,
      myFastForwardActive: state.myFastForwardActive,
      opponentFastForwardActive: state.opponentFastForwardActive,
      targetHalfPoints: state.targetHalfPoints,
      endReason: MatchEndReason(wire: matchFinished.reason),
      myPartyId: state.myPartyId,
      opponentPartyId: state.opponentPartyId,
      myPartyBase: state.myPartyBases?.base(for: finishedCategory) ?? state.myPartyBase,
      opponentPartyBase: state.opponentPartyBases?.base(for: finishedCategory)
        ?? state.opponentPartyBase,
      myPartyBases: state.myPartyBases,
      opponentPartyBases: state.opponentPartyBases
    )
    let board = ClientMatchBoard(
      visibleState: visible,
      rules: existing.rules,
      opponentLook: existing.opponentLook,
      yourUsername: existing.yourUsername,
      opponentUsername: existing.opponentUsername,
      opponentUserId: existing.opponentUserId,
      deadline: nil,
      opponentConnected: opponentConnected,
      opponentHasLocked: false,
      stage: existing.stage,
      opponentIsComputer: matchFinished.opponentIsComputer ?? existing.opponentIsComputer,
      opponentComputerDifficulty: existing.opponentComputerDifficulty,
      series: matchFinished.series.map(ClientRematchSeries.init(wire:)) ?? existing.series,
      opponentReportCard: existing.opponentReportCard,
      opponentStageLook: existing.opponentStageLook,
      electionBanner: existing.electionBanner
    )
    self.currentBoard = board
    return board
  }

  internal mutating func applyOpponentLocked() -> ClientMatchBoard? {
    guard let existing = currentBoard else { return nil }
    let state = existing.visibleState
    let visible = PlayerVisibleMatchState(
      myBase: state.myBase,
      opponentBase: state.opponentBase,
      myBases: state.myBases,
      opponentBases: state.opponentBases,
      myAnchor: state.myAnchor,
      opponentAnchor: state.opponentAnchor,
      myAvailableOptions: state.myAvailableOptions,
      opponentAvailableOptions: state.opponentAvailableOptions,
      currentCategory: state.currentCategory,
      schedule: state.schedule,
      myHalfPoints: state.myHalfPoints,
      opponentHalfPoints: state.opponentHalfPoints,
      phase: state.phase,
      currentPrompt: state.currentPrompt,
      myPendingMove: state.myPendingMove,
      opponentHasSubmitted: true,
      history: state.history,
      myConsecutiveMisses: state.myConsecutiveMisses,
      opponentConsecutiveMisses: state.opponentConsecutiveMisses,
      myConsecutiveAutoPicks: state.myConsecutiveAutoPicks,
      opponentConsecutiveAutoPicks: state.opponentConsecutiveAutoPicks,
      myFastForwardActive: state.myFastForwardActive,
      opponentFastForwardActive: state.opponentFastForwardActive,
      targetHalfPoints: state.targetHalfPoints,
      endReason: state.endReason,
      myPartyId: state.myPartyId,
      opponentPartyId: state.opponentPartyId,
      myPartyBase: state.myPartyBase,
      opponentPartyBase: state.opponentPartyBase,
      myPartyBases: state.myPartyBases,
      opponentPartyBases: state.opponentPartyBases
    )
    let board = ClientMatchBoard(
      visibleState: visible,
      rules: existing.rules,
      opponentLook: existing.opponentLook,
      yourUsername: existing.yourUsername,
      opponentUsername: existing.opponentUsername,
      opponentUserId: existing.opponentUserId,
      deadline: existing.deadline,
      opponentConnected: opponentConnected,
      opponentHasLocked: true,
      stage: existing.stage,
      opponentIsComputer: existing.opponentIsComputer,
      opponentComputerDifficulty: existing.opponentComputerDifficulty,
      series: existing.series,
      opponentReportCard: existing.opponentReportCard,
      opponentStageLook: existing.opponentStageLook,
      electionBanner: existing.electionBanner
    )
    self.currentBoard = board
    return board
  }

  internal mutating func applyMoveAccepted(ideology: Ideology) -> ClientMatchBoard? {
    guard let existing = currentBoard else { return nil }
    let state = existing.visibleState
    let visible = PlayerVisibleMatchState(
      myBase: state.myBase,
      opponentBase: state.opponentBase,
      myBases: state.myBases,
      opponentBases: state.opponentBases,
      myAnchor: state.myAnchor,
      opponentAnchor: state.opponentAnchor,
      myAvailableOptions: state.myAvailableOptions,
      opponentAvailableOptions: state.opponentAvailableOptions,
      currentCategory: state.currentCategory,
      schedule: state.schedule,
      myHalfPoints: state.myHalfPoints,
      opponentHalfPoints: state.opponentHalfPoints,
      phase: state.phase,
      currentPrompt: state.currentPrompt,
      myPendingMove: ideology,
      opponentHasSubmitted: state.opponentHasSubmitted,
      history: state.history,
      myConsecutiveMisses: state.myConsecutiveMisses,
      opponentConsecutiveMisses: state.opponentConsecutiveMisses,
      myConsecutiveAutoPicks: state.myConsecutiveAutoPicks,
      opponentConsecutiveAutoPicks: state.opponentConsecutiveAutoPicks,
      myFastForwardActive: state.myFastForwardActive,
      opponentFastForwardActive: state.opponentFastForwardActive,
      targetHalfPoints: state.targetHalfPoints,
      endReason: state.endReason,
      myPartyId: state.myPartyId,
      opponentPartyId: state.opponentPartyId,
      myPartyBase: state.myPartyBase,
      opponentPartyBase: state.opponentPartyBase,
      myPartyBases: state.myPartyBases,
      opponentPartyBases: state.opponentPartyBases
    )
    let board = ClientMatchBoard(
      visibleState: visible,
      rules: existing.rules,
      opponentLook: existing.opponentLook,
      yourUsername: existing.yourUsername,
      opponentUsername: existing.opponentUsername,
      opponentUserId: existing.opponentUserId,
      deadline: existing.deadline,
      opponentConnected: opponentConnected,
      opponentHasLocked: existing.opponentHasLocked,
      stage: existing.stage,
      opponentIsComputer: existing.opponentIsComputer,
      opponentComputerDifficulty: existing.opponentComputerDifficulty,
      series: existing.series,
      opponentReportCard: existing.opponentReportCard,
      opponentStageLook: existing.opponentStageLook,
      electionBanner: existing.electionBanner
    )
    self.currentBoard = board
    return board
  }

  internal mutating func applyOpponentPresence(isConnected: Bool) -> ClientMatchBoard? {
    opponentConnected = isConnected
    guard let existing = currentBoard else { return nil }
    let board = ClientMatchBoard(
      visibleState: existing.visibleState,
      rules: existing.rules,
      opponentLook: existing.opponentLook,
      yourUsername: existing.yourUsername,
      opponentUsername: existing.opponentUsername,
      opponentUserId: existing.opponentUserId,
      deadline: existing.deadline,
      opponentConnected: isConnected,
      opponentHasLocked: existing.opponentHasLocked,
      stage: existing.stage,
      opponentIsComputer: existing.opponentIsComputer,
      opponentComputerDifficulty: existing.opponentComputerDifficulty,
      series: existing.series,
      opponentReportCard: existing.opponentReportCard,
      opponentStageLook: existing.opponentStageLook,
      electionBanner: existing.electionBanner
    )
    self.currentBoard = board
    return board
  }

  // MARK: - Pure Conversion Helpers

  internal static func visibleState(
    setup: WireMatchSetup,
    progress: WireMatchProgress,
    history: [VisibleTurnResolution]
  ) -> PlayerVisibleMatchState {
    let myBases = CategoryBaseProfile(bases: setup.yourBases)
    let opponentBases = CategoryBaseProfile(bases: setup.opponentBases)
    let myPartyBases = setup.yourPartyBases.map { CategoryBaseProfile(bases: $0) }
    let opponentPartyBases = setup.opponentPartyBases.map { CategoryBaseProfile(bases: $0) }
    let phase: VisibleMatchPhase
    let endReason: MatchEndReason?

    switch progress.phase {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      phase = .awaitingMoves(turnIndex: turnIndex, isSuddenDeath: isSuddenDeath)
      endReason = nil
    case .finished(let outcome, let reason):
      if let mapped = ClientMatchOutcome(wire: outcome).visibleOutcome {
        phase = .finished(mapped)
      } else {
        phase = .awaitingMoves(turnIndex: history.count, isSuddenDeath: false)
      }
      endReason = MatchEndReason(wire: reason)
    case .unknown:
      phase = .awaitingMoves(turnIndex: 0, isSuddenDeath: false)
      endReason = nil
    }

    let currentPrompt = resolvePrompt(id: progress.currentPromptId, in: setup.schedule)

    return PlayerVisibleMatchState(
      myBase: myBases.base(for: progress.currentCategory),
      opponentBase: opponentBases.base(for: progress.currentCategory),
      myBases: myBases,
      opponentBases: opponentBases,
      myAnchor: progress.yourAnchor,
      opponentAnchor: progress.opponentAnchor,
      myAvailableOptions: progress.yourOptions,
      opponentAvailableOptions: progress.opponentOptions,
      currentCategory: progress.currentCategory,
      schedule: setup.schedule,
      myHalfPoints: progress.yourTotalHalfPoints,
      opponentHalfPoints: progress.opponentTotalHalfPoints,
      phase: phase,
      currentPrompt: currentPrompt,
      myPendingMove: progress.yourPendingMove,
      opponentHasSubmitted: progress.opponentHasLocked,
      history: history,
      myConsecutiveMisses: progress.yourConsecutiveMisses,
      opponentConsecutiveMisses: progress.opponentConsecutiveMisses,
      myConsecutiveAutoPicks: progress.yourConsecutiveAutoPicks ?? 0,
      opponentConsecutiveAutoPicks: progress.opponentConsecutiveAutoPicks ?? 0,
      myFastForwardActive: progress.yourFastForwardActive ?? false,
      opponentFastForwardActive: progress.opponentFastForwardActive ?? false,
      targetHalfPoints: setup.rules.targetHalfPoints,
      endReason: endReason,
      myPartyId: setup.yourPartyId,
      opponentPartyId: setup.opponentPartyId,
      myPartyBase: myPartyBases?.base(for: progress.currentCategory),
      opponentPartyBase: opponentPartyBases?.base(for: progress.currentCategory),
      myPartyBases: myPartyBases,
      opponentPartyBases: opponentPartyBases
    )
  }

  internal static func visibleTurnResolution(
    from wire: WireTurnResult,
    schedule: TopicSchedule
  ) -> VisibleTurnResolution {
    VisibleTurnResolution(
      turnIndex: wire.turnIndex,
      isSuddenDeath: wire.isSuddenDeath,
      category: wire.category,
      prompt: resolvePrompt(id: wire.promptId, in: schedule),
      yourBase: wire.yourBase,
      opponentBase: wire.opponentBase,
      yourPartyBase: wire.yourPartyBase,
      opponentPartyBase: wire.opponentPartyBase,
      yourMove: wire.yourMove,
      opponentMove: wire.opponentMove,
      yourAnchorAfter: wire.yourAnchorAfter,
      opponentAnchorAfter: wire.opponentAnchorAfter,
      yourDeltaHalfPoints: wire.yourDeltaHalfPoints,
      opponentDeltaHalfPoints: wire.opponentDeltaHalfPoints,
      yourTotalHalfPoints: wire.yourTotalHalfPoints,
      opponentTotalHalfPoints: wire.opponentTotalHalfPoints,
      yourMoveWasAutoPick: wire.yourMoveWasAutoPick ?? false,
      opponentMoveWasAutoPick: wire.opponentMoveWasAutoPick ?? false,
      yourMoveWasFlipFlop: wire.yourMoveWasFlipFlop ?? false,
      opponentMoveWasFlipFlop: wire.opponentMoveWasFlipFlop ?? false,
      resolutionKind: wire.resolutionKind
    )
  }

  private static func resolvePrompt(id: String?, in schedule: TopicSchedule) -> DebatePrompt? {
    guard let id else { return nil }
    if let match = schedule.allStandardPrompts.first(where: { $0.id == id }) {
      return match
    }
    if let match = schedule.suddenDeathPrompts.first(where: { $0.id == id }) {
      return match
    }
    return DebatePrompts.all.first(where: { $0.id == id })
  }
}
