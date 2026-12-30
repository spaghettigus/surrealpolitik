import Foundation
import GameClient
import GameCore

/// Plays an offline match against `ComputerOpponent`, answering every call synchronously.
@MainActor
public final class LocalMatchDriver: MatchDriving {
  public typealias OpponentBasesGenerator =
    @MainActor (inout SeededRandomNumberGenerator) -> CategoryBaseProfile

  /// Full two-seat state of the match in progress; `nil` before `begin(_:)` and after `leave()`.
  public private(set) var matchState: MatchState?

  private let promptPool: [DebatePrompt]
  private let makeOpponentBases: OpponentBasesGenerator

  private var sink: (@MainActor (MatchUpdate) -> Void)?
  private var rng: SeededRandomNumberGenerator
  private var opponentRng: SeededRandomNumberGenerator
  private var strategy: ComputerStrategy = .strategist
  private var opponentLook: CandidateLook = .vultureSenator
  private var activeStage: ClientMatchStage = ClientMatchStage()
  private var currentSeries: RematchSeriesState?
  private var activeOpponentBases: CategoryBaseProfile = .uniform(.conservative)
  private var activeOpponentPartyId: String = PoliticalPartyCatalog.grandMaverickCoalitionID

  public init(
    seed: UInt64 = .random(in: 1...UInt64.max),
    promptPool: [DebatePrompt] = DebatePrompts.all,
    makeOpponentBases: @escaping OpponentBasesGenerator = LocalMatchDriver.randomOpponentBases
  ) {
    self.promptPool = promptPool
    self.makeOpponentBases = makeOpponentBases
    self.rng = SeededRandomNumberGenerator(seed: seed)
    self.opponentRng = SeededRandomNumberGenerator(seed: Self.opponentSeed(from: seed))
  }

  // MARK: - MatchDriving

