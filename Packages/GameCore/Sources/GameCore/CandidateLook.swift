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

/// One customizable wearable or body slot on a candidate avatar (9 live slots + silk accent).
public enum CandidatePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case head
  case arms
  case legs
  case body
  case outfit
  case hair
  case hat
  case glasses
  case lapel
  case silkColor

  /// The 9 wearable/body part slots browsed in the Wardrobe slot strip (all support custom color).
  public static let wearableSlots: [CandidatePartSlot] = [
    .head, .arms, .legs, .body, .outfit, .hair, .hat, .glasses, .lapel,
  ]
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

  /// Open slot map (`slot rawValue -> selection`). Unknown future slots are preserved round-trip.
  public var parts: [String: CandidatePartSelection]
  /// Open animation map (`emote slot rawValue -> emote id`). Unknown future emotes are preserved.
  public var emotes: [String: String]
  /// Default archival silk accent used by silk ties/hatbands when a slot uses its original palette.
  public var silkColor: String

  public init(
    parts: [String: CandidatePartSelection],
    emotes: [String: String] = [:],
    silkColor: String = AccessoryPalette.vermilion.rawValue
  ) {
    self.parts = parts
    var resolvedEmotes = emotes
    for slot in CandidateEmoteSlot.allCases where resolvedEmotes[slot.rawValue] == nil {
      resolvedEmotes[slot.rawValue] = slot.defaultEmoteId
    }
    self.emotes = resolvedEmotes
    self.silkColor = silkColor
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
    dance: String = CandidateEmoteSlot.dance.defaultEmoteId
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
  }

  // MARK: - Typed Wearable Accessors

  public var head: String {
    get { parts[CandidatePartSlot.head.rawValue]?.item ?? Self.defaultItem(for: .head) }
    set { setValue(newValue, for: .head) }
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
      ?? CandidatePartSelection(item: Self.defaultItem(for: slot))
    selection.primaryColorRGB = rgb
    parts[slot.rawValue] = selection
  }

  /// `true` if any wearable slot currently overrides the artist's original palette.
  public var hasAnyCustomColor: Bool {
    CandidatePartSlot.wearableSlots.contains { tintRGB(for: $0) != nil }
  }

  /// Resets every wearable slot back to its original authored palette.
  public mutating func clearAllCustomColors() {
    for slot in CandidatePartSlot.wearableSlots {
      setTintRGB(nil, for: slot)
    }
  }

  // MARK: - Slot Lookup & Safe Defaults

  public static func defaultItem(for slot: CandidatePartSlot) -> String {
    switch slot {
    case .head: "boar"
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
    return parts[slot.rawValue]?.item ?? Self.defaultItem(for: slot)
  }

  public mutating func setValue(_ value: String, for slot: CandidatePartSlot) {
    if slot == .silkColor {
      silkColor = value
      return
    }
    var selection =
      parts[slot.rawValue]
      ?? CandidatePartSelection(item: Self.defaultItem(for: slot))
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
    return issues
  }

  public var isValid: Bool {
    validationIssues.isEmpty
  }

  /// Strips any uncatalogued extra `parts` or `emotes` keys while preserving all 10 known
  /// wearable/silk slots and 3 known emote slots so arbitrary client keys are never persisted
  /// or forwarded to opponents.
  public func sanitizedToKnownSlots() -> CandidateLook {
    let knownPartKeys = Set(CandidatePartSlot.allCases.map(\.rawValue))
    let knownEmoteKeys = Set(CandidateEmoteSlot.allCases.map(\.rawValue))
    let filteredParts = parts.filter { knownPartKeys.contains($0.key) }
    let filteredEmotes = emotes.filter { knownEmoteKeys.contains($0.key) }
    return CandidateLook(parts: filteredParts, emotes: filteredEmotes, silkColor: silkColor)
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
    // Legacy flat fallback keys for seamless decode migration:
    case head, arms, legs, body, outfit, hair, hat, glasses, lapel
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let decodedSilk =
      try container.decodeIfPresent(String.self, forKey: .silkColor)
      ?? AccessoryPalette.vermilion.rawValue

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

    for slot in CandidatePartSlot.wearableSlots where decodedParts[slot.rawValue] == nil {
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
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(parts, forKey: .parts)
    try container.encode(emotes, forKey: .emotes)
    try container.encode(silkColor, forKey: .silkColor)
  }
}
