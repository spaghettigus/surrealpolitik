import GameClient
import GameCore
import GameUI
import Testing

/// Collects everything a driver reports.
@MainActor
private final class UpdateRecorder {
  private(set) var updates: [MatchUpdate] = []

  func record(from driver: any MatchDriving) {
    driver.attach { [weak self] in self?.updates.append($0) }
  }
}

/// Records what the model asks for and reports only what a test sends.
@MainActor
private final class FakeMatchDriver: MatchDriving {
  private(set) var requests: [MatchRequest] = []
  private(set) var submissions: [Submission] = []
  private(set) var leaveCount = 0
  private var sink: (@MainActor (MatchUpdate) -> Void)?

  struct Submission: Equatable {
    let turnIndex: Int
    let ideology: Ideology
  }

  func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) { self.sink = sink }
  func begin(_ request: MatchRequest) { requests.append(request) }
  func submit(turnIndex: Int, ideology: Ideology) {
    submissions.append(Submission(turnIndex: turnIndex, ideology: ideology))
  }
  func leave() { leaveCount += 1 }
  func send(_ update: MatchUpdate) { sink?(update) }
}

private func request(
  strategy: ComputerStrategy = .strategist, seed: UInt64? = nil
) -> MatchRequest {
  MatchRequest(
    playerBases: .defaultSurrealProfile,
    playerLook: .boarMagnate,
    opponentStrategy: strategy,
    rules: .standardOffline,
    seed: seed
  )
}

