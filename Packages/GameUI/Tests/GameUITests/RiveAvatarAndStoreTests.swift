import Foundation
import GameCore
import GameUI
import RiveRuntime
import Testing

@MainActor
@Suite("Rive Multi-Species Assets, Profile Store & Audio")
struct RiveAvatarAndStoreTests {
  @Test("All 4 studio species .riv assets are bundled in GameUI resources")
  func allFourSpeciesRigsAreBundled() {
    for species in CandidateLook.faces {
      let url = RiveAvatarLoader.bundledRigURL(forSpecies: species)
      #expect(url != nil, "Missing bundled \(species).riv in GameUI Resources")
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

  @Test("Profile store round-trips valid 9-slot CandidateLook and CategoryBaseProfile")
  func storeRoundTripsValidData() throws {
    let suiteName = "surrealpolitik.test.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = UserDefaultsCandidateProfileStore(defaults: defaults)
    try store.saveLook(.octopusDiva, accountKey: "guest")
    try store.saveBaseProfile(.defaultSurrealProfile, accountKey: "guest")

    #expect(try store.loadLook(accountKey: "guest") == .octopusDiva)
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
    "RiveAvatarController loads boar.riv once and mutates accessory/tint/pose with zero rebuilds")
  func riveControllerMutatesInPlaceWithoutRebuild() async throws {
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

    var updatedLook = CandidateLook.boarMagnate
    updatedLook.accessory = "bowler"
    updatedLook.accessoryColor = AccessoryPalette.cobalt.rawValue
    controller.apply(look: updatedLook, pose: .victorious, mirrored: false, reduceMotion: true)

    // Yield and dwell briefly so any wrongly-scheduled rebuild Task would actually execute.
    try await Task.sleep(for: .milliseconds(60))

    #expect(controller.playerCreationCount == 1)
    #expect(try await controller.currentBoundEnumValue(path: "accessory") == "bowler")
    #expect(try await controller.currentBoundEnumValue(path: "pose") == "victorious")
    #expect(try await controller.currentBoundBoolValue(path: "mirrored") == false)
    #expect(try await controller.currentBoundBoolValue(path: "reduceMotion") == true)
    let boundTint = try await controller.currentBoundColorValue(path: "accessoryTint")
    let expectedCobalt = SurrealpolitikTheme.lightSurreal.palette.accessoryARGB(for: "cobalt")
    #expect(boundTint == RiveRuntime.Color(expectedCobalt))
  }

  @Test(
    "RiveAvatarController switches across all 4 species and recovers after rapid back-and-forth")
  func riveControllerSwitchesSpeciesWithoutSticking() async throws {
    let controller = RiveAvatarController()
    await controller.loadIfNeeded(
      initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(controller.loadedSpecies == "boar")

    // Rapid switch boar -> octopus -> boar -> octopus must never stick on stale activeLoadSpecies
    controller.apply(look: .octopusDiva, pose: .smug, mirrored: true, reduceMotion: false)
    controller.apply(look: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    controller.apply(look: .octopusDiva, pose: .speaking, mirrored: true, reduceMotion: false)
    await controller.waitForPendingLoad()
    #expect(controller.loadedSpecies == "octopus")
    #expect(controller.loadErrorMessage == nil)

    controller.apply(look: .vultureSenator, pose: .idle, mirrored: false, reduceMotion: false)
    await controller.waitForPendingLoad()
    #expect(controller.loadedSpecies == "vulture")
    #expect(controller.loadErrorMessage == nil)

    controller.apply(look: .elephantPomp, pose: .idle, mirrored: false, reduceMotion: false)
    await controller.waitForPendingLoad()
    #expect(controller.loadedSpecies == "elephant")
    #expect(controller.loadErrorMessage == nil)
  }

  @Test("RiveAvatarLoader drops failed load tasks so subsequent retry succeeds")
  func loaderRetriesAfterFailure() async throws {
    enum TestLoadError: Error { case transient }
    var shouldFail = true
    let loader = RiveAvatarLoader { species, worker in
      if shouldFail {
        shouldFail = false
        throw TestLoadError.transient
      }
      return try await RiveAvatarLoader.loadBundledSpecies(species, worker: worker)
    }

    await #expect(throws: TestLoadError.transient) {
      _ = try await loader.load(species: "boar")
    }
    let recovered = try await loader.load(species: "boar")
    #expect(recovered.species == "boar")
    #expect(loader.loadAttemptCounts["boar"] == 2)
  }

  @Test("Simultaneous RiveAvatarLoader loads coalesce into one parse and fast-path clears errors")
  func loaderCoalescesSimultaneousLoadsAndFastPathClearsError() async throws {
    enum TestLoadError: Error { case octopusUnavailable }
    let loader = RiveAvatarLoader { species, worker in
      if species == "octopus" {
        throw TestLoadError.octopusUnavailable
      }
      return try await RiveAvatarLoader.loadBundledSpecies(species, worker: worker)
    }

    async let first = loader.load(species: "boar")
    async let second = loader.load(species: "boar")
    let (a, b) = try await (first, second)
    #expect(a.species == "boar")
    #expect(b.species == "boar")
    #expect(loader.loadAttemptCounts["boar"] == 1)

    let controller = RiveAvatarController(loader: loader)
    await controller.loadIfNeeded(
      initialLook: .boarMagnate, pose: .idle, mirrored: true, reduceMotion: false)
    #expect(controller.loadErrorMessage == nil)

    // Failing switch sets loadErrorMessage; returning to already-loaded boar clears it cleanly
    controller.apply(look: .octopusDiva, pose: .idle, mirrored: true, reduceMotion: false)
    await controller.waitForPendingLoad()
    #expect(controller.loadErrorMessage != nil)

    controller.apply(look: .boarMagnate, pose: .smug, mirrored: true, reduceMotion: false)
    #expect(controller.loadErrorMessage == nil)
    #expect(controller.loadedSpecies == "boar")
  }
}
