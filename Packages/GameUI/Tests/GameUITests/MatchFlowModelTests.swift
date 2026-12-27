import GameCore
import GameUI
import Testing

@Suite("MatchFlowModel")
struct MatchFlowModelTests {
  @Test("Full 5-turn offline match reaches result with valid outcome and history")
  func fullFiveTurnOfflineMatch() throws {
    let model = MatchFlowModel(rules: .standardOffline, seed: 1924)
    #expect(model.screen == .chooseBase)
    #expect(model.chosenBase == .radical)
    #expect(model.selectedStrategy == .optimal)

    model.selectBase(.liberal)
    model.selectStrategy(.loyal)
    #expect(model.chosenBase == .liberal)
    #expect(model.selectedStrategy == .loyal)

    model.startMatch()
    #expect(model.screen == .debate)
    #expect(model.selectedIdeology == .liberal)
    #expect(model.completedTurnCount == 0)
    #expect(model.totalStandardTurns == 5)
    #expect(model.turnLabel == "TURN 1 OF 5")

    var turnsPlayed = 0
    while model.screen == .debate, turnsPlayed < model.rules.maxTotalTurns {
      let pick = Ideology.allCases[turnsPlayed % Ideology.allCases.count]
      model.selectIdeology(pick)
      #expect(model.selectedIdeology == pick)

      model.castBallot()
      #expect(model.isRevealingTurn)
      #expect(model.lastResolution != nil)
      #expect(model.errorMessage == nil)

      model.advanceAfterReveal()
      turnsPlayed += 1
    }

    #expect(turnsPlayed >= 5)
    #expect(model.screen == .result)
    #expect(model.completedTurnCount == turnsPlayed)
    #expect(model.matchCompleteHapticCount == 1)

    let state = try #require(model.matchState)
    #expect(state.isFinished)
    #expect(state.history.count == turnsPlayed)
    #expect(["VICTORY", "DEFEAT", "DRAW"].contains(model.outcomeTitle))
  }

  @Test("Inline turn reveal locks selection and increments monotonic trigger counters")
  func inlineTurnRevealAndCounters() throws {
    let model = MatchFlowModel(rules: .standardOffline, seed: 2026)
    model.startMatch()

    let turnOnePrompt = model.currentPrompt
    #expect(model.turnLabel == "TURN 1 OF 5")
    #expect(!model.isRevealingTurn)
    #expect(model.revealHeadline == nil)

    model.selectIdeology(.moderate)
    #expect(model.selectedIdeology == .moderate)

    model.castBallot()
    #expect(model.isRevealingTurn)
    let resolution = try #require(model.lastResolution)
    #expect(resolution.turnIndex == 0)
    #expect(resolution.yourMove == .moderate)
    #expect(model.turnLabel == "TURN 1 OF 5")
    #expect(model.currentPrompt == turnOnePrompt)
    #expect(model.revealHeadline != nil)
    #expect(model.advanceButtonTitle == "NEXT TURN")

    #expect(model.playerShoutCount == 1)
    #expect(model.opponentShoutCount == 1)
    #expect(model.ballotCastHapticCount == 1)

    // Selection changes are ignored while revealing a resolved turn.
    model.selectIdeology(.reactionary)
    #expect(model.selectedIdeology == .moderate)

    model.advanceAfterReveal()
    #expect(!model.isRevealingTurn)
    #expect(model.lastResolution == nil)
    #expect(model.revealHeadline == nil)
    #expect(model.selectedIdeology == model.chosenBase)
    #expect(model.turnLabel == "TURN 2 OF 5")

    // Casting a second turn increments monotonic counters again.
    model.castBallot()
    #expect(model.playerShoutCount == 2)
    #expect(model.opponentShoutCount == 2)
    #expect(model.ballotCastHapticCount == 2)
  }

  @Test("Sudden death and draw flow transitions through labels into result")
  func suddenDeathAndDrawFlow() throws {
    let tieRules = RuleSet(
      standardTurns: 1,
      maxSuddenDeathTurns: 2,
      baseWinHalfPoints: 0,
      adjacentWinHalfPoints: 0,
      farWinHalfPoints: 0
    )
    let model = MatchFlowModel(rules: tieRules, seed: 77)
    model.startMatch()

    #expect(model.turnLabel == "TURN 1 OF 1")
    model.castBallot()
    #expect(model.isRevealingTurn)
    #expect(model.turnLabel == "TURN 1 OF 1")
    #expect(model.revealHeadline == "STANDOFF \u{00B7} NO POINTS")
    #expect(model.advanceButtonTitle == "SUDDEN DEATH")

    model.advanceAfterReveal()
    #expect(model.screen == .debate)
    #expect(model.turnLabel == "SUDDEN DEATH 1 OF 2")

    model.castBallot()
    #expect(model.turnLabel == "SUDDEN DEATH 1 OF 2")
    #expect(model.advanceButtonTitle == "SUDDEN DEATH")

    model.advanceAfterReveal()
    #expect(model.screen == .debate)
    #expect(model.turnLabel == "SUDDEN DEATH 2 OF 2")

    model.castBallot()
    #expect(model.turnLabel == "SUDDEN DEATH 2 OF 2")
    #expect(model.advanceButtonTitle == "SEE RESULT")

    model.advanceAfterReveal()
    #expect(model.screen == .result)
    #expect(model.outcomeTitle == "DRAW")
    #expect(model.completedTurnCount == 3)
    #expect(model.matchCompleteHapticCount == 1)

    let state = try #require(model.matchState)
    #expect(state.phase == .finished(.draw))
  }

