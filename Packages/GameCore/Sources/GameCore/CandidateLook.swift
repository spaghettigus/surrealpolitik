/// Parametric 1920s marionette body silhouettes (all 3 free forever; driven live on `CandidateVM.bodyBuild`).
public enum CandidateBodyBuild: String, CaseIterable, Codable, Hashable, Sendable {
  case lanky
  case classic
  case stout

  public var displayName: String {
    switch self {
    case .lanky: "Lanky"
    case .classic: "Classic"
    case .stout: "Stout"
    }
  }
}

/// Curated archival silk accent palette (all 6 free forever).
public enum AccessoryPalette: String, CaseIterable, Codable, Hashable, Sendable {
  case vermilion
  case gold
  case cobalt
  case emerald
  case plum
  case ivory

  /// Canonical RGB value inside `TintGamut`.
  public var rgb: Int {
    switch self {
    case .vermilion: 0xD93829
    case .gold: 0xD49A2A
    case .cobalt: 0x2855C7
    case .emerald: 0x2A7D52
    case .plum: 0x7A388C
    case .ivory: 0xDCD2B6
    }
  }
}

/// One customizable wearable or body slot on a candidate avatar (13 live slots + silk accent).
public enum CandidatePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case head
  case ears
  case eyes
  case nose
  case mouth
  case arms
  case legs
  case body
  case outfit
  case hair
  case hat
  case glasses
  case lapel
  case silkColor

  public enum SlotGroup: String, CaseIterable, Hashable, Sendable {
    case face
    case body

    public var title: String {
      switch self {
      case .face: "Face"
      case .body: "Body"
      }
    }
  }

  /// 8 Face & Head slots browsed under the FACE section of the Wardrobe slot menu.
  public static let faceSlots: [CandidatePartSlot] = [
    .head, .ears, .eyes, .nose, .mouth, .hair, .glasses, .hat,
  ]

  /// 5 Suit & Body slots browsed under the BODY section of the Wardrobe slot menu.
  public static let bodySlots: [CandidatePartSlot] = [
    .outfit, .body, .lapel, .arms, .legs,
  ]

  /// The 13 wearable/body part slots browsed in Wardrobe (ordered cleanly FACE -> BODY).
  public static let wearableSlots: [CandidatePartSlot] = faceSlots + bodySlots

  /// Core 9 slots always present in serialized JSON for full backward compatibility with v3/v4 wire fixtures.
  public static let coreSerializedSlots: [CandidatePartSlot] = [
    .head, .arms, .legs, .body, .outfit, .hair, .hat, .glasses, .lapel,
  ]

  /// Modular head sub-features that inherit species-matched defaults automatically when omitted in `parts`.
  public var isHeadSubFeature: Bool {
    switch self {
    case .ears, .eyes, .nose, .mouth: true
    default: false
    }
  }

  public var group: SlotGroup {
    Self.faceSlots.contains(self) ? .face : .body
  }

  public var displayName: String {
    switch self {
    case .head: "Head"
    case .ears: "Ears"
    case .eyes: "Eyes"
    case .nose: "Nose"
    case .mouth: "Mouth"
    case .arms: "Arms"
    case .legs: "Bottom"
    case .body: "Neck"
    case .outfit: "Top"
    case .hair: "Hair"
    case .hat: "Hat"
    case .glasses: "Glasses"
    case .lapel: "Lapel"
    case .silkColor: "Silk"
    }
  }
}

/// One customizable character performance animation slot (all driven on the shared 15-bone rig).
public enum CandidateEmoteSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case celebration
  case reaction
  case dance

  public var defaultEmoteId: String {
    switch self {
    case .celebration: "classic_bow"
    case .reaction: "classic_gasp"
    case .dance: "gentle_sway"
    }
  }
}

/// Equipped item + optional per-zone custom tint RGB values (`0xRRGGBB`, nil = artist original).
public struct CandidatePartSelection: Equatable, Hashable, Codable, Sendable {
  public static let primaryColorZone = "primary"
  public static let shadingColorZone = "shading"

  public var item: String
  /// Optional zone-keyed `0xRRGGBB` custom colors. Absent/nil means artist's authored palette.
  public var colors: [String: Int]?

  public init(item: String, colors: [String: Int]? = nil) {
    self.item = item
    self.colors = colors?.isEmpty == true ? nil : colors
  }

  public var primaryColorRGB: Int? {
    get { colors?[Self.primaryColorZone] }
    set {
      if let newValue {
        var next = colors ?? [:]
        next[Self.primaryColorZone] = newValue
        colors = next
      } else {
        colors?[Self.primaryColorZone] = nil
        if colors?.isEmpty == true {
          colors = nil
        }
      }
    }
  }

