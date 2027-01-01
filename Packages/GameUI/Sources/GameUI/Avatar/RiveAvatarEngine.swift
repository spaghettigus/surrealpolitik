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

/// One-shot reaction triggers exposed on both `CandidateSM` and nested `LooneyFaceVM`.
public nonisolated enum CandidateReaction: String, CaseIterable, Equatable, Hashable, Sendable {
  case shout
  case winFlourish
  case loseWince
  /// RuleSet v6 extra-scandalized Flip-Flop double-take (`!?` cutout + neck whiplash).
  case flipFlopWince
  /// RuleSet v6 high-drama Conviction Clash gavel-slam & furrowed V-brow glare.
  case convictionClash
  /// RuleSet v6 Authentic Mirror (+1%) antique brass hand-mirror flourish + woodcut `+1%` cutout.
  case authenticMirror
  /// RuleSet v6 100% Poll Sweep "EXTRA!" broadsheet hoist + vaudeville star-kick leap.
  case pollSweepWin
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
  var gaze: AvatarGazeTarget
  var bodyBuild: String
}

/// Retains one avatar's unified `Rive` player, root `CandidateVM` instance, and nested
/// `LooneyFaceVM` instance driven declaratively through `RiveRigSchema`.
/// Swapping ANY of the 9 wearable slots, custom colors, emotes, gaze targets, or poses mutates
/// the retained instances in place with ZERO player rebuilds.
@MainActor
@Observable
public final class RiveAvatarController {
  public private(set) var playerCreationCount: Int = 0
  public private(set) var isLoaded: Bool = false
  public private(set) var loadErrorMessage: String?
  public private(set) var isPaused: Bool = false

  private(set) var player: Rive?

  @ObservationIgnored private var viewModelInstance: ViewModelInstance?
  @ObservationIgnored private var faceViewModelInstance: ViewModelInstance?
  @ObservationIgnored private var latestInputs: RiveAvatarInputs?
  @ObservationIgnored private var loadTask: Task<Void, Never>?
  @ObservationIgnored private let loader: RiveAvatarLoader

  public init(
    loader: RiveAvatarLoader = .shared,
    initiallyPaused: Bool = false
  ) {
    self.loader = loader
    self.isPaused = initiallyPaused
  }

