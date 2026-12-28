import Foundation
import GameCore
import Observation
import RiveRuntime
import SwiftUI

/// Sustained animation pose exposed by all 4 studio `.riv` rigs (`PoseState` enum).
public nonisolated enum CandidatePose: String, CaseIterable, Equatable, Hashable, Sendable {
  case idle
  case speaking
  case smug
  case shocked
  case victorious
  case defeated
  case deadlock
}

/// One-shot reaction triggers exposed on `ReactionLayer` of all 4 studio `.riv` rigs.
public nonisolated enum CandidateReaction: String, CaseIterable, Equatable, Hashable, Sendable {
  case shout
  case winFlourish
  case loseWince
}

/// Parsed species `.riv` asset + shared `Worker` thread that must outlive every player.
public struct RiveLoadedSpeciesAsset: Sendable {
  public let species: String
  let worker: Worker
  let file: File
}

/// Loads each bundled species `.riv` (`boar`, `octopus`, `vulture`, `elephant`) at most once
/// on a single shared `Worker`, so only active debaters live in memory. Failed loads clear
/// their cached task so a retry succeeds cleanly.
@MainActor
public final class RiveAvatarLoader {
  public static let shared = RiveAvatarLoader()

  public private(set) var loadAttemptCounts: [String: Int] = [:]

  private let loadSpeciesAsset: @MainActor (String, Worker) async throws -> RiveLoadedSpeciesAsset
  private var sharedWorkerTask: Task<Worker, any Error>?
  private var fileTasks: [String: Task<RiveLoadedSpeciesAsset, any Error>] = [:]

  public init(
    loadSpeciesAsset: @escaping @MainActor (String, Worker) async throws -> RiveLoadedSpeciesAsset =
      { species, worker in
        try await RiveAvatarLoader.loadBundledSpecies(species, worker: worker)
      }
  ) {
    self.loadSpeciesAsset = loadSpeciesAsset
  }

  public static func bundledRigURL(forSpecies species: String) -> URL? {
    Bundle.module.url(forResource: species, withExtension: "riv")
  }

  public static func loadBundledSpecies(
    _ species: String,
    worker: Worker
  ) async throws -> RiveLoadedSpeciesAsset {
    let file = try await File(source: .local(species, .module), worker: worker)
    return RiveLoadedSpeciesAsset(species: species, worker: worker, file: file)
  }

  private func resolveWorker() async throws -> Worker {
    if let sharedWorkerTask {
      return try await sharedWorkerTask.value
    }
    let task = Task { try await Worker() }
    sharedWorkerTask = task
    do {
      return try await task.value
    } catch {
      if sharedWorkerTask == task {
        sharedWorkerTask = nil
      }
      throw error
    }
  }

  public func load(species: String) async throws -> RiveLoadedSpeciesAsset {
    if let existing = fileTasks[species] {
      return try await existing.value
    }
    loadAttemptCounts[species, default: 0] += 1
    let loaderClosure = loadSpeciesAsset
    let task = Task { [weak self] () throws -> RiveLoadedSpeciesAsset in
      guard let self else {
        throw CancellationError()
      }
      let worker = try await self.resolveWorker()
      return try await loaderClosure(species, worker)
    }
    fileTasks[species] = task
    do {
      return try await task.value
    } catch {
      if fileTasks[species] == task {
        fileTasks.removeValue(forKey: species)
      }
      throw error
    }
  }
}

struct RiveAvatarInputs: Equatable, Sendable {
  var look: CandidateLook
  var pose: CandidatePose
  var mirrored: Bool
  var reduceMotion: Bool
  var accessoryARGB: UInt32
}

/// Retains one avatar's `Rive` player + `ViewModelInstance`.
/// Architecture ruling: each species archetype (`boar`, `octopus`, `vulture`, `elephant`) has its
/// own custom hand-inked `.riv` rig cached once in `RiveAvatarLoader`. Switching species loads that
/// species' rig cleanly; all in-species customizations and live debate reactions (`accessory`,
/// `accessoryColor`, `pose`, `mirrored`, `reduceMotion`, `shout`, `winFlourish`, `loseWince`)
/// mutate the bound `ViewModelInstance` in place with ZERO player rebuilds.
@MainActor
@Observable
public final class RiveAvatarController {
  public private(set) var playerCreationCount: Int = 0
  public private(set) var loadedSpecies: String?
  public private(set) var isLoaded: Bool = false
  public private(set) var loadErrorMessage: String?
  public private(set) var isPaused: Bool = false

  private(set) var player: Rive?

  @ObservationIgnored private var viewModelInstance: ViewModelInstance?
  @ObservationIgnored private var latestInputs: RiveAvatarInputs?
  @ObservationIgnored private var activeLoadSpecies: String?
  @ObservationIgnored private var loadGeneration: Int = 0
  @ObservationIgnored private var loadTask: Task<Void, Never>?
  @ObservationIgnored private let loader: RiveAvatarLoader

  public init(loader: RiveAvatarLoader = .shared) {
    self.loader = loader
  }