  /// Optional secondary shading/trim override (`nil` = auto-harmonized from `primaryColorRGB`).
  public var shadingColorRGB: Int? {
    get { colors?[Self.shadingColorZone] }
    set {
      if let newValue {
        var next = colors ?? [:]
        next[Self.shadingColorZone] = newValue
        colors = next
      } else {
        colors?[Self.shadingColorZone] = nil
        if colors?.isEmpty == true {
          colors = nil
        }
      }
    }
  }
}

/// 1-tap starter candidate archetype preset (all 8 free forever — loads a cohesive species look).
public struct CandidateArchetypePreset: Equatable, Hashable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let look: CandidateLook

  public init(id: String, displayName: String, look: CandidateLook) {
    self.id = id
    self.displayName = displayName
    self.look = look
  }
}

/// Extensible, forward-compatible value describing a candidate's 9 mix-and-match slots,
/// per-element custom color selectors, and equipped Celebrations / Reactions / Dances.
///
/// Wire & persistence representation uses open `parts` and `emotes` maps so adding future slots
/// (e.g. `footwear`, `back`, new emotes) never breaks older saves or forces protocol bumps.
/// Unknown parts, unknown emotes, and out-of-gamut colors are reported honestly via
/// `unknownParts`, `unknownEmotes`, `disallowedColors`, and `validationIssues` — never silently dropped.
public struct CandidateLook: Equatable, Hashable, Codable, Sendable {
  public static var heads: [String] { CosmeticCatalog.items(for: .head).map(\.id) }
  public static var earsOptions: [String] { CosmeticCatalog.items(for: .ears).map(\.id) }
  public static var eyesOptions: [String] { CosmeticCatalog.items(for: .eyes).map(\.id) }
  public static var noseOptions: [String] { CosmeticCatalog.items(for: .nose).map(\.id) }
  public static var mouthOptions: [String] { CosmeticCatalog.items(for: .mouth).map(\.id) }
  public static var armsOptions: [String] { CosmeticCatalog.items(for: .arms).map(\.id) }
  public static var legsOptions: [String] { CosmeticCatalog.items(for: .legs).map(\.id) }
  public static var bodyOptions: [String] { CosmeticCatalog.items(for: .body).map(\.id) }
  public static var outfits: [String] { CosmeticCatalog.items(for: .outfit).map(\.id) }
  public static var hairOptions: [String] { CosmeticCatalog.items(for: .hair).map(\.id) }
  public static var hats: [String] { CosmeticCatalog.items(for: .hat).map(\.id) }
  public static var glassesOptions: [String] { CosmeticCatalog.items(for: .glasses).map(\.id) }
  public static var lapels: [String] { CosmeticCatalog.items(for: .lapel).map(\.id) }
  public static let silkColors: [String] = AccessoryPalette.allCases.map(\.rawValue)

  public static let boarMagnate = CandidateLook(
    head: "boar",
    arms: "claws",
    legs: "spats",
    body: "boar_ruff",
    outfit: "morning_coat",
    hair: "none",
    hat: "top_hat",
    glasses: "none",
    lapel: "none",
    silkColor: AccessoryPalette.vermilion.rawValue
  )

  public static let vultureSenator = CandidateLook(
    head: "vulture",
    arms: "feathered_claws",
    legs: "talons",
    body: "vulture_ruff",
    outfit: "velvet_cape",
    hair: "none",
    hat: "bowler",
    glasses: "none",
    lapel: "none",
    silkColor: AccessoryPalette.gold.rawValue
  )

  public static let octopusDiva = CandidateLook(
    head: "octopus",
    arms: "tentacles",
    legs: "coils",
    body: "octopus_ruff",
    outfit: "opera_tux",
    hair: "none",
    hat: "opera_plume",
    glasses: "none",
    lapel: "none",
    silkColor: AccessoryPalette.plum.rawValue
  )

  public static let elephantPomp = CandidateLook(
    head: "elephant",
    arms: "mechanical",
    legs: "pistons",
    body: "elephant_ruff",
    outfit: "brass_vest",
    hair: "none",
    hat: "homburg",
    glasses: "none",
    lapel: "carnation",
    silkColor: AccessoryPalette.emerald.rawValue
  )

