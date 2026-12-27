import Foundation
import GameCore
import Observation

/// Active screen in the offline match flow.
public nonisolated enum MatchFlowScreen: Equatable, Sendable {
  case chooseBase
  case debate
  case result
}

/// Deterministic launch arguments for UI tests and multi-device screenshot capture.
public nonisolated struct MatchLaunchConfiguration: Equatable, Sendable {
  public let initialSeed: UInt64?
  public let initialStage: String?

  public init(initialSeed: UInt64? = nil, initialStage: String? = nil) {
    self.initialSeed = initialSeed
    self.initialStage = initialStage
  }

  public static func fromProcessArguments(
    _ arguments: [String] = ProcessInfo.processInfo.arguments
  ) -> MatchLaunchConfiguration {
    var seed: UInt64?
    var stage: String?

    var index = 0
    while index < arguments.count {
      let arg = arguments[index]
      if arg == "--surrealpolitik-seed", index + 1 < arguments.count {
        seed = UInt64(arguments[index + 1])
        index += 2
      } else if arg == "--surrealpolitik-stage", index + 1 < arguments.count {
        stage = arguments[index + 1]
        index += 2
      } else {
        index += 1
      }
    }

    return MatchLaunchConfiguration(initialSeed: seed, initialStage: stage)
  }
}

/// Exact integer half-point formatting at the UI boundary. Never uses `Double`.
public nonisolated enum HalfPointFormatter {
  public static func formatScore(_ halfPoints: Int) -> String {
    let isNegative = halfPoints < 0
    let magnitude = abs(halfPoints)
    let whole = magnitude / 2
    let decimal = magnitude.isMultiple(of: 2) ? 0 : 5
    return isNegative ? "-\(whole).\(decimal)" : "\(whole).\(decimal)"
  }

  public static func formatDelta(_ halfPoints: Int) -> String {
    if halfPoints == 0 {
      return "0"
    }
    let formatted = formatScore(abs(halfPoints))
    return halfPoints > 0 ? "+\(formatted)" : "-\(formatted)"
  }

  public static func formatMultiplier(halfPoints: Int) -> String {
    guard halfPoints > 0 else { return "0x" }
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "\(whole)x"
    }
    return "\(whole).5x"
  }
}

/// Drives the full offline playable match strictly through `GameCore`.
@MainActor
@Observable
public final class MatchFlowModel {
  public private(set) var screen: MatchFlowScreen = .chooseBase
  public private(set) var chosenBase: Ideology = .radical
  public private(set) var selectedStrategy: ComputerStrategy = .optimal
  public private(set) var matchState: MatchState?
  public private(set) var selectedIdeology: Ideology = .radical
  public private(set) var lastResolution: VisibleTurnResolution?
  public private(set) var playerLook: CandidateLook = .boarMagnate
  public private(set) var opponentLook: CandidateLook = .vultureSenator
  public private(set) var errorMessage: String?

  public private(set) var playerShoutCount: Int = 0
  public private(set) var opponentShoutCount: Int = 0
  public private(set) var ballotCastHapticCount: Int = 0
  public private(set) var matchCompleteHapticCount: Int = 0

  public let rules: RuleSet

  private let baseSeed: UInt64
  private var matchCounter: UInt64 = 0
  private var rng: SeededRandomNumberGenerator
  private var opponentRng: SeededRandomNumberGenerator

  public init(
    rules: RuleSet = .standardOffline,
    seed: UInt64 = 1924,
    launchConfiguration: MatchLaunchConfiguration? = nil
  ) {
    self.rules = rules
    let resolvedSeed = launchConfiguration?.initialSeed ?? seed
    self.baseSeed = resolvedSeed
    self.rng = SeededRandomNumberGenerator(seed: resolvedSeed)
    self.opponentRng = SeededRandomNumberGenerator(
      seed: Self.opponentSeed(from: resolvedSeed, matchIndex: 0)
    )

    if let stage = launchConfiguration?.initialStage {
      applyInitialStage(stage)
    }
  }

  // MARK: - Pure Projections

  /// The match as the local player sees it. Screen projections read this, not seat fields.
  public var visibleState: PlayerVisibleMatchState? {
    matchState?.visibleState(for: .playerOne)
  }

