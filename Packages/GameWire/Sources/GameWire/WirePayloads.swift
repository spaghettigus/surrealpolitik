import Foundation
import GameCore

public struct WireRules: Codable, Hashable, Sendable {
  public let version: Int
  public let categoriesPerMatch: Int
  public let questionsPerCategory: Int
  public let standardTurns: Int
  public let maxSuddenDeathTurns: Int
  public let baseWinHalfPoints: Int
  public let adjacentWinHalfPoints: Int
  public let farWinHalfPoints: Int
  public let missedTurnOpponentHalfPoints: Int
  public let samePickHalfPoints: Int
  public let turnTimeLimitMs: Int?
  public let forfeitAfterConsecutiveMisses: Int?
  public let enforceDialWindow: Bool
  public let targetHalfPoints: Int?
  public let autoPickOnTimeout: Bool?
  public let fastForwardAutoPickThreshold: Int?
  public let useDualPartyScoring: Bool?
  public let unalignedWinHalfPoints: Int?
  public let personalMatchBonusHalfPoints: Int?
  public let partyMatchBonusHalfPoints: Int?
  public let useHorseshoeRules: Bool?
  public let usePollTugOfWar: Bool?
  public let startingPollHalfPoints: Int?
  public let personalBetrayalPenaltyHalfPoints: Int?
  public let partyBetrayalPenaltyHalfPoints: Int?
  public let allowFlipFlop: Bool?
  public let flipFlopPenaltyHalfPoints: Int?
  public let minWinHalfPoints: Int?
  public let mirrorAuthenticWinHalfPoints: Int?

  public init(
    version: Int,
    categoriesPerMatch: Int,
    questionsPerCategory: Int,
    standardTurns: Int,
    maxSuddenDeathTurns: Int,
    baseWinHalfPoints: Int,
    adjacentWinHalfPoints: Int,
    farWinHalfPoints: Int,
    missedTurnOpponentHalfPoints: Int,
    samePickHalfPoints: Int,
    turnTimeLimitMs: Int?,
    forfeitAfterConsecutiveMisses: Int?,
    enforceDialWindow: Bool,
    targetHalfPoints: Int? = nil,
    autoPickOnTimeout: Bool? = nil,
    fastForwardAutoPickThreshold: Int? = nil,
    useDualPartyScoring: Bool? = nil,
    unalignedWinHalfPoints: Int? = nil,
    personalMatchBonusHalfPoints: Int? = nil,
    partyMatchBonusHalfPoints: Int? = nil,
    useHorseshoeRules: Bool? = nil,
    usePollTugOfWar: Bool? = nil,
    startingPollHalfPoints: Int? = nil,
    personalBetrayalPenaltyHalfPoints: Int? = nil,
    partyBetrayalPenaltyHalfPoints: Int? = nil,
    allowFlipFlop: Bool? = nil,
    flipFlopPenaltyHalfPoints: Int? = nil,
    minWinHalfPoints: Int? = nil,
    mirrorAuthenticWinHalfPoints: Int? = nil
  ) {
    self.version = version
    self.categoriesPerMatch = categoriesPerMatch
    self.questionsPerCategory = questionsPerCategory
    self.standardTurns = standardTurns
    self.maxSuddenDeathTurns = maxSuddenDeathTurns
    self.baseWinHalfPoints = baseWinHalfPoints
    self.adjacentWinHalfPoints = adjacentWinHalfPoints
    self.farWinHalfPoints = farWinHalfPoints
    self.missedTurnOpponentHalfPoints = missedTurnOpponentHalfPoints
    self.samePickHalfPoints = samePickHalfPoints
    self.turnTimeLimitMs = turnTimeLimitMs
    self.forfeitAfterConsecutiveMisses = forfeitAfterConsecutiveMisses
    self.enforceDialWindow = enforceDialWindow
    self.targetHalfPoints = targetHalfPoints
    self.autoPickOnTimeout = autoPickOnTimeout
    self.fastForwardAutoPickThreshold = fastForwardAutoPickThreshold
    self.useDualPartyScoring = useDualPartyScoring
    self.unalignedWinHalfPoints = unalignedWinHalfPoints
    self.personalMatchBonusHalfPoints = personalMatchBonusHalfPoints
    self.partyMatchBonusHalfPoints = partyMatchBonusHalfPoints
    self.useHorseshoeRules = useHorseshoeRules
    self.usePollTugOfWar = usePollTugOfWar
    self.startingPollHalfPoints = startingPollHalfPoints
    self.personalBetrayalPenaltyHalfPoints = personalBetrayalPenaltyHalfPoints
    self.partyBetrayalPenaltyHalfPoints = partyBetrayalPenaltyHalfPoints
    self.allowFlipFlop = allowFlipFlop
    self.flipFlopPenaltyHalfPoints = flipFlopPenaltyHalfPoints
    self.minWinHalfPoints = minWinHalfPoints
    self.mirrorAuthenticWinHalfPoints = mirrorAuthenticWinHalfPoints
  }