@MainActor
@Suite("LocalMatchDriver")
struct LocalMatchDriverTests {
  /// Plays a match on `GameCore` alone, drawing look, bases, schedule and picks in the seeded order.
  private func referenceMatch(
    seed: UInt64, strategy: ComputerStrategy, name: String
  ) throws -> [MatchUpdate] {
    var rng = SeededRandomNumberGenerator(seed: seed)
    var opponentRng = SeededRandomNumberGenerator(seed: seed ^ 0x517c_c1b7_2722_0a95)
    let looks: [CandidateLook] = [.vultureSenator, .octopusDiva, .elephantPomp]
    let look = try #require(looks.randomElement(using: &rng))
    var bases: [TopicCategory: Ideology] = [:]
    for category in TopicCategory.allCases {
      bases[category] = Ideology.allCases.randomElement(using: &rng)
    }
    var state = MatchState.start(
      p1Bases: .defaultSurrealProfile,
      p2Bases: CategoryBaseProfile(bases: bases, defaultBase: .conservative),
      rules: .standardOffline,
      using: &rng
    )
    func board() -> MatchBoard {
      MatchBoard(
        visibleState: state.visibleState(for: .playerOne),
        opponentLook: look,
        opponentName: name,
        stage: ClientMatchStage(host: .you)
      )
    }

    var updates: [MatchUpdate] = [.started(board())]
    while let turn = state.currentTurnIndex {
      let upcoming = state.schedule.upcomingCategory(afterTurn: turn)
      let reply = ComputerOpponent.chooseMove(
        strategy: strategy,
        myAnchor: state.p2Anchor,
        myBase: state.currentP2Base,
        opponentBase: state.currentP1Base,
        opponentAnchor: state.p1Anchor,
        nextCategoryBase: upcoming.map { state.p2Bases.base(for: $0.category) },
        turnsRemainingInCategory: state.schedule.turnsRemainingInCurrentCategory(atTurn: turn),
        using: &opponentRng
      )
      let pick = state.availableOptions(for: .playerOne)[turn % 3]
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: pick)
      ).state
      let result = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: reply))
      state = result.state
      let resolution = try #require(result.resolution)
      updates.append(.resolved(resolution.visible(for: .playerOne), board()))
    }
    let outcome: VisibleMatchOutcome =
      if state.p1HalfPoints > state.p2HalfPoints {
        .youWon
      } else if state.p1HalfPoints < state.p2HalfPoints {
        .opponentWon
      } else {
        .draw
      }
    updates.append(
      .finished(
        MatchEnding(
          outcome: outcome,
          endReason: .completed,
          yourTotalHalfPoints: state.p1HalfPoints,
          opponentTotalHalfPoints: state.p2HalfPoints)))
    return updates
  }

  private func playToEnd(_ driver: LocalMatchDriver) {
    while let state = driver.matchState, let turn = state.currentTurnIndex {
      driver.submit(
        turnIndex: turn, ideology: state.availableOptions(for: .playerOne)[turn % 3])
    }
  }

  @Test("A seeded match reports exactly what GameCore plays, turn for turn")
  func matchesGameCore() throws {
    var sawSuddenDeath = false
    for strategy in ComputerStrategy.allCases {
      for seed in UInt64(1)...15 {
        let driver = LocalMatchDriver(seed: seed)
        let recorder = UpdateRecorder()
        recorder.record(from: driver)
        driver.begin(request(strategy: strategy))
        playToEnd(driver)

        var name = ""
        if case .started(let board) = recorder.updates.first { name = board.opponentName }
        let expected = try referenceMatch(seed: seed, strategy: strategy, name: name)
        #expect(!name.isEmpty)
        #expect(recorder.updates == expected, "\(strategy), seed \(seed)")
        // Nine turns plus the start and the finish make 11 updates.
        sawSuddenDeath = sawSuddenDeath || expected.count > 11
      }
    }
    #expect(sawSuddenDeath)
  }

  @Test("Refused moves are reported and leave the match untouched")
  func refusedMovesLeaveStateAlone() {
    let driver = LocalMatchDriver(seed: 1924)
    let recorder = UpdateRecorder()
    recorder.record(from: driver)

    driver.submit(turnIndex: 0, ideology: .liberal)
    #expect(recorder.updates == [.rejected(.matchFinished)])

    driver.begin(request())
    let opening = driver.matchState
    let anchor = opening?.p1Anchor ?? .liberal

    driver.submit(turnIndex: 0, ideology: anchor.shifted(by: 2))
    #expect(recorder.updates.last == .rejected(.outOfWindow))
    #expect(driver.matchState == opening)

    driver.submit(turnIndex: 1, ideology: anchor)
    #expect(recorder.updates.last == .rejected(.staleTurn))
    #expect(driver.matchState == opening)

    playToEnd(driver)
    let final = driver.matchState
    #expect(final?.isFinished == true)
    driver.submit(turnIndex: final?.history.count ?? 0, ideology: anchor)
    #expect(recorder.updates.last == .rejected(.matchFinished))
    #expect(driver.matchState == final)
  }

  @Test("A request seed restarts the random stream and no seed continues it")
  func requestSeedControlsReplay() {
    let driver = LocalMatchDriver(seed: 7)
    let recorder = UpdateRecorder()
    recorder.record(from: driver)
    driver.begin(request())
    driver.begin(request())
    driver.begin(request(seed: 7))

    #expect(recorder.updates.count == 3)
    #expect(recorder.updates.first != recorder.updates.dropFirst().first)
    #expect(recorder.updates.first == recorder.updates.last)
  }

  @Test("Injected opponent bases and prompt pool are the ones played")
  func injectedSetupIsUsed() {
    let pool = DebatePrompts.all.filter { $0.category == .publicSpectacle }
    let driver = LocalMatchDriver(
      seed: 3, promptPool: pool, makeOpponentBases: { _ in .uniform(.reactionary) })
    driver.begin(request())

    #expect(driver.matchState?.p2Bases == .uniform(.reactionary))
    #expect(
      driver.matchState?.schedule.blocks.allSatisfy { $0.category == .publicSpectacle } == true)
  }

  @Test("Leaving discards the match and reports an idle link")
  func leaveDiscardsMatch() {
    let driver = LocalMatchDriver(seed: 5)
    let recorder = UpdateRecorder()
    recorder.record(from: driver)
    driver.begin(request())
    driver.leave()

    #expect(driver.matchState == nil)
    #expect(recorder.updates.last == .link(.idle))
  }
}

@MainActor
@Suite("MatchFlowModel on a fake driver")
struct MatchFlowModelDriverTests {
  private let driver = FakeMatchDriver()
  private let sound = SilentSoundPlayer()
  private let model: MatchFlowModel

  init() {
    model = MatchFlowModel(
      seed: 11,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: sound,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      driver: driver
    )
  }

