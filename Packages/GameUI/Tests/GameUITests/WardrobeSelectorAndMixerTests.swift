import Foundation
import GameCore
import Testing

@testable import GameUI

@MainActor
private final class RecordingSoundPlayer: SoundPlaying {
  var isMuted: Bool = false
  var playedCues: [SoundCue] = []

  func play(_ cue: SoundCue) {
    playedCues.append(cue)
  }
}

@MainActor
private final class CountingCandidateProfileStore: CandidateProfileStoring {
  private let backing = InMemoryCandidateProfileStore()
  var saveLookCount: Int = 0
  var saveStageLookCount: Int = 0

  func loadLook(accountKey: String) throws(CandidateProfileError) -> CandidateLook? {
    try backing.loadLook(accountKey: accountKey)
  }

  func saveLook(_ look: CandidateLook, accountKey: String) throws(CandidateProfileError) {
    saveLookCount += 1
    try backing.saveLook(look, accountKey: accountKey)
  }

  func loadBaseProfile(accountKey: String) throws(CandidateProfileError) -> CategoryBaseProfile? {
    try backing.loadBaseProfile(accountKey: accountKey)
  }

  func saveBaseProfile(
    _ profile: CategoryBaseProfile,
    accountKey: String
  ) throws(CandidateProfileError) {
    try backing.saveBaseProfile(profile, accountKey: accountKey)
  }

  func loadStageLook(accountKey: String) throws(CandidateProfileError) -> StageLook? {
    try backing.loadStageLook(accountKey: accountKey)
  }

  func saveStageLook(_ stageLook: StageLook, accountKey: String) throws(CandidateProfileError) {
    saveStageLookCount += 1
    try backing.saveStageLook(stageLook, accountKey: accountKey)
  }

  func loadPartyId(accountKey: String) -> String? {
    backing.loadPartyId(accountKey: accountKey)
  }

  func savePartyId(_ partyId: String, accountKey: String) {
    backing.savePartyId(partyId, accountKey: accountKey)
  }

  func loadHasCompletedFirstTurn(accountKey: String) -> Bool {
    backing.loadHasCompletedFirstTurn(accountKey: accountKey)
  }

  func saveHasCompletedFirstTurn(_ completed: Bool, accountKey: String) {
    backing.saveHasCompletedFirstTurn(completed, accountKey: accountKey)
  }

  func clear(accountKey: String) {
    backing.clear(accountKey: accountKey)
  }
}