  public var turnLabel: String {
    if let resolution = lastResolution {
      return formatTurnLabel(
        turnIndex: resolution.turnIndex,
        isSuddenDeath: resolution.isSuddenDeath,
        rules: matchState?.rules ?? rules
      )
    }
    guard let state = visibleState else {
      return "TURN 1 OF \(rules.standardTurns)"
    }
    switch state.phase {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      return formatTurnLabel(
        turnIndex: turnIndex,
        isSuddenDeath: isSuddenDeath,
        rules: matchState?.rules ?? rules
      )
    case .finished:
      return "MATCH COMPLETE"
    }
  }

  public var completedTurnCount: Int {
    visibleState?.history.count ?? 0
  }

  public var totalStandardTurns: Int {
    matchState?.rules.standardTurns ?? rules.standardTurns
  }

  public var currentPrompt: DebatePrompt {
    if let prompt = lastResolution?.prompt {
      return prompt
    }
    if let prompt = visibleState?.currentPrompt {
      return prompt
    }
    if let prompt = visibleState?.history.last?.prompt {
      return prompt
    }
    return DebatePrompts.all[0]
  }

  public var playerScoreText: String {
    HalfPointFormatter.formatScore(visibleState?.myHalfPoints ?? 0)
  }

  public var opponentScoreText: String {
    HalfPointFormatter.formatScore(visibleState?.opponentHalfPoints ?? 0)
  }

  public var opponentBase: Ideology {
    visibleState?.opponentBase ?? .conservative
  }

  public var isRevealingTurn: Bool {
    lastResolution != nil
  }

  public var revealHeadline: String? {
    guard let resolution = lastResolution else { return nil }
    if resolution.yourDeltaHalfPoints > 0 {
      return "YOU SCORED \(HalfPointFormatter.formatDelta(resolution.yourDeltaHalfPoints))"
    }
    if resolution.opponentDeltaHalfPoints > 0 {
      return "OPPONENT SCORED \(HalfPointFormatter.formatDelta(resolution.opponentDeltaHalfPoints))"
    }
    return "STANDOFF \u{00B7} NO POINTS"
  }

  public var advanceButtonTitle: String {
    guard let state = visibleState else { return "NEXT TURN" }
    switch state.phase {
    case .finished:
      return "SEE RESULT"
    case .awaitingMoves(_, let isSuddenDeath):
      return isSuddenDeath ? "SUDDEN DEATH" : "NEXT TURN"
    }
  }

  public var outcomeTitle: String {
    guard let state = visibleState else { return "DRAW" }
    switch state.phase {
    case .finished(.youWon):
      return "VICTORY"
    case .finished(.opponentWon):
      return "DEFEAT"
    case .finished(.draw), .awaitingMoves:
      return "DRAW"
    }
  }

  public var outcomeSubtitle: String {
    guard let state = visibleState else {
      return "Final tally recorded by the press gallery."
    }
    switch state.phase {
    case .finished(.youWon):
      return "The electorate rallies behind your platform."
    case .finished(.opponentWon):
      return "The opposition carries the hall tonight."
    case .finished(.draw):
      return "The chamber remains deadlocked after sudden death."
    case .awaitingMoves:
      return "Final tally recorded by the press gallery."
    }
  }