  public init(from rules: RuleSet) {
    let includeV6Fields = rules.version >= 6 || rules.useHorseshoeRules || rules.usePollTugOfWar
    self.init(
      version: rules.version,
      categoriesPerMatch: rules.categoriesPerMatch,
      questionsPerCategory: rules.questionsPerCategory,
      standardTurns: rules.standardTurns,
      maxSuddenDeathTurns: rules.maxSuddenDeathTurns,
      baseWinHalfPoints: rules.baseWinHalfPoints,
      adjacentWinHalfPoints: rules.adjacentWinHalfPoints,
      farWinHalfPoints: rules.farWinHalfPoints,
      missedTurnOpponentHalfPoints: rules.missedTurnOpponentHalfPoints,
      samePickHalfPoints: rules.samePickHalfPoints,
      turnTimeLimitMs: rules.turnTimeLimitMilliseconds,
      forfeitAfterConsecutiveMisses: rules.forfeitAfterConsecutiveMisses,
      enforceDialWindow: rules.enforceDialWindow,
      targetHalfPoints: rules.targetHalfPoints,
      autoPickOnTimeout: rules.autoPickOnTimeout ? true : nil,
      fastForwardAutoPickThreshold: rules.fastForwardAutoPickThreshold,
      useDualPartyScoring: rules.version >= 5
        ? rules.useDualPartyScoring : (rules.useDualPartyScoring ? true : nil),
      unalignedWinHalfPoints: rules.useDualPartyScoring ? rules.unalignedWinHalfPoints : nil,
      personalMatchBonusHalfPoints: rules.useDualPartyScoring
        ? rules.personalMatchBonusHalfPoints : nil,
      partyMatchBonusHalfPoints: rules.useDualPartyScoring ? rules.partyMatchBonusHalfPoints : nil,
      useHorseshoeRules: includeV6Fields ? rules.useHorseshoeRules : nil,
      usePollTugOfWar: includeV6Fields ? rules.usePollTugOfWar : nil,
      startingPollHalfPoints: includeV6Fields ? rules.startingPollHalfPoints : nil,
      personalBetrayalPenaltyHalfPoints: includeV6Fields
        ? rules.personalBetrayalPenaltyHalfPoints : nil,
      partyBetrayalPenaltyHalfPoints: includeV6Fields
        ? rules.partyBetrayalPenaltyHalfPoints : nil,
      allowFlipFlop: includeV6Fields ? rules.allowFlipFlop : nil,
      flipFlopPenaltyHalfPoints: includeV6Fields ? rules.flipFlopPenaltyHalfPoints : nil,
      minWinHalfPoints: includeV6Fields ? rules.minWinHalfPoints : nil,
      mirrorAuthenticWinHalfPoints: includeV6Fields ? rules.mirrorAuthenticWinHalfPoints : nil
    )
  }

