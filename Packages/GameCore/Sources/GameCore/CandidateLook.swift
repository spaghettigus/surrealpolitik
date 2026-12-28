/// Curated palette for candidate accessories.
public enum AccessoryPalette: String, CaseIterable, Codable, Hashable, Sendable {
  case vermilion
  case gold
  case cobalt
  case emerald
  case plum
  case ivory
}

/// One customizable part of a candidate avatar.
public enum CandidatePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case face
  case eyes
  case ears
  case mouth
  case arms
  case legs
  case outfit
  case accessory
  case accessoryColor
}

/// Value describing the customizable body parts and colored accessory of a candidate avatar.
/// Unknown part names or colors are reported through `unknownParts`, never silently replaced.
public struct CandidateLook: Equatable, Hashable, Codable, Sendable {
  public static let faces: [String] = ["boar", "vulture", "octopus", "elephant"]
  public static let eyes: [String] = ["monocle", "clockwork", "staring", "pince_nez"]
  public static let ears: [String] = ["tusked", "feathered", "frilled", "flared"]
  public static let mouths: [String] = [
    "snout_cigar", "hooked_beak", "ink_mustache", "ivory_trunk",
  ]
  public static let arms: [String] = ["claws", "tentacles", "hooves", "mechanical"]
  public static let legs: [String] = ["spats", "talons", "coils", "pistons"]
  public static let outfits: [String] = ["morning_coat", "velvet_cape", "brass_vest", "opera_tux"]
  public static let accessories: [String] = [
    "top_hat", "bowler", "slicked_part", "opera_glasses", "carnation",
  ]
  public static let accessoryColors: [String] = AccessoryPalette.allCases.map(\.rawValue)

  public static let boarMagnate = CandidateLook(
    face: "boar",
    eyes: "monocle",
    ears: "tusked",
    mouth: "snout_cigar",
    arms: "claws",
    legs: "spats",
    outfit: "morning_coat",
    accessory: "top_hat",
    accessoryColor: AccessoryPalette.vermilion.rawValue
  )

  public static let vultureSenator = CandidateLook(
    face: "vulture",
    eyes: "clockwork",
    ears: "feathered",
    mouth: "hooked_beak",
    arms: "tentacles",
    legs: "talons",
    outfit: "velvet_cape",
    accessory: "bowler",
    accessoryColor: AccessoryPalette.gold.rawValue
  )

  public static let octopusDiva = CandidateLook(
    face: "octopus",
    eyes: "staring",
    ears: "frilled",
    mouth: "ink_mustache",
    arms: "tentacles",
    legs: "coils",
    outfit: "opera_tux",
    accessory: "opera_glasses",
    accessoryColor: AccessoryPalette.plum.rawValue
  )

  public static let elephantPomp = CandidateLook(
    face: "elephant",
    eyes: "pince_nez",
    ears: "flared",
    mouth: "ivory_trunk",
    arms: "mechanical",
    legs: "pistons",
    outfit: "brass_vest",
    accessory: "carnation",
    accessoryColor: AccessoryPalette.emerald.rawValue
  )

  public var face: String
  public var eyes: String
  public var ears: String
  public var mouth: String
  public var arms: String
  public var legs: String
  public var outfit: String
  public var accessory: String
  public var accessoryColor: String

  public init(
    face: String,
    eyes: String,
    ears: String,
    mouth: String,
    arms: String,
    legs: String,
    outfit: String,
    accessory: String,
    accessoryColor: String
  ) {
    self.face = face
    self.eyes = eyes
    self.ears = ears
    self.mouth = mouth
    self.arms = arms
    self.legs = legs
    self.outfit = outfit
    self.accessory = accessory
    self.accessoryColor = accessoryColor
  }

  public static func allowedValues(for slot: CandidatePartSlot) -> [String] {
    switch slot {
    case .face: faces
    case .eyes: eyes
    case .ears: ears
    case .mouth: mouths
    case .arms: arms
    case .legs: legs
    case .outfit: outfits
    case .accessory: accessories
    case .accessoryColor: accessoryColors
    }
  }

  public func value(for slot: CandidatePartSlot) -> String {
    switch slot {
    case .face: face
    case .eyes: eyes
    case .ears: ears
    case .mouth: mouth
    case .arms: arms
    case .legs: legs
    case .outfit: outfit
    case .accessory: accessory
    case .accessoryColor: accessoryColor
    }
  }

  /// Every slot whose current value is not in `allowedValues(for:)`.
  public var unknownParts: [CandidatePartSlot: String] {
    var unknown: [CandidatePartSlot: String] = [:]
    for slot in CandidatePartSlot.allCases
    where !Self.allowedValues(for: slot).contains(value(for: slot)) {
      unknown[slot] = value(for: slot)
    }
    return unknown
  }

  public var isValid: Bool {
    unknownParts.isEmpty
  }
}