  public func strategyDisplayName(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Wildcard"
    case .loyal: "Loyalist"
    case .optimal: "Strategist"
    }
  }

  public func strategySummary(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Unpredictable picks across all five wings."
    case .loyal: "Favors its own base with occasional gambits."
    case .optimal: "Balances every pick to the exact Nash mix."
    }
  }

  public func payoffBadge(for ideology: Ideology) -> String {
    let halfPoints = Scoring.halfPointsForWin(
      pick: ideology,
      base: chosenBase,
      rules: rules
    )
    return HalfPointFormatter.formatMultiplier(halfPoints: halfPoints)
  }

  // MARK: - Intents

  public func selectBase(_ ideology: Ideology) {
    chosenBase = ideology
    selectedIdeology = ideology
  }

  public func selectStrategy(_ strategy: ComputerStrategy) {
    selectedStrategy = strategy
  }

  public func startMatch() {
    let distinctBases = Ideology.allCases.filter { $0 != chosenBase }
    let drawnOpponentBase = distinctBases.randomElement(using: &rng) ?? chosenBase

    matchState = MatchState.start(
      p1Base: chosenBase,
      p2Base: drawnOpponentBase,
      rules: rules,
      using: &rng
    )
    selectedIdeology = chosenBase
    lastResolution = nil
    errorMessage = nil
    screen = .debate
  }

  public func selectIdeology(_ ideology: Ideology) {
    guard !isRevealingTurn else { return }
    selectedIdeology = ideology
  }

  public func castBallot() {
    guard let state = matchState, !isRevealingTurn else { return }
    // A finished match has no current turn; the reducer rejects it with `.matchFinished`.
    let turnIndex = state.currentTurnIndex ?? state.history.count

    let opponentPick = ComputerOpponent.chooseMove(
      strategy: selectedStrategy,
      myBase: state.p2Base,
      opponentBase: state.p1Base,
      using: &opponentRng
    )

    do {
      let afterPlayerOne = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: selectedIdeology)
      )
      let afterPlayerTwo = try MatchReducer.reduce(
        state: afterPlayerOne.state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: opponentPick)
      )

      matchState = afterPlayerTwo.state
      lastResolution = afterPlayerTwo.resolution?.visible(for: .playerOne)
      errorMessage = nil
      playerShoutCount += 1
      opponentShoutCount += 1
      ballotCastHapticCount += 1
    } catch {
      errorMessage = describe(error)
    }
  }

  public func advanceAfterReveal() {
    guard isRevealingTurn else { return }
    lastResolution = nil

    if matchState?.isFinished == true {
      matchCompleteHapticCount += 1
      screen = .result
    } else {
      selectedIdeology = chosenBase
    }
  }

  public func playAgain() {
    matchCounter &+= 1
    let nextMatchSeed = Self.matchSeed(from: baseSeed, matchIndex: matchCounter)
    rng = SeededRandomNumberGenerator(seed: nextMatchSeed)
    opponentRng = SeededRandomNumberGenerator(
      seed: Self.opponentSeed(from: baseSeed, matchIndex: matchCounter)
    )
    startMatch()
  }

  public func returnToBaseSelection() {
    matchState = nil
    lastResolution = nil
    errorMessage = nil
    selectedIdeology = chosenBase
    screen = .chooseBase
  }

  // MARK: - Private Helpers

  private func applyInitialStage(_ stage: String) {
    switch stage {
    case "choose-base":
      screen = .chooseBase
    case "debate":
      startMatch()
      castBallot()
      if matchState?.isFinished == false {
        advanceAfterReveal()
      }
    case "reveal":
      startMatch()
      castBallot()
    case "result":
      startMatch()
      let maxSteps = rules.maxTotalTurns + 1
      var steps = 0
      while screen != .result, steps < maxSteps {
        castBallot()
        advanceAfterReveal()
        steps += 1
      }
    default:
      break
    }
  }

  private func formatTurnLabel(
    turnIndex: Int,
    isSuddenDeath: Bool,
    rules: RuleSet
  ) -> String {
    if isSuddenDeath {
      let suddenDeathTurn = turnIndex - rules.standardTurns + 1
      return "SUDDEN DEATH \(suddenDeathTurn) OF \(rules.maxSuddenDeathTurns)"
    }
    return "TURN \(turnIndex + 1) OF \(rules.standardTurns)"
  }

  private func describe(_ error: MatchError) -> String {
    switch error {
    case .matchFinished:
      return "This debate has already concluded."
    case .alreadySubmitted:
      return "A ballot was already recorded for this turn."
    case .staleTurn:
      return "That turn has already closed."
    }
  }

  private static func matchSeed(from baseSeed: UInt64, matchIndex: UInt64) -> UInt64 {
    baseSeed &+ (matchIndex &* 10_007)
  }

  private static func opponentSeed(from baseSeed: UInt64, matchIndex: UInt64) -> UInt64 {
    matchSeed(from: baseSeed, matchIndex: matchIndex) ^ 0x517c_c1b7_2722_0a95
  }
}