  public var ruleSet: RuleSet {
    RuleSet(
      version: version,
      categoriesPerMatch: categoriesPerMatch,
      questionsPerCategory: questionsPerCategory,
      standardTurns: standardTurns,
      maxSuddenDeathTurns: maxSuddenDeathTurns,
      baseWinHalfPoints: baseWinHalfPoints,
      adjacentWinHalfPoints: adjacentWinHalfPoints,
      farWinHalfPoints: farWinHalfPoints,
      missedTurnOpponentHalfPoints: missedTurnOpponentHalfPoints,
      samePickHalfPoints: samePickHalfPoints,
      turnTimeLimitMilliseconds: turnTimeLimitMs,
      enforceDialWindow: enforceDialWindow,
      forfeitAfterConsecutiveMisses: forfeitAfterConsecutiveMisses,
      targetHalfPoints: targetHalfPoints,
      autoPickOnTimeout: autoPickOnTimeout ?? false,
      fastForwardAutoPickThreshold: fastForwardAutoPickThreshold,
      useDualPartyScoring: useDualPartyScoring ?? (version >= 5),
      unalignedWinHalfPoints: unalignedWinHalfPoints ?? 2,
      personalMatchBonusHalfPoints: personalMatchBonusHalfPoints ?? 2,
      partyMatchBonusHalfPoints: partyMatchBonusHalfPoints ?? 2,
      useHorseshoeRules: useHorseshoeRules,
      usePollTugOfWar: usePollTugOfWar,
      startingPollHalfPoints: startingPollHalfPoints,
      personalBetrayalPenaltyHalfPoints: personalBetrayalPenaltyHalfPoints,
      partyBetrayalPenaltyHalfPoints: partyBetrayalPenaltyHalfPoints,
      allowFlipFlop: allowFlipFlop,
      flipFlopPenaltyHalfPoints: flipFlopPenaltyHalfPoints,
      minWinHalfPoints: minWinHalfPoints ?? 2,
      mirrorAuthenticWinHalfPoints: mirrorAuthenticWinHalfPoints
    )
  }
}

public struct WireTurnTimer: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let opensInMs: Int
  public let remainingMs: Int
  public let limitMs: Int

  public init(turnIndex: Int, opensInMs: Int, remainingMs: Int, limitMs: Int) {
    self.turnIndex = turnIndex
    self.opensInMs = opensInMs
    self.remainingMs = remainingMs
    self.limitMs = limitMs
  }
}

public struct WireMatchStage: Codable, Hashable, Sendable {
  public let host: WireStageHost
  public let activeThemeId: String
  public let activeLightingId: String
  public let activeChromeId: String?
  public let activePinwheelId: String?
  public let yourPodiumId: String
  public let opponentPodiumId: String

  public init(
    host: WireStageHost = .you,
    activeThemeId: String,
    activeLightingId: String,
    activeChromeId: String? = nil,
    activePinwheelId: String? = nil,
    yourPodiumId: String,
    opponentPodiumId: String
  ) {
    self.host = host
    self.activeThemeId = activeThemeId
    self.activeLightingId = activeLightingId
    self.activeChromeId = activeChromeId
    self.activePinwheelId = activePinwheelId
    self.yourPodiumId = yourPodiumId
    self.opponentPodiumId = opponentPodiumId
  }
}

public struct WireComputerStakeOption: Codable, Hashable, Sendable {
  public let difficulty: WireComputerDifficulty
  public let winDelta: Int
  public let lossDelta: Int

  public init(difficulty: WireComputerDifficulty, winDelta: Int, lossDelta: Int) {
    self.difficulty = difficulty
    self.winDelta = winDelta
    self.lossDelta = lossDelta
  }
}

public struct WireComputerOffer: Codable, Hashable, Sendable {
  public let options: [WireComputerStakeOption]
  public let isCapped: Bool
  public let seasonNetGain: Int
  public let seasonCap: Int

  public init(
    options: [WireComputerStakeOption],
    isCapped: Bool,
    seasonNetGain: Int,
    seasonCap: Int
  ) {
    self.options = options
    self.isCapped = isCapped
    self.seasonNetGain = seasonNetGain
    self.seasonCap = seasonCap
  }
}

