import Foundation
import GameCore
import GameUI
import Testing

@MainActor
@Suite("V2 MatchFlowModel")
struct MatchFlowModelTests {
  @Test("Neutral idle start, 250ms focus guard, and two-tap pinwheel cast")
  func pinwheelTwoTapWithFocusGuard() {
    let clock = ContinuousClock()
    var now = clock.now
    let sound = SilentSoundPlayer()
    let model = MatchFlowModel(
      rules: .standardOffline,
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: sound,
      focusGuardDuration: .milliseconds(250),
      nowProvider: { now }
    )

    model.startMatch()
    #expect(model.screen == .debate)
    #expect(model.focusedIdeology == nil)
    #expect(!model.isRevealingTurn)

    let target = model.currentAnchor.shifted(by: -1)
    // First tap focuses the slice without casting
    model.tapPinwheelSlice(target)
    #expect(model.focusedIdeology == target)
    #expect(!model.isRevealingTurn)

    // Immediate accidental double-tap within 250ms is guarded on BOTH tapPinwheelSlice and castFocusedIdeology
    now = now.advanced(by: .milliseconds(100))
    model.tapPinwheelSlice(target)
    #expect(!model.isRevealingTurn)
    model.castFocusedIdeology()
    #expect(!model.isRevealingTurn)

    // Second tap through tapPinwheelSlice after 250ms casts cleanly
    now = now.advanced(by: .milliseconds(200))
    model.tapPinwheelSlice(target)
    #expect(model.isRevealingTurn)
    #expect(model.focusedIdeology == nil)
    #expect(model.ballotCastHapticCount == 1)

    // Verify castFocusedIdeology also casts cleanly after 250ms on Turn 2
    model.advanceAfterReveal()
    let turn2Target = model.currentAnchor
    model.tapPinwheelSlice(turn2Target)
    now = now.advanced(by: .milliseconds(300))
    model.castFocusedIdeology()
    #expect(model.isRevealingTurn)
    #expect(model.ballotCastHapticCount == 2)
  }

  @Test("Locked slice taps are ignored cleanly")
  func lockedSliceIsIgnored() {
    let model = MatchFlowModel(
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch()
    let locked = model.currentAnchor.shifted(by: 2)
    #expect(!model.availableOptions.contains(locked))
    model.tapPinwheelSlice(locked)
    #expect(model.focusedIdeology == nil)
    #expect(!model.isRevealingTurn)
  }

  @Test("Alignment Quiz offers 3 questions per category across all 5 ideologies")
  func alignmentQuizFlow() throws {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 99,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )

    // Verify stepping back in Quiz preserves prior answers without discarding progress
    model.openAlignmentQuiz()
    model.selectQuizAnswer(.reactionary)
    model.advanceQuiz()
    #expect(model.quizIndex == 1)
    model.previousQuizQuestion()
    #expect(model.quizIndex == 0)
    #expect(model.currentQuizLeaning == .reactionary)
    model.previousQuizQuestion()
    #expect(model.screen == .home)

    model.openAlignmentQuiz()
    #expect(model.screen == .quiz)
    #expect(model.quizQuestions.count == TopicCategory.allCases.count * 3)

    // Assign every category a distinct ideology including Conservative and Reactionary
    let categoryTargets: [TopicCategory: Ideology] = [
      .monetarySurrealism: .reactionary,
      .impossibleTransit: .conservative,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .moderate,
      .celestialCustoms: .liberal,
    ]
    for question in model.quizQuestions {
      #expect(question.choices.count == 5)
      let pick = categoryTargets[question.category] ?? .moderate
      #expect(question.choices.contains { $0.ideology == pick })
      model.selectQuizAnswer(pick)
      #expect(model.canAdvanceQuiz)
      model.advanceQuiz()
    }

    #expect(model.screen == .debate)
    let saved = try store.loadBaseProfile(accountKey: ProfileAccountKey.guest)
    #expect(saved?.base(for: .monetarySurrealism) == .reactionary)
    #expect(saved?.base(for: .impossibleTransit) == .conservative)
    #expect(saved?.base(for: .publicSpectacle) == .radical)
  }

