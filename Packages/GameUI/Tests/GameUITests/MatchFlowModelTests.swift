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

    // Second tap / castFocusedIdeology after 250ms casts cleanly
    now = now.advanced(by: .milliseconds(200))
    model.castFocusedIdeology()
    #expect(model.isRevealingTurn)
    #expect(model.focusedIdeology == nil)
    #expect(model.ballotCastHapticCount == 1)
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

  @Test("Full 3x3=9 match plays deterministically to Result and Play Again resets")
  func fullNineTurnMatchAndReplay() {
    let model = MatchFlowModel(
      seed: 2026,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch()

    var turns = 0
    while model.screen != .result, turns < 15 {
      let pick = model.availableOptions[turns % model.availableOptions.count]
      model.castBallot(pick)
      #expect(model.isRevealingTurn)
      model.advanceAfterReveal()
      turns += 1
    }

    #expect(model.screen == .result)
    #expect(turns >= 9)
    #expect(model.matchCompleteHapticCount == 1)

    model.playAgain()
    #expect(model.screen == .debate)
    #expect(model.visibleState?.history.isEmpty == true)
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
}
