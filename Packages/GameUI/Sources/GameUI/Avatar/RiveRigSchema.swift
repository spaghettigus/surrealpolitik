import Foundation
import GameCore

/// Expressive cartoon eye-gaze targets bound to `LooneyFaceVM` (`gazeX`, `gazeY`).
/// Coordinates are in head-facing local space (`x < 0` looks forward toward the rival
/// across the debate stage, `y > 0` glances down toward the Brass Pinwheel).
public nonisolated enum AvatarGazeTarget: Equatable, Hashable, Sendable {
  case center
  case opponent
  case pinwheel
  case skyward
  case sideEye
  case custom(x: Double, y: Double)

  public var normalizedOffset: (x: Float, y: Float) {
    switch self {
    case .center:
      (0.0, 0.0)
    case .opponent:
      (-0.75, 0.05)
    case .pinwheel:
      (-0.15, 0.85)
    case .skyward:
      (0.0, -0.80)
    case .sideEye:
      (0.85, -0.20)
    case .custom(let x, let y):
      (Float(min(1.0, max(-1.0, x))), Float(min(1.0, max(-1.0, y))))
    }
  }

  /// Suggested Looney Tunes eye-gaze target derived from a candidate's sustained pose.
  public static func contextual(
    for pose: CandidatePose,
    facingOpponent: Bool = true
  ) -> AvatarGazeTarget {
    switch pose {
    case .speaking, .deadlock:
      facingOpponent ? .opponent : .center
    case .smug:
      .sideEye
    case .victorious:
      .skyward
    case .shocked:
      facingOpponent ? .opponent : .center
    case .idle, .defeated, .dancing:
      .center
    }
  }
}

/// Declarative Data Binding descriptor for one modular wearable slot inside `CandidateVM`.
public nonisolated struct RiveSlotBindingDescriptor: Equatable, Hashable, Sendable {
  public let slot: CandidatePartSlot
  public let enumPath: String
  public let tintPath: String
  public let accentTintPath: String?

  public init(
    slot: CandidatePartSlot,
    enumPath: String,
    tintPath: String,
    accentTintPath: String? = nil
  ) {
    self.slot = slot
    self.enumPath = enumPath
    self.tintPath = tintPath
    self.accentTintPath = accentTintPath
  }
}

/// Declarative Data Binding descriptor for one performance animation slot inside `CandidateVM`.
public nonisolated struct RiveEmoteBindingDescriptor: Equatable, Hashable, Sendable {
  public let slot: CandidateEmoteSlot
  public let enumPath: String

  public init(slot: CandidateEmoteSlot, enumPath: String) {
    self.slot = slot
    self.enumPath = enumPath
  }
}

/// Per-species facial skin tone metadata mirrored from `Assets/RiveSrc/candidate/rig_manifest.json`
/// so the reusable `LooneyEyesComponent` matches every species's eyelids automatically.
public nonisolated struct RiveSpeciesFaceProfile: Equatable, Hashable, Sendable {
  public let headId: String
  public let eyelidARGB: UInt32

  public init(headId: String, eyelidARGB: UInt32) {
    self.headId = headId
    self.eyelidARGB = eyelidARGB
  }
}