  @Test("Invalid saved look is preserved for fallback UI and errors survive startMatch")
  func invalidLookPreservedAndErrorsSurvive() throws {
    let store = InMemoryCandidateProfileStore()
    var invalidLook = CandidateLook.boarMagnate
    invalidLook.accessory = "mystery_monocle_v99"
    try store.saveLook(invalidLook, accountKey: ProfileAccountKey.guest)
    var customMap = CategoryBaseProfile.defaultSurrealProfile.bases
    customMap[.monetarySurrealism] = .reactionary
    let customBases = CategoryBaseProfile(bases: customMap, defaultBase: .liberal)
    try store.saveBaseProfile(customBases, accountKey: ProfileAccountKey.guest)

    let model = MatchFlowModel(
      seed: 123,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )

    #expect(!model.playerLook.isValid)
    #expect(model.playerLook.accessory == "mystery_monocle_v99")
    #expect(model.playerBases.base(for: .monetarySurrealism) == .reactionary)
    #expect(model.errorMessage != nil)

    model.startMatch()
    #expect(model.errorMessage != nil)
    // Gameplay focus/cast/returnToHome must NOT wipe an undismissed persistence notice
    model.tapPinwheelSlice(model.currentAnchor)
    #expect(model.errorMessage != nil)
    model.castBallot(model.currentAnchor)
    #expect(model.errorMessage != nil)
    model.returnToHome()
    #expect(model.errorMessage != nil)
    model.dismissError()
    #expect(model.errorMessage == nil)
  }

  @Test("Opponent base can naturally match player base across seeded matches (BOTH 2x reachable)")
  func opponentBaseCanMatchPlayerBase() {
    var sawSharedBase = false
    for seed in UInt64(1)...40 {
      let model = MatchFlowModel(
        seed: seed,
        profileStore: InMemoryCandidateProfileStore(),
        soundPlayer: SilentSoundPlayer()
      )
      model.startMatch()
      if model.currentPlayerBase == model.currentOpponentBase {
        sawSharedBase = true
        break
      }
    }
    #expect(sawSharedBase)
  }

  @Test("Full 3x3=9 match plays deterministically across two seeded runs and Play Again resets")
  func fullNineTurnMatchAndReplay() {
    func playSeededRun(seed: UInt64) -> ([VisibleTurnResolution], Int, Int, [SoundCue]) {
      let clock = ContinuousClock()
      var now = clock.now
      let sound = SilentSoundPlayer()
      let model = MatchFlowModel(
        seed: seed,
        profileStore: InMemoryCandidateProfileStore(),
        soundPlayer: sound,
        focusGuardDuration: .milliseconds(250),
        nowProvider: { now }
      )
      model.startMatch()

      var turns = 0
      while model.screen != .result, turns < 15 {
        let pick = model.availableOptions[turns % model.availableOptions.count]
        model.tapPinwheelSlice(pick)
        now = now.advanced(by: .milliseconds(300))
        model.tapPinwheelSlice(pick)
        #expect(model.isRevealingTurn)
        model.advanceAfterReveal()
        turns += 1
      }

      #expect(model.screen == .result)
      #expect(turns >= 9)
      #expect(model.matchCompleteHapticCount == 1)

      let history = model.visibleState?.history ?? []
      let myPts = model.visibleState?.myHalfPoints ?? 0
      let oppPts = model.visibleState?.opponentHalfPoints ?? 0
      model.playAgain()
      #expect(model.screen == .debate)
      #expect(model.visibleState?.history.isEmpty == true)
      return (history, myPts, oppPts, sound.playedCues)
    }

    let first = playSeededRun(seed: 2026)
    let second = playSeededRun(seed: 2026)
    #expect(first.0 == second.0)
    #expect(first.1 == second.1)
    #expect(first.2 == second.2)
    // Verify finale cue matches outcome (no victory fanfare on loss)
    if first.1 < first.2 {
      #expect(first.3.contains(.defeatThud))
    }
  }