  public static let humanMayor: CandidateLook = {
    var look = CandidateLook(
      head: "human",
      arms: "white_gloves",
      legs: "spats",
      body: "vulture_ruff",
      outfit: "velvet_cape",
      hair: "slicked_part",
      hat: "top_hat",
      glasses: "none",
      lapel: "carnation",
      silkColor: AccessoryPalette.vermilion.rawValue,
      bodyBuild: CandidateBodyBuild.classic.rawValue
    )
    look.setValue("human_ears", for: .ears)
    look.setValue("tammany_schemer", for: .eyes)
    look.setValue("human_bulbous", for: .nose)
    look.setValue("magnate_grin", for: .mouth)
    return look
  }()

  public static let bearIndustrialist: CandidateLook = {
    var look = CandidateLook(
      head: "boar",
      arms: "claws",
      legs: "spats",
      body: "elephant_ruff",
      outfit: "brass_vest",
      hair: "none",
      hat: "bowler",
      glasses: "none",
      lapel: "carnation",
      silkColor: AccessoryPalette.gold.rawValue,
      bodyBuild: CandidateBodyBuild.stout.rawValue
    )
    look.setValue("bear_ears", for: .ears)
    look.setValue("vanity_heavy", for: .eyes)
    look.setValue("bear_snout", for: .nose)
    look.setValue("cigar_smirk", for: .mouth)
    return look
  }()

  public static let donkeyFirebrand: CandidateLook = {
    var look = CandidateLook(
      head: "equine",
      arms: "white_gloves",
      legs: "spats",
      body: "boar_ruff",
      outfit: "morning_coat",
      hair: "none",
      hat: "homburg",
      glasses: "none",
      lapel: "none",
      silkColor: AccessoryPalette.cobalt.rawValue,
      bodyBuild: CandidateBodyBuild.lanky.rawValue
    )
    look.setValue("donkey_ears", for: .ears)
    look.setValue("fleischer_pie", for: .eyes)
    look.setValue("equine_nostrils", for: .nose)
    look.setValue("donkey_buck", for: .mouth)
    return look
  }()

  public static let horseAristocrat: CandidateLook = {
    var look = CandidateLook(
      head: "equine",
      arms: "white_gloves",
      legs: "spats",
      body: "octopus_ruff",
      outfit: "opera_tux",
      hair: "none",
      hat: "top_hat",
      glasses: "none",
      lapel: "carnation",
      silkColor: AccessoryPalette.gold.rawValue,
      bodyBuild: CandidateBodyBuild.lanky.rawValue
    )
    look.setValue("donkey_ears", for: .ears)
    look.setValue("vanity_heavy", for: .eyes)
    look.setValue("equine_nostrils", for: .nose)
    look.setValue("gold_smirk", for: .mouth)
    return look
  }()

  /// All 8 free 1-tap Archetype Presets surfaced in the Wardrobe top-bar `PRESETS` dropdown.
  public static let archetypePresets: [CandidateArchetypePreset] = [
    CandidateArchetypePreset(id: "human_mayor", displayName: "Human Mayor", look: .humanMayor),
    CandidateArchetypePreset(id: "boar_magnate", displayName: "Boar Magnate", look: .boarMagnate),
    CandidateArchetypePreset(
      id: "bear_industrialist", displayName: "Bear Industrialist", look: .bearIndustrialist),
    CandidateArchetypePreset(
      id: "donkey_firebrand", displayName: "Donkey Firebrand", look: .donkeyFirebrand),
    CandidateArchetypePreset(
      id: "horse_aristocrat", displayName: "Horse Aristocrat", look: .horseAristocrat),
    CandidateArchetypePreset(
      id: "elephant_pomp", displayName: "Elephant Senator", look: .elephantPomp),
    CandidateArchetypePreset(
      id: "vulture_senator", displayName: "Vulture Critic", look: .vultureSenator),
    CandidateArchetypePreset(
      id: "octopus_diva", displayName: "Octopus Baron", look: .octopusDiva),
  ]

  /// Generates a chaotic, 100%-owned surrealist mix using only items owned under `entitlements`
  /// and ink varieties mastered under `mastery` so the returned look is always immediately valid
  /// for online play even at 0 debates.
  public static func unhingedRandom<R: RandomNumberGenerator>(
    entitlements: [String: PassEntitlement] = [:],
    mastery: [String: Int] = [:],
    using rng: inout R
  ) -> CandidateLook {
    func pickOwned(for slot: CandidatePartSlot) -> String {
      let owned = CosmeticCatalog.items(for: slot).filter {
        PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: entitlements)
      }
      guard !owned.isEmpty else { return Self.defaultItem(for: slot) }
      return owned[Int.random(in: 0..<owned.count, using: &rng)].id
    }