public struct WireRematchSeries: Codable, Hashable, Sendable {
  public let seriesId: String
  public let stage: WireRematchStage
  public let gameNumber: Int
  public let stakesMultiplier: Int
  public let yourWins: Int
  public let opponentWins: Int
  public let draws: Int
  public let nextAvailableStage: WireRematchStage?

  public init(
    seriesId: String,
    stage: WireRematchStage,
    gameNumber: Int,
    stakesMultiplier: Int,
    yourWins: Int,
    opponentWins: Int,
    draws: Int,
    nextAvailableStage: WireRematchStage? = nil
  ) {
    self.seriesId = seriesId
    self.stage = stage
    self.gameNumber = gameNumber
    self.stakesMultiplier = stakesMultiplier
    self.yourWins = yourWins
    self.opponentWins = opponentWins
    self.draws = draws
    self.nextAvailableStage = nextAvailableStage
  }

  public init(from visible: VisibleRematchSeries) {
    self.init(
      seriesId: visible.seriesId,
      stage: WireRematchStage(core: visible.stage),
      gameNumber: visible.gameNumber,
      stakesMultiplier: visible.stakesMultiplier,
      yourWins: visible.yourWins,
      opponentWins: visible.opponentWins,
      draws: visible.draws,
      nextAvailableStage: visible.nextAvailableStage.map(WireRematchStage.init(core:))
    )
  }

  public var visibleSeries: VisibleRematchSeries? {
    guard let coreStage = stage.coreStage else { return nil }
    return VisibleRematchSeries(
      seriesId: seriesId,
      stage: coreStage,
      gameNumber: gameNumber,
      stakesMultiplier: stakesMultiplier,
      yourWins: yourWins,
      opponentWins: opponentWins,
      draws: draws,
      nextAvailableStage: nextAvailableStage?.coreStage
    )
  }
}

public struct WireMatchSetup: Codable, Hashable, Sendable {
  public let rules: WireRules
  public let schedule: TopicSchedule
  public let yourLook: CandidateLook
  public let opponentLook: CandidateLook
  public let yourBases: [TopicCategory: Ideology]
  public let opponentBases: [TopicCategory: Ideology]
  public let yourUsername: String?
  public let opponentUsername: String?
  public let opponentUserId: UUID?
  public let stage: WireMatchStage?
  public let opponentIsComputer: Bool?
  public let opponentComputerDifficulty: WireComputerDifficulty?
  public let series: WireRematchSeries?
  public let opponentReportCard: WirePlayerReportCard?
  public let opponentStageLook: StageLook?
  public let yourPartyId: String?
  public let opponentPartyId: String?
  public let yourPartyBases: [TopicCategory: Ideology]?
  public let opponentPartyBases: [TopicCategory: Ideology]?
  public let electionBanner: WireMatchElectionBanner?

  public init(
    rules: WireRules,
    schedule: TopicSchedule,
    yourLook: CandidateLook,
    opponentLook: CandidateLook,
    yourBases: [TopicCategory: Ideology],
    opponentBases: [TopicCategory: Ideology],
    yourUsername: String? = nil,
    opponentUsername: String? = nil,
    opponentUserId: UUID? = nil,
    stage: WireMatchStage? = nil,
    opponentIsComputer: Bool? = nil,
    opponentComputerDifficulty: WireComputerDifficulty? = nil,
    series: WireRematchSeries? = nil,
    opponentReportCard: WirePlayerReportCard? = nil,
    opponentStageLook: StageLook? = nil,
    yourPartyId: String? = nil,
    opponentPartyId: String? = nil,
    yourPartyBases: [TopicCategory: Ideology]? = nil,
    opponentPartyBases: [TopicCategory: Ideology]? = nil,
    electionBanner: WireMatchElectionBanner? = nil
  ) {
    self.rules = rules
    self.schedule = schedule
    self.yourLook = yourLook
    self.opponentLook = opponentLook
    self.yourBases = yourBases
    self.opponentBases = opponentBases
    self.yourUsername = yourUsername
    self.opponentUsername = opponentUsername
    self.opponentUserId = opponentUserId
    self.stage = stage
    self.opponentIsComputer = opponentIsComputer
    self.opponentComputerDifficulty = opponentComputerDifficulty
    self.series = series
    self.opponentReportCard = opponentReportCard
    self.opponentStageLook = opponentStageLook
    self.yourPartyId = yourPartyId
    self.opponentPartyId = opponentPartyId
    self.yourPartyBases = yourPartyBases
    self.opponentPartyBases = opponentPartyBases
    self.electionBanner = electionBanner
  }
}