  @Test("Wardrobe customizer persists archetype, accessory, and silk tint")
  func customizerPersistsLook() throws {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 7,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )

    model.openCustomizer()
    model.selectArchetype(face: "octopus")
    model.selectAccessory("top_hat")
    model.selectAccessoryColor("cobalt")
    model.closeCustomizer()

    #expect(model.screen == .home)
    let persisted = try store.loadLook(accountKey: ProfileAccountKey.guest)
    #expect(persisted?.face == "octopus")
    #expect(persisted?.accessory == "top_hat")
    #expect(persisted?.accessoryColor == "cobalt")
  }

  @Test(
    "focusedRebuttal updates immediately on slice tap and clears on reveal; tie title has no em dash"
  )
  func focusedRebuttalAndTieTitle() {
    let clock = ContinuousClock()
    var now = clock.now
    let model = MatchFlowModel(
      rules: .standardOffline,
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .milliseconds(250),
      nowProvider: { now }
    )

    model.startMatch()
    #expect(model.focusedRebuttal == nil)
    #expect(model.focusedRebuttalLine == nil)

    let target = model.currentAnchor.shifted(by: -1)
    model.tapPinwheelSlice(target)
    #expect(model.focusedRebuttal?.ideology == target)
    #expect(model.focusedRebuttalLine?.isEmpty == false)

    now = now.advanced(by: .milliseconds(300))
    model.tapPinwheelSlice(target)
    #expect(model.isRevealingTurn)
    #expect(model.focusedRebuttal == nil)
    #expect(model.revealPunchline?.line.isEmpty == false)

    // Verify tie revealTitle has no em dash
    let tieModel = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1924, initialStage: "reveal-tie")
    )
    #expect(tieModel.revealTitle == "Tie: Deadlock (0.0)")
    #expect(!tieModel.revealTitle.contains("—"))
  }

  @Test("Margin-scaled outcomeTitle distinguishes narrow, decisive, and landslide wins")
  func marginScaledOutcomeTitles() {
    final class StubDriver: MatchDriving {
      var sink: (@MainActor (MatchUpdate) -> Void)?
      func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) { self.sink = sink }
      func begin(_ request: MatchRequest) {}
      func submit(turnIndex: Int, ideology: Ideology) {}
      func leave() {}
    }

    func titleForMargin(yourHalfPoints: Int, oppHalfPoints: Int) -> String {
      let driver = StubDriver()
      let model = MatchFlowModel(
        seed: 1,
        profileStore: InMemoryCandidateProfileStore(),
        soundPlayer: SilentSoundPlayer(),
        driver: driver
      )
      driver.sink?(
        .finished(
          MatchEnding(
            outcome: .youWon,
            endReason: .completed,
            yourTotalHalfPoints: yourHalfPoints,
            opponentTotalHalfPoints: oppHalfPoints
          )
        )
      )
      return model.outcomeTitle
    }

    #expect(titleForMargin(yourHalfPoints: 5, oppHalfPoints: 4) == "Narrow Victory")
    #expect(titleForMargin(yourHalfPoints: 7, oppHalfPoints: 4) == "Narrow Victory")
    #expect(titleForMargin(yourHalfPoints: 8, oppHalfPoints: 4) == "Decisive Victory")
    #expect(titleForMargin(yourHalfPoints: 11, oppHalfPoints: 4) == "Decisive Victory")
    #expect(titleForMargin(yourHalfPoints: 12, oppHalfPoints: 4) == "Landslide Victory")
  }

  @Test("MatchLaunchConfiguration parses --surrealpolitik-arena-preset cleanly")
  func arenaPresetLaunchParsing() {
    let defaultConfig = MatchLaunchConfiguration.fromProcessArguments(["Surrealpolitik"])
    #expect(defaultConfig.arenaPreset == nil)
    #expect(defaultConfig.resolvedArenaMetrics == .frostedEditorial)

    let sheerConfig = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "sheer",
    ])
    #expect(sheerConfig.arenaPreset == "sheer")
    #expect(sheerConfig.resolvedArenaMetrics == .sheerStage)

    let belowDialConfig = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "belowDial",
    ])
    #expect(belowDialConfig.arenaPreset == "belowDial")
    #expect(belowDialConfig.resolvedArenaMetrics == .belowDialFooter)

    let broadsheetConfig = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "broadsheetCurtain",
    ])
    #expect(broadsheetConfig.resolvedArenaMetrics == .broadsheetCurtain)

    let dualConfig = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "dualCurtain",
    ])
    #expect(dualConfig.resolvedArenaMetrics == .dualCurtain)

    let velvetConfig = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "velvetCurtain",
    ])
    #expect(velvetConfig.resolvedArenaMetrics == .velvetCurtain)

    let expandingCrimson = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "expandingCurtain",
      "--surrealpolitik-curtain-tint", "crimson",
    ])
    #expect(
      expandingCrimson.resolvedArenaMetrics
        == DebateArenaMetrics.expandingCurtain.withCurtainPalette(.operaCrimson)
    )

    let hangingCobalt = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "hangingSign",
      "--surrealpolitik-curtain-tint", "cobalt",
    ])
    #expect(
      hangingCobalt.resolvedArenaMetrics
        == DebateArenaMetrics.hangingSign.withCurtainPalette(.midnightCobalt)
    )

    let marqueeEmerald = MatchLaunchConfiguration.fromProcessArguments([
      "Surrealpolitik", "--surrealpolitik-arena-preset", "marqueeBanner",
      "--surrealpolitik-curtain-tint", "emerald",
    ])
    #expect(
      marqueeEmerald.resolvedArenaMetrics
        == DebateArenaMetrics.marqueeBanner.withCurtainPalette(.parlorEmerald)
    )

    let defaultModel = MatchFlowModel(
      seed: 1,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: defaultConfig
    )
    #expect(defaultModel.debugArenaPresetOverride == nil)
    #expect(defaultModel.arenaMetrics == .frostedEditorial)

    let model = MatchFlowModel(
      seed: 1,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: sheerConfig
    )
    #expect(model.debugArenaPresetOverride == .sheerStage)
    #expect(model.arenaMetrics == .sheerStage)
  }

  @Test("Double-timeout reveal uses distinct subtitle instead of same-stance copy")
  func doubleTimeoutRevealSubtitle() {
    final class StubDriver: MatchDriving {
      var sink: (@MainActor (MatchUpdate) -> Void)?
      func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) { self.sink = sink }
      func begin(_ request: MatchRequest) {}
      func submit(turnIndex: Int, ideology: Ideology) {}
      func leave() {}
    }

    let driver = StubDriver()
    let model = MatchFlowModel(
      seed: 1,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      driver: driver
    )
    var rng = SeededRandomNumberGenerator(seed: 1)
    let state = MatchState.start(
      p1Bases: .defaultSurrealProfile,
      p2Bases: .uniform(.conservative),
      rules: .standardOnline,
      using: &rng
    )
    let board = MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: .standardOnline,
      opponentLook: .vultureSenator,
      opponentName: "Rival",
      isOnline: true
    )
    let doubleTimeout = VisibleTurnResolution(
      turnIndex: 0,
      isSuddenDeath: false,
      category: state.currentCategory,
      prompt: state.currentPrompt ?? DebatePrompts.all[0],
      yourBase: .liberal,
      opponentBase: .conservative,
      yourMove: nil,
      opponentMove: nil,
      yourAnchorAfter: .liberal,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 0
    )
    driver.sink?(.started(board))
    driver.sink?(.resolved(doubleTimeout, board))

    #expect(model.revealTitle == "Tie: Deadlock (0.0)")
    #expect(model.revealSubtitle == "Both lecterns missed the bell.")
    #expect(model.revealPunchline?.line.lowercased().contains("silent") == true)
  }
}
