import Foundation
import GameCore
import Observation
import RiveRuntime
import SwiftUI

/// Sustained animation pose exposed by the unified composite `candidate.riv` rig (`PoseState`).
public nonisolated enum CandidatePose: String, CaseIterable, Equatable, Hashable, Sendable {
  case idle
  case speaking
  case smug
  case shocked
  case victorious
  case defeated
  case deadlock
  case dancing
}

/// One-shot reaction triggers exposed on `ReactionLayer` of the unified `candidate.riv` rig.
public nonisolated enum CandidateReaction: String, CaseIterable, Equatable, Hashable, Sendable {
  case shout
  case winFlourish
  case loseWince
}

/// Parsed unified `candidate.riv` asset + shared `Worker` thread that must outlive every player.
public struct RiveLoadedRigAsset: Sendable {
  public let resourceName: String
  let worker: Worker
  let file: File
}

/// Loads the single bundled unified `candidate.riv` asset at most once on a shared `Worker`.
/// Failed loads clear the cached task so a retry succeeds cleanly; concurrent callers coalesce
/// into one parse.
@MainActor
public final class RiveAvatarLoader {
  public static let shared = RiveAvatarLoader()
  public static let candidateResourceName = "candidate"
  /// Hard production size ceiling for the unified character `.riv` asset (5 MB).
  public static let maxAllowedRigBytes = 5_000_000

  public private(set) var loadAttemptCount: Int = 0

  private let loadRigAsset: @MainActor (Worker) async throws -> RiveLoadedRigAsset
  private var sharedWorkerTask: Task<Worker, any Error>?
  private var rigTask: Task<RiveLoadedRigAsset, any Error>?

  public init(
    loadRigAsset: @escaping @MainActor (Worker) async throws -> RiveLoadedRigAsset = { worker in
      try await RiveAvatarLoader.loadBundledCandidateRig(worker: worker)
    }
  ) {
    self.loadRigAsset = loadRigAsset
  }

  public static func bundledCandidateRigURL() -> URL? {
    Bundle.module.url(forResource: candidateResourceName, withExtension: "riv")
  }