public struct WireMatchProgress: Codable, Hashable, Sendable {
  public let phase: WirePhase
  public let currentCategory: TopicCategory
  public let currentPromptId: String?
  public let yourAnchor: Ideology
  public let opponentAnchor: Ideology
  public let yourOptions: [Ideology]
  public let opponentOptions: [Ideology]
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let yourPendingMove: Ideology?
  public let opponentHasLocked: Bool
  public let yourConsecutiveMisses: Int
  public let opponentConsecutiveMisses: Int
  public let timer: WireTurnTimer?
  public let yourConsecutiveAutoPicks: Int?
  public let opponentConsecutiveAutoPicks: Int?
  public let yourFastForwardActive: Bool?
  public let opponentFastForwardActive: Bool?

  public init(
    phase: WirePhase,
    currentCategory: TopicCategory,
    currentPromptId: String?,
    yourAnchor: Ideology,
    opponentAnchor: Ideology,
    yourOptions: [Ideology],
    opponentOptions: [Ideology],
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    yourPendingMove: Ideology?,
    opponentHasLocked: Bool,
    yourConsecutiveMisses: Int,
    opponentConsecutiveMisses: Int,
    timer: WireTurnTimer?,
    yourConsecutiveAutoPicks: Int? = nil,
    opponentConsecutiveAutoPicks: Int? = nil,
    yourFastForwardActive: Bool? = nil,
    opponentFastForwardActive: Bool? = nil
  ) {
    self.phase = phase
    self.currentCategory = currentCategory
    self.currentPromptId = currentPromptId
    self.yourAnchor = yourAnchor
    self.opponentAnchor = opponentAnchor
    self.yourOptions = yourOptions
    self.opponentOptions = opponentOptions
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.yourPendingMove = yourPendingMove
    self.opponentHasLocked = opponentHasLocked
    self.yourConsecutiveMisses = yourConsecutiveMisses
    self.opponentConsecutiveMisses = opponentConsecutiveMisses
    self.timer = timer
    self.yourConsecutiveAutoPicks = yourConsecutiveAutoPicks
    self.opponentConsecutiveAutoPicks = opponentConsecutiveAutoPicks
    self.yourFastForwardActive = yourFastForwardActive
    self.opponentFastForwardActive = opponentFastForwardActive
  }
}