  /// Boards after 0, 1, 2… resolved turns of one match in which both seats hold their anchor.
  private func script(turns: Int) throws -> (boards: [MatchBoard], turns: [VisibleTurnResolution]) {
    var rng = SeededRandomNumberGenerator(seed: 21)
    var state = MatchState.start(
      p1Bases: .uniform(.liberal), p2Bases: .uniform(.moderate), using: &rng)
    func board() -> MatchBoard {
      MatchBoard(
        visibleState: state.visibleState(for: .playerOne),
        opponentLook: .elephantPomp,
        opponentName: "Remote Rival")
    }
    var boards = [board()]
    var resolutions: [VisibleTurnResolution] = []
    for turn in 0..<turns {
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: .liberal)
      ).state
      let result = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: .moderate))
      state = result.state
      resolutions.append(try #require(result.resolution).visible(for: .playerOne))
      boards.append(board())
    }
    return (boards, resolutions)
  }

  @Test("Match intents go to the driver, and only its updates change the screen")
  func intentsReachDriver() throws {
    let script = try script(turns: 1)
    model.selectStrategy(.loyal)
    model.startMatch()
    #expect(driver.requests.count == 1)
    #expect(driver.requests.first?.opponentStrategy == .loyal)
    #expect(driver.requests.first?.playerBases == model.playerBases)
    #expect(driver.requests.first?.seed == nil)
    #expect(model.screen == .home)

    driver.send(.started(script.boards[0]))
    #expect(model.screen == .debate)
    #expect(model.board == script.boards[0])
    #expect(model.opponentLook == .elephantPomp)
    #expect(model.matchState == nil)

    model.tapPinwheelSlice(.liberal)
    model.castFocusedIdeology()
    #expect(driver.submissions == [.init(turnIndex: 0, ideology: .liberal)])
    #expect(!model.isRevealingTurn)

    model.playAgain()
    #expect(driver.requests.last?.seed == 11 + 10_007)

    model.returnToHome()
    #expect(driver.leaveCount == 1)
    #expect(model.visibleState == nil)
    #expect(model.screen == .home)
  }

  @Test("A resolved turn reveals, and the finish waits for the player to leave the reveal")
  func resolvedThenFinished() throws {
    let script = try script(turns: 9)
    driver.send(.started(script.boards[0]))
    driver.send(.resolved(script.turns[0], script.boards[1]))
    #expect(model.lastResolution == script.turns[0])
    #expect(model.visibleState == script.boards[1].visibleState)
    #expect(model.ballotCastHapticCount == 1)
    #expect(model.playerWinCount == 1)
    model.advanceAfterReveal()
    #expect(model.screen == .debate)

    driver.send(.resolved(script.turns[8], script.boards[9]))
    driver.send(
      .finished(MatchEnding(outcome: .youWon, yourTotalHalfPoints: 36, opponentTotalHalfPoints: 0)))
    #expect(model.activeRoute == .reveal)
    #expect(model.advanceButtonTitle == "Results")
    model.advanceAfterReveal()
    #expect(model.screen == .result)
    #expect(model.outcomeTitle == "Landslide Victory")
    #expect(model.matchCompleteHapticCount == 1)
  }

  @Test("A forfeit ends an unfinished board at once, with the driver's result and reason")
  func forfeitFinishesImmediately() throws {
    let script = try script(turns: 1)
    driver.send(.started(script.boards[1]))
    model.openRoadmap()
    driver.send(
      .finished(
        MatchEnding(
          outcome: .opponentWon,
          yourTotalHalfPoints: 1,
          opponentTotalHalfPoints: 3,
          summaryMessage: "You left the chamber.")))
    #expect(model.activeRoute == .result)
    #expect(model.outcomeTitle == "Opposition Wins")
    #expect(model.outcomeSubtitle == "You left the chamber.")
    #expect(model.playerScoreText == "0.5")
    #expect(model.opponentScoreText == "1.5")
    #expect(model.playerPose == .defeated)
    #expect(model.opponentPose == .victorious)
    #expect(sound.playedCues.last == .defeatThud)

    driver.send(.started(script.boards[0]))
    #expect(model.matchEnding == nil)
    #expect(model.playerScoreText == "0.0")
  }

  @Test("A sync replaces the whole match, including a reveal and focus in progress")
  func syncReplacesEverything() throws {
    let script = try script(turns: 5)
    driver.send(.started(script.boards[0]))
    driver.send(.resolved(script.turns[0], script.boards[1]))
    driver.send(.synced(script.boards[4]))
    #expect(!model.isRevealingTurn)
    #expect(model.board == script.boards[4])
    #expect(model.visibleState?.history.count == 4)

    model.tapPinwheelSlice(.liberal)
    #expect(model.focusedIdeology == .liberal)
    driver.send(.synced(script.boards[5]))
    #expect(model.focusedIdeology == nil)
    #expect(model.board == script.boards[5])
  }

  @Test("Every refusal is shown, and keeps the board and the player's focus")
  func refusalsAreShown() throws {
    let script = try script(turns: 0)
    driver.send(.started(script.boards[0]))
    model.tapPinwheelSlice(.liberal)
    let messages: [(MoveProblem, String)] = [
      (.staleTurn, "That turn has already closed."),
      (.alreadySubmitted, "A ballot was already recorded for this turn."),
      (.outOfWindow, "That stance is locked on the current wheel rotation."),
      (.matchFinished, "This debate has already concluded."),
      (.transportError("The telegraph is down."), "The telegraph is down."),
    ]
    for (problem, message) in messages {
      driver.send(.rejected(problem))
      #expect(model.errorMessage == message)
    }
    #expect(model.focusedIdeology == .liberal)
    #expect(model.board == script.boards[0])
    #expect(!model.isRevealingTurn)
  }

  @Test("Link changes are readable, and a stopped link shows its reason")
  func linkUpdates() {
    for status in [LinkStatus.connecting, .live, .reconnecting] {
      driver.send(.link(status))
      #expect(model.linkStatus == status)
      #expect(model.errorMessage == nil)
    }
    driver.send(.link(.stopped("This debate moved to another device.")))
    #expect(model.linkStatus == .stopped("This debate moved to another device."))
    #expect(model.errorMessage == "This debate moved to another device.")
  }

  @Test("Queue, lock and presence updates are readable and reset with the turn or match")
  func waitingUpdates() throws {
    let script = try script(turns: 1)
    let progress = QueueProgress(waitedMs: 4_000, ratingBracket: 150)
    driver.send(.searching(progress))
    #expect(model.queueProgress == progress)
    driver.send(.started(script.boards[0]))
    #expect(model.queueProgress == nil)

    driver.send(.moveLocked(turnIndex: 0))
    driver.send(.opponentLocked(turnIndex: 0))
    driver.send(.opponentPresence(isConnected: false))
    #expect(model.lockedTurnIndex == 0)
    #expect(model.opponentLockedTurnIndex == 0)
    #expect(!model.isOpponentConnected)

    driver.send(.resolved(script.turns[0], script.boards[1]))
    #expect(model.lockedTurnIndex == nil)
    #expect(model.opponentLockedTurnIndex == nil)
    driver.send(.started(script.boards[0]))
    #expect(model.isOpponentConnected)
  }

  @Test("Starting or syncing a board clears stale gameplay errors")
  func startAndSyncClearStaleGameplayError() throws {
    let script = try script(turns: 1)
    driver.send(.link(.stopped("Could not reach the chamber.")))
    #expect(model.errorMessage == "Could not reach the chamber.")

    driver.send(.started(script.boards[0]))
    #expect(model.errorMessage == nil)

    driver.send(.rejected(.staleTurn))
    #expect(model.errorMessage == "That turn has already closed.")

    driver.send(.synced(script.boards[1]))
    #expect(model.errorMessage == nil)
  }

  @Test("Active match rules come from the board and return to defaults at Home")
  func boardRulesOverrideDefaults() throws {
    let script = try script(turns: 1)
    let customRules = RuleSet(
      categoriesPerMatch: 3,
      questionsPerCategory: 3,
      standardTurns: 9,
      maxSuddenDeathTurns: 3,
      baseWinHalfPoints: 6,
      turnTimeLimitMilliseconds: 15_000
    )
    let serverBoard = MatchBoard(
      visibleState: script.boards[0].visibleState,
      rules: customRules,
      opponentLook: script.boards[0].opponentLook,
      opponentName: script.boards[0].opponentName
    )
    #expect(model.rules == .v6Offline)
    driver.send(.started(serverBoard))
    #expect(model.rules == customRules)

    let forfeitEnd = MatchEnding(
      outcome: .youWon,
      endReason: .forfeitQuit,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 0,
      summaryMessage: "Your opponent left the chamber."
    )
    driver.send(.finished(forfeitEnd))
    #expect(model.matchEnding?.endReason == .forfeitQuit)

    model.returnToHome()
    #expect(model.rules == .v6Offline)
  }
}