/// Single Swift source of truth for the unified modular `candidate.riv` Data Binding schema.
/// Keeps `RiveAvatarEngine`, `Assets/RiveSrc/candidate/rig_manifest.json`, and `GameCore.CosmeticCatalog`
/// in lockstep so future seasons add parts or species without ad-hoc string paths.
public nonisolated enum RiveRigSchema {
  public static let artboardName = "Candidate"
  public static let stateMachineName = "CandidateSM"
  public static let faceViewModelPath = "face"

  /// Transparent white leaves the artist's original hand-painted palette untouched in Rive `color` blend mode.
  public static let untouchedTintARGB: UInt32 = 0x00FF_FFFF

  public enum HostPropertyPath {
    public static let pose = "pose"
    public static let mirrored = "mirrored"
    public static let reduceMotion = "reduceMotion"
    public static let debugStageBg = "debugStageBg"
    public static let accessoryTint = "accessoryTint"
    public static let eyewearProfile = "eyewearProfile"
    public static let hatProfile = "hatProfile"
    public static let hairProfile = "hairProfile"
  }

  public enum FacePropertyPath {
    public static let pose = "pose"
    public static let reduceMotion = "reduceMotion"
    public static let gazeX = "gazeX"
    public static let gazeY = "gazeY"
    public static let eyelidColor = "eyelidColor"
    public static let headTint = "headTint"
    public static let shout = "shout"
    public static let winFlourish = "winFlourish"
    public static let loseWince = "loseWince"
    public static let blinkNow = "blinkNow"
  }

  public static let wearableSlots: [RiveSlotBindingDescriptor] = [
    RiveSlotBindingDescriptor(slot: .head, enumPath: "head", tintPath: "headTint"),
    RiveSlotBindingDescriptor(slot: .arms, enumPath: "arms", tintPath: "armsTint"),
    RiveSlotBindingDescriptor(slot: .legs, enumPath: "legs", tintPath: "legsTint"),
    RiveSlotBindingDescriptor(
      slot: .body, enumPath: "body", tintPath: "bodyTint", accentTintPath: "bodyAccentTint"),
    RiveSlotBindingDescriptor(
      slot: .outfit, enumPath: "outfit", tintPath: "outfitTint", accentTintPath: "outfitAccentTint"),
    RiveSlotBindingDescriptor(
      slot: .hair, enumPath: "hair", tintPath: "hairTint", accentTintPath: "hairAccentTint"),
    RiveSlotBindingDescriptor(
      slot: .hat, enumPath: "hat", tintPath: "hatTint", accentTintPath: "hatAccentTint"),
    RiveSlotBindingDescriptor(
      slot: .glasses, enumPath: "glasses", tintPath: "glassesTint",
      accentTintPath: "glassesAccentTint"),
    RiveSlotBindingDescriptor(
      slot: .lapel, enumPath: "lapel", tintPath: "lapelTint", accentTintPath: "lapelAccentTint"),
  ]

  public static let emoteSlots: [RiveEmoteBindingDescriptor] = [
    RiveEmoteBindingDescriptor(slot: .celebration, enumPath: "celebration"),
    RiveEmoteBindingDescriptor(slot: .reaction, enumPath: "reaction"),
    RiveEmoteBindingDescriptor(slot: .dance, enumPath: "dance"),
  ]

  public static let speciesFaceProfiles: [String: RiveSpeciesFaceProfile] = [
    "boar": RiveSpeciesFaceProfile(headId: "boar", eyelidARGB: 0xFFB2_7B5A),
    "vulture": RiveSpeciesFaceProfile(headId: "vulture", eyelidARGB: 0xFFCF_A5A9),
    "octopus": RiveSpeciesFaceProfile(headId: "octopus", eyelidARGB: 0xFFDE_7C82),
    "elephant": RiveSpeciesFaceProfile(headId: "elephant", eyelidARGB: 0xFFA4_9F98),
  ]

  public static func eyelidARGB(forHead headId: String) -> UInt32 {
    speciesFaceProfiles[headId]?.eyelidARGB ?? 0xFFB2_7B5A
  }

  /// Semantic eyewear clearance profile (`none`, `open_rim`, `opaque_shades`) mirroring
  /// `rig_manifest.json` so opaque shades slide down on `smug` and push up on `victorious`/`deadlock`.
  public static func eyewearProfile(forGlasses glassesId: String) -> String {
    switch glassesId {
    case "none": "none"
    case "brass_pince_nez": "open_rim"
    case "cat_eye", "round_shades", "aviator_goggles": "opaque_shades"
    default: "open_rim"
    }
  }

  /// Semantic hat silhouette profile (`none`, `low_brim`, `standard`, `tall_crown`) mirroring
  /// `rig_manifest.json` so low brims tilt clear of raised brows and tall hats lift comic FX.
  public static func hatProfile(forHat hatId: String) -> String {
    switch hatId {
    case "none": "none"
    case "press_fedora", "jazz_cloche", "homburg", "bowler": "low_brim"
    case "top_hat", "opera_plume", "surreal_birdcage", "feather_fascinator", "opera_crown":
      "tall_crown"
    default: "standard"
    }
  }

  /// Semantic hair volume profile (`flat`, `voluminous`) mirroring `rig_manifest.json` so hats
  /// perch naturally atop voluminous wigs without clipping.
  public static func hairProfile(forHair hairId: String) -> String {
    switch hairId {
    case "powdered_wig": "voluminous"
    default: "flat"
    }
  }

  public static func resolveSlotTintARGB(
    for slot: CandidatePartSlot,
    in look: CandidateLook
  ) -> UInt32 {
    if let rgb = look.tintRGB(for: slot), TintGamut.isAllowed(rgb) {
      return 0xFF00_0000 | UInt32(rgb & 0xFF_FFFF)
    }
    return untouchedTintARGB
  }

  public static func resolveAccentTintARGB(
    for slot: CandidatePartSlot,
    in look: CandidateLook,
    silkARGB: UInt32
  ) -> UInt32 {
    if let rgb = look.tintRGB(for: slot), TintGamut.isAllowed(rgb) {
      return 0xFF00_0000 | UInt32(rgb & 0xFF_FFFF)
    }
    return silkARGB
  }
}