public struct WireTurnResult: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let isSuddenDeath: Bool
  public let category: TopicCategory
  public let promptId: String?
  public let yourBase: Ideology
  public let opponentBase: Ideology
  public let yourPartyBase: Ideology?
  public let opponentPartyBase: Ideology?
  public let yourMove: Ideology?
  public let opponentMove: Ideology?
  public let yourAnchorAfter: Ideology
  public let opponentAnchorAfter: Ideology
  public let yourDeltaHalfPoints: Int
  public let opponentDeltaHalfPoints: Int
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let winner: WireRelativeWinner
  public let yourMoveWasAutoPick: Bool?
  public let opponentMoveWasAutoPick: Bool?
  public let yourMoveWasFlipFlop: Bool?
  public let opponentMoveWasFlipFlop: Bool?
  public let resolutionKind: TurnResolutionKind?

  public init(
    turnIndex: Int,
    isSuddenDeath: Bool,
    category: TopicCategory,
    promptId: String?,
    yourBase: Ideology,
    opponentBase: Ideology,
    yourPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    yourMove: Ideology?,
    opponentMove: Ideology?,
    yourAnchorAfter: Ideology,
    opponentAnchorAfter: Ideology,
    yourDeltaHalfPoints: Int,
    opponentDeltaHalfPoints: Int,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    winner: WireRelativeWinner,
    yourMoveWasAutoPick: Bool? = nil,
    opponentMoveWasAutoPick: Bool? = nil,
    yourMoveWasFlipFlop: Bool? = nil,
    opponentMoveWasFlipFlop: Bool? = nil,
    resolutionKind: TurnResolutionKind? = nil
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.category = category
    self.promptId = promptId
    self.yourBase = yourBase
    self.opponentBase = opponentBase
    self.yourPartyBase = yourPartyBase
    self.opponentPartyBase = opponentPartyBase
    self.yourMove = yourMove
    self.opponentMove = opponentMove
    self.yourAnchorAfter = yourAnchorAfter
    self.opponentAnchorAfter = opponentAnchorAfter
    self.yourDeltaHalfPoints = yourDeltaHalfPoints
    self.opponentDeltaHalfPoints = opponentDeltaHalfPoints
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.winner = winner
    self.yourMoveWasAutoPick = yourMoveWasAutoPick
    self.opponentMoveWasAutoPick = opponentMoveWasAutoPick
    self.yourMoveWasFlipFlop = yourMoveWasFlipFlop
    self.opponentMoveWasFlipFlop = opponentMoveWasFlipFlop
    self.resolutionKind = resolutionKind
  }
}

// MARK: - Client Payloads

public struct JoinQueue: Codable, Hashable, Sendable {
  public let bases: [TopicCategory: Ideology]
  public let look: CandidateLook
  public let stageLook: StageLook?
  public let partyId: String?

  public init(
    bases: [TopicCategory: Ideology],
    look: CandidateLook,
    stageLook: StageLook? = nil,
    partyId: String? = nil
  ) {
    self.bases = bases
    self.look = look
    self.stageLook = stageLook
    self.partyId = partyId
  }
}

public struct SubmitMove: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let ideology: Ideology

  public init(turnIndex: Int, ideology: Ideology) {
    self.turnIndex = turnIndex
    self.ideology = ideology
  }
}

public struct AcceptComputerMatch: Codable, Hashable, Sendable {
  public let difficulty: WireComputerDifficulty

  public init(difficulty: WireComputerDifficulty) {
    self.difficulty = difficulty
  }
}

// MARK: - Server Payloads

public struct Hello: Codable, Hashable, Sendable {
  public let supportedProtocolVersions: [Int]
  public let hasActiveMatch: Bool

  public init(supportedProtocolVersions: [Int], hasActiveMatch: Bool) {
    self.supportedProtocolVersions = supportedProtocolVersions
    self.hasActiveMatch = hasActiveMatch
  }
}

public struct QueueStatus: Codable, Hashable, Sendable {
  public let waitedMs: Int
  public let ratingBracket: Int
  /// Why pairing is paused; absent while it is running.
  public let hold: WireQueueHoldReason?
  /// Offered after waiting long enough without a human match; absent before 30s or during season closing.
  public let computerOffer: WireComputerOffer?

  public init(
    waitedMs: Int,
    ratingBracket: Int,
    hold: WireQueueHoldReason? = nil,
    computerOffer: WireComputerOffer? = nil
  ) {
    self.waitedMs = waitedMs
    self.ratingBracket = ratingBracket
    self.hold = hold
    self.computerOffer = computerOffer
  }
}

public struct QueueLeft: Codable, Hashable, Sendable {
  public let reason: QueueLeftReason

  public init(reason: QueueLeftReason) {
    self.reason = reason
  }
}

public struct MatchFound: Codable, Hashable, Sendable {
  public let setup: WireMatchSetup
  public let progress: WireMatchProgress

  public init(setup: WireMatchSetup, progress: WireMatchProgress) {
    self.setup = setup
    self.progress = progress
  }
}

public struct MatchSnapshot: Codable, Hashable, Sendable {
  public let setup: WireMatchSetup
  public let progress: WireMatchProgress
  public let history: [WireTurnResult]