    let headId = pickOwned(for: .head)
    let allBuilds = CandidateBodyBuild.allCases
    let pickedBuild = allBuilds[Int.random(in: 0..<allBuilds.count, using: &rng)].rawValue
    var look = CandidateLook(
      head: headId,
      arms: pickOwned(for: .arms),
      legs: pickOwned(for: .legs),
      body: pickOwned(for: .body),
      outfit: pickOwned(for: .outfit),
      hair: pickOwned(for: .hair),
      hat: pickOwned(for: .hat),
      glasses: pickOwned(for: .glasses),
      lapel: pickOwned(for: .lapel),
      silkColor: Self.silkColors[Int.random(in: 0..<Self.silkColors.count, using: &rng)],
      bodyBuild: pickedBuild
    )
    look.setValue(pickOwned(for: .ears), for: .ears)
    look.setValue(pickOwned(for: .eyes), for: .eyes)
    look.setValue(pickOwned(for: .nose), for: .nose)
    look.setValue(pickOwned(for: .mouth), for: .mouth)

    // Apply only Printing Press mastered inks (Artist Original at 0 debates; unlocked Varieties and
    // full custom archival swatches as the player racks up debates on each piece).
    let swatches = CandidateColorSwatch.curatedSwatches
    for slot: CandidatePartSlot in [.head, .nose] {
      let itemId = look.value(for: slot)
      guard itemId != "none",
        CosmeticCatalog.item(slot: slot, id: itemId)?.supportsCustomColor == true
      else { continue }
      let key = ObjectMasteryEngine.wearableKey(slot: slot, itemId: itemId)
      let debates = mastery[key] ?? 0
      if ObjectMasteryEngine.isCustomInkUnlocked(debates: debates), !swatches.isEmpty {
        let swatch = swatches[Int.random(in: 0..<swatches.count, using: &rng)]
        look.setTintRGB(swatch.rgb, for: slot)
        if slot == .head, Int.random(in: 0...1, using: &rng) == 1 {
          let shade = swatches[Int.random(in: 0..<swatches.count, using: &rng)]
          look.setShadingTintRGB(shade.rgb, for: .head)
        }
      } else {
        let presets = CosmeticCatalog.defaultPalettes(
          for: slot,
          itemId: itemId,
          headId: look.head,
          headCustomRGB: look.tintRGB(for: .head)
        )
        let unlocked = presets.enumerated().filter { index, _ in
          ObjectMasteryEngine.isPresetUnlocked(presetIndex: index, debates: debates)
        }.map(\.element)
        if !unlocked.isEmpty {
          let chosen = unlocked[Int.random(in: 0..<unlocked.count, using: &rng)]
          look.setTintRGB(chosen.primaryRGB, for: slot)
          look.setShadingTintRGB(chosen.shadingRGB, for: slot)
        }
      }
    }
    return look
  }

  /// Open slot map (`slot rawValue -> selection`). Unknown future slots are preserved round-trip.
  public var parts: [String: CandidatePartSelection]
  /// Open animation map (`emote slot rawValue -> emote id`). Unknown future emotes are preserved.
  public var emotes: [String: String]
  /// Default archival silk accent used by silk ties/hatbands when a slot uses its original palette.
  public var silkColor: String
  /// Parametric puppet silhouette (`"lanky"`, `"classic"`, or `"stout"`). Defaults to `"classic"`.
  public var bodyBuild: String

  public init(
    parts: [String: CandidatePartSelection],
    emotes: [String: String] = [:],
    silkColor: String = AccessoryPalette.vermilion.rawValue,
    bodyBuild: String = CandidateBodyBuild.classic.rawValue
  ) {
    self.parts = parts
    var resolvedEmotes = emotes
    for slot in CandidateEmoteSlot.allCases where resolvedEmotes[slot.rawValue] == nil {
      resolvedEmotes[slot.rawValue] = slot.defaultEmoteId
    }
    self.emotes = resolvedEmotes
    self.silkColor = silkColor
    self.bodyBuild = bodyBuild
  }

  public init(
    head: String,
    arms: String,
    legs: String,
    body: String,
    outfit: String,
    hair: String = "none",
    hat: String = "none",
    glasses: String = "none",
    lapel: String = "none",
    silkColor: String = AccessoryPalette.vermilion.rawValue,
    slotColors: [CandidatePartSlot: Int] = [:],
    celebration: String = CandidateEmoteSlot.celebration.defaultEmoteId,
    reaction: String = CandidateEmoteSlot.reaction.defaultEmoteId,
    dance: String = CandidateEmoteSlot.dance.defaultEmoteId,
    bodyBuild: String = CandidateBodyBuild.classic.rawValue
  ) {
    let rawItems: [(CandidatePartSlot, String)] = [
      (.head, head), (.arms, arms), (.legs, legs), (.body, body), (.outfit, outfit),
      (.hair, hair), (.hat, hat), (.glasses, glasses), (.lapel, lapel),
    ]
    var builtParts: [String: CandidatePartSelection] = [:]
    for (slot, item) in rawItems {
      let colors = slotColors[slot].map { [CandidatePartSelection.primaryColorZone: $0] }
      builtParts[slot.rawValue] = CandidatePartSelection(item: item, colors: colors)
    }
    self.parts = builtParts
    self.emotes = [
      CandidateEmoteSlot.celebration.rawValue: celebration,
      CandidateEmoteSlot.reaction.rawValue: reaction,
      CandidateEmoteSlot.dance.rawValue: dance,
    ]
    self.silkColor = silkColor
    self.bodyBuild = bodyBuild
  }

  // MARK: - Typed Wearable Accessors

  public var head: String {
    get { parts[CandidatePartSlot.head.rawValue]?.item ?? Self.defaultItem(for: .head) }
    set { setValue(newValue, for: .head) }
  }
  public var ears: String {
    get { value(for: .ears) }
    set { setValue(newValue, for: .ears) }
  }
  public var eyes: String {
    get { value(for: .eyes) }
    set { setValue(newValue, for: .eyes) }
  }
  public var nose: String {
    get { value(for: .nose) }
    set { setValue(newValue, for: .nose) }
  }
  public var mouth: String {
    get { value(for: .mouth) }
    set { setValue(newValue, for: .mouth) }
  }
  public var arms: String {
    get { parts[CandidatePartSlot.arms.rawValue]?.item ?? Self.defaultItem(for: .arms) }
    set { setValue(newValue, for: .arms) }
  }
  public var legs: String {
    get { parts[CandidatePartSlot.legs.rawValue]?.item ?? Self.defaultItem(for: .legs) }
    set { setValue(newValue, for: .legs) }
  }
  public var body: String {
    get { parts[CandidatePartSlot.body.rawValue]?.item ?? Self.defaultItem(for: .body) }
    set { setValue(newValue, for: .body) }
  }
  public var outfit: String {
    get { parts[CandidatePartSlot.outfit.rawValue]?.item ?? Self.defaultItem(for: .outfit) }
    set { setValue(newValue, for: .outfit) }
  }
  public var hair: String {
    get { parts[CandidatePartSlot.hair.rawValue]?.item ?? Self.defaultItem(for: .hair) }
    set { setValue(newValue, for: .hair) }
  }
  public var hat: String {
    get { parts[CandidatePartSlot.hat.rawValue]?.item ?? Self.defaultItem(for: .hat) }
    set { setValue(newValue, for: .hat) }
  }
  public var glasses: String {
    get { parts[CandidatePartSlot.glasses.rawValue]?.item ?? Self.defaultItem(for: .glasses) }
    set { setValue(newValue, for: .glasses) }
  }
  public var lapel: String {
    get { parts[CandidatePartSlot.lapel.rawValue]?.item ?? Self.defaultItem(for: .lapel) }
    set { setValue(newValue, for: .lapel) }
  }

  // MARK: - Typed Emote Accessors

  public var celebration: String {
    get {
      emotes[CandidateEmoteSlot.celebration.rawValue]
        ?? CandidateEmoteSlot.celebration.defaultEmoteId
    }
    set { emotes[CandidateEmoteSlot.celebration.rawValue] = newValue }
  }
  public var reaction: String {
    get {
      emotes[CandidateEmoteSlot.reaction.rawValue] ?? CandidateEmoteSlot.reaction.defaultEmoteId
    }
    set { emotes[CandidateEmoteSlot.reaction.rawValue] = newValue }
  }
  public var dance: String {
    get { emotes[CandidateEmoteSlot.dance.rawValue] ?? CandidateEmoteSlot.dance.defaultEmoteId }
    set { emotes[CandidateEmoteSlot.dance.rawValue] = newValue }
  }

  public func emoteValue(for slot: CandidateEmoteSlot) -> String {
    emotes[slot.rawValue] ?? slot.defaultEmoteId
  }

  public mutating func setEmoteValue(_ value: String, for slot: CandidateEmoteSlot) {
    emotes[slot.rawValue] = value
  }

  // MARK: - Per-Element Custom Color Selectors

  /// Returns the custom `0xRRGGBB` tint for `slot`, or `nil` when using the artist's original colors.
  public func tintRGB(for slot: CandidatePartSlot) -> Int? {
    guard slot != .silkColor else {
      return AccessoryPalette(rawValue: silkColor)?.rgb
    }
    return parts[slot.rawValue]?.primaryColorRGB
  }

  /// Sets (or clears with `nil`) the custom `0xRRGGBB` tint for a wearable slot.
  public mutating func setTintRGB(_ rgb: Int?, for slot: CandidatePartSlot) {
    guard slot != .silkColor else { return }
    var selection =
      parts[slot.rawValue]
      ?? CandidatePartSelection(item: value(for: slot))
    selection.primaryColorRGB = rgb
    parts[slot.rawValue] = selection
  }

  /// Returns the custom `0xRRGGBB` shading/trim override for `slot`, or `nil` when auto-harmonized.
  public func shadingTintRGB(for slot: CandidatePartSlot) -> Int? {
    guard slot != .silkColor else { return nil }
    return parts[slot.rawValue]?.shadingColorRGB
  }

  /// Sets (or clears with `nil` for Auto-Match) the custom shading/trim RGB for a wearable slot.
  public mutating func setShadingTintRGB(_ rgb: Int?, for slot: CandidatePartSlot) {
    guard slot != .silkColor else { return }
    var selection =
      parts[slot.rawValue]
      ?? CandidatePartSelection(item: value(for: slot))
    selection.shadingColorRGB = rgb
    parts[slot.rawValue] = selection
  }

  /// `true` if any wearable slot currently overrides the artist's original palette.
  public var hasAnyCustomColor: Bool {
    CandidatePartSlot.wearableSlots.contains {
      tintRGB(for: $0) != nil || shadingTintRGB(for: $0) != nil
    }
  }

  /// Resets every wearable slot back to its original authored palette (clearing base & shading).
  public mutating func clearAllCustomColors() {
    for slot in CandidatePartSlot.wearableSlots {
      if var selection = parts[slot.rawValue] {
        selection.primaryColorRGB = nil
        selection.shadingColorRGB = nil
        parts[slot.rawValue] = selection
      }
    }
  }

  // MARK: - Slot Lookup & Safe Defaults

  public static func defaultSubFeature(for slot: CandidatePartSlot, head: String) -> String {
    switch (slot, head) {
    case (.ears, "boar"): "boar_ears"
    case (.ears, "vulture"): "vulture_tufts"
    case (.ears, "octopus"): "octopus_frills"
    case (.ears, "elephant"): "elephant_fans"
    case (.ears, "human"): "human_ears"
    case (.ears, "equine"): "donkey_ears"
    case (.eyes, "boar"): "tammany_schemer"
    case (.eyes, "vulture"): "vanity_heavy"
    case (.eyes, "octopus"): "vaudeville_starlet"
    case (.eyes, "elephant"): "fleischer_pie"
    case (.eyes, "human"): "tammany_schemer"
    case (.eyes, "equine"): "fleischer_pie"
    case (.nose, "boar"): "boar_snout"
    case (.nose, "vulture"): "vulture_beak"
    case (.nose, "octopus"): "octopus_snub"
    case (.nose, "elephant"): "elephant_trunk"
    case (.nose, "human"): "human_bulbous"
    case (.nose, "equine"): "equine_nostrils"
    case (.mouth, "boar"): "boar_tusks"
    case (.mouth, "vulture"): "gold_smirk"
    case (.mouth, "octopus"): "octopus_tentacles"
    case (.mouth, "elephant"): "magnate_grin"
    case (.mouth, "human"): "magnate_grin"
    case (.mouth, "equine"): "donkey_buck"
    default: defaultItem(for: slot)
    }
  }

  public static func defaultItem(for slot: CandidatePartSlot) -> String {
    switch slot {
    case .head: "boar"
    case .ears: "boar_ears"
    case .eyes: "tammany_schemer"
    case .nose: "boar_snout"
    case .mouth: "boar_tusks"
    case .arms: "claws"
    case .legs: "spats"
    case .body: "boar_ruff"
    case .outfit: "morning_coat"
    case .hair: "none"
    case .hat: "none"
    case .glasses: "none"
    case .lapel: "none"
    case .silkColor: AccessoryPalette.vermilion.rawValue
    }
  }

  public static func allowedValues(for slot: CandidatePartSlot) -> [String] {
    switch slot {
    case .head: heads
    case .ears: earsOptions
    case .eyes: eyesOptions
    case .nose: noseOptions
    case .mouth: mouthOptions
    case .arms: armsOptions
    case .legs: legsOptions
    case .body: bodyOptions
    case .outfit: outfits
    case .hair: hairOptions
    case .hat: hats
    case .glasses: glassesOptions
    case .lapel: lapels
    case .silkColor: silkColors
    }
  }

  public static func allowedValues(for emoteSlot: CandidateEmoteSlot) -> [String] {
    CosmeticCatalog.emotes(for: emoteSlot).map(\.id)
  }

  public func value(for slot: CandidatePartSlot) -> String {
    if slot == .silkColor {
      return silkColor
    }
    if let explicit = parts[slot.rawValue]?.item {
      return explicit
    }
    if slot.isHeadSubFeature {
      return Self.defaultSubFeature(for: slot, head: head)
    }
    return Self.defaultItem(for: slot)
  }

  public mutating func setValue(_ value: String, for slot: CandidatePartSlot) {
    if slot == .silkColor {
      silkColor = value
      return
    }
    var selection =
      parts[slot.rawValue]
      ?? CandidatePartSelection(item: self.value(for: slot))
    selection.item = value
    parts[slot.rawValue] = selection
  }

  // MARK: - Honest Validation & Per-Slot Fallback

  /// Every wearable/silk slot whose current value is not in `allowedValues(for:)`.
  public var unknownParts: [CandidatePartSlot: String] {
    var unknown: [CandidatePartSlot: String] = [:]
    for slot in CandidatePartSlot.allCases
    where !Self.allowedValues(for: slot).contains(value(for: slot)) {
      unknown[slot] = value(for: slot)
    }
    return unknown
  }

  /// Every emote slot whose current value is not in `CosmeticCatalog.allEmotes`.
  public var unknownEmotes: [CandidateEmoteSlot: String] {
    var unknown: [CandidateEmoteSlot: String] = [:]
    for slot in CandidateEmoteSlot.allCases
    where !Self.allowedValues(for: slot).contains(emoteValue(for: slot)) {
      unknown[slot] = emoteValue(for: slot)
    }
    return unknown
  }

  /// Every wearable slot carrying a custom tint color outside `TintGamut`.
  public var disallowedColors: [CandidatePartSlot: Int] {
    var bad: [CandidatePartSlot: Int] = [:]
    for slot in CandidatePartSlot.wearableSlots {
      if let colors = parts[slot.rawValue]?.colors {
        for (_, rgb) in colors where !TintGamut.isAllowed(rgb) {
          bad[slot] = rgb
          break
        }
      }
    }
    return bad
  }

  /// Unified validation issue dictionary for wire/server rejection (`JoinQueueValidator`).
  public var validationIssues: [String: String] {
    var issues: [String: String] = [:]
    for (slot, val) in unknownParts {
      issues[slot.rawValue] = val
    }
    for (slot, val) in unknownEmotes {
      issues[slot.rawValue] = val
    }
    for (slot, rgb) in disallowedColors {
      issues["\(slot.rawValue).color"] = TintGamut.hexString(for: rgb)
    }
    if CandidateBodyBuild(rawValue: bodyBuild) == nil {
      issues["bodyBuild"] = bodyBuild
    }
    return issues
  }

  public var isValid: Bool {
    validationIssues.isEmpty
  }

  /// Safe parametric build value for rendering on an older client without rejecting valid slots.
  public var resolvedBodyBuildForRendering: String {
    CandidateBodyBuild(rawValue: bodyBuild)?.rawValue ?? CandidateBodyBuild.classic.rawValue
  }

  /// Strips any uncatalogued extra `parts` or `emotes` keys while preserving all known
  /// wearable/silk slots, emote slots, and parametric body build so arbitrary client keys
  /// are never persisted or forwarded to opponents.
  public func sanitizedToKnownSlots() -> CandidateLook {
    let knownPartKeys = Set(CandidatePartSlot.allCases.map(\.rawValue))
    let knownEmoteKeys = Set(CandidateEmoteSlot.allCases.map(\.rawValue))
    let filteredParts = parts.filter { knownPartKeys.contains($0.key) }
    let filteredEmotes = emotes.filter { knownEmoteKeys.contains($0.key) }
    return CandidateLook(
      parts: filteredParts, emotes: filteredEmotes, silkColor: silkColor, bodyBuild: bodyBuild)
  }

  /// Safe item value for rendering a single slot on an older client without blanking valid slots.
  public func resolvedItemForRendering(slot: CandidatePartSlot) -> String {
    let raw = value(for: slot)
    return Self.allowedValues(for: slot).contains(raw) ? raw : Self.defaultItem(for: slot)
  }

  /// Safe emote value for rendering a single animation slot on an older client.
  public func resolvedEmoteForRendering(slot: CandidateEmoteSlot) -> String {
    let raw = emoteValue(for: slot)
    return Self.allowedValues(for: slot).contains(raw) ? raw : slot.defaultEmoteId
  }

  // MARK: - Derived Content Pass Ownership Checks

  /// Every equipped wearable that is not owned under `entitlements` (defaults to free-only).
  public func lockedPassItems(entitlements: [String: PassEntitlement] = [:]) -> [CosmeticItem] {
    CandidatePartSlot.wearableSlots.compactMap { slot in
      guard let item = CosmeticCatalog.item(slot: slot, id: value(for: slot)),
        !PassProgressEngine.isOwned(unlock: item.unlock, entitlements: entitlements)
      else {
        return nil
      }
      return item
    }
  }

  /// Every equipped emote that is not owned under `entitlements` (defaults to free-only).
  public func lockedPassEmotes(entitlements: [String: PassEntitlement] = [:]) -> [EmoteItem] {
    CandidateEmoteSlot.allCases.compactMap { slot in
      guard let emote = CosmeticCatalog.emote(slot: slot, id: emoteValue(for: slot)),
        !PassProgressEngine.isOwned(unlock: emote.unlock, entitlements: entitlements)
      else {
        return nil
      }
      return emote
    }
  }

  /// Map of `slot -> itemId` for every equipped wearable or emote not owned under `entitlements`.
  /// Used by the server on `joinQueue` to refuse unowned Pass items explicitly without silent repair.
  public func unownedPartReasons(entitlements: [String: PassEntitlement] = [:]) -> [String: String]
  {
    var unowned: [String: String] = [:]
    for item in lockedPassItems(entitlements: entitlements) {
      unowned[item.slot.rawValue] = item.id
    }
    for emote in lockedPassEmotes(entitlements: entitlements) {
      unowned[emote.slot.rawValue] = emote.id
    }
    return unowned
  }

  /// Convenience property for free-only checks.
  public var lockedPassItems: [CosmeticItem] {
    lockedPassItems(entitlements: [:])
  }

  /// Convenience property for free-only emote checks.
  public var lockedPassEmotes: [EmoteItem] {
    lockedPassEmotes(entitlements: [:])
  }

  /// Total unowned equipped wearables + emotes under `entitlements`.
  public func lockedPassCount(entitlements: [String: PassEntitlement] = [:]) -> Int {
    lockedPassItems(entitlements: entitlements).count
      + lockedPassEmotes(entitlements: entitlements).count
  }

  // MARK: - Forward-Compatible Codable (Supports Extensible Map + Legacy Flat Migration)

  private enum CodingKeys: String, CodingKey {
    case parts
    case emotes
    case silkColor
    case bodyBuild
    // Legacy flat fallback keys for seamless decode migration:
    case head, arms, legs, body, outfit, hair, hat, glasses, lapel
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let decodedSilk =
      try container.decodeIfPresent(String.self, forKey: .silkColor)
      ?? AccessoryPalette.vermilion.rawValue
    let decodedBuild =
      try container.decodeIfPresent(String.self, forKey: .bodyBuild)
      ?? CandidateBodyBuild.classic.rawValue

    var decodedParts: [String: CandidatePartSelection]
    if let openParts = try container.decodeIfPresent(
      [String: CandidatePartSelection].self,
      forKey: .parts
    ) {
      decodedParts = openParts
    } else {
      decodedParts = [:]
      let flatKeys: [(CandidatePartSlot, CodingKeys)] = [
        (.head, .head), (.arms, .arms), (.legs, .legs), (.body, .body), (.outfit, .outfit),
        (.hair, .hair), (.hat, .hat), (.glasses, .glasses), (.lapel, .lapel),
      ]
      for (slot, key) in flatKeys {
        if let raw = try container.decodeIfPresent(String.self, forKey: key) {
          decodedParts[slot.rawValue] = CandidatePartSelection(item: raw)
        }
      }
    }

    for slot in CandidatePartSlot.coreSerializedSlots where decodedParts[slot.rawValue] == nil {
      decodedParts[slot.rawValue] = CandidatePartSelection(item: Self.defaultItem(for: slot))
    }

    var decodedEmotes =
      try container.decodeIfPresent([String: String].self, forKey: .emotes) ?? [:]
    for slot in CandidateEmoteSlot.allCases where decodedEmotes[slot.rawValue] == nil {
      decodedEmotes[slot.rawValue] = slot.defaultEmoteId
    }

    self.parts = decodedParts
    self.emotes = decodedEmotes
    self.silkColor = decodedSilk
    self.bodyBuild = decodedBuild
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(parts, forKey: .parts)
    try container.encode(emotes, forKey: .emotes)
    try container.encode(silkColor, forKey: .silkColor)
    if bodyBuild != CandidateBodyBuild.classic.rawValue {
      try container.encode(bodyBuild, forKey: .bodyBuild)
    }
  }
}