  @Test("visibleState drives score, turn count, opponent base, and outcome projections")
  func visibleStateDrivesProjections() throws {
    let model = MatchFlowModel(rules: .standardOffline, seed: 1924)
    #expect(model.visibleState == nil)
    model.startMatch()

    var steps = 0
    while model.screen == .debate, steps < model.rules.maxTotalTurns {
      model.castBallot()
      let view = try #require(model.visibleState)
      #expect(view.seat == .playerOne)
      #expect(model.lastResolution == view.history.last)
      #expect(model.playerScoreText == HalfPointFormatter.formatScore(view.myHalfPoints))
      #expect(model.opponentScoreText == HalfPointFormatter.formatScore(view.opponentHalfPoints))
      #expect(model.completedTurnCount == view.history.count)
      #expect(model.opponentBase == view.opponentBase)
      model.advanceAfterReveal()
      steps += 1
    }

    let final = try #require(model.visibleState)
    let expectedTitle =
      switch final.phase {
      case .finished(.youWon): "VICTORY"
      case .finished(.opponentWon): "DEFEAT"
      case .finished(.draw), .awaitingMoves: "DRAW"
      }
    #expect(final.isFinished)
    #expect(model.outcomeTitle == expectedTitle)
  }

  @Test("playAgain and returnToBaseSelection reset state and advance deterministic seed")
  func playAgainAndReturnToBaseSelection() throws {
    let model = MatchFlowModel(rules: .standardOffline, seed: 1924)
    model.selectBase(.conservative)
    model.selectStrategy(.random)
    model.startMatch()

    let firstMatchPrompts = try #require(model.matchState?.prompts)
    model.castBallot()
    #expect(model.isRevealingTurn)

    model.playAgain()
    #expect(model.screen == .debate)
    #expect(model.chosenBase == .conservative)
    #expect(model.selectedStrategy == .random)
    #expect(model.selectedIdeology == .conservative)
    #expect(!model.isRevealingTurn)
    #expect(model.completedTurnCount == 0)
    #expect(model.errorMessage == nil)

    let secondMatchPrompts = try #require(model.matchState?.prompts)
    #expect(secondMatchPrompts != firstMatchPrompts)

    // Determinism check: a second model with the same seed gets the exact same second-match prompts.
    let mirror = MatchFlowModel(rules: .standardOffline, seed: 1924)
    mirror.selectBase(.conservative)
    mirror.selectStrategy(.random)
    mirror.startMatch()
    mirror.playAgain()
    #expect(mirror.matchState?.prompts == secondMatchPrompts)

    model.returnToBaseSelection()
    #expect(model.screen == .chooseBase)
    #expect(model.matchState == nil)
    #expect(model.lastResolution == nil)
    #expect(model.errorMessage == nil)
    #expect(model.chosenBase == .conservative)
  }

  @Test("MatchLaunchConfiguration parses arguments and initializes all four stages")
  func launchConfigurationParsingAndStages() {
    let parsed = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik",
      "--surrealpolitik-seed", "4242",
      "--surrealpolitik-stage", "reveal",
    ])
    #expect(parsed.initialSeed == 4242)
    #expect(parsed.initialStage == "reveal")

    let empty = MatchLaunchConfiguration.fromProcessArguments(["Surrealpolitik"])
    #expect(empty.initialSeed == nil)
    #expect(empty.initialStage == nil)

    let chooseBaseModel = MatchFlowModel(
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1924, initialStage: "choose-base")
    )
    #expect(chooseBaseModel.screen == .chooseBase)
    #expect(chooseBaseModel.matchState == nil)

    let debateModel = MatchFlowModel(
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1924, initialStage: "debate")
    )
    #expect(debateModel.screen == .debate)
    #expect(!debateModel.isRevealingTurn)
    #expect(debateModel.completedTurnCount == 1)
    #expect(debateModel.turnLabel == "TURN 2 OF 5")

    let revealModel = MatchFlowModel(
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1924, initialStage: "reveal")
    )
    #expect(revealModel.screen == .debate)
    #expect(revealModel.isRevealingTurn)
    #expect(revealModel.lastResolution != nil)

    let resultModel = MatchFlowModel(
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1924, initialStage: "result")
    )
    #expect(resultModel.screen == .result)
    #expect(resultModel.matchState?.isFinished == true)
    #expect(resultModel.completedTurnCount >= 5)
  }

  @Test("HalfPointFormatter formats integer half-points accurately without Double")
  func halfPointFormatterOutputs() {
    #expect(HalfPointFormatter.formatScore(0) == "0.0")
    #expect(HalfPointFormatter.formatScore(1) == "0.5")
    #expect(HalfPointFormatter.formatScore(2) == "1.0")
    #expect(HalfPointFormatter.formatScore(3) == "1.5")
    #expect(HalfPointFormatter.formatScore(4) == "2.0")

    #expect(HalfPointFormatter.formatDelta(0) == "0")
    #expect(HalfPointFormatter.formatDelta(1) == "+0.5")
    #expect(HalfPointFormatter.formatDelta(2) == "+1.0")
    #expect(HalfPointFormatter.formatDelta(3) == "+1.5")
    #expect(HalfPointFormatter.formatDelta(4) == "+2.0")

    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 0) == "0x")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 1) == "0.5x")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 2) == "1x")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 3) == "1.5x")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 4) == "2x")
  }
}