  public init(
    setup: WireMatchSetup,
    progress: WireMatchProgress,
    history: [WireTurnResult]
  ) {
    self.setup = setup
    self.progress = progress
    self.history = history
  }
}

public struct MoveAck: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let clientSeq: Int

  public init(turnIndex: Int, clientSeq: Int) {
    self.turnIndex = turnIndex
    self.clientSeq = clientSeq
  }
}

public struct MoveRejection: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let clientSeq: Int
  public let reason: MoveRejectionReason
  public let allowed: [Ideology]?

  public init(
    turnIndex: Int,
    clientSeq: Int,
    reason: MoveRejectionReason,
    allowed: [Ideology]? = nil
  ) {
    self.turnIndex = turnIndex
    self.clientSeq = clientSeq
    self.reason = reason
    self.allowed = allowed
  }
}

public struct TurnRef: Codable, Hashable, Sendable {
  public let turnIndex: Int

  public init(turnIndex: Int) {
    self.turnIndex = turnIndex
  }
}

public struct Presence: Codable, Hashable, Sendable {
  public let isConnected: Bool

  public init(isConnected: Bool) {
    self.isConnected = isConnected
  }
}

public struct TurnResolved: Codable, Hashable, Sendable {
  public let result: WireTurnResult
  public let progress: WireMatchProgress

  public init(result: WireTurnResult, progress: WireMatchProgress) {
    self.result = result
    self.progress = progress
  }
}

public struct WireRatingChange: Codable, Hashable, Sendable {
  public let before: Int
  public let after: Int

  public init(before: Int, after: Int) {
    self.before = before
    self.after = after
  }
}

public struct MatchFinished: Codable, Hashable, Sendable {
  public let outcome: WireMatchOutcome
  public let reason: WireEndReason
  public let forfeitedBy: WireForfeitSide?
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let yourRating: WireRatingChange?
  public let series: WireRematchSeries?
  public let rematchWindowMs: Int?
  public let opponentIsComputer: Bool?
  public let electionResult: WireMatchElectionResult?

  public init(
    outcome: WireMatchOutcome,
    reason: WireEndReason,
    forfeitedBy: WireForfeitSide?,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    yourRating: WireRatingChange? = nil,
    series: WireRematchSeries? = nil,
    rematchWindowMs: Int? = nil,
    opponentIsComputer: Bool? = nil,
    electionResult: WireMatchElectionResult? = nil
  ) {
    self.outcome = outcome
    self.reason = reason
    self.forfeitedBy = forfeitedBy
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.yourRating = yourRating
    self.series = series
    self.rematchWindowMs = rematchWindowMs
    self.opponentIsComputer = opponentIsComputer
    self.electionResult = electionResult
  }
}

public struct RematchOffer: Codable, Hashable, Sendable {
  public let seriesId: String
  public let nextStage: WireRematchStage
  public let stakesMultiplier: Int
  public let offeredByOpponent: Bool
  public let expiresInMs: Int

  public init(
    seriesId: String,
    nextStage: WireRematchStage,
    stakesMultiplier: Int,
    offeredByOpponent: Bool,
    expiresInMs: Int
  ) {
    self.seriesId = seriesId
    self.nextStage = nextStage
    self.stakesMultiplier = stakesMultiplier
    self.offeredByOpponent = offeredByOpponent
    self.expiresInMs = expiresInMs
  }
}

public struct RematchUnavailable: Codable, Hashable, Sendable {
  public let reason: WireRematchUnavailableReason

  public init(reason: WireRematchUnavailableReason) {
    self.reason = reason
  }
}

public struct WireError: Codable, Hashable, Sendable {
  public let code: WireErrorCode
  public let clientSeq: Int?
  public let unknownParts: [String: String]?
  public let retryAfterSeconds: Int?

  public init(
    code: WireErrorCode,
    clientSeq: Int? = nil,
    unknownParts: [String: String]? = nil,
    retryAfterSeconds: Int? = nil
  ) {
    self.code = code
    self.clientSeq = clientSeq
    self.unknownParts = unknownParts
    self.retryAfterSeconds = retryAfterSeconds
  }
}