  public func loadIfNeeded(
    initialLook: CandidateLook,
    pose: CandidatePose,
    mirrored: Bool,
    reduceMotion: Bool,
    theme: SurrealpolitikTheme = .lightSurreal,
    gaze: AvatarGazeTarget = .center,
    bodyBuild: String = RiveRigSchema.defaultBodyBuild
  ) async {
    let inputs = RiveAvatarInputs(
      look: initialLook,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      silkARGB: theme.palette.accessoryARGB(for: initialLook.silkColor),
      gaze: gaze,
      bodyBuild: RiveRigSchema.resolveBodyBuild(bodyBuild)
    )
    if latestInputs == nil {
      latestInputs = inputs
    }

    if isLoaded, let viewModelInstance {
      loadErrorMessage = nil
      if let latestInputs {
        write(latestInputs, to: viewModelInstance, face: faceViewModelInstance)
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
    theme: SurrealpolitikTheme = .lightSurreal,
    gaze: AvatarGazeTarget = .center,
    bodyBuild: String = RiveRigSchema.defaultBodyBuild
  ) {
    let inputs = RiveAvatarInputs(
      look: look,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      silkARGB: theme.palette.accessoryARGB(for: look.silkColor),
      gaze: gaze,
      bodyBuild: RiveRigSchema.resolveBodyBuild(bodyBuild)
    )
    latestInputs = inputs

    if let viewModelInstance, isLoaded {
      loadErrorMessage = nil
      write(inputs, to: viewModelInstance, face: faceViewModelInstance)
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
    guard !reduceMotion, !isPaused, let viewModelInstance else { return false }
    viewModelInstance.fire(trigger: TriggerProperty(path: reaction.rawValue))
    faceViewModelInstance?.fire(trigger: TriggerProperty(path: reaction.rawValue))
    return true
  }

  @discardableResult
  public func fireBlink(reduceMotion: Bool) -> Bool {
    guard !reduceMotion, !isPaused, let faceViewModelInstance else { return false }
    faceViewModelInstance.fire(
      trigger: TriggerProperty(path: RiveRigSchema.FacePropertyPath.blinkNow)
    )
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

  public func currentBoundFaceEnumValue(path: String) async throws -> String? {
    try await faceViewModelInstance?.value(of: EnumProperty(path: path))
  }

  public func currentBoundFaceNumberValue(path: String) async throws -> Float? {
    try await faceViewModelInstance?.value(of: NumberProperty(path: path))
  }

  public func currentBoundFaceColorValue(path: String) async throws -> RiveRuntime.Color? {
    try await faceViewModelInstance?.value(of: ColorProperty(path: path))
  }

  private func createPlayer() async {
    loadErrorMessage = nil
    defer {
      loadTask = nil
    }
    do {
      let loaded = try await loader.loadCandidateRig()
      guard !Task.isCancelled else { return }
      let artboard = try await loaded.file.createArtboard(RiveRigSchema.artboardName)
      let instance = try await loaded.file.createViewModelInstance(
        .viewModelDefault(from: .artboardDefault(artboard))
      )
      let faceInstance = instance.value(
        of: ViewModelInstanceProperty(path: RiveRigSchema.faceViewModelPath)
      )
      let stateMachine = try await artboard.createStateMachine(
        RiveRigSchema.stateMachineName, binding: instance
      )
      let rive = try await Rive(
        file: loaded.file,
        artboard: artboard,
        stateMachine: stateMachine
      )

      guard !Task.isCancelled else { return }
      if let latestInputs {
        write(latestInputs, to: instance, face: faceInstance)
      }
      // Advance cleanly past initial 120ms pose blend so Frame 1 renders settled (zero bind-pose flash).
      stateMachine.advance(by: 0.016)
      stateMachine.advance(by: 0.20)
      viewModelInstance = instance
      faceViewModelInstance = faceInstance
      player = rive
      playerCreationCount += 1
      isLoaded = true
    } catch {
      if !Task.isCancelled {
        loadErrorMessage = error.localizedDescription
      }
    }
  }

  private func write(
    _ inputs: RiveAvatarInputs,
    to instance: ViewModelInstance,
    face: ViewModelInstance?
  ) {
    // 1. Bind all 13 modular wearable slots + per-slot Base & Shading/Accent tints via RiveRigSchema
    instance.setValue(
      of: ColorProperty(path: RiveRigSchema.HostPropertyPath.accessoryTint),
      to: RiveRuntime.Color(inputs.silkARGB)
    )
    for binding in RiveRigSchema.wearableSlots {
      instance.setValue(
        of: EnumProperty(path: binding.enumPath),
        to: inputs.look.resolvedItemForRendering(slot: binding.slot)
      )
      if let tintPath = binding.tintPath {
        let tintARGB = RiveRigSchema.resolveSlotTintARGB(for: binding.slot, in: inputs.look)
        instance.setValue(
          of: ColorProperty(path: tintPath),
          to: RiveRuntime.Color(tintARGB)
        )
      }
      if let shadePath = binding.shadeTintPath {
        let shadeARGB = RiveRigSchema.resolveSlotShadingARGB(for: binding.slot, in: inputs.look)
        instance.setValue(
          of: ColorProperty(path: shadePath),
          to: RiveRuntime.Color(shadeARGB)
        )
      }
      if let accentPath = binding.accentTintPath {
        let accentARGB = RiveRigSchema.resolveAccentTintARGB(
          for: binding.slot, in: inputs.look, silkARGB: inputs.silkARGB)
        instance.setValue(
          of: ColorProperty(path: accentPath),
          to: RiveRuntime.Color(accentARGB)
        )
      }
    }

    // 2. Bind all 3 performance animation slots (Celebration, Reaction, Dance)
    for emoteBinding in RiveRigSchema.emoteSlots {
      instance.setValue(
        of: EnumProperty(path: emoteBinding.enumPath),
        to: inputs.look.resolvedEmoteForRendering(slot: emoteBinding.slot)
      )
    }

    // 2b. Bind semantic conditional clearance profiles (`eyewearProfile`, `hatProfile`, `hairProfile`, `noseProfile`)
    let resolvedGlasses = inputs.look.resolvedItemForRendering(slot: .glasses)
    let resolvedHat = inputs.look.resolvedItemForRendering(slot: .hat)
    let resolvedHair = inputs.look.resolvedItemForRendering(slot: .hair)
    let resolvedNose = inputs.look.resolvedItemForRendering(slot: .nose)
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.eyewearProfile),
      to: RiveRigSchema.eyewearProfile(forGlasses: resolvedGlasses)
    )
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.hatProfile),
      to: RiveRigSchema.hatProfile(forHat: resolvedHat)
    )
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.hairProfile),
      to: RiveRigSchema.hairProfile(forHair: resolvedHair)
    )
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.noseProfile),
      to: RiveRigSchema.noseProfile(forNose: resolvedNose)
    )

    // 3. Sustained pose, parametric body build & runtime toggles on host CandidateVM
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.pose), to: inputs.pose.rawValue)
    instance.setValue(
      of: EnumProperty(path: RiveRigSchema.HostPropertyPath.bodyBuild), to: inputs.bodyBuild)
    instance.setValue(
      of: BoolProperty(path: RiveRigSchema.HostPropertyPath.mirrored), to: inputs.mirrored)
    instance.setValue(
      of: BoolProperty(path: RiveRigSchema.HostPropertyPath.reduceMotion), to: inputs.reduceMotion)
    instance.setValue(
      of: BoolProperty(path: RiveRigSchema.HostPropertyPath.debugStageBg), to: false)

    // 4. Sync nested LooneyFaceVM driving reusable `LooneyEyesComponent` (5 1920s eye styles) & `CartoonFXComponent`
    if let face {
      let resolvedHead = inputs.look.resolvedItemForRendering(slot: .head)
      let resolvedEyes = inputs.look.resolvedItemForRendering(slot: .eyes)
      let headTintARGB = RiveRigSchema.resolveSlotTintARGB(for: .head, in: inputs.look)
      let gazeOffset =
        inputs.reduceMotion ? (x: Float(0), y: Float(0)) : inputs.gaze.normalizedOffset
      face.setValue(
        of: EnumProperty(path: RiveRigSchema.FacePropertyPath.pose), to: inputs.pose.rawValue)
      face.setValue(
        of: EnumProperty(path: RiveRigSchema.FacePropertyPath.eyeStyle), to: resolvedEyes)
      face.setValue(
        of: BoolProperty(path: RiveRigSchema.FacePropertyPath.reduceMotion), to: inputs.reduceMotion
      )
      face.setValue(
        of: NumberProperty(path: RiveRigSchema.FacePropertyPath.gazeX), to: gazeOffset.x)
      face.setValue(
        of: NumberProperty(path: RiveRigSchema.FacePropertyPath.gazeY), to: gazeOffset.y)
      face.setValue(
        of: ColorProperty(path: RiveRigSchema.FacePropertyPath.eyelidColor),
        to: RiveRuntime.Color(RiveRigSchema.eyelidARGB(forHead: resolvedHead))
      )
      face.setValue(
        of: ColorProperty(path: RiveRigSchema.FacePropertyPath.headTint),
        to: RiveRuntime.Color(headTintARGB)
      )
    }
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
  let isPaused: Bool

  func representable() -> RiveUIViewRepresentable {
    RiveUIViewRepresentable(rive: controller.player, delegate: controller)
      .paused(controller.isPaused || isPaused)
  }

  var body: some View {
    representable()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