  public func loadIfNeeded(
    initialLook: CandidateLook,
    pose: CandidatePose,
    mirrored: Bool,
    reduceMotion: Bool,
    theme: SurrealpolitikTheme = .lightSurreal
  ) async {
    let inputs = RiveAvatarInputs(
      look: initialLook,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      accessoryARGB: theme.palette.accessoryARGB(for: initialLook.accessoryColor)
    )
    if latestInputs == nil {
      latestInputs = inputs
    }
    let targetSpecies = latestInputs?.look.face ?? initialLook.face
    guard CandidateLook.faces.contains(targetSpecies) else { return }
    if isLoaded, loadedSpecies == targetSpecies {
      loadErrorMessage = nil
      if let viewModelInstance, let latestInputs {
        write(latestInputs, to: viewModelInstance)
      }
      return
    }
    if activeLoadSpecies == targetSpecies, let loadTask {
      await loadTask.value
      return
    }
    let task = startSpeciesLoad(targetSpecies)
    await task.value
  }

  public func apply(
    look: CandidateLook,
    pose: CandidatePose,
    mirrored: Bool,
    reduceMotion: Bool,
    theme: SurrealpolitikTheme = .lightSurreal
  ) {
    let inputs = RiveAvatarInputs(
      look: look,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      accessoryARGB: theme.palette.accessoryARGB(for: look.accessoryColor)
    )
    latestInputs = inputs

    guard look.unknownParts.isEmpty else { return }

    if let loadedSpecies, loadedSpecies == look.face, let viewModelInstance {
      // Cancel any abandoned in-flight switch back to another species and clear stale errors.
      loadGeneration += 1
      loadTask?.cancel()
      loadTask = nil
      activeLoadSpecies = nil
      loadErrorMessage = nil
      write(inputs, to: viewModelInstance)
    } else if activeLoadSpecies != look.face, CandidateLook.faces.contains(look.face) {
      _ = startSpeciesLoad(look.face)
    }
  }

  private func startSpeciesLoad(_ species: String) -> Task<Void, Never> {
    loadGeneration += 1
    let generation = loadGeneration
    loadTask?.cancel()
    activeLoadSpecies = species
    let task = Task { await createPlayer(forSpecies: species, generation: generation) }
    loadTask = task
    return task
  }

  @discardableResult
  public func fireReaction(_ reaction: CandidateReaction, reduceMotion: Bool) -> Bool {
    guard !reduceMotion, let viewModelInstance else { return false }
    viewModelInstance.fire(trigger: TriggerProperty(path: reaction.rawValue))
    return true
  }

  public func setPaused(_ paused: Bool) {
    isPaused = paused
  }

  /// Suspends until any in-flight species rig load finishes.
  public func waitForPendingLoad() async {
    if let loadTask {
      await loadTask.value
    }
  }

  public func currentBoundEnumValue(path: String) async throws -> String? {
    try await viewModelInstance?.value(of: EnumProperty(path: path))
  }

  public func currentBoundBoolValue(path: String) async throws -> Bool? {
    try await viewModelInstance?.value(of: BoolProperty(path: path))
  }

  public func currentBoundColorValue(path: String) async throws -> RiveRuntime.Color? {
    try await viewModelInstance?.value(of: ColorProperty(path: path))
  }

  private func createPlayer(forSpecies species: String, generation: Int) async {
    loadErrorMessage = nil
    defer {
      if loadGeneration == generation {
        activeLoadSpecies = nil
        loadTask = nil
      }
    }
    do {
      let loaded = try await loader.load(species: species)
      guard loadGeneration == generation, !Task.isCancelled else { return }
      if let latestSpecies = latestInputs?.look.face, latestSpecies != species {
        return
      }
      let artboard = try await loaded.file.createArtboard("Candidate")
      let instance = try await loaded.file.createViewModelInstance(
        .viewModelDefault(from: .artboardDefault(artboard))
      )
      let stateMachine = try await artboard.createStateMachine("CandidateSM", binding: instance)
      let rive = try await Rive(
        file: loaded.file,
        artboard: artboard,
        stateMachine: stateMachine
      )

      guard loadGeneration == generation, !Task.isCancelled else { return }
      if let latestInputs {
        guard latestInputs.look.face == species else { return }
        write(latestInputs, to: instance)
      }
      // Advance cleanly past initial 120ms pose blend so Frame 1 renders settled (zero bind-pose flash).
      stateMachine.advance(by: 0.016)
      stateMachine.advance(by: 0.20)
      viewModelInstance = instance
      player = rive
      loadedSpecies = species
      playerCreationCount += 1
      isLoaded = true
    } catch {
      if loadGeneration == generation, !Task.isCancelled {
        loadErrorMessage = error.localizedDescription
      }
    }
  }

  private func write(_ inputs: RiveAvatarInputs, to instance: ViewModelInstance) {
    if inputs.look.unknownParts.isEmpty {
      instance.setValue(of: EnumProperty(path: "accessory"), to: inputs.look.accessory)
      instance.setValue(
        of: ColorProperty(path: "accessoryTint"), to: RiveRuntime.Color(inputs.accessoryARGB)
      )
    }
    instance.setValue(of: EnumProperty(path: "pose"), to: inputs.pose.rawValue)
    instance.setValue(of: BoolProperty(path: "mirrored"), to: inputs.mirrored)
    instance.setValue(of: BoolProperty(path: "reduceMotion"), to: inputs.reduceMotion)
    instance.setValue(of: BoolProperty(path: "debugStageBg"), to: false)
  }
}

extension RiveAvatarController: RiveUIViewDelegate {
  public func view(_ view: RiveUIView, didReceiveError error: RiveUIViewError) {
    if case .noDrawable = error { return }
    loadErrorMessage = error.localizedDescription
  }
}

struct RiveAvatarPlayerView: View {
  let controller: RiveAvatarController

  var body: some View {
    RiveUIViewRepresentable(rive: controller.player, delegate: controller)
      .paused(controller.isPaused)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
