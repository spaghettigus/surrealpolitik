import Foundation
import GameCore
import RiveRuntime
import SwiftUI
import Testing

@testable import GameUI

@MainActor
@Suite("Rive Unified 9-Slot Rig, Profile Store & Audio")
struct RiveAvatarAndStoreTests {
  @Test("Single unified candidate.riv asset is bundled in GameUI resources and under 5 MB cap")
  func unifiedCandidateRigIsBundledAndUnderFiveMegabytes() throws {
    let url = try #require(
      RiveAvatarLoader.bundledCandidateRigURL(),
      "Missing bundled candidate.riv in GameUI Resources"
    )
    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
    let byteCount = try #require(attrs[.size] as? NSNumber).intValue
    #expect(byteCount > 100_000, "candidate.riv unexpectedly tiny (\(byteCount) bytes)")
    #expect(
      byteCount < RiveAvatarLoader.maxAllowedRigBytes,
      "candidate.riv exceeds 5 MB hard cap (\(byteCount) bytes)"
    )
  }

  @Test("Modular stage themes stay <= 1.2 MB each and podiums stay <= 80 KB each")
  func modularStageAssetSizeCaps() throws {
    func totalBytes(_ assets: [StageArtAsset]) throws -> Int {
      var sum = 0
      for asset in assets {
        let url = try #require(
          StageArtAsset.url(for: asset), "Missing modular stage asset \(asset.rawValue)")
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = try #require(attrs[.size] as? NSNumber).intValue
        #expect(bytes > 0)
        #expect(
          bytes <= StageArtAsset.maxStageFlatBytes,
          "Stage flat \(asset.rawValue) exceeds 250 KB cap (\(bytes) bytes)"
        )
        #expect(StageArtAsset.image(for: asset) != nil)
        sum += bytes
      }
      return sum
    }

    let broadsheetBytes = try totalBytes(StageArtAsset.broadsheetThemeAssets)
    let speakeasyBytes = try totalBytes(StageArtAsset.speakeasyThemeAssets)
    let operaBytes = try totalBytes(StageArtAsset.operaThemeAssets)
    #expect(
      broadsheetBytes <= StageArtAsset.maxThemeBytes,
      "Standard Broadsheet exceeds 1.2 MB cap (\(broadsheetBytes) bytes)"
    )
    #expect(
      speakeasyBytes <= StageArtAsset.maxThemeBytes,
      "Parlor Emerald Speakeasy exceeds 1.2 MB cap (\(speakeasyBytes) bytes)"
    )
    #expect(
      operaBytes <= StageArtAsset.maxThemeBytes,
      "Midnight Grand Opera exceeds 1.2 MB cap (\(operaBytes) bytes)"
    )

    #expect(StageArtAsset.podiumAssets.count == 3)
    for podium in StageArtAsset.podiumAssets {
      let bytes = try totalBytes([podium])
      #expect(
        bytes <= StageArtAsset.maxPodiumBytes,
        "Podium \(podium.rawValue) exceeds 80 KB cap (\(bytes) bytes)"
      )
    }
  }

  @Test("Profile store throws explicit errors on corrupted look or base data")
  func storeThrowsOnCorruptedPayloads() throws {
    let suiteName = "surrealpolitik.test.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = UserDefaultsCandidateProfileStore(defaults: defaults)
    defaults.set(
      Data("not json".utf8), forKey: UserDefaultsCandidateProfileStore.lookKey(for: "guest"))
    defaults.set(
      Data("not json".utf8), forKey: UserDefaultsCandidateProfileStore.profileKey(for: "guest"))

    #expect(throws: CandidateProfileError.corruptedLookData(accountKey: "guest")) {
      _ = try store.loadLook(accountKey: "guest")
    }
    #expect(throws: CandidateProfileError.corruptedProfileData(accountKey: "guest")) {
      _ = try store.loadBaseProfile(accountKey: "guest")
    }
  }

  @Test("Profile store round-trips valid 9-slot CandidateLook (v3 key) and CategoryBaseProfile")
  func storeRoundTripsValidData() throws {
    let suiteName = "surrealpolitik.test.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(
      UserDefaultsCandidateProfileStore.lookKey(for: "guest")
        == "surrealpolitik.v3.profile.guest.look"
    )

    let store = UserDefaultsCandidateProfileStore(defaults: defaults)
    let unhinged = CandidateLook(
      head: "boar",
      arms: "tentacles",
      legs: "talons",
      body: "vulture_ruff",
      outfit: "opera_tux",
      hair: "slicked_part",
      hat: "homburg",
      glasses: "none",
      lapel: "carnation",
      silkColor: AccessoryPalette.emerald.rawValue
    )
    try store.saveLook(unhinged, accountKey: "guest")
    try store.saveBaseProfile(.defaultSurrealProfile, accountKey: "guest")

    #expect(try store.loadLook(accountKey: "guest") == unhinged)
    #expect(try store.loadBaseProfile(accountKey: "guest") == .defaultSurrealProfile)
  }

  @Test("SilentSoundPlayer suppresses cues when muted")
  func soundPlayerHonorsMute() {
    let player = SilentSoundPlayer(isMuted: false)
    player.play(.wheelClick)
    player.isMuted = true
    player.play(.ballotStamp)
    #expect(player.playedCues == [.wheelClick])
  }

  @Test(
    "RiveAvatarController loads candidate.riv once and swaps all 9 slots, species, Pass #1 items & silk tint with ZERO rebuilds"
  )
  func riveControllerSwapsEverySlotWithoutRebuild() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: false
    )
    #expect(controller.isLoaded)
    #expect(controller.loadErrorMessage == nil)
    #expect(controller.playerCreationCount == 1)

    // Swap EVERY single slot (including head, arms, legs, body, outfit, hair, hat, glasses, lapel, silkColor)!
    let unhingedPass1 = CandidateLook(
      head: "octopus",
      arms: "mechanical",
      legs: "talons",
      body: "velvet_bow",
      outfit: "brass_vest",
      hair: "powdered_wig",
      hat: "gilded_fez",
      glasses: "cat_eye",
      lapel: "gilded_gavel",
      silkColor: AccessoryPalette.cobalt.rawValue
    )
    controller.apply(look: unhingedPass1, pose: .victorious, mirrored: false, reduceMotion: true)

    // Yield and dwell briefly so any wrongly-scheduled rebuild Task would actually execute.
    try await Task.sleep(for: .milliseconds(60))

    #expect(controller.playerCreationCount == 1)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "octopus")
    #expect(try await controller.currentBoundEnumValue(path: "arms") == "mechanical")
    #expect(try await controller.currentBoundEnumValue(path: "legs") == "talons")
    #expect(try await controller.currentBoundEnumValue(path: "body") == "velvet_bow")
    #expect(try await controller.currentBoundEnumValue(path: "outfit") == "brass_vest")
    #expect(try await controller.currentBoundEnumValue(path: "hair") == "powdered_wig")
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "gilded_fez")
    #expect(try await controller.currentBoundEnumValue(path: "glasses") == "cat_eye")
    #expect(try await controller.currentBoundEnumValue(path: "lapel") == "gilded_gavel")
    #expect(try await controller.currentBoundEnumValue(path: "pose") == "victorious")
    #expect(try await controller.currentBoundBoolValue(path: "mirrored") == false)
    #expect(try await controller.currentBoundBoolValue(path: "reduceMotion") == true)
    let boundTint = try await controller.currentBoundColorValue(path: "accessoryTint")
    let expectedCobalt = SurrealpolitikTheme.lightSurreal.palette.accessoryARGB(for: "cobalt")
    #expect(boundTint == RiveRuntime.Color(expectedCobalt))

    // Also swap rapidly across all 4 presets -> still exactly 1 player created!
    for preset in [CandidateLook.vultureSenator, .elephantPomp, .octopusDiva, .boarMagnate] {
      controller.apply(look: preset, pose: .speaking, mirrored: true, reduceMotion: false)
    }
    try await Task.sleep(for: .milliseconds(40))
    #expect(controller.playerCreationCount == 1)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "boar")
  }

  @Test("RiveAvatarLoader drops failed load tasks so subsequent retry succeeds")
  func loaderRetriesAfterFailure() async throws {
    enum TestLoadError: Error { case transient }
    var shouldFail = true
    let loader = RiveAvatarLoader { worker in
      if shouldFail {
        shouldFail = false
        throw TestLoadError.transient
      }
      return try await RiveAvatarLoader.loadBundledCandidateRig(worker: worker)
    }

    await #expect(throws: TestLoadError.transient) {
      _ = try await loader.loadCandidateRig()
    }
    let recovered = try await loader.loadCandidateRig()
    #expect(recovered.resourceName == RiveAvatarLoader.candidateResourceName)
    #expect(loader.loadAttemptCount == 2)
  }

  @Test("Simultaneous RiveAvatarLoader loads coalesce into one parse")
  func loaderCoalescesSimultaneousLoads() async throws {
    let loader = RiveAvatarLoader()

    async let first = loader.loadCandidateRig()
    async let second = loader.loadCandidateRig()
    let (a, b) = try await (first, second)
    #expect(a.resourceName == RiveAvatarLoader.candidateResourceName)
    #expect(b.resourceName == RiveAvatarLoader.candidateResourceName)
    #expect(loader.loadAttemptCount == 1)
  }

  @Test(
    "RiveAvatarController applies mid-load swaps and recovers cleanly after a transient load failure"
  )
  func controllerAppliesMidLoadSwapsAndRecoversAfterError() async throws {
    enum TestLoadError: Error { case transient }
    var shouldFail = true
    let loader = RiveAvatarLoader { worker in
      try await Task.sleep(for: .milliseconds(35))
      if shouldFail {
        shouldFail = false
        throw TestLoadError.transient
      }
      return try await RiveAvatarLoader.loadBundledCandidateRig(worker: worker)
    }

    let controller = RiveAvatarController(loader: loader)
    // First attempt fails and surfaces loadErrorMessage honestly
    await controller.loadIfNeeded(
      initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(!controller.isLoaded)
    #expect(controller.loadErrorMessage != nil)
    #expect(controller.playerCreationCount == 0)

    // Kick off recovery load and swap look BEFORE the async parse finishes
    let loadTask = Task {
      await controller.loadIfNeeded(
        initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    }
    var midLoadSwap = CandidateLook.octopusDiva
    midLoadSwap.hat = "gilded_fez"
    midLoadSwap.glasses = "cat_eye"
    controller.apply(look: midLoadSwap, pose: .smug, mirrored: false, reduceMotion: true)
    await loadTask.value

    #expect(controller.isLoaded)
    #expect(controller.loadErrorMessage == nil)
    #expect(controller.playerCreationCount == 1)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "octopus")
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "gilded_fez")
    #expect(try await controller.currentBoundEnumValue(path: "glasses") == "cat_eye")
    #expect(try await controller.currentBoundEnumValue(path: "pose") == "smug")
  }

  @Test(
    "Every CosmeticCatalog item, Emote, Pose, and per-slot custom color binds cleanly to candidate.riv with ZERO rebuilds and zero stale color leaks"
  )
  func everyCatalogItemEmoteAndColorBindsToUnifiedRig() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(controller.isLoaded)

    var look = CandidateLook.boarMagnate
    for item in CosmeticCatalog.allItems {
      look.setValue(item.id, for: item.slot)
      controller.apply(look: look, pose: .idle, mirrored: true, reduceMotion: false)
      let bound = try await controller.currentBoundEnumValue(path: item.slot.rawValue)
      #expect(
        bound == item.id,
        "Catalog item \(item.slot.rawValue)=\(item.id) failed to bind (got \(String(describing: bound)))"
      )
    }

    for emote in CosmeticCatalog.allEmotes {
      look.setEmoteValue(emote.id, for: emote.slot)
      let pose: CandidatePose =
        switch emote.slot {
        case .celebration: .victorious
        case .reaction: .shocked
        case .dance: .dancing
        }
      controller.apply(look: look, pose: pose, mirrored: true, reduceMotion: false)
      #expect(try await controller.currentBoundEnumValue(path: emote.slot.rawValue) == emote.id)
      #expect(try await controller.currentBoundEnumValue(path: "pose") == pose.rawValue)
    }

    // Per-slot custom color binding + explicit reset back to 0x00FFFFFF (no stale tint leak!)
    look.setTintRGB(0x2855C7, for: .head)
    look.setTintRGB(0x96B82E, for: .arms)
    look.setTintRGB(0x993440, for: .outfit)
    controller.apply(look: look, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(
      try await controller.currentBoundColorValue(path: "headTint")
        == RiveRuntime.Color(0xFF28_55C7)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "armsTint")
        == RiveRuntime.Color(0xFF96_B82E)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "outfitTint")
        == RiveRuntime.Color(0xFF99_3440)
    )

    look.clearAllCustomColors()
    controller.apply(look: look, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(
      try await controller.currentBoundColorValue(path: "headTint")
        == RiveRuntime.Color(0x00FF_FFFF)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "armsTint")
        == RiveRuntime.Color(0x00FF_FFFF)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "outfitTint")
        == RiveRuntime.Color(0x00FF_FFFF)
    )

    // Verify newly added Speakeasy / Opera / Surrealist wearables and Looney emotes bind cleanly with 0 rebuilds
    var speakeasyLook = CandidateLook.boarMagnate
    speakeasyLook.hat = "opera_crown"
    speakeasyLook.glasses = "brass_pince_nez"
    speakeasyLook.lapel = "brass_key"
    speakeasyLook.dance = "speakeasy_shimmy"
    controller.apply(look: speakeasyLook, pose: .dancing, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "opera_crown")
    #expect(try await controller.currentBoundEnumValue(path: "glasses") == "brass_pince_nez")
    #expect(try await controller.currentBoundEnumValue(path: "lapel") == "brass_key")
    #expect(try await controller.currentBoundEnumValue(path: "dance") == "speakeasy_shimmy")

    var surrealLook = CandidateLook.octopusDiva
    surrealLook.hat = "surreal_birdcage"
    surrealLook.lapel = "brass_monocle_fob"
    surrealLook.celebration = "victorious_cakewalk"
    surrealLook.reaction = "steam_kettle"
    controller.apply(look: surrealLook, pose: .victorious, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "surreal_birdcage")
    #expect(try await controller.currentBoundEnumValue(path: "lapel") == "brass_monocle_fob")
    #expect(
      try await controller.currentBoundEnumValue(path: "celebration") == "victorious_cakewalk")
    #expect(try await controller.currentBoundEnumValue(path: "reaction") == "steam_kettle")

    surrealLook.hat = "jazz_cloche"
    surrealLook.celebration = "vaudeville_cane_bow"
    surrealLook.dance = "cape_flourish_waltz"
    controller.apply(look: surrealLook, pose: .victorious, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "jazz_cloche")
    #expect(
      try await controller.currentBoundEnumValue(path: "celebration") == "vaudeville_cane_bow")
    controller.apply(look: surrealLook, pose: .dancing, mirrored: true, reduceMotion: false)
    #expect(
      try await controller.currentBoundEnumValue(path: "dance") == "cape_flourish_waltz")

    // Verify new Presidential & 1920s Election wearables + Inaugural Salute bind cleanly with 0 rebuilds
    var electionLook = CandidateLook.elephantPomp
    electionLook.hat = "press_fedora"
    electionLook.lapel = "presidential_sash"
    electionLook.celebration = "inaugural_salute"
    electionLook.setTintRGB(0x2855C7, for: .hat)
    controller.apply(look: electionLook, pose: .victorious, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "press_fedora")
    #expect(try await controller.currentBoundEnumValue(path: "lapel") == "presidential_sash")
    #expect(try await controller.currentBoundEnumValue(path: "celebration") == "inaugural_salute")
    #expect(
      try await controller.currentBoundColorValue(path: "hatTint")
        == RiveRuntime.Color(0xFF28_55C7)
    )

    electionLook.hat = "filibuster_laurel"
    controller.apply(look: electionLook, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "filibuster_laurel")
    #expect(try await controller.currentBoundEnumValue(path: "hatProfile") == "standard")
    #expect(try await controller.currentBoundEnumValue(path: "pose") == "idle")

    // Verify profile-driven conditional clearance enums bind cleanly across eyewear, hat & hair profiles
    var clearanceLook = CandidateLook.boarMagnate
    clearanceLook.hat = "press_fedora"
    clearanceLook.glasses = "cat_eye"
    clearanceLook.hair = "powdered_wig"
    controller.apply(look: clearanceLook, pose: .smug, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "eyewearProfile") == "opaque_shades")
    #expect(try await controller.currentBoundEnumValue(path: "hatProfile") == "low_brim")
    #expect(try await controller.currentBoundEnumValue(path: "hairProfile") == "voluminous")

    clearanceLook.hat = "surreal_birdcage"
    clearanceLook.glasses = "brass_pince_nez"
    clearanceLook.hair = "none"
    controller.apply(look: clearanceLook, pose: .defeated, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "eyewearProfile") == "open_rim")
    #expect(try await controller.currentBoundEnumValue(path: "hatProfile") == "tall_crown")
    #expect(try await controller.currentBoundEnumValue(path: "hairProfile") == "flat")

    // One unknown future item falls back per-slot without blanking valid slots
    var futureLook = CandidateLook.octopusDiva
    futureLook.hat = "future_season_crown"
    controller.apply(look: futureLook, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "octopus")
    #expect(try await controller.currentBoundEnumValue(path: "hat") == "none")

    #expect(controller.playerCreationCount == 1)
  }

  @Test(
    "UserDefaultsCandidateProfileStore stage look round-trips, handles missing, and rejects corrupt data"
  )
  func stageLookPersistenceRoundTripAndCorruption() throws {
    let suiteName = "surrealpolitik.test.stage.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = UserDefaultsCandidateProfileStore(defaults: defaults)
    #expect(try store.loadStageLook(accountKey: "guest") == nil)

    try store.saveStageLook(.midnightGrandOpera, accountKey: "guest")
    #expect(try store.loadStageLook(accountKey: "guest") == .midnightGrandOpera)

    // Corrupt stage payload throws `.corruptedStageData`, separate from `.corruptedLookData`
    defaults.set(
      Data("not-json".utf8), forKey: UserDefaultsCandidateProfileStore.stageLookKey(for: "guest"))
    #expect(throws: CandidateProfileError.corruptedStageData(accountKey: "guest")) {
      _ = try store.loadStageLook(accountKey: "guest")
    }

    // Opening and closing Wardrobe without editing stage must NOT overwrite corrupt saved stage
    let model = MatchFlowModel(profileStore: store, soundPlayer: SilentSoundPlayer())
    #expect(model.stagePersistenceError != nil)
    #expect(model.lookPersistenceError == nil)
    model.openCustomizer()
    model.closeCustomizer()
    #expect(throws: CandidateProfileError.corruptedStageData(accountKey: "guest")) {
      _ = try store.loadStageLook(accountKey: "guest")
    }

    // Saving a valid stage explicitly clears `stagePersistenceError` without touching `lookPersistenceError`
    model.selectStagePart(StageCatalog.standardBroadsheetId, for: .theme)
    #expect(model.stagePersistenceError == nil)
    #expect(try store.loadStageLook(accountKey: "guest") == .standardBroadsheet)
  }

  @Test(
    "Modular RiveRigSchema and nested LooneyFaceVM bind pose, gaze, per-species eyelids, headTint, blink, and reactions with ZERO rebuilds"
  )
  func modularRiveSchemaAndNestedLooneyFaceVMContract() async throws {
    // 1. Schema covers every single wearable slot & emote slot in GameCore
    #expect(
      Set(RiveRigSchema.wearableSlots.map(\.slot)) == Set(CandidatePartSlot.wearableSlots)
    )
    #expect(Set(RiveRigSchema.emoteSlots.map(\.slot)) == Set(CandidateEmoteSlot.allCases))
    for headItem in CosmeticCatalog.items(for: .head) {
      #expect(
        RiveRigSchema.speciesFaceProfiles[headItem.id] != nil,
        "Missing RiveSpeciesFaceProfile for head species \(headItem.id)"
      )
    }

    // 2. Live nested LooneyFaceVM contract against bundled unwatermarked candidate.riv
    let controller = RiveAvatarController()
    var look = CandidateLook.octopusDiva
    look.setTintRGB(0x2855C7, for: .head)
    await controller.loadIfNeeded(
      initialLook: look,
      pose: .shocked,
      mirrored: true,
      reduceMotion: false,
      gaze: .opponent
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)

    #expect(
      try await controller.currentBoundFaceEnumValue(path: RiveRigSchema.FacePropertyPath.pose)
        == "shocked"
    )
    let gx = try await controller.currentBoundFaceNumberValue(
      path: RiveRigSchema.FacePropertyPath.gazeX)
    let gy = try await controller.currentBoundFaceNumberValue(
      path: RiveRigSchema.FacePropertyPath.gazeY)
    #expect(gx == AvatarGazeTarget.opponent.normalizedOffset.x)
    #expect(gy == AvatarGazeTarget.opponent.normalizedOffset.y)
    #expect(
      try await controller.currentBoundFaceColorValue(
        path: RiveRigSchema.FacePropertyPath.eyelidColor)
        == RiveRuntime.Color(RiveRigSchema.eyelidARGB(forHead: "octopus"))
    )
    #expect(
      try await controller.currentBoundFaceColorValue(path: RiveRigSchema.FacePropertyPath.headTint)
        == RiveRuntime.Color(0xFF28_55C7)
    )

    // Switch species + gaze to pinwheel + reduceMotion true -> zeros gaze and swaps eyelid color with 0 rebuilds
    controller.apply(
      look: .vultureSenator,
      pose: .smug,
      mirrored: false,
      reduceMotion: true,
      gaze: .pinwheel
    )
    #expect(
      try await controller.currentBoundFaceEnumValue(path: RiveRigSchema.FacePropertyPath.pose)
        == "smug"
    )
    #expect(
      try await controller.currentBoundFaceNumberValue(path: RiveRigSchema.FacePropertyPath.gazeX)
        == 0.0
    )
    #expect(
      try await controller.currentBoundFaceNumberValue(path: RiveRigSchema.FacePropertyPath.gazeY)
        == 0.0
    )
    #expect(
      try await controller.currentBoundFaceColorValue(
        path: RiveRigSchema.FacePropertyPath.eyelidColor)
        == RiveRuntime.Color(RiveRigSchema.eyelidARGB(forHead: "vulture"))
    )
    #expect(controller.fireBlink(reduceMotion: true) == false)
    #expect(controller.fireBlink(reduceMotion: false) == true)
    #expect(controller.fireReaction(.loseWince, reduceMotion: false) == true)
    #expect(controller.fireReaction(.winFlourish, reduceMotion: false) == true)
    #expect(controller.fireReaction(.shout, reduceMotion: false) == true)
    #expect(AvatarGazeTarget.contextual(for: .speaking) == .opponent)
    #expect(AvatarGazeTarget.contextual(for: .smug) == .sideEye)
    #expect(AvatarGazeTarget.contextual(for: .victorious) == .skyward)
    #expect(AvatarGazeTarget.contextual(for: .idle) == .center)
    #expect(controller.playerCreationCount == 1)
  }

  @Test(
    "AvatarView and RiveAvatarController halt RiveUIView cleanly when isActive is false and suppress triggers while paused"
  )
  func avatarViewHaltsCleanlyWhenInactive() async throws {
    // 1. Pure pause truth table: any of inactive, off-screen, or non-active scenePhase halts playback
    #expect(AvatarView.shouldPause(isActive: true, isOnScreen: true, scenePhase: .active) == false)
    #expect(AvatarView.shouldPause(isActive: false, isOnScreen: true, scenePhase: .active) == true)
    #expect(AvatarView.shouldPause(isActive: true, isOnScreen: false, scenePhase: .active) == true)
    #expect(AvatarView.shouldPause(isActive: true, isOnScreen: true, scenePhase: .inactive) == true)
    #expect(
      AvatarView.shouldPause(isActive: true, isOnScreen: true, scenePhase: .background) == true)

    // 2. Controller initialized paused starts paused from Frame 0 and suppresses reactions/blinks
    let controller = RiveAvatarController(initiallyPaused: true)
    #expect(controller.isPaused == true)
    await controller.loadIfNeeded(
      initialLook: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: false
    )
    #expect(controller.isLoaded)
    #expect(controller.isPaused == true)
    #expect(controller.fireReaction(.shout, reduceMotion: false) == false)
    #expect(controller.fireBlink(reduceMotion: false) == false)

    // Look updates still bind cleanly while paused with zero player rebuilds
    controller.apply(look: .vultureSenator, pose: .smug, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "vulture")
    #expect(controller.playerCreationCount == 1)

    // Resuming re-enables one-shot reactions & blinks cleanly
    controller.setPaused(false)
    #expect(controller.isPaused == false)
    #expect(controller.fireReaction(.winFlourish, reduceMotion: false) == true)
    #expect(controller.fireBlink(reduceMotion: false) == true)

    // 3. End-to-end RiveAvatarPlayerView & RiveUIView check: isActive == false -> .paused(true) & RiveUIView.isPaused == true
    let liveController = RiveAvatarController(initiallyPaused: true)
    await liveController.loadIfNeeded(
      initialLook: .elephantPomp,
      pose: .idle,
      mirrored: true,
      reduceMotion: false
    )
    let livePlayer = try #require(liveController.player)

    let pausedRep = RiveAvatarPlayerView(controller: liveController, isPaused: true)
      .representable()
    let expectedPausedRep = RiveUIViewRepresentable(rive: livePlayer, delegate: liveController)
      .paused(true)
    let expectedRunningRep = RiveUIViewRepresentable(rive: livePlayer, delegate: liveController)
      .paused(false)
    #expect(pausedRep == expectedPausedRep)
    #expect(pausedRep != expectedRunningRep)

    // Even if isPaused arg is false, controller.isPaused == true keeps representable paused
    let controllerPausedRep = RiveAvatarPlayerView(controller: liveController, isPaused: false)
      .representable()
    #expect(controllerPausedRep == expectedPausedRep)

    // Once controller resumes AND isActive is true, representable switches to .paused(false)
    liveController.setPaused(false)
    let runningRep = RiveAvatarPlayerView(controller: liveController, isPaused: false)
      .representable()
    #expect(runningRep == expectedRunningRep)

    // Direct RiveUIView verification matching RiveUIViewRepresentable.makeUIView / updateUIView
    let riveView = RiveUIView(rive: livePlayer, delegate: liveController, isPaused: true)
    #expect(riveView.isPaused == true)
    riveView.isPaused = false
    #expect(riveView.isPaused == false)
    riveView.isPaused = true
    #expect(riveView.isPaused == true)
    #expect(liveController.playerCreationCount == 1)
  }

  @Test(
    "v8 Modular 5-Socket Head binds eyeStyle, noseProfile, Match-Head inheritance, dual Base/Shading tints, and loads every Wardrobe thumbnail"
  )
  func modularHeadV8BindingMatchHeadShadingAndThumbnails() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .donkeyFirebrand,
      pose: .speaking,
      mirrored: true,
      reduceMotion: false
    )
    #expect(controller.isLoaded)
    #expect(try await controller.currentBoundEnumValue(path: "head") == "equine")
    #expect(try await controller.currentBoundEnumValue(path: "ears") == "donkey_ears")
    #expect(try await controller.currentBoundEnumValue(path: "nose") == "equine_nostrils")
    #expect(try await controller.currentBoundEnumValue(path: "mouth") == "donkey_buck")
    #expect(try await controller.currentBoundEnumValue(path: "noseProfile") == "independent")
    #expect(
      try await controller.currentBoundFaceEnumValue(path: RiveRigSchema.FacePropertyPath.eyeStyle)
        == "fleischer_pie"
    )

    // Cross-species Match-Head inheritance: Boar Ears on Elephant Dome inherits Elephant grey automatically!
    var cross = CandidateLook.elephantPomp
    cross.ears = "boar_ears"
    cross.eyes = "unhinged_dada"
    cross.nose = "vulture_beak"
    controller.apply(look: cross, pose: .speaking, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "noseProfile") == "full_beak")
    #expect(
      try await controller.currentBoundFaceEnumValue(path: RiveRigSchema.FacePropertyPath.eyeStyle)
        == "unhinged_dada"
    )
    let expectedEleGrey = 0xFF00_0000 | UInt32(CosmeticCatalog.nativeHeadSkinRGB(for: "elephant"))
    #expect(
      try await controller.currentBoundColorValue(path: "earsTint")
        == RiveRuntime.Color(expectedEleGrey)
    )

    // Custom Base Hue + Auto Shading + Explicit Shading Override propagate to Match-Head ears cleanly!
    var customDonkey = CandidateLook.donkeyFirebrand
    customDonkey.setTintRGB(0x2855C7, for: .head)
    controller.apply(look: customDonkey, pose: .idle, mirrored: true, reduceMotion: false)
    let autoShade = 0xFF00_0000 | UInt32(TintGamut.harmonizedShadingRGB(forBaseRGB: 0x2855C7))
    #expect(
      try await controller.currentBoundColorValue(path: "headTint")
        == RiveRuntime.Color(0xFF28_55C7)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "headShadeTint")
        == RiveRuntime.Color(autoShade)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "earsTint")
        == RiveRuntime.Color(0xFF28_55C7)
    )

    customDonkey.setShadingTintRGB(0xCF387A, for: .head)
    controller.apply(look: customDonkey, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(
      try await controller.currentBoundColorValue(path: "headShadeTint")
        == RiveRuntime.Color(0xFFCF_387A)
    )
    #expect(
      try await controller.currentBoundColorValue(path: "earsShadeTint")
        == RiveRuntime.Color(0xFFCF_387A)
    )
    #expect(controller.playerCreationCount == 1)

    // Every non-'none' wearable item across all 13 slots resolves a bundled Wardrobe thumbnail!
    for item in CosmeticCatalog.allItems where item.id != "none" {
      #expect(
        WardrobeThumbnailAsset.image(slot: item.slot, itemId: item.id) != nil,
        "Missing bundled Wardrobe thumbnail for \(item.slot.rawValue).\(item.id)"
      )
    }
  }

  @Test(
    "RuleSet v6 signature reactions (flipFlopWince, convictionClash, authenticMirror, pollSweepWin) fire cleanly with zero rebuilds and honor Reduce Motion & Pause"
  )
  func ruleSetV6SignatureReactionsAndReduceMotion() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate,
      pose: .speaking,
      mirrored: true,
      reduceMotion: false
    )
    #expect(controller.isLoaded)

    let v6Reactions: [CandidateReaction] = [
      .flipFlopWince, .convictionClash, .authenticMirror, .pollSweepWin,
    ]

    // All 4 v6 signature triggers fire cleanly on live active avatar with zero player rebuilds
    for reaction in v6Reactions {
      #expect(controller.fireReaction(reaction, reduceMotion: false) == true)
    }

    // Reduce Motion cleanly suppresses all one-shot triggers while binding reduceMotion=true across poses
    for reaction in v6Reactions {
      #expect(controller.fireReaction(reaction, reduceMotion: true) == false)
    }

    for pose in CandidatePose.allCases {
      controller.apply(look: .boarMagnate, pose: pose, mirrored: true, reduceMotion: true)
      #expect(try await controller.currentBoundEnumValue(path: "pose") == pose.rawValue)
      #expect(try await controller.currentBoundBoolValue(path: "reduceMotion") == true)
    }

    // Paused off-screen avatar suppresses all v6 triggers cleanly
    controller.setPaused(true)
    for reaction in v6Reactions {
      #expect(controller.fireReaction(reaction, reduceMotion: false) == false)
    }
    #expect(controller.playerCreationCount == 1)

    // Backward-compatible AvatarView & RevealSurrealOverlay highlight initializers compile cleanly
    let avatar = AvatarView(
      look: .boarMagnate,
      pose: .victorious,
      flipFlopTriggerCount: 1,
      clashTriggerCount: 1,
      authenticMirrorTriggerCount: 1,
      pollSweepTriggerCount: 1
    )
    #expect(avatar.authenticMirrorTriggerCount == 1)
    #expect(avatar.pollSweepTriggerCount == 1)

    let mirrorOverlay = RevealSurrealOverlay(
      winner: .you,
      deltaText: "+1%",
      highlight: .authenticMirror
    )
    let sweepOverlay = RevealSurrealOverlay(
      winner: .you,
      deltaText: "100%",
      highlight: .pollSweep
    )
    #expect(mirrorOverlay.highlight == .authenticMirror)
    #expect(sweepOverlay.highlight == .pollSweep)
  }

  @Test(
    "Wardrobe head swap auto-pairs native ears, nose, and mouth while clearing stale sub-feature tints without blocking explicit cross-species edits"
  )
  func wardrobeHeadSwapAutoPairsNativeSubFeatures() throws {
    let model = MatchFlowModel(
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    // Start on Elephant with custom blue ears tint
    model.applyArchetypePreset(
      try #require(CandidateLook.archetypePresets.first(where: { $0.id == "elephant_pomp" }))
    )
    model.updateItemMastery(["ears:elephant_fans": 15])
    model.selectSlotColor(0x2855C7, for: .ears)
    #expect(model.activeWardrobeLook.head == "elephant")
    #expect(model.activeWardrobeLook.ears == "elephant_fans")
    #expect(model.activeWardrobeLook.tintRGB(for: .ears) != nil)

    // Switch Head to Donkey / Horse (`equine`) via Wardrobe tile action
    let equineHead = try #require(CosmeticCatalog.item(slot: .head, id: "equine"))
    CustomizerView.applyWardrobeSelection(
      item: equineHead,
      currentValue: model.activeWardrobeLook.head,
      model: model
    )

    #expect(model.activeWardrobeLook.head == "equine")
    #expect(model.activeWardrobeLook.ears == "donkey_ears")
    #expect(model.activeWardrobeLook.nose == "equine_nostrils")
    #expect(model.activeWardrobeLook.mouth == "donkey_buck")
    #expect(model.activeWardrobeLook.tintRGB(for: .ears) == nil)

    // Explicit cross-species edit afterward still sticks cleanly
    let elephantFans = try #require(CosmeticCatalog.item(slot: .ears, id: "elephant_fans"))
    CustomizerView.applyWardrobeSelection(
      item: elephantFans,
      currentValue: model.activeWardrobeLook.ears,
      model: model
    )
    #expect(model.activeWardrobeLook.head == "equine")
    #expect(model.activeWardrobeLook.ears == "elephant_fans")
  }

  @Test(
    "v10 Wave 1 StageGagKind and StageGagOverlayView honor Reduce Motion, monotonic progress, and TheaterStageBackdrop compatibility"
  )
  func livingStageGagsHonorReduceMotionAndStageCompatibility() {
    #expect(StageGagKind.allCases == [.convictionClash, .pollSweep, .flipFlop, .authenticMirror])
    for kind in StageGagKind.allCases {
      #expect(!kind.shortLabel.isEmpty)
      let overlay = StageGagOverlayView(
        gag: kind,
        triggerCount: 1,
        isDarkBackdrop: false,
        isActive: true,
        frozenProgress: 0.42
      )
      #expect(overlay.gag == kind)
      #expect(overlay.frozenProgress == 0.42)
    }

    // Reduce Motion freezes cleanly at keyframe 0.42 regardless of elapsed time
    #expect(StageGagKind.normalizedProgress(elapsed: 0.0, reduceMotion: true) == 0.42)
    #expect(StageGagKind.normalizedProgress(elapsed: 1.5, reduceMotion: true) == 0.42)

    // Normal motion clamps monotonically within [0, 1]
    #expect(
      StageGagKind.normalizedProgress(elapsed: -0.2, duration: 2.0, reduceMotion: false) == 0.0)
    #expect(
      StageGagKind.normalizedProgress(elapsed: 1.0, duration: 2.0, reduceMotion: false) == 0.5)
    #expect(
      StageGagKind.normalizedProgress(elapsed: 5.0, duration: 2.0, reduceMotion: false) == 1.0)

    // Preserve TheaterStageBackdrop showBoardFloor / floorHeight contract untouched
    let backdrop = TheaterStageBackdrop(
      route: .debate,
      showBoardFloor: true,
      floorHeight: 54,
      stageLook: .standardBroadsheet,
      isActive: true
    )
    #expect(backdrop.showBoardFloor == true)
    #expect(backdrop.floorHeight == 54)
  }

  @Test(
    "v12 promoted candidate.riv stays under 3.00 MB, mounts all Wave 2B/2C sub-rigs, and binds idle debate-floor gaze targets cleanly"
  )
  func wave2ShippingRigGazeBindingsAndZeroDeadProtoArtboards() async throws {
    // 1. Shipping v12 candidate.riv (with all 15 promoted Wave 2B/2C cutouts + white_gloves + 4
    //    new 15-bone emotes + parametric builds) must stay strictly under the 3.00 MB soft budget.
    let rivURL = try #require(
      RiveAvatarLoader.bundledCandidateRigURL(),
      "Missing bundled candidate.riv in GameUI Resources"
    )
    let rivBytes = try Data(contentsOf: rivURL).count
    #expect(rivBytes < 3_000_000, "Shipping candidate.riv (\(rivBytes) bytes) must stay < 3.00 MB")

    // 2. Verify live idle debate-floor gaze targets (.opponent, .pinwheel, .sideEye, .center) bind
    //    without rebuilding the player and snap cleanly to (0, 0) under Reduce Motion.
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: false,
      gaze: .center
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)

    for target in [
      AvatarGazeTarget.opponent,
      AvatarGazeTarget.pinwheel,
      AvatarGazeTarget.sideEye,
      AvatarGazeTarget.center,
    ] {
      controller.apply(
        look: .boarMagnate,
        pose: .idle,
        mirrored: true,
        reduceMotion: false,
        gaze: target
      )
      #expect(
        try await controller.currentBoundFaceNumberValue(
          path: RiveRigSchema.FacePropertyPath.gazeX)
          == target.normalizedOffset.x
      )
      #expect(
        try await controller.currentBoundFaceNumberValue(
          path: RiveRigSchema.FacePropertyPath.gazeY)
          == target.normalizedOffset.y
      )
    }

    // Under Reduce Motion, gaze offsets zero cleanly while pose stays intact
    controller.apply(
      look: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: true,
      gaze: .opponent
    )
    #expect(
      try await controller.currentBoundFaceNumberValue(path: RiveRigSchema.FacePropertyPath.gazeX)
        == 0.0
    )
    #expect(
      try await controller.currentBoundFaceNumberValue(path: RiveRigSchema.FacePropertyPath.gazeY)
        == 0.0
    )
    #expect(controller.playerCreationCount == 1)
  }

  @Test(
    "AvatarFraming defaults to .fullBody and .bossBust amplifies upper torso > 1.5x with zero horizontal or top-hat clipping"
  )
  func avatarFramingGeometryAndBackwardCompatibility() {
    // Backward-compatible default on AvatarView(look:) stays .fullBody
    let defaultAvatar = AvatarView(look: .boarMagnate)
    #expect(defaultAvatar.framing == .fullBody)

    let bustAvatar = AvatarView(look: .boarMagnate, pose: .speaking, framing: .bossBust)
    #expect(bustAvatar.framing == .bossBust)

    // Exact 680x880 rig preservation for .fullBody
    let fullContainer = CGSize(width: 170, height: 220)
    let fullPlayer = AvatarFraming.fullBody.playerSize(in: fullContainer)
    #expect(abs(fullPlayer.width - 170) < 0.01)
    #expect(abs(fullPlayer.height - 220) < 0.01)

    // .bossBust at same 220pt height amplifies rig > 1.5x while preserving full 680pt horizontal width
    let bustNaturalContainer = CGSize(
      width: 220 * AvatarFraming.bossBust.aspectRatio,
      height: 220
    )
    let bustPlayer = AvatarFraming.bossBust.playerSize(in: bustNaturalContainer)
    #expect(bustPlayer.height > fullPlayer.height * 1.5)
    #expect(abs(bustPlayer.width - bustNaturalContainer.width) < 0.01)
    #expect(abs(bustPlayer.height * AvatarFraming.bossBust.visibleTopFraction - 220) < 0.01)

    // Even in a narrow square dispatch badge (72x72), .bossBust never exceeds container width (antler-safe)
    let squareBadge = CGSize(width: 72, height: 72)
    let badgePlayer = AvatarFraming.bossBust.playerSize(in: squareBadge)
    #expect(badgePlayer.width <= squareBadge.width + 0.01)
    #expect(badgePlayer.height > squareBadge.height)

    // Zero / negative sizes return .zero cleanly
    #expect(AvatarFraming.bossBust.playerSize(in: .zero) == .zero)
    #expect(AvatarFraming.bossPortrait.playerSize(in: .zero) == .zero)

    // .bossPortrait crops tightly to head-and-shoulders (top ~44%, centered 58% width) so
    // compact 48–56pt dispatch thumbnails frame Boss faces boldly with zero tall-hat/antler clip
    let portraitAvatar = AvatarView(look: .boarMagnate, pose: .speaking, framing: .bossPortrait)
    #expect(portraitAvatar.framing == .bossPortrait)
    #expect(AvatarFraming.bossPortrait.visibleTopFraction == 0.44)
    #expect(AvatarFraming.bossPortrait.visibleWidthFraction < 0.65)
    #expect(AvatarFraming.bossPortrait.visibleWidthFraction >= 0.54)
    #expect(AvatarFraming.fullBody.visibleWidthFraction == 1.0)
    #expect(AvatarFraming.bossBust.visibleWidthFraction == 1.0)

    // In PartyBossDispatchView's compact 46x50 and 54x58 thumbnails, .bossPortrait amplifies
    // head scale > 1.5x over .bossBust while keeping horizontal crop strictly >= 58% of 680pt
    for thumbSize in [
      CGSize(width: 46, height: 50), CGSize(width: 54, height: 58), CGSize(width: 56, height: 56),
    ] {
      let bustThumb = AvatarFraming.bossBust.playerSize(in: thumbSize)
      let portraitThumb = AvatarFraming.bossPortrait.playerSize(in: thumbSize)
      #expect(portraitThumb.height > bustThumb.height * 1.5)
      #expect(portraitThumb.width > bustThumb.width * 1.5)
      // Visible centered horizontal fraction stays >= visibleWidthFraction (antlers/elephant fans safe)
      let exposedWidthFraction = thumbSize.width / portraitThumb.width
      #expect(exposedWidthFraction >= AvatarFraming.bossPortrait.visibleWidthFraction - 0.001)
      // Top-aligned window exposes <= 50% of the 880pt rig height (crisp head-and-shoulders crop)
      let exposedTopFraction = thumbSize.height / portraitThumb.height
      #expect(exposedTopFraction >= AvatarFraming.bossPortrait.visibleTopFraction - 0.001)
      #expect(exposedTopFraction <= 0.52)
    }
  }

  @Test("Party HQ caucus desk prop is bundled, loads as UIImage, and stays <= 80 KB cap")
  func caucusDeskPropAssetAndBudget() throws {
    let url = try #require(
      StageArtAsset.url(for: .podiumCaucusDesk),
      "Missing bundled podium_caucus_desk.webp in GameUI Resources"
    )
    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
    let bytes = try #require(attrs[.size] as? NSNumber).intValue
    #expect(bytes > 0)
    #expect(
      bytes <= StageArtAsset.maxPodiumBytes,
      "podium_caucus_desk.webp exceeds 80 KB cap (\(bytes) bytes)"
    )
    let img = try #require(StageArtAsset.image(for: .podiumCaucusDesk))
    #expect(img.size.width > 400 && img.size.height > 200)
    // Personal debate podium list remains locked at 3
    #expect(StageArtAsset.podiumAssets.count == 3)
  }

  @Test(
    "Parametric bodyBuild binds classic, stout, and lanky live on CandidateVM with ZERO rebuilds and safe fallback"
  )
  func bodyBuildBindsClassicStoutLankyWithoutRebuildAndFallsBackSafely() async throws {
    let defaultAvatar = AvatarView(look: .boarMagnate)
    #expect(defaultAvatar.bodyBuild == RiveRigSchema.defaultBodyBuild)

    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: false,
      bodyBuild: "classic"
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)
    #expect(
      try await controller.currentBoundEnumValue(path: RiveRigSchema.HostPropertyPath.bodyBuild)
        == "classic"
    )

    for build in ["stout", "lanky", "classic"] {
      controller.apply(
        look: .boarMagnate,
        pose: .speaking,
        mirrored: true,
        reduceMotion: false,
        bodyBuild: build
      )
      #expect(
        try await controller.currentBoundEnumValue(path: RiveRigSchema.HostPropertyPath.bodyBuild)
          == build
      )
    }

    // Unknown future build falls back cleanly to "classic" without crashing or rebuilding
    controller.apply(
      look: .boarMagnate,
      pose: .idle,
      mirrored: true,
      reduceMotion: false,
      bodyBuild: "colossal_future_build"
    )
    #expect(
      try await controller.currentBoundEnumValue(path: RiveRigSchema.HostPropertyPath.bodyBuild)
        == "classic"
    )
    #expect(controller.playerCreationCount == 1)
  }

  @Test(
    "All 8 hand-inked Party Wax-Seal Crests map 1:1 to PoliticalPartyCatalog, load cleanly, and stay <= 20 KB"
  )
  func partyCrestAssetsCoverAllPartiesWithinBudget() throws {
    #expect(PartyCrestAsset.allCases.count == PoliticalPartyCatalog.all.count)
    for party in PoliticalPartyCatalog.all {
      let asset = try #require(
        PartyCrestAsset.asset(forPartyId: party.id),
        "Missing PartyCrestAsset mapping for party \(party.id)"
      )
      let url = try #require(
        PartyCrestAsset.url(for: asset),
        "Missing bundled crest asset \(asset.rawValue)"
      )
      let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
      let bytes = try #require(attrs[.size] as? NSNumber).intValue
      #expect(bytes > 0)
      #expect(
        bytes <= PartyCrestAsset.maxCrestBytes,
        "Party crest \(asset.rawValue) exceeds 20 KB cap (\(bytes) bytes)"
      )
      let img = try #require(PartyCrestAsset.image(forPartyId: party.id))
      #expect(img.size.width >= 200 && img.size.height >= 200)
    }
    #expect(PartyCrestAsset.asset(forPartyId: "unknown_future_party") == nil)
    #expect(PartyCrestAsset.image(forPartyId: "unknown_future_party") == nil)
  }

  @Test(
    "Reactive Broadsheet stagecraft activates podium paper-flutter & ink-puff bursts on convictionClash and pollSweep while keeping StageEffectsView backward-compatible"
  )
  func reactiveStagecraftPodiumPaperFlutterAndInkPuffs() {
    let clashSpec = StageGagKind.convictionClash.podiumAccentSpec
    #expect(clashSpec.hasPodiumReactiveBurst)
    #expect(clashSpec.paperFlutterCount >= 4)
    #expect(clashSpec.inkPuffCount >= 4)

    let sweepSpec = StageGagKind.pollSweep.podiumAccentSpec
    #expect(sweepSpec.hasPodiumReactiveBurst)
    #expect(sweepSpec.paperFlutterCount > clashSpec.paperFlutterCount)
    #expect(sweepSpec.inkPuffCount > clashSpec.inkPuffCount)

    #expect(!StageGagKind.flipFlop.podiumAccentSpec.hasPodiumReactiveBurst)
    #expect(!StageGagKind.authenticMirror.podiumAccentSpec.hasPodiumReactiveBurst)

    // StageEffectsView remains backward-compatible (defaults reactionAccent to nil) and accepts reactive accents
    let baselineEffects = StageEffectsView(
      lightingId: StageCatalog.gildedFootlightsId,
      spotlightSide: .balanced,
      isDarkBackdrop: true
    )
    #expect(baselineEffects.reactionAccent == nil)

    let clashEffects = StageEffectsView(
      lightingId: StageCatalog.emeraldGaslightId,
      spotlightSide: .leftWinner,
      isDarkBackdrop: true,
      reactionAccent: .convictionClash
    )
    #expect(clashEffects.reactionAccent == .convictionClash)
  }

  @Test(
    "Live HeadLayer round-trip (human -> boar -> equine -> octopus -> human) plus champagne_pop and pinocchio_nose bind cleanly with zero rebuilds"
  )
  func headRoundTripAndWave2TransitionsBindCleanlyWithoutRebuild() async throws {
    let controller = RiveAvatarController()
    var look = CandidateLook.humanMayor
    await controller.loadIfNeeded(
      initialLook: look,
      pose: .idle,
      mirrored: true,
      reduceMotion: false
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)

    for nextHead in ["human", "boar", "equine", "octopus", "human"] {
      look.head = nextHead
      controller.apply(look: look, pose: .idle, mirrored: true, reduceMotion: false)
      #expect(try await controller.currentBoundEnumValue(path: "head") == nextHead)
    }

    // Switching from vaudeville_cane_bow / inaugural_salute to champagne_pop and equipping pinocchio_nose
    look.celebration = "vaudeville_cane_bow"
    controller.apply(look: look, pose: .victorious, mirrored: true, reduceMotion: false)
    #expect(
      try await controller.currentBoundEnumValue(path: "celebration") == "vaudeville_cane_bow")

    look.celebration = "champagne_pop"
    look.nose = "pinocchio_nose"
    controller.apply(look: look, pose: .victorious, mirrored: true, reduceMotion: false)
    #expect(try await controller.currentBoundEnumValue(path: "celebration") == "champagne_pop")
    #expect(try await controller.currentBoundEnumValue(path: "nose") == "pinocchio_nose")
    #expect(controller.playerCreationCount == 1)
  }

  @Test(
    "Debate podium WebPs stay <= 60 KB each and cross-slot 6x6 glasses, Barrister wig + hat stacks, and poses bind live with zero rebuilds"
  )
  func podiumTightBudgetAndCrossSlotRigFitBindCleanly() async throws {
    let maxDebatePodiumBytes = 61_440  // 60 KB debate podium WebP budget
    #expect(StageArtAsset.podiumAssets.count == 3)
    for podium in StageArtAsset.podiumAssets {
      let url = try #require(
        StageArtAsset.url(for: podium),
        "Missing debate podium asset \(podium.rawValue)"
      )
      let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
      let bytes = try #require(attrs[.size] as? NSNumber).intValue
      #expect(bytes > 0)
      #expect(
        bytes <= maxDebatePodiumBytes,
        "Debate podium \(podium.rawValue) exceeds 60 KB budget (\(bytes) bytes)"
      )
      let img = try #require(StageArtAsset.image(for: podium))
      #expect(img.size.width >= 200 && img.size.height >= 400)
    }

    let controller = RiveAvatarController()
    var look = CandidateLook.boarMagnate
    look.ears = "bear_ears"
    look.eyes = "fleischer_pie"
    look.nose = "bear_snout"
    look.mouth = "cigar_smirk"
    look.arms = "white_gloves"
    look.legs = "spats"
    look.body = "boar_ruff"
    look.outfit = "morning_coat"
    look.hair = "powdered_wig"
    look.hat = "bowler"
    look.glasses = "none"
    look.lapel = "carnation"
    await controller.loadIfNeeded(
      initialLook: look,
      pose: .idle,
      mirrored: true,
      reduceMotion: false,
      bodyBuild: "stout"
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)

    let allHeads = ["boar", "vulture", "octopus", "elephant", "human", "equine"]
    let allGlasses = [
      "cat_eye", "round_shades", "brass_pince_nez",
      "chain_monocle", "aviator_goggles", "hypno_specs",
    ]
    for (idx, head) in allHeads.enumerated() {
      look.head = head
      look.glasses = allGlasses[idx]
      controller.apply(
        look: look,
        pose: .speaking,
        mirrored: idx.isMultiple(of: 2),
        reduceMotion: false,
        bodyBuild: "classic"
      )
      #expect(try await controller.currentBoundEnumValue(path: "head") == head)
      #expect(try await controller.currentBoundEnumValue(path: "glasses") == allGlasses[idx])
    }

    let stackedHats = [
      "bowler", "top_hat", "opera_plume", "jazz_cloche",
      "press_fedora", "filibuster_laurel", "surreal_birdcage", "marionette_crossbar",
    ]
    let poses: [CandidatePose] = [.idle, .speaking, .smug, .shocked, .deadlock]
    for (idx, hat) in stackedHats.enumerated() {
      look.head = allHeads[idx % allHeads.count]
      look.hair = idx.isMultiple(of: 2) ? "powdered_wig" : "slicked_part"
      look.hat = hat
      look.glasses = "cat_eye"
      let pose = poses[idx % poses.count]
      controller.apply(
        look: look,
        pose: pose,
        mirrored: true,
        reduceMotion: false,
        bodyBuild: idx.isMultiple(of: 2) ? "stout" : "lanky"
      )
      #expect(try await controller.currentBoundEnumValue(path: "hat") == hat)
      #expect(try await controller.currentBoundEnumValue(path: "hair") == look.hair)
      #expect(try await controller.currentBoundEnumValue(path: "pose") == pose.rawValue)
    }
    #expect(controller.playerCreationCount == 1)
  }
}
