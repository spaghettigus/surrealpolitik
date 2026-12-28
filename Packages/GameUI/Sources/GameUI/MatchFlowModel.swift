import Foundation
import GameCore
import Observation

/// Active top-level screen in the Surrealpolitik V2 offline flow.
public nonisolated enum MatchFlowScreen: Equatable, Sendable {
  case home
  case quiz
  case customizer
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
      return "0.0"
    }
    let formatted = formatScore(abs(halfPoints))
    return halfPoints > 0 ? "+\(formatted)" : "-\(formatted)"
  }

  /// Compact win-payoff format used on pinwheel slices (`+2`, `+1`, `+0.5`).
  public static func formatCompactWin(_ halfPoints: Int) -> String {
    guard halfPoints > 0 else { return "0" }
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "+\(whole)"
    }
    return "+\(whole).5"
  }

  public static func formatMultiplier(halfPoints: Int) -> String {
    guard halfPoints > 0 else { return "0×" }
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "\(whole)×"
    }
    return "\(whole).5×"
  }
}

/// Drives the full Surrealpolitik V2 offline experience strictly through `GameCore`.
@MainActor
@Observable
public final class MatchFlowModel {
  public private(set) var screen: MatchFlowScreen = .home
  public private(set) var isShowingRoadmap: Bool = false

  // Candidate profile & opponent setup
  public private(set) var playerLook: CandidateLook = .boarMagnate
  public private(set) var opponentLook: CandidateLook = .vultureSenator
  public private(set) var playerBases: CategoryBaseProfile = .defaultSurrealProfile
  public private(set) var selectedStrategy: ComputerStrategy = .strategist
  public private(set) var customizerPreviewPose: CandidatePose = .idle

  // Active match state
  public private(set) var matchState: MatchState?
  public private(set) var focusedIdeology: Ideology?
  public private(set) var lastResolution: VisibleTurnResolution?
  public private(set) var gameplayErrorMessage: String?
  public private(set) var lookPersistenceError: String?
  public private(set) var profilePersistenceError: String?

  /// Combined active error/persistence notice displayed across all screens.
  public var errorMessage: String? {
    let parts = [gameplayErrorMessage, lookPersistenceError, profilePersistenceError].compactMap {
      $0
    }
    return parts.isEmpty ? nil : parts.joined(separator: " ")
  }

  // Alignment Quiz state (3 questions for the active category or full 3-topic onboarding)
  public private(set) var quizQuestions: [AlignmentQuizQuestion] = []
  public private(set) var quizIndex: Int = 0
  public private(set) var quizAnswers: [String: Ideology] = [:]

  // Audio state
  public private(set) var isMuted: Bool = false

  // Monotonic animation & haptic counters
  public private(set) var playerShoutCount: Int = 0
  public private(set) var playerWinCount: Int = 0
  public private(set) var playerLoseCount: Int = 0
  public private(set) var opponentShoutCount: Int = 0
  public private(set) var opponentWinCount: Int = 0
  public private(set) var opponentLoseCount: Int = 0
  public private(set) var wheelTickHapticCount: Int = 0
  public private(set) var ballotCastHapticCount: Int = 0
  public private(set) var matchCompleteHapticCount: Int = 0

  public let rules: RuleSet

  private let baseSeed: UInt64
  private let accountKey: String
  private let profileStore: any CandidateProfileStoring
  private let soundPlayer: any SoundPlaying
  private let nowProvider: @MainActor () -> ContinuousClock.Instant
  private let focusGuardDuration: Duration

  private var matchCounter: UInt64 = 0
  private var rng: SeededRandomNumberGenerator
  private var opponentRng: SeededRandomNumberGenerator
  private var lastFocusChangedAt: ContinuousClock.Instant?