@Suite("Wardrobe selector, mixer drag commits, and unlock badge parity")
@MainActor
struct WardrobeSelectorAndMixerTests {
  @Test(
    "Head selector round-trips cleanly across all 6 domes including human and equine back to animals"
  )
  func headSelectorRoundTripsAllSixDomesCleanly() {
    let store = CountingCandidateProfileStore()
    let sounds = RecordingSoundPlayer()
    let model = MatchFlowModel(seed: 1924, profileStore: store, soundPlayer: sounds)
    model.openCustomizer()

    let sequence = [
      "boar", "human", "boar", "equine", "octopus", "elephant", "vulture", "human", "boar",
    ]
    for headId in sequence {
      model.selectPart(headId, for: .head)
      #expect(model.activeWardrobeLook.head == headId)
      #expect(model.playerLook.head == headId)
      #expect(
        model.activeWardrobeLook.ears == CandidateLook.defaultSubFeature(for: .ears, head: headId)
      )
      #expect(
        model.activeWardrobeLook.nose == CandidateLook.defaultSubFeature(for: .nose, head: headId)
      )
      #expect(
        model.activeWardrobeLook.mouth == CandidateLook.defaultSubFeature(for: .mouth, head: headId)
      )
    }
  }

  @Test("Selecting a free emote preserves an active unmastered custom-ink preview")
  func selectingFreeEmotePreservesUnmasteredInkPreview() {
    let store = CountingCandidateProfileStore()
    let sounds = RecordingSoundPlayer()
    let model = MatchFlowModel(seed: 1924, profileStore: store, soundPlayer: sounds)
    model.openCustomizer()

    // With 0 debates mastery, custom ink auditions in customizerPreviewLook while playerLook stays untouched.
    let previewBlue = TintGamut.clamp(0x2855C7)
    model.selectSlotColor(previewBlue, for: .head)
    #expect(model.playerLook.tintRGB(for: .head) == nil)
    #expect(model.activeWardrobeLook.tintRGB(for: .head) == previewBlue)
    #expect(model.previewedUnmasteredInkCount == 1)

    // Tapping a free base emote must update the emote WITHOUT wiping the unmastered ink preview.
    model.selectEmote("gentle_sway", for: .dance)
    #expect(model.activeWardrobeLook.dance == "gentle_sway")
    #expect(model.activeWardrobeLook.tintRGB(for: .head) == previewBlue)
    #expect(model.previewedUnmasteredInkCount == 1)
  }

  @Test(
    "Continuous color wheel and shading drags update live state with zero per-frame audio or disk writes until commit"
  )
  func colorMixerDragDefersAudioAndPersistenceUntilRelease() throws {
    let store = CountingCandidateProfileStore()
    let sounds = RecordingSoundPlayer()
    let model = MatchFlowModel(seed: 1924, profileStore: store, soundPlayer: sounds)
    model.updateItemMastery(["head:boar": 15])
    model.openCustomizer()
    sounds.playedCues.removeAll()
    store.saveLookCount = 0

    // Simulate 10 drag frames of ArchivalColorWheel (commit: false)
    let dragSteps = [
      0x2855C7, 0x3A68D2, 0x4C79DD, 0x5E88E2, 0x8B3A3A, 0x9C4438, 0xA85236, 0xB46034, 0x2F6B54,
      0x1F7A5A,
    ]
    for rgb in dragSteps {
      model.updateSlotInk(primaryRGB: rgb, shadingRGB: nil, for: .head, commit: false)
    }

    let finalRGB = TintGamut.clamp(0x1F7A5A)
    #expect(model.playerLook.tintRGB(for: .head) == finalRGB)
    #expect(model.activeWardrobeLook.tintRGB(for: .head) == finalRGB)
    #expect(sounds.playedCues.isEmpty)
    #expect(store.saveLookCount == 0)

    // Release finger (commit: true) -> exactly 1 tick + 1 save
    model.updateSlotInk(primaryRGB: 0x1F7A5A, shadingRGB: nil, for: .head, commit: true)
    #expect(sounds.playedCues == [.buttonTick])
    #expect(store.saveLookCount == 1)
    let persisted = try #require(try store.loadLook(accountKey: ProfileAccountKey.guest))
    #expect(persisted.tintRGB(for: .head) == finalRGB)

    // Interrupted drag flushed cleanly on DONE without losing edits
    sounds.playedCues.removeAll()
    store.saveLookCount = 0
    model.selectSlotShadingColor(0x52316E, for: .head, commit: false)
    #expect(store.saveLookCount == 0)
    #expect(sounds.playedCues.isEmpty)
    model.flushPendingWardrobeEdits()
    #expect(store.saveLookCount == 1)
    let persistedAfterFlush = try #require(try store.loadLook(accountKey: ProfileAccountKey.guest))
    #expect(persistedAfterFlush.shadingTintRGB(for: .head) == TintGamut.clamp(0x52316E))
  }

  @Test("Continuous curtain ink slider drag defers audio and disk writes until release")
  func curtainSliderDragDefersAudioAndPersistenceUntilRelease() throws {
    let store = CountingCandidateProfileStore()
    let sounds = RecordingSoundPlayer()
    let model = MatchFlowModel(seed: 1924, profileStore: store, soundPlayer: sounds)
    model.updateItemMastery([
      ObjectMasteryEngine.stageThemeKey(themeId: StageCatalog.standardBroadsheetId):
        ObjectMasteryEngine.stageCurtainInkDebatesRequired
    ])
    model.openCustomizer()
    sounds.playedCues.removeAll()
    store.saveStageLookCount = 0

    let targetRGB = TintGamut.clampedCurtainRGB(
      hueDegrees: 165, saturationPercent: 62, lightnessPercent: 20)
    var lookA = model.playerStageLook
    lookA.curtainColor = TintGamut.clampedCurtainRGB(
      hueDegrees: 140, saturationPercent: 62, lightnessPercent: 20)
    var lookB = model.playerStageLook
    lookB.curtainColor = targetRGB

    model.applyStagePreset(
      StagePreset(
        id: "curtain_color", displayName: "Curtain", shortLabel: "Curtain", look: lookA,
        unlock: .baseFree),
      commit: false
    )
    model.applyStagePreset(
      StagePreset(
        id: "curtain_color", displayName: "Curtain", shortLabel: "Curtain", look: lookB,
        unlock: .baseFree),
      commit: false
    )
    #expect(model.playerStageLook.curtainColor == targetRGB)
    #expect(sounds.playedCues.isEmpty)
    #expect(store.saveStageLookCount == 0)

    // Releasing slider at same RGB must still commit the pending drag to disk once!
    model.applyStagePreset(
      StagePreset(
        id: "curtain_color", displayName: "Curtain", shortLabel: "Curtain", look: lookB,
        unlock: .baseFree),
      commit: true
    )
    #expect(sounds.playedCues == [.confirmChime])
    #expect(store.saveStageLookCount == 1)
    let persistedStage = try #require(try store.loadStageLook(accountKey: ProfileAccountKey.guest))
    #expect(persistedStage.curtainColor == targetRGB)
  }

  @Test("Wardrobe unlock badges hide when owned and use unified Stage/Free labels everywhere")
  func wardrobeUnlockBadgesHideWhenOwnedAndUseUnifiedStageLabels() {
    let freeStageUnlock = CosmeticUnlock.passFreeLevel(seasonId: PassCatalog.season1Id, level: 4)
    let paidStageUnlock = CosmeticUnlock.passLevel(seasonId: PassCatalog.season1Id, level: 12)
    let capstoneUnlock = CosmeticUnlock.passPaidLevel(
      seasonId: PassCatalog.season1Id, level: PassCatalog.season1.maxLevel)
    let instantUnlock = CosmeticUnlock.passInstant(seasonId: PassCatalog.season1Id)

    #expect(CustomizerView.unlockBadgeText(for: .baseFree, isOwned: true) == nil)
    #expect(CustomizerView.unlockBadgeText(for: paidStageUnlock, isOwned: true) == nil)
    #expect(CustomizerView.unlockBadgeText(for: capstoneUnlock, isOwned: true) == nil)

    #expect(CustomizerView.unlockBadgeText(for: freeStageUnlock, isOwned: false) == "FREE 4")
    #expect(CustomizerView.unlockBadgeText(for: paidStageUnlock, isOwned: false) == "STG 12")
    #expect(
      CustomizerView.unlockBadgeText(for: capstoneUnlock, isOwned: false)
        == "STG \(PassCatalog.season1.maxLevel) ★"
    )
    #expect(CustomizerView.unlockBadgeText(for: instantUnlock, isOwned: false) == "INSTANT")

    // Zero stale "LV" copy in badges or accessibility labels
    for unlock in [freeStageUnlock, paidStageUnlock, capstoneUnlock, instantUnlock] {
      let badge = CustomizerView.unlockBadgeText(for: unlock, isOwned: false) ?? ""
      let spoken = CustomizerView.unlockAccessibilitySuffix(for: unlock, isOwned: false)
      #expect(!badge.contains("LV"))
      #expect(!spoken.contains("Level"))
    }
    #expect(
      CustomizerView.unlockAccessibilitySuffix(for: paidStageUnlock, isOwned: true) == "unlocked")
  }

  @Test("Launch Splash woodcut brand plate loads cleanly within budget and StagePodiumView mirrors")
  func launchSplashPlateAndStagePodiumMirrorContract() throws {
    let url = try #require(
      StageArtAsset.url(for: .appLogoPlate),
      "Missing bundled app_logo_stage_plate.webp in GameUI Resources"
    )
    let bytes = try #require(
      try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    )
    #expect(
      bytes > 5_000 && bytes <= 85_000, "app_logo_stage_plate.webp size \(bytes)B out of bounds")
    #expect(StageArtAsset.image(for: .appLogoPlate) != nil)
    #expect(StageArtAsset.podiumAssets.count == 3)

    let leftPodium = StagePodiumView(podiumId: StageCatalog.broadsheetLecternId, height: 92)
    let rightPodium = StagePodiumView(
      podiumId: StageCatalog.broadsheetLecternId, height: 92, mirrored: true)
    #expect(leftPodium.mirrored == false)
    #expect(rightPodium.mirrored == true)
  }

  @Test("Build 5 body/ears/nose None options bind cleanly on candidate.riv with zero rebuilds")
  func build5BodyEarsNoseNoneBindCleanly() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(controller.isLoaded)

    var look = CandidateLook.boarMagnate
    look.body = "none"
    look.ears = "none"
    look.nose = "none"
    controller.apply(look: look, pose: .idle, mirrored: true, reduceMotion: false)

    #expect(try await controller.currentBoundEnumValue(path: "body") == "none")
    #expect(try await controller.currentBoundEnumValue(path: "ears") == "none")
    #expect(try await controller.currentBoundEnumValue(path: "nose") == "none")
    #expect(controller.playerCreationCount == 1)
    #expect(WardrobeThumbnailAsset.image(slot: .body, itemId: "none") == nil)
    #expect(WardrobeThumbnailAsset.image(slot: .ears, itemId: "none") == nil)
    #expect(WardrobeThumbnailAsset.image(slot: .nose, itemId: "none") == nil)
  }
}