  public func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) {
    self.sink = sink
  }

  public func begin(_ request: MatchRequest) {
    if let seed = request.seed {
      rng = SeededRandomNumberGenerator(seed: seed)
      opponentRng = SeededRandomNumberGenerator(seed: Self.opponentSeed(from: seed))
    }
    strategy = request.opponentStrategy
    // Offline Practice always plays on the player's own Home theater stage & podium!
    activeStage = ClientMatchStage(
      host: .you,
      activeThemeId: request.playerStageLook.themeId,
      activeLightingId: request.playerStageLook.lightingId,
      yourPodiumId: request.playerStageLook.podiumId,
      opponentPodiumId: StageCatalog.broadsheetLecternId
    )

    // Draw order (look, bases, schedule) is what makes a seed replay the same match.
    let isRematch = request.series != nil && (request.series?.gameNumber ?? 1) > 1
    let opponentBases: CategoryBaseProfile
    if isRematch {
      opponentBases = activeOpponentBases
      currentSeries = request.series
    } else {
      let rivals: [CandidateLook] = [
        .vultureSenator, .octopusDiva, .elephantPomp, .boarMagnate,
      ].filter { $0.head != request.playerLook.head }
      opponentLook = rivals.randomElement(using: &rng) ?? .vultureSenator
      opponentBases = makeOpponentBases(&rng)
      activeOpponentBases = opponentBases
      activeOpponentPartyId = PoliticalPartyCatalog.bestMatch(for: opponentBases).id
      currentSeries =
        request.series
        ?? (request.rules.targetHalfPoints != nil
          ? RematchSeriesState.start(seriesId: "practice-series") : nil)
    }
    let excludedPrompts = Set(currentSeries?.usedPromptIds ?? [])
    let priorCategories = Set(currentSeries?.lastGameCategories ?? [])
    let state: MatchState
    if request.rules.useDualPartyScoring {
      let resolvedP1Party = PoliticalPartyCatalog.resolve(
        partyId: request.playerPartyId,
        for: request.playerBases
      )
      let resolvedP2Party = PoliticalPartyCatalog.resolve(
        partyId: activeOpponentPartyId,
        for: opponentBases
      )
      state = MatchState.start(
        p1Bases: request.playerBases,
        p2Bases: opponentBases,
        rules: request.rules,
        using: &rng,
        promptPool: promptPool,
        excludedPromptIds: excludedPrompts,
        p1PartyId: resolvedP1Party.id,
        p2PartyId: resolvedP2Party.id,
        p1PartyBases: resolvedP1Party.platformProfile(for: request.playerBases),
        p2PartyBases: resolvedP2Party.platformProfile(for: opponentBases),
        priorCategories: priorCategories
      )
    } else {
      state = MatchState.start(
        p1Bases: request.playerBases,
        p2Bases: opponentBases,
        rules: request.rules,
        using: &rng,
        promptPool: promptPool,
        excludedPromptIds: excludedPrompts,
        priorCategories: priorCategories
      )
    }
    matchState = state
    sink?(.started(board(for: state)))
  }

  /// Advances the current offline Practice series to Game 2 (Double Down) or Game 3 (REALPOLITIK)
  /// with non-repeating prompts, rotated sitting-out categories, and the same rival.
  public func nextPracticeSeriesState() -> RematchSeriesState? {
    guard let state = matchState,
      let series = currentSeries,
      case .finished(let outcome) = state.phase,
      let endReason = state.endReason
    else {
      return nil
    }
    let playedPromptIds = state.history.compactMap { $0.prompt?.id }
    let playedCategories = state.schedule.blocks.map(\.category)
    return series.advancing(
      after: outcome,
      endReason: endReason,
      playedPromptIds: playedPromptIds,
      playedCategories: playedCategories,
      isComputerMatch: true,
      allowPracticeRematch: true
    )
  }

  public func submit(turnIndex: Int, ideology: Ideology) {
    guard let state = matchState else {
      sink?(.rejected(.matchFinished))
      return
    }
    // The computer picks before the player's move is checked, so a refused move still advances its
    // random stream.
    let opponentPick = chooseOpponentMove(in: state)
    do {
      let (next, resolution) = try Self.playTurn(
        turnIndex, playerPick: ideology, opponentPick: opponentPick, in: state)
      matchState = next
      sink?(.resolved(resolution, board(for: next)))
      if let ending = ending(of: next) {
        sink?(.finished(ending))
      }
    } catch {
      sink?(.rejected(Self.problem(for: error)))
    }
  }

  public func leave() {
    matchState = nil
    currentSeries = nil
    sink?(.link(.idle))
  }

  // MARK: - Launch Staging

  /// Restarts the current match with both anchors on the given picks and plays its first turn.
  /// Returns the result instead of reporting it, so a staged frame plays no cues or haptics.
  func stageFirstTurn(
    playerPick: Ideology, opponentPick: Ideology
  ) throws(MatchError) -> (resolution: VisibleTurnResolution, board: MatchBoard)? {
    guard let state = matchState else { return nil }
    let staged = MatchState(
      p1Bases: state.p1Bases,
      p2Bases: state.p2Bases,
      rules: state.rules,
      schedule: state.schedule,
      p1StartingAnchor: playerPick,
      p2StartingAnchor: opponentPick,
      p1PartyId: state.p1PartyId,
      p2PartyId: state.p2PartyId,
      p1PartyBases: state.p1PartyBases,
      p2PartyBases: state.p2PartyBases
    )
    let (next, resolution) = try Self.playTurn(
      0, playerPick: playerPick, opponentPick: opponentPick, in: staged)
    matchState = next
    return (resolution, board(for: next))
  }

  // MARK: - Turn Resolution

  private func chooseOpponentMove(in state: MatchState) -> Ideology {
    let turnIndex = state.currentTurnIndex ?? state.history.count
    let upcoming = state.schedule.upcomingCategory(afterTurn: turnIndex)
    return ComputerOpponent.chooseMove(
      strategy: strategy,
      myAnchor: state.p2Anchor,
      myBase: state.currentP2Base,
      opponentBase: state.currentP1Base,
      opponentAnchor: state.p1Anchor,
      nextCategoryBase: upcoming.map { state.p2Bases.base(for: $0.category) },
      turnsRemainingInCategory: state.schedule.turnsRemainingInCurrentCategory(atTurn: turnIndex),
      enforceDialWindow: state.rules.enforceDialWindow,
      rules: state.rules,
      myPartyBase: state.currentP2PartyBase,
      opponentPartyBase: state.currentP1PartyBase,
      using: &opponentRng
    )
  }

  private static func playTurn(
    _ turnIndex: Int, playerPick: Ideology, opponentPick: Ideology, in state: MatchState
  ) throws(MatchError) -> (state: MatchState, resolution: VisibleTurnResolution) {
    let afterPlayer = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: playerPick)
    )
    let afterOpponent = try MatchReducer.reduce(
      state: afterPlayer.state,
      event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: opponentPick)
    )
    guard let resolution = afterOpponent.resolution else {
      preconditionFailure("MatchReducer must resolve a turn once both seats have moved")
    }
    return (afterOpponent.state, resolution.visible(for: .playerOne))
  }

  private func board(for state: MatchState) -> MatchBoard {
    let visibleSeries = currentSeries?.visible(for: .playerOne)
    return MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: state.rules,
      opponentLook: opponentLook,
      opponentName: Self.opponentName(for: opponentLook),
      stage: activeStage,
      opponentIsComputer: currentSeries != nil,
      series: visibleSeries
    )
  }

  private func ending(of state: MatchState) -> MatchEnding? {
    guard case .finished(let outcome) = state.phase,
      case .finished(let visibleOutcome) = state.phase.visible(for: .playerOne)
    else { return nil }
    let nextStage =
      currentSeries?.nextAvailableStage(
        after: outcome,
        endReason: state.endReason ?? .completed,
        isComputerMatch: true,
        allowPracticeRematch: true
      )
    let projectedSeries: VisibleRematchSeries? = currentSeries.map { series in
      var p1Wins = series.p1Wins
      var p2Wins = series.p2Wins
      var draws = series.draws
      switch outcome {
      case .winner(.playerOne): p1Wins += 1
      case .winner(.playerTwo): p2Wins += 1
      case .draw: draws += 1
      }
      return VisibleRematchSeries(
        seriesId: series.seriesId,
        stage: series.stage,
        gameNumber: series.gameNumber,
        stakesMultiplier: series.stakesMultiplier,
        yourWins: p1Wins,
        opponentWins: p2Wins,
        draws: draws,
        nextAvailableStage: nextStage
      )
    }
    return MatchEnding(
      outcome: visibleOutcome,
      endReason: state.endReason,
      yourTotalHalfPoints: state.p1HalfPoints,
      opponentTotalHalfPoints: state.p2HalfPoints,
      series: projectedSeries,
      opponentIsComputer: currentSeries != nil
    )
  }

  static func problem(for error: MatchError) -> MoveProblem {
    switch error {
    case .matchFinished: .matchFinished
    case .alreadySubmitted: .alreadySubmitted
    case .staleTurn: .staleTurn
    case .ideologyOutOfRange: .outOfWindow
    }
  }

  // MARK: - Opponent Setup

  public static func randomOpponentBases(
    using rng: inout SeededRandomNumberGenerator
  ) -> CategoryBaseProfile {
    var bases: [TopicCategory: Ideology] = [:]
    for category in TopicCategory.allCases {
      bases[category] = Ideology.allCases.randomElement(using: &rng) ?? .conservative
    }
    return CategoryBaseProfile(bases: bases, defaultBase: .conservative)
  }

  private static func opponentName(for look: CandidateLook) -> String {
    switch look.head {
    case "octopus": "Octopus Diva"
    case "elephant": "Elephant Pomp"
    case "boar": "Boar Magnate"
    default: "Vulture Senator"
    }
  }

  private static func opponentSeed(from seed: UInt64) -> UInt64 {
    seed ^ 0x517c_c1b7_2722_0a95
  }
}
