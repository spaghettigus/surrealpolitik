import Foundation
import GameCore
import GameUI
import SwiftUI
import Testing
import UIKit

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

  @Test("Legacy v5 ignores locked slices; v6 focuses and casts shuttered Flip-Flop moves")
  func lockedSliceAndV6FlipFlop() {
    // 1. Legacy v5 (allowFlipFlop == false): shuttered slice is ignored cleanly
    let v5Model = MatchFlowModel(
      rules: .v5Offline,
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    v5Model.startMatch()
    let v5Locked = v5Model.currentAnchor.shifted(by: 2)
    #expect(!v5Model.availableOptions.contains(v5Locked))
    v5Model.tapPinwheelSlice(v5Locked)
    #expect(v5Model.focusedIdeology == nil)
    #expect(!v5Model.isRevealingTurn)

    // 2. Default v6 (allowFlipFlop == true): shuttered slice focuses as Flip-Flop and casts on 2nd tap
    let clock = ContinuousClock()
    var now = clock.now
    let v6Model = MatchFlowModel(
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .milliseconds(250),
      nowProvider: { now }
    )
    v6Model.startMatch()
    let flipTarget = v6Model.currentAnchor.shifted(by: 2)
    #expect(!v6Model.availableOptions.contains(flipTarget))
    #expect(v6Model.legalMoves.contains(flipTarget))
    let untaxedWinPts = Scoring.halfPointsForWin(
      pick: flipTarget,
      base: v6Model.currentPlayerBase,
      partyBase: v6Model.currentPlayerPartyBase,
      isFlipFlop: false,
      rules: v6Model.rules
    )
    let taxedWinPts = v6Model.winHalfPoints(for: flipTarget)
    #expect(taxedWinPts == max(v6Model.rules.minWinHalfPoints, untaxedWinPts - 2))

    v6Model.tapPinwheelSlice(flipTarget)
    #expect(v6Model.focusedIdeology == flipTarget)
    #expect(v6Model.isFocusedFlipFlop == true)
    #expect(v6Model.pinwheelCaption.contains("Flip-Flop"))

    // 250ms focus guard protects against accidental double-tap on Flip-Flop too
    now = now.advanced(by: .milliseconds(100))
    v6Model.tapPinwheelSlice(flipTarget)
    #expect(!v6Model.isRevealingTurn)

    now = now.advanced(by: .milliseconds(200))
    v6Model.tapPinwheelSlice(flipTarget)
    #expect(v6Model.isRevealingTurn)
    #expect(v6Model.lastResolution?.yourMove == flipTarget)
    #expect(v6Model.lastResolution?.yourMoveWasFlipFlop == true)
    #expect(v6Model.lastResolution?.yourAnchorAfter == flipTarget)
    if v6Model.lastResolution?.winner == .you {
      #expect(v6Model.lastResolution?.yourDeltaHalfPoints == taxedWinPts)
    }
  }

  @Test("Practice Leave button and Party Reveal Close exit cleanly to Home without hardstuck state")
  func antiHardstuckExitsToHome() {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )
    let originalParty = model.activeParty.id

    // Practice match -> leavePracticeMatch() returns cleanly to Home
    model.startMatch(playSound: false)
    #expect(model.screen == .debate)
    model.leavePracticeMatch()
    #expect(model.screen == .home)
    #expect(model.visibleState == nil)

    // Quiz -> PartyReveal -> exitQuizToHome() returns cleanly to Home without overwriting saved party
    model.openAlignmentQuiz(questionsPerCategory: 1)
    while model.screen == .quiz {
      model.selectQuizAnswer(.conservative)
      model.advanceQuiz()
    }
    #expect(model.screen == .quizResult)
    model.exitQuizToHome()
    #expect(model.screen == .home)
    #expect(model.activeParty.id == originalParty)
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

    #expect(model.screen == .quizResult)
    #expect(model.latestQuizEvaluation != nil)
    #expect(model.selectedPartyIdInReveal != nil)
    model.confirmPartySelectionAndFinishQuiz()
    #expect(model.screen == .home)
    let saved = try store.loadBaseProfile(accountKey: ProfileAccountKey.guest)
    #expect(saved?.base(for: .monetarySurrealism) == .reactionary)
    #expect(saved?.base(for: .impossibleTransit) == .conservative)
    #expect(saved?.base(for: .publicSpectacle) == .radical)
    #expect(store.loadPartyId(accountKey: ProfileAccountKey.guest) == model.activeParty.id)
  }

  @Test("Invalid saved look is preserved for fallback UI and errors survive startMatch")
  func invalidLookPreservedAndErrorsSurvive() throws {
    let store = InMemoryCandidateProfileStore()
    var invalidLook = CandidateLook.boarMagnate
    invalidLook.hat = "mystery_monocle_v99"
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
    #expect(model.playerLook.hat == "mystery_monocle_v99")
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
        rules: .standardOffline,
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

  @Test(
    "Wardrobe Option A persists free 9-slot mixes, previews Pass #1 live, and reverts locked preview on Done"
  )
  func customizerPersistsLookAndHandlesPassPreview() throws {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 7,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )

    model.openCustomizer()
    model.selectPart("octopus", for: .head)
    model.selectPart("tentacles", for: .arms)
    model.selectPart("talons", for: .legs)
    model.selectPart("carnation", for: .lapel)
    model.selectSilkColor("cobalt")
    #expect(!model.isPreviewingLockedPassItems)

    // Audition Pass #1 items live on stage without polluting owned playerLook
    model.selectPart("gilded_fez", for: .hat)
    model.selectPart("cat_eye", for: .glasses)
    #expect(model.isPreviewingLockedPassItems)
    #expect(model.previewedLockedPassItems.count == 2)
    #expect(model.activeWardrobeLook.hat == "gilded_fez")
    #expect(model.activeWardrobeLook.glasses == "cat_eye")
    #expect(model.playerLook.hat == "top_hat")
    #expect(model.playerLook.glasses == "none")

    // Picking a free base item during a Pass preview updates BOTH owned playerLook AND live preview
    model.selectPart("pistons", for: .legs)
    model.selectSilkColor("emerald")
    #expect(model.playerLook.legs == "pistons")
    #expect(model.activeWardrobeLook.legs == "pistons")
    #expect(model.activeWardrobeLook.silkColor == "emerald")
    #expect(model.activeWardrobeLook.hat == "gilded_fez")
    #expect(model.isPreviewingLockedPassItems)

    // Explicit Revert restores owned look on stage immediately without losing the free picks
    model.revertLockedWardrobePreview()
    #expect(!model.isPreviewingLockedPassItems)
    #expect(model.activeWardrobeLook.hat == "top_hat")
    #expect(model.activeWardrobeLook.glasses == "none")
    #expect(model.activeWardrobeLook.legs == "pistons")

    // Custom per-element coloring requires Object Mastery (15 debates -> Hand-Inked Original);
    // at 0 debates it auditions live in preview, and once mastered it clamps via TintGamut and persists!
    model.selectSlotColor(0x00FF00, for: .head)
    #expect(model.playerLook.tintRGB(for: .head) == nil)
    #expect(model.activeWardrobeLook.tintRGB(for: .head) != nil)
    #expect(model.isPreviewingLockedPassItems)
    model.revertLockedWardrobePreview()

    model.updateItemMastery([
      "head:octopus": 15, "outfit:morning_coat": 15,
      "stage:\(StageCatalog.standardBroadsheetId)": 10,
    ])
    model.selectSlotColor(0x00FF00, for: .head)  // raw neon green -> clamped into TintGamut!
    let clampedHead = try #require(model.playerLook.tintRGB(for: .head))
    #expect(TintGamut.isAllowed(clampedHead))
    #expect(clampedHead != 0x00FF00)
    model.selectSlotColor(0x993440, for: .outfit)
    #expect(model.playerLook.tintRGB(for: .outfit) == 0x993440)

    // Switching to another owned wearable in the same slot with 0 debates clears stale unmastered
    // tint AND sets a visible wardrobeStatusNotice (never silent!) so playerLook never drifts into
    // a server-rejected `unownedItem` state!
    model.selectPart("opera_tux", for: .outfit)
    #expect(model.playerLook.outfit == "opera_tux")
    #expect(model.playerLook.tintRGB(for: .outfit) == nil)
    #expect(model.wardrobeStatusNotice != nil)
    model.selectPart("morning_coat", for: .outfit)
    model.selectSlotColor(0x993440, for: .outfit)
    #expect(model.playerLook.tintRGB(for: .outfit) == 0x993440)

    // Switching stage theme away from a mastered theme with custom curtain ink to an unmastered
    // owned theme clears stale unmastered curtainColor AND surfaces a visible notice.
    var customCurtainStage = model.playerStageLook
    customCurtainStage.curtainColor = 0x104A38
    model.applyStagePreset(
      StagePreset(
        id: "curtain_test",
        displayName: "Curtain Test",
        shortLabel: "Curtain",
        look: customCurtainStage,
        unlock: .baseFree
      )
    )
    #expect(model.playerStageLook.curtainColor == 0x104A38)
    model.updateItemMastery([
      "head:octopus": 15, "outfit:morning_coat": 15,
    ])
    #expect(model.savedUnmasteredInkCount == 1)
    model.resetSavedUnmasteredInks()
    #expect(model.savedUnmasteredInkCount == 0)
    #expect(model.playerStageLook.curtainColor == nil)
    // Re-apply with mastery then strip on unmastered theme swap to verify visible notice:
    model.updateItemMastery([
      "head:octopus": 15, "outfit:morning_coat": 15,
      "stage:\(StageCatalog.standardBroadsheetId)": 10,
    ])
    model.applyStagePreset(
      StagePreset(
        id: "curtain_test_2",
        displayName: "Curtain Test",
        shortLabel: "Curtain",
        look: customCurtainStage,
        unlock: .baseFree
      )
    )
    model.updateItemMastery(["head:octopus": 15, "outfit:morning_coat": 15])
    model.selectStagePart(StageCatalog.standardBroadsheetId, for: .theme)
    #expect(model.playerStageLook.curtainColor == nil)
    #expect(model.wardrobeStatusNotice != nil)

    // Auditioning a Season 1 Dance emote previews live (.dancing pose) without overwriting saved dance
    model.selectEmote("charleston", for: .dance)
    #expect(model.customizerPreviewPose == .dancing)
    #expect(model.isPreviewingLockedPassItems)
    #expect(model.activeWardrobeLook.dance == "charleston")
    #expect(model.playerLook.dance == "gentle_sway")

    // Re-enter Pass preview, cycle pose, and verify Done reverts locked items & emotes while saving owned mix & colors
    model.selectPart("gilded_fez", for: .hat)
    #expect(model.isPreviewingLockedPassItems)
    model.setCustomizerPreviewPose(.idle)
    model.cycleCustomizerPreviewPose()
    #expect(model.customizerPreviewPose == .speaking)

    model.closeCustomizer()

    #expect(model.screen == .home)
    #expect(!model.isPreviewingLockedPassItems)
    let persisted = try store.loadLook(accountKey: ProfileAccountKey.guest)
    #expect(persisted?.head == "octopus")
    #expect(persisted?.arms == "tentacles")
    #expect(persisted?.legs == "pistons")
    #expect(persisted?.lapel == "carnation")
    #expect(persisted?.hat == "top_hat")
    #expect(persisted?.glasses == "none")
    #expect(persisted?.silkColor == "emerald")
    #expect(persisted?.dance == "gentle_sway")
    #expect(persisted?.tintRGB(for: .outfit) == 0x993440)
    #expect(persisted?.tintRGB(for: .head) == clampedHead)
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
    #expect(tieModel.revealTitle == "Tie: Deadlock (0%)")
    #expect(!tieModel.revealTitle.contains("—"))
  }

  @Test(
    "Margin-scaled outcomeTitle distinguishes narrow, decisive, and landslide wins across v6 and v5"
  )
  func marginScaledOutcomeTitles() {
    final class StubDriver: MatchDriving {
      var sink: (@MainActor (MatchUpdate) -> Void)?
      func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) { self.sink = sink }
      func begin(_ request: MatchRequest) {}
      func submit(turnIndex: Int, ideology: Ideology) {}
      func leave() {}
    }

    func titleForMargin(
      rules: RuleSet,
      yourHalfPoints: Int,
      oppHalfPoints: Int
    ) -> String {
      let driver = StubDriver()
      let model = MatchFlowModel(
        rules: rules,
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

    // RuleSet v6 Live Poll (0..200 scale) — exact 30 Narrow vs 32 Decisive boundary & 100% Sweep
    #expect(
      titleForMargin(rules: .v6Offline, yourHalfPoints: 115, oppHalfPoints: 85) == "Narrow Victory")
    #expect(
      titleForMargin(rules: .v6Offline, yourHalfPoints: 116, oppHalfPoints: 84)
        == "Decisive Victory")
    #expect(
      titleForMargin(rules: .v6Offline, yourHalfPoints: 200, oppHalfPoints: 0)
        == "100% Landslide Sweep!")

    // RuleSet v6 Mathematical Knockout (< 15 turns played) & 100% Landslide Defeat
    func titleWithTurns(
      outcome: VisibleMatchOutcome,
      turnsPlayed: Int,
      yourHalfPoints: Int,
      oppHalfPoints: Int
    ) -> String {
      let driver = StubDriver()
      let model = MatchFlowModel(
        rules: .v6Offline,
        seed: 7,
        profileStore: InMemoryCandidateProfileStore(),
        soundPlayer: SilentSoundPlayer(),
        driver: driver
      )
      var rng = SeededRandomNumberGenerator(seed: 7)
      var state = MatchState.start(
        p1Bases: .defaultSurrealProfile,
        p2Bases: .uniform(.conservative),
        rules: .v6Offline,
        using: &rng
      )
      for t in 0..<turnsPlayed {
        let p1 = state.availableOptions(for: .playerOne)[0]
        let p2 = state.availableOptions(for: .playerTwo)[0]
        if let s1 = try? MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: p1)
        ),
          let s2 = try? MatchReducer.reduce(
            state: s1.state, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: p2)
          )
        {
          state = s2.state
        }
      }
      let board = MatchBoard(
        visibleState: state.visibleState(for: .playerOne),
        rules: .v6Offline,
        opponentLook: .vultureSenator,
        opponentName: "Rival"
      )
      driver.sink?(.started(board))
      driver.sink?(
        .finished(
          MatchEnding(
            outcome: outcome,
            endReason: .completed,
            yourTotalHalfPoints: yourHalfPoints,
            opponentTotalHalfPoints: oppHalfPoints
          )
        )
      )
      return model.outcomeTitle
    }

    #expect(
      titleWithTurns(outcome: .youWon, turnsPlayed: 8, yourHalfPoints: 164, oppHalfPoints: 36)
        == "Debate Winner!"
    )
    #expect(
      titleWithTurns(outcome: .opponentWon, turnsPlayed: 8, yourHalfPoints: 36, oppHalfPoints: 164)
        == "Debate Defeat"
    )
    #expect(
      titleWithTurns(outcome: .opponentWon, turnsPlayed: 15, yourHalfPoints: 0, oppHalfPoints: 200)
        == "Opposition Landslide"
    )

    // Legacy RuleSet v5 scale
    #expect(
      titleForMargin(rules: .v5Offline, yourHalfPoints: 5, oppHalfPoints: 4) == "Narrow Victory")
    #expect(
      titleForMargin(rules: .v5Offline, yourHalfPoints: 7, oppHalfPoints: 4) == "Narrow Victory")
    #expect(
      titleForMargin(rules: .v5Offline, yourHalfPoints: 8, oppHalfPoints: 4) == "Decisive Victory")
    #expect(
      titleForMargin(rules: .v5Offline, yourHalfPoints: 11, oppHalfPoints: 4) == "Decisive Victory")
    #expect(
      titleForMargin(rules: .v5Offline, yourHalfPoints: 12, oppHalfPoints: 4) == "Landslide Victory"
    )
  }

  @Test(
    "v6 Conviction Clash and Authentic Mirror reveal titles, and leavePracticeMatch ignores online matches"
  )
  func v6RevealTitlesAndOnlineLeaveGuard() {
    final class StubDriver: MatchDriving {
      var sink: (@MainActor (MatchUpdate) -> Void)?
      func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) { self.sink = sink }
      func begin(_ request: MatchRequest) {}
      func submit(turnIndex: Int, ideology: Ideology) {}
      func leave() {}
    }

    let driver = StubDriver()
    let model = MatchFlowModel(
      rules: .v6Offline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      driver: driver
    )
    var rng = SeededRandomNumberGenerator(seed: 1926)
    let state = MatchState.start(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.conservative),
      rules: .v6Online,
      using: &rng
    )
    let onlineBoard = MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: .v6Online,
      opponentLook: .vultureSenator,
      opponentName: "Rival",
      isOnline: true
    )
    driver.sink?(.started(onlineBoard))
    #expect(model.screen == .debate)
    #expect(model.isOnlineMatch == true)

    // leavePracticeMatch() must be a safe no-op during an online match
    model.leavePracticeMatch()
    #expect(model.screen == .debate)
    #expect(model.visibleState != nil)

    let prompt = state.currentPrompt ?? DebatePrompts.all[0]
    let clashWin = VisibleTurnResolution(
      turnIndex: 0,
      isSuddenDeath: false,
      category: state.currentCategory,
      prompt: prompt,
      yourBase: .liberal,
      opponentBase: .conservative,
      yourMove: .liberal,
      opponentMove: .conservative,
      yourAnchorAfter: .liberal,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 12,
      opponentDeltaHalfPoints: -12,
      yourTotalHalfPoints: 112,
      opponentTotalHalfPoints: 88,
      resolutionKind: .convictionClash
    )
    driver.sink?(.resolved(clashWin, onlineBoard))
    #expect(model.revealTitle == "Conviction Clash! (+6%)")

    let mirrorWin = VisibleTurnResolution(
      turnIndex: 1,
      isSuddenDeath: false,
      category: state.currentCategory,
      prompt: prompt,
      yourBase: .liberal,
      opponentBase: .conservative,
      yourMove: .liberal,
      opponentMove: .liberal,
      yourAnchorAfter: .liberal,
      opponentAnchorAfter: .liberal,
      yourDeltaHalfPoints: 2,
      opponentDeltaHalfPoints: -2,
      yourTotalHalfPoints: 114,
      opponentTotalHalfPoints: 86,
      resolutionKind: .authenticMirror
    )
    driver.sink?(.resolved(mirrorWin, onlineBoard))
    #expect(model.revealTitle == "Authentic Voice! (+1%)")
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

  @Test("Debate curtains, custom tints, and 5-shade pinwheels meet strict WCAG AAA (>= 7.0:1)")
  func debateCurtainsAndPinwheelsMeetWCAGAAA() {
    func relativeLuminance(_ color: SwiftUI.Color) -> Double {
      var r: CGFloat = 0
      var g: CGFloat = 0
      var b: CGFloat = 0
      var a: CGFloat = 0
      UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
      return DebateCurtainPalette.relativeLuminance(
        red: Double(r), green: Double(g), blue: Double(b)
      )
    }

    func contrastRatio(_ fg: SwiftUI.Color, on bg: SwiftUI.Color) -> Double {
      let l1 = relativeLuminance(fg)
      let l2 = relativeLuminance(bg)
      return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    let curtainPalettes: [(String, DebateCurtainPalette)] = [
      ("archivalLinen", .archivalLinen),
      ("gildedParchment", .gildedParchment),
      ("operaCrimson", .operaCrimson),
      ("parlorEmerald", .parlorEmerald),
      ("midnightCobalt", .midnightCobalt),
      (
        "customBrightRedDark",
        .tinted(id: "brightRed", red: 1.0, green: 0.15, blue: 0.15, isDarkFabric: true)
      ),
      (
        "customBrightMintDark",
        .tinted(id: "brightMint", red: 0.25, green: 0.95, blue: 0.65, isDarkFabric: true)
      ),
      (
        "customMidGreyLight",
        .tinted(id: "midGrey", red: 0.45, green: 0.45, blue: 0.48, isDarkFabric: false)
      ),
      ("customTintGamutGold", .fromRGB(AccessoryPalette.gold.rgb, id: "gamutGold")),
      ("customTintGamutPlum", .fromRGB(AccessoryPalette.plum.rgb, id: "gamutPlum")),
      ("customTintGamutIvory", .fromRGB(AccessoryPalette.ivory.rgb, id: "gamutIvory")),
    ]

    for (name, p) in curtainPalettes {
      let worstSurface = p.isDarkFabric ? p.fabricHighlight : p.fabricPleat
      for (surfaceName, bg) in [("base", p.fabricBase), ("worstFold", worstSurface)] {
        #expect(
          contrastRatio(p.inkPrimary, on: bg) >= 7.0,
          "\(name) inkPrimary on \(surfaceName)")
        #expect(
          contrastRatio(p.inkSecondary, on: bg) >= 7.0,
          "\(name) inkSecondary on \(surfaceName)")
        #expect(
          contrastRatio(p.inkMuted, on: bg) >= 7.0,
          "\(name) inkMuted on \(surfaceName)")
        #expect(
          contrastRatio(p.inkOrnament, on: bg) >= 7.0,
          "\(name) inkOrnament on \(surfaceName)")
        #expect(
          contrastRatio(p.inkAccent, on: bg) >= 7.0,
          "\(name) inkAccent on \(surfaceName)")
        #expect(
          contrastRatio(p.inkError, on: bg) >= 7.0,
          "\(name) inkError on \(surfaceName)")
        #expect(
          contrastRatio(p.inkWin, on: bg) >= 7.0,
          "\(name) inkWin on \(surfaceName)")
      }
      #expect(contrastRatio(p.ctaInk, on: p.ctaStart) >= 7.0, "\(name) ctaInk on ctaStart")
      #expect(contrastRatio(p.ctaInk, on: p.ctaEnd) >= 7.0, "\(name) ctaInk on ctaEnd")
    }

    // Verify every fixed-dial PinwheelStyle finish meets AAA >= 7.0:1 across open, focused, and shuttered surfaces
    let pinwheelFinishes: [(String, SurrealpolitikTheme.PinwheelStyle)] = [
      ("classicVellum", .classicVellum),
      ("brassFiligree", .brassFiligree),
      ("gildedOpera", .gildedOpera),
    ]
    for (name, pw) in pinwheelFinishes {
      #expect(
        contrastRatio(pw.activeTitleInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) activeTitleInk")
      #expect(
        contrastRatio(pw.activeTitleInk, on: pw.focusedWedgeFill) >= 7.0,
        "\(name) focusedTitleInk")
      #expect(
        contrastRatio(pw.lockedTitleInk, on: pw.shutterFill) >= 7.0,
        "\(name) lockedTitleInk")
      #expect(
        contrastRatio(pw.metaInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) metaInk")
      #expect(
        contrastRatio(pw.baseMetaInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) baseMetaInk")
      #expect(
        contrastRatio(pw.partyMetaInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) partyMetaInk")
      #expect(
        contrastRatio(pw.winInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) winInk")
      #expect(
        contrastRatio(pw.loseInk, on: pw.activeWedgeFill) >= 7.0,
        "\(name) loseInk")
      #expect(
        contrastRatio(pw.castPillInk, on: pw.castPillBackground) >= 7.0,
        "\(name) castPill")
      #expect(
        contrastRatio(pw.jewelInk, on: pw.jewelYouFill) >= 7.0,
        "\(name) jewelYou")
      #expect(
        contrastRatio(pw.jewelInk, on: pw.jewelPartyFill) >= 7.0,
        "\(name) jewelParty")
      #expect(
        contrastRatio(pw.jewelInk, on: pw.jewelOppFill) >= 7.0,
        "\(name) jewelOpp")
    }

    // Verify StageLook theme resolution honors signStyleId and custom curtainColor
    let broadsheetTheme = SurrealpolitikTheme.resolve(for: .standardBroadsheet)
    #expect(broadsheetTheme.debateArena.topPresentation == .hangingSign)
    #expect(broadsheetTheme.debateArena.curtainPalette == .archivalLinen)

    let operaTheme = SurrealpolitikTheme.resolve(for: .midnightGrandOpera)
    #expect(operaTheme.debateArena.topPresentation == .marqueeBanner)
    #expect(operaTheme.debateArena.curtainPalette == .operaCrimson)

    let customStage = StageLook(
      themeId: StageCatalog.parlorEmeraldId,
      curtainColor: 0x1A5E3A,
      signStyleId: StageCatalog.expandingCurtainSignId
    )
    let customTheme = SurrealpolitikTheme.resolve(for: customStage)
    #expect(customTheme.debateArena.topPresentation == .expandingCurtain)
    #expect(customTheme.debateArena.curtainPalette == DebateCurtainPalette.fromRGB(0x1A5E3A))
  }
}