  public init(
    rules: RuleSet = .standardOffline,
    seed: UInt64? = nil,
    accountKey: String = ProfileAccountKey.guest,
    profileStore: any CandidateProfileStoring = UserDefaultsCandidateProfileStore(),
    soundPlayer: any SoundPlaying = ProceduralSoundPlayer(),
    focusGuardDuration: Duration = .milliseconds(250),
    nowProvider: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now },
    launchConfiguration: MatchLaunchConfiguration? = nil
  ) {
    self.rules = rules
    let resolvedSeed =
      launchConfiguration?.initialSeed ?? seed ?? UInt64.random(in: 1...UInt64.max)
    self.baseSeed = resolvedSeed
    self.accountKey = accountKey
    self.profileStore = profileStore
    self.soundPlayer = soundPlayer
    self.focusGuardDuration = focusGuardDuration
    self.nowProvider = nowProvider
    self.isMuted = soundPlayer.isMuted
    self.rng = SeededRandomNumberGenerator(seed: resolvedSeed)
    self.opponentRng = SeededRandomNumberGenerator(
      seed: Self.opponentSeed(from: resolvedSeed, matchIndex: 0)
    )

    loadPersistedProfile()

    #if DEBUG
      if let stage = launchConfiguration?.initialStage {
        applyInitialStage(stage)
      }
    #endif
  }

  // MARK: - Pure Projections

  public var visibleState: PlayerVisibleMatchState? {
    matchState?.visibleState(for: .playerOne)
  }

  public var isRevealingTurn: Bool {
    lastResolution != nil
  }

  public var activeRoute: SurrealpolitikRoute {
    if isShowingRoadmap {
      return .roadmap
    }
    switch screen {
    case .home: return .home
    case .quiz: return .quiz
    case .customizer: return .customizer
    case .debate: return isRevealingTurn ? .reveal : .debate
    case .result: return .result
    }
  }

  public var currentCategory: TopicCategory {
    if let resolution = lastResolution {
      return resolution.category
    }
    return visibleState?.currentCategory ?? .monetarySurrealism
  }

  public var currentPlayerBase: Ideology {
    if let resolution = lastResolution {
      return resolution.yourBase
    }
    return visibleState?.myBase ?? playerBases.base(for: currentCategory)
  }

  public var currentOpponentBase: Ideology {
    if let resolution = lastResolution {
      return resolution.opponentBase
    }
    return visibleState?.opponentBase ?? .conservative
  }

  public var currentAnchor: Ideology {
    visibleState?.myAnchor ?? currentPlayerBase
  }

  public var availableOptions: [Ideology] {
    visibleState?.myAvailableOptions ?? currentAnchor.availableDialOptions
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

  /// Compact HUD pill label matching the approved Option 1 mockup (`MONETARY · 2/3`).
  public var compactCategoryProgressLabel: String {
    guard let state = visibleState else {
      return "\(currentCategory.shortName.uppercased()) · 1/3"
    }
    if let resolution = lastResolution {
      if resolution.isSuddenDeath {
        let sd = resolution.turnIndex - rules.standardTurns + 1
        return "SUDDEN DEATH · \(sd)/\(rules.maxSuddenDeathTurns)"
      }
      if let pos = state.schedule.questionPosition(forTurn: resolution.turnIndex) {
        return
          "\(resolution.category.shortName.uppercased()) · \(pos.questionIndex + 1)/\(pos.questionsInBlock)"
      }
    }
    switch state.phase {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      if isSuddenDeath {
        let sd = turnIndex - rules.standardTurns + 1
        return "SUDDEN DEATH · \(sd)/\(rules.maxSuddenDeathTurns)"
      }
      if let pos = state.schedule.questionPosition(forTurn: turnIndex) {
        return
          "\(state.currentCategory.shortName.uppercased()) · \(pos.questionIndex + 1)/\(pos.questionsInBlock)"
      }
      return
        "\(state.currentCategory.shortName.uppercased()) · \(turnIndex + 1)/\(rules.standardTurns)"
    case .finished:
      return "FINAL TALLY"
    }
  }

  public var playerScoreText: String {
    HalfPointFormatter.formatScore(visibleState?.myHalfPoints ?? 0)
  }

  public var opponentScoreText: String {
    HalfPointFormatter.formatScore(visibleState?.opponentHalfPoints ?? 0)
  }

  /// Dynamic live pose for the player's Rive avatar across Debate, Focus, Reveal, Quiz, and Result.
  public var playerPose: CandidatePose {
    switch screen {
    case .home:
      return .idle
    case .customizer:
      return customizerPreviewPose
    case .quiz:
      if let current = currentQuizQuestion, quizAnswers[current.id] != nil {
        return .speaking
      }
      return .idle
    case .result:
      switch visibleState?.phase {
      case .finished(.youWon): return .victorious
      case .finished(.opponentWon): return .defeated
      default: return .deadlock
      }
    case .debate:
      if let res = lastResolution {
        switch res.winner {
        case .you: return .victorious
        case .opponent: return .defeated
        case .none: return .deadlock
        }
      }
      if let focused = focusedIdeology {
        return focused == currentPlayerBase ? .smug : .speaking
      }
      return .idle
    }
  }

  /// Dynamic live pose for the opponent's Rive avatar during Debate, Reveal, and Result.
  public var opponentPose: CandidatePose {
    switch screen {
    case .result:
      switch visibleState?.phase {
      case .finished(.youWon): return .defeated
      case .finished(.opponentWon): return .victorious
      default: return .deadlock
      }
    case .debate:
      if let res = lastResolution {
        switch res.winner {
        case .you: return .defeated
        case .opponent: return .victorious
        case .none: return .deadlock
        }
      }
      if let focused = focusedIdeology {
        return focused.defeats(currentOpponentBase) ? .shocked : .smug
      }
      return .idle
    default:
      return .idle
    }
  }

  public var focusedTransition: DialTransition? {
    guard let focused = focusedIdeology else { return nil }
    return currentAnchor.dialTransition(for: focused)
  }

  public var pinwheelCaption: String {
    guard let focused = focusedIdeology, let transition = focusedTransition else {
      return "Tap a top slice to preview · tap again to cast"
    }
    switch transition.direction {
    case .hold:
      return "Holds \(focused.displayName) at 12:00 next turn"
    case .left, .right:
      let unlocked = transition.unlocked?.displayName ?? ""
      let locked = transition.locked?.displayName ?? ""
      return "Opens \(unlocked) · Locks \(locked)"
    }
  }

  public var revealTitle: String {
    guard let res = lastResolution else { return "" }
    switch res.winner {
    case .you:
      return "You Win the Floor! (\(HalfPointFormatter.formatDelta(res.yourDeltaHalfPoints)))"
    case .opponent:
      return
        "Opposition Carries It (\(HalfPointFormatter.formatDelta(res.opponentDeltaHalfPoints)))"
    case .none:
      return "Tie — Deadlock (0.0)"
    }
  }

  public var revealSubtitle: String {
    guard let res = lastResolution else { return "" }
    switch res.winner {
    case .you:
      if res.yourMove == res.yourBase {
        return "Your 2× base doubles your victory."
      }
      return "Outmaneuvered the opposition on the floor."
    case .opponent:
      if res.opponentMove == res.opponentBase {
        return "Their 2× base doubled their score."
      }
      return "Regroup on the next rotation."
    case .none:
      return "Same stance. Neither candidate scores."
    }
  }

  public var advanceButtonTitle: String {
    guard let state = visibleState else { return "Next" }
    switch state.phase {
    case .finished: return "Results"
    case .awaitingMoves(_, let isSuddenDeath):
      return isSuddenDeath ? "Tiebreak" : "Next"
    }
  }

  public var outcomeTitle: String {
    switch visibleState?.phase {
    case .finished(.youWon): return "Landslide Victory"
    case .finished(.opponentWon): return "Opposition Wins"
    default: return "Deadlocked Chamber"
    }
  }

  public var outcomeSubtitle: String {
    switch visibleState?.phase {
    case .finished(.youWon):
      return "The gallery erupts in confetti and top hats."
    case .finished(.opponentWon):
      return "Your rival claims the chandelier spotlight tonight."
    default:
      return "Even sudden death could not break the tie."
    }
  }

  public func winHalfPoints(for ideology: Ideology) -> Int {
    Scoring.halfPointsForWin(pick: ideology, base: currentPlayerBase, rules: rules)
  }

  public func strategyDisplayName(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Wildcard"
    case .loyal: "Loyalist"
    case .optimal: "Balanced"
    case .strategist: "Strategist"
    }
  }

  public func strategySummary(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Unpredictable whims inside its 3-slice window."
    case .loyal: "Clings tightly to its 2× category base."
    case .optimal: "Mixes Nash-weighted picks inside its 3-slice window."
    case .strategist: "Reads your window and plans ahead for upcoming topics."
    }
  }

  // MARK: - Alignment Quiz Projections

  public var currentQuizQuestion: AlignmentQuizQuestion? {
    guard quizQuestions.indices.contains(quizIndex) else { return nil }
    return quizQuestions[quizIndex]
  }

  public var currentQuizLeaning: Ideology? {
    guard let question = currentQuizQuestion else { return nil }
    let catAnswers =
      quizQuestions
      .filter { $0.category == question.category }
      .compactMap { quizAnswers[$0.id] }
    guard !catAnswers.isEmpty else { return nil }
    return AlignmentQuiz.computeBase(answers: catAnswers)
  }

  public var canAdvanceQuiz: Bool {
    guard let question = currentQuizQuestion else { return false }
    return quizAnswers[question.id] != nil
  }

  public var isLastQuizQuestion: Bool {
    !quizQuestions.isEmpty && quizIndex >= quizQuestions.count - 1
  }

  // MARK: - Navigation & Setup Intents

  public func toggleMute() {
    isMuted.toggle()
    soundPlayer.isMuted = isMuted
    if !isMuted {
      soundPlayer.play(.buttonTick)
    }
  }

  public func selectStrategy(_ strategy: ComputerStrategy) {
    selectedStrategy = strategy
    soundPlayer.play(.buttonTick)
  }

  public func openCustomizer() {
    customizerPreviewPose = .idle
    soundPlayer.play(.paperRustle)
    screen = .customizer
  }

  public func closeCustomizer() {
    persistLook()
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func setCustomizerPreviewPose(_ pose: CandidatePose) {
    customizerPreviewPose = pose
    soundPlayer.play(.wheelClick)
    if pose == .victorious {
      playerWinCount += 1
    } else if pose == .defeated {
      playerLoseCount += 1
    } else if pose == .speaking || pose == .deadlock {
      playerShoutCount += 1
    }
  }

  public func selectPreset(_ preset: CandidateLook) {
    playerLook = preset
    soundPlayer.play(.wheelClick)
    persistLook()
  }

  public func selectArchetype(face: String) {
    let basePreset: CandidateLook =
      switch face {
      case "octopus": .octopusDiva
      case "vulture": .vultureSenator
      case "elephant": .elephantPomp
      default: .boarMagnate
      }
    var updated = basePreset
    updated.accessory = playerLook.accessory
    updated.accessoryColor = playerLook.accessoryColor
    playerLook = updated
    soundPlayer.play(.wheelClick)
    persistLook()
  }

  public func selectAccessory(_ accessory: String) {
    playerLook.accessory = accessory
    soundPlayer.play(.wheelClick)
    persistLook()
  }

  public func selectAccessoryColor(_ color: String) {
    playerLook.accessoryColor = color
    soundPlayer.play(.wheelClick)
    persistLook()
  }

  public func dismissError() {
    gameplayErrorMessage = nil
    lookPersistenceError = nil
    profilePersistenceError = nil
  }

  public func openAlignmentQuiz(questionsPerCategory: Int = 3) {
    // Settled D5: 3 questions per topic category across all 5 categories (15 total),
    // exposing all 5 ideologies per dilemma so every base is reachable.
    var questions: [AlignmentQuizQuestion] = []
    for category in TopicCategory.allCases {
      questions.append(
        contentsOf: AlignmentQuiz.questions(for: category, count: questionsPerCategory))
    }
    quizQuestions = questions
    quizIndex = 0
    quizAnswers = [:]
    soundPlayer.play(.paperRustle)
    screen = .quiz
  }

  public func selectQuizAnswer(_ ideology: Ideology) {
    guard let question = currentQuizQuestion else { return }
    quizAnswers[question.id] = ideology
    soundPlayer.play(.wheelClick)
    wheelTickHapticCount += 1
    playerShoutCount += 1
  }

  public func advanceQuiz() {
    guard canAdvanceQuiz else { return }
    if isLastQuizQuestion {
      var grouped: [TopicCategory: [Ideology]] = [:]
      for q in quizQuestions {
        if let ans = quizAnswers[q.id] {
          grouped[q.category, default: []].append(ans)
        }
      }
      playerBases = AlignmentQuiz.computeProfile(answersByCategory: grouped, defaultBase: .liberal)
      persistBaseProfile()
      soundPlayer.play(.victoryFanfare)
      startMatch(playSound: false)
    } else {
      quizIndex += 1
      soundPlayer.play(.paperRustle)
    }
  }

  public func previousQuizQuestion() {
    if quizIndex > 0 {
      quizIndex -= 1
      soundPlayer.play(.paperRustle)
    } else {
      exitQuizToHome()
    }
  }

  public func exitQuizToHome() {
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func openRoadmap() {
    guard matchState != nil else { return }
    isShowingRoadmap = true
    soundPlayer.play(.paperRustle)
  }

  public func closeRoadmap() {
    isShowingRoadmap = false
    soundPlayer.play(.buttonTick)
  }

  // MARK: - Match Intents

  public func startMatch(playSound: Bool = true) {
    let opponentPresets: [CandidateLook] = [
      .vultureSenator, .octopusDiva, .elephantPomp, .boarMagnate,
    ].filter { $0.face != playerLook.face }
    opponentLook = opponentPresets.randomElement(using: &rng) ?? .vultureSenator

    var oppMap: [TopicCategory: Ideology] = [:]
    for category in TopicCategory.allCases {
      oppMap[category] = Ideology.allCases.randomElement(using: &rng) ?? .conservative
    }
    let opponentProfile = CategoryBaseProfile(bases: oppMap, defaultBase: .conservative)

    matchState = MatchState.start(
      p1Bases: playerBases,
      p2Bases: opponentProfile,
      rules: rules,
      using: &rng
    )
    focusedIdeology = nil
    lastFocusChangedAt = nil
    lastResolution = nil
    isShowingRoadmap = false
    if playSound {
      soundPlayer.play(.paperRustle)
    }
    screen = .debate
  }

  /// Option 1 Neutral-Idle + 2-Tap Pinwheel Interaction:
  /// - Tapping an unfocused active slice previews its matchups & next-turn rotation (with 250ms guard).
  /// - Tapping the already-focused slice (once the 250ms guard elapses) immediately casts it!
  public func tapPinwheelSlice(_ ideology: Ideology) {
    guard !isRevealingTurn else { return }
    guard availableOptions.contains(ideology) else {
      soundPlayer.play(.buttonTick)
      return
    }

    let now = nowProvider()
    if focusedIdeology == ideology {
      castFocusedIdeology()
    } else {
      focusedIdeology = ideology
      lastFocusChangedAt = now
      gameplayErrorMessage = nil
      wheelTickHapticCount += 1
      soundPlayer.play(.wheelClick)
    }
  }

  public func clearFocus() {
    guard !isRevealingTurn, focusedIdeology != nil else { return }
    focusedIdeology = nil
    lastFocusChangedAt = nil
  }

  /// Explicit cast (used by tapping the solid `CAST +N` pill or second tap on focused slice).
  /// Always enforces `focusGuardDuration` so an accidental rapid double-tap cannot cast.
  public func castFocusedIdeology() {
    guard let pick = focusedIdeology else { return }
    let now = nowProvider()
    if let changedAt = lastFocusChangedAt, changedAt.duration(to: now) < focusGuardDuration {
      return
    }
    castBallot(pick)
  }

  public func castBallot(_ ideology: Ideology) {
    guard let state = matchState, !isRevealingTurn else { return }
    let turnIndex = state.currentTurnIndex ?? state.history.count
    let upcoming = state.schedule.upcomingCategory(afterTurn: turnIndex)
    let nextCategoryBase = upcoming.map { state.p2Bases.base(for: $0.category) }
    let turnsRemaining = state.schedule.turnsRemainingInCurrentCategory(atTurn: turnIndex)

    let opponentPick = ComputerOpponent.chooseMove(
      strategy: selectedStrategy,
      myAnchor: state.p2Anchor,
      myBase: state.currentP2Base,
      opponentBase: state.currentP1Base,
      opponentAnchor: state.p1Anchor,
      nextCategoryBase: nextCategoryBase,
      turnsRemainingInCategory: turnsRemaining,
      enforceDialWindow: state.rules.enforceDialWindow,
      rules: state.rules,
      using: &opponentRng
    )

    do {
      let afterPlayerOne = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: ideology)
      )
      let afterPlayerTwo = try MatchReducer.reduce(
        state: afterPlayerOne.state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: opponentPick)
      )

      matchState = afterPlayerTwo.state
      let visibleRes = afterPlayerTwo.resolution?.visible(for: .playerOne)
      lastResolution = visibleRes
      focusedIdeology = nil
      lastFocusChangedAt = nil
      gameplayErrorMessage = nil
      ballotCastHapticCount += 1

      if let visibleRes {
        switch visibleRes.winner {
        case .you:
          playerWinCount += 1
          opponentLoseCount += 1
          soundPlayer.play(.victoryFanfare)
        case .opponent:
          playerLoseCount += 1
          opponentWinCount += 1
          soundPlayer.play(.defeatThud)
        case .none:
          playerShoutCount += 1
          opponentShoutCount += 1
          soundPlayer.play(.deadlockBell)
        }
      }
    } catch {
      gameplayErrorMessage = describe(error)
    }
  }

  public func advanceAfterReveal() {
    guard isRevealingTurn else { return }
    lastResolution = nil
    focusedIdeology = nil
    lastFocusChangedAt = nil

    if matchState?.isFinished == true {
      matchCompleteHapticCount += 1
      switch visibleState?.phase {
      case .finished(.youWon):
        soundPlayer.play(.victoryFanfare)
      case .finished(.opponentWon):
        soundPlayer.play(.defeatThud)
      default:
        soundPlayer.play(.deadlockBell)
      }
      screen = .result
    } else {
      soundPlayer.play(.paperRustle)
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

  public func returnToHome() {
    matchState = nil
    lastResolution = nil
    focusedIdeology = nil
    isShowingRoadmap = false
    gameplayErrorMessage = nil
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  // MARK: - Persistence

  private func loadPersistedProfile() {
    do {
      if let savedLook = try profileStore.loadLook(accountKey: accountKey) {
        // Preserve invalid looks so AvatarView surfaces its visible "UNKNOWN PART" fallback
        // instead of silently replacing the saved candidate.
        playerLook = savedLook
        if !savedLook.isValid {
          lookPersistenceError = "Saved wardrobe includes an unknown part."
        }
      }
    } catch {
      lookPersistenceError = "Saved candidate wardrobe could not be read; using default."
    }

    do {
      if let savedProfile = try profileStore.loadBaseProfile(accountKey: accountKey) {
        playerBases = savedProfile
      }
    } catch {
      profilePersistenceError = "Saved alignment profile could not be read; using defaults."
    }
  }

  private func persistLook() {
    do {
      try profileStore.saveLook(playerLook, accountKey: accountKey)
      lookPersistenceError = nil
    } catch {
      lookPersistenceError = "Could not save candidate wardrobe."
    }
  }

  private func persistBaseProfile() {
    do {
      try profileStore.saveBaseProfile(playerBases, accountKey: accountKey)
      profilePersistenceError = nil
    } catch {
      profilePersistenceError = "Could not save alignment profile."
    }
  }

  // MARK: - Deterministic Launch Staging (Screenshots & XCUITests)

  private func applyInitialStage(_ stage: String) {
    // Keep deterministic launch staging isolated from prior UI-test UserDefaults mutations.
    playerLook = stage == "customizer" ? .octopusDiva : .boarMagnate
    playerBases = .defaultSurrealProfile

    switch stage {
    case "home":
      screen = .home
    case "quiz":
      openAlignmentQuiz()
      if let q0 = quizQuestions.first {
        quizAnswers[q0.id] = .liberal
      }
      if quizQuestions.count > 1 {
        quizIndex = 1
        quizAnswers[quizQuestions[1].id] = .liberal
      }
    case "customizer":
      openCustomizer()
    case "debate":
      startMatch()
    case "focus":
      startMatch()
      focusedIdeology = currentAnchor.shifted(by: -1)
    case "reveal-win":
      stageReveal(desiredWinner: .you)
    case "reveal-tie":
      stageReveal(desiredWinner: .none)
    case "roadmap":
      startMatch()
      if let opt = availableOptions.first {
        castBallot(opt)
        advanceAfterReveal()
      }
      isShowingRoadmap = true
    case "result":
      startMatch()
      var steps = 0
      let maxSteps = rules.maxTotalTurns + 2
      while screen != .result, steps < maxSteps {
        let pick = availableOptions[steps % max(1, availableOptions.count)]
        castBallot(pick)
        advanceAfterReveal()
        steps += 1
      }
    default:
      break
    }
  }

  private func stageReveal(desiredWinner: RelativeWinner) {
    startMatch()
    guard let state = matchState else { return }
    let p1Pick = state.currentP1Base
    let p2Pick: Ideology =
      switch desiredWinner {
      case .you: p1Pick.shifted(by: 1)  // p1 defeats p1+1
      case .opponent: p1Pick.shifted(by: 2)  // p1+2 defeats p1
      case .none: p1Pick
      }
    // Construct deterministic single-turn reveal via MatchReducer (explicit error handling, no try?)
    let baseState = MatchState(
      p1Bases: state.p1Bases,
      p2Bases: state.p2Bases,
      rules: state.rules,
      schedule: state.schedule,
      p1StartingAnchor: p1Pick,
      p2StartingAnchor: p2Pick
    )
    do {
      let r1 = try MatchReducer.reduce(
        state: baseState,
        event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: p1Pick)
      )
      let r2 = try MatchReducer.reduce(
        state: r1.state,
        event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: p2Pick)
      )
      matchState = r2.state
      lastResolution = r2.resolution?.visible(for: .playerOne)
      focusedIdeology = nil
    } catch {
      gameplayErrorMessage = describe(error)
    }
  }

  private func describe(_ error: MatchError) -> String {
    switch error {
    case .matchFinished:
      return "This debate has already concluded."
    case .alreadySubmitted:
      return "A ballot was already recorded for this turn."
    case .staleTurn:
      return "That turn has already closed."
    case .ideologyOutOfRange:
      return "That stance is locked on the current wheel rotation."
    }
  }

  private static func matchSeed(from baseSeed: UInt64, matchIndex: UInt64) -> UInt64 {
    baseSeed &+ (matchIndex &* 10_007)
  }

  private static func opponentSeed(from baseSeed: UInt64, matchIndex: UInt64) -> UInt64 {
    matchSeed(from: baseSeed, matchIndex: matchIndex) ^ 0x517c_c1b7_2722_0a95
  }
}

extension CategoryBaseProfile {
  /// Default varied 5-category profile before the player takes the Alignment Quiz.
  public static let defaultSurrealProfile = CategoryBaseProfile(
    bases: [
      .monetarySurrealism: .liberal,
      .impossibleTransit: .conservative,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .moderate,
      .celestialCustoms: .reactionary,
    ],
    defaultBase: .liberal
  )
}
