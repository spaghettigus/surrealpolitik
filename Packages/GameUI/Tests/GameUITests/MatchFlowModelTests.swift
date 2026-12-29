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

    // Custom per-element coloring clamps via TintGamut and persists across slots
    model.selectSlotColor(0x00FF00, for: .head)  // raw neon green -> clamped into TintGamut!
    let clampedHead = try #require(model.playerLook.tintRGB(for: .head))
    #expect(TintGamut.isAllowed(clampedHead))
    #expect(clampedHead != 0x00FF00)
    model.selectSlotColor(0x993440, for: .outfit)
    #expect(model.playerLook.tintRGB(for: .outfit) == 0x993440)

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
}