  public static func loadBundledCandidateRig(worker: Worker) async throws -> RiveLoadedRigAsset {
    let file = try await File(source: .local(candidateResourceName, .module), worker: worker)
    return RiveLoadedRigAsset(resourceName: candidateResourceName, worker: worker, file: file)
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

  public func loadCandidateRig() async throws -> RiveLoadedRigAsset {
    if let existing = rigTask {
      return try await existing.value
    }
    loadAttemptCount += 1
    let loaderClosure = loadRigAsset
    let task = Task { [weak self] () throws -> RiveLoadedRigAsset in
      guard let self else {
        throw CancellationError()
      }
      let worker = try await self.resolveWorker()
      return try await loaderClosure(worker)
    }
    rigTask = task
    do {
      return try await task.value
    } catch {
      if rigTask == task {
        rigTask = nil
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
  var silkARGB: UInt32
}

/// Retains one avatar's unified `Rive` player + `ViewModelInstance`.
/// Architecture ruling: all 4 base species split into 9 independent live slots, per-element
/// custom color tinting across every slot, Pass #1 items, and Celebrations/Reactions/Dances
/// live inside ONE unified `< 5 MB` `candidate.riv` rig cached once in `RiveAvatarLoader`.
/// Swapping ANY slot, custom color, emote, or pose mutates the retained `ViewModelInstance`
/// in place with ZERO player rebuilds.
@MainActor
@Observable
public final class RiveAvatarController {
  /// Accent-multiply slots whose silk ribbon/bow follows the slot's custom tint when set,
  /// or falls back to the look's signature silk color when the slot uses its Original palette.
  private static let accentMultiplySlots: [CandidatePartSlot] = [
    .body, .outfit, .hair, .hat, .glasses, .lapel,
  ]

  public private(set) var playerCreationCount: Int = 0
  public private(set) var isLoaded: Bool = false
  public private(set) var loadErrorMessage: String?
  public private(set) var isPaused: Bool = false

  private(set) var player: Rive?

  @ObservationIgnored private var viewModelInstance: ViewModelInstance?
  @ObservationIgnored private var latestInputs: RiveAvatarInputs?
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
      silkARGB: theme.palette.accessoryARGB(for: initialLook.silkColor)
    )
    if latestInputs == nil {
      latestInputs = inputs
    }

    if isLoaded, let viewModelInstance {
      loadErrorMessage = nil
      if let latestInputs {
        write(latestInputs, to: viewModelInstance)
      }
      return
    }
    if let loadTask {
      await loadTask.value
      return
    }
    let task = startLoad()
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
      silkARGB: theme.palette.accessoryARGB(for: look.silkColor)
    )
    latestInputs = inputs

    if let viewModelInstance, isLoaded {
      loadErrorMessage = nil
      write(inputs, to: viewModelInstance)
    } else if loadTask == nil {
      _ = startLoad()
    }
  }

  private func startLoad() -> Task<Void, Never> {
    let task = Task { await createPlayer() }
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

  /// Suspends until any in-flight rig load finishes.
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

  private func createPlayer() async {
    loadErrorMessage = nil
    defer {
      loadTask = nil
    }
    do {
      let loaded = try await loader.loadCandidateRig()
      guard !Task.isCancelled else { return }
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

      guard !Task.isCancelled else { return }
      if let latestInputs {
        write(latestInputs, to: instance)
      }
      // Advance cleanly past initial 120ms pose blend so Frame 1 renders settled (zero bind-pose flash).
      stateMachine.advance(by: 0.016)
      stateMachine.advance(by: 0.20)
      viewModelInstance = instance
      player = rive
      playerCreationCount += 1
      isLoaded = true
    } catch {
      if !Task.isCancelled {
        loadErrorMessage = error.localizedDescription
      }
    }
  }

  private func write(_ inputs: RiveAvatarInputs, to instance: ViewModelInstance) {
    // 1. Bind all 9 wearable slots (per-slot safe fallback so 1 future item never blanks valid slots)
    for slot in CandidatePartSlot.wearableSlots {
      instance.setValue(
        of: EnumProperty(path: slot.rawValue),
        to: inputs.look.resolvedItemForRendering(slot: slot)
      )
    }

    // 2. Bind all 3 performance animation slots (Celebration, Reaction, Dance)
    for emoteSlot in CandidateEmoteSlot.allCases {
      instance.setValue(
        of: EnumProperty(path: emoteSlot.rawValue),
        to: inputs.look.resolvedEmoteForRendering(slot: emoteSlot)
      )
    }

    // 3. Explicitly write EVERY color property so retained ViewModelInstances never leak stale colors.
    instance.setValue(
      of: ColorProperty(path: "accessoryTint"),
      to: RiveRuntime.Color(inputs.silkARGB)
    )
    for slot in CandidatePartSlot.wearableSlots {
      let tintARGB: UInt32
      if let rgb = inputs.look.tintRGB(for: slot), TintGamut.isAllowed(rgb) {
        tintARGB = 0xFF00_0000 | UInt32(rgb & 0xFF_FFFF)
      } else {
        // Alpha 0x00 leaves the artist's original hand-painted palette 100% untouched.
        tintARGB = 0x00FF_FFFF
      }
      instance.setValue(
        of: ColorProperty(path: "\(slot.rawValue)Tint"),
        to: RiveRuntime.Color(tintARGB)
      )
    }
    for slot in Self.accentMultiplySlots {
      let accentARGB: UInt32
      if let rgb = inputs.look.tintRGB(for: slot), TintGamut.isAllowed(rgb) {
        accentARGB = 0xFF00_0000 | UInt32(rgb & 0xFF_FFFF)
      } else {
        accentARGB = inputs.silkARGB
      }
      instance.setValue(
        of: ColorProperty(path: "\(slot.rawValue)AccentTint"),
        to: RiveRuntime.Color(accentARGB)
      )
    }

    // 4. Sustained pose & runtime toggles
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
