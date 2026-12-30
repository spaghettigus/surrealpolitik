/// Flat, open-kind unlock descriptor so new unlock types (events, milestones, legacy rewards)
/// can be added without breaking decoders or forcing wire protocol bumps.
public struct CosmeticUnlock: Equatable, Hashable, Codable, Sendable {
  public enum Kind {
    public static let baseFree = "baseFree"
    public static let passInstant = "passInstant"
    public static let passLevel = "passLevel"
  }

  public let kind: String
  public let seasonId: String?
  public let level: Int?

  public init(kind: String, seasonId: String? = nil, level: Int? = nil) {
    self.kind = kind
    self.seasonId = seasonId
    self.level = level
  }

  public static let baseFree = CosmeticUnlock(kind: Kind.baseFree)

  public static func passInstant(seasonId: String) -> CosmeticUnlock {
    CosmeticUnlock(kind: Kind.passInstant, seasonId: seasonId)
  }

  public static func passLevel(seasonId: String, level: Int) -> CosmeticUnlock {
    CosmeticUnlock(kind: Kind.passLevel, seasonId: seasonId, level: level)
  }

  public var isFreeBase: Bool {
    kind == Kind.baseFree
  }

  public var isInstantPackage: Bool {
    kind == Kind.passInstant
  }

  public var isCapstone: Bool {
    guard kind == Kind.passLevel, let seasonId, let level,
      let season = PassCatalog.season(id: seasonId)
    else {
      return false
    }
    return level == season.maxLevel
  }
}

/// Data-driven catalog entry for one customizable avatar part or wearable item.
public struct CosmeticItem: Equatable, Hashable, Codable, Sendable {
  public let id: String
  public let slot: CandidatePartSlot
  public let displayName: String
  public let shortLabel: String
  public let unlock: CosmeticUnlock
  /// Per owner design: custom color selectors are default ON across all visual elements.
  public let supportsCustomColor: Bool

  public init(
    id: String,
    slot: CandidatePartSlot,
    displayName: String,
    shortLabel: String,
    unlock: CosmeticUnlock,
    supportsCustomColor: Bool = true
  ) {
    self.id = id
    self.slot = slot
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.unlock = unlock
    self.supportsCustomColor = supportsCustomColor
  }

  public var seasonId: String? { unlock.seasonId }
}

/// Data-driven catalog entry for one equipped character animation (Celebration, Reaction, or Dance).
public struct EmoteItem: Equatable, Hashable, Codable, Sendable {
  public let id: String
  public let slot: CandidateEmoteSlot
  public let displayName: String
  public let shortLabel: String
  public let unlock: CosmeticUnlock

  public init(
    id: String,
    slot: CandidateEmoteSlot,
    displayName: String,
    shortLabel: String,
    unlock: CosmeticUnlock
  ) {
    self.id = id
    self.slot = slot
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.unlock = unlock
  }

  public var seasonId: String? { unlock.seasonId }
}

/// Single authoritative data catalog of all base-free and Content Pass wearables + emotes.
/// Adding a future season's parts or animations is pure data in this table + art/curves in `candidate.riv`.
public enum CosmeticCatalog {
  public static let pass1Id = PassCatalog.season1Id

  public static let allItems: [CosmeticItem] = [
    // MARK: 1. Head (4 Base Free Forever — all tintable!)
    CosmeticItem(
      id: "boar", slot: .head, displayName: "Boar Magnate", shortLabel: "Boar",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "vulture", slot: .head, displayName: "Vulture Senator", shortLabel: "Vulture",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus", slot: .head, displayName: "Octopus Diva", shortLabel: "Octopus",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "elephant", slot: .head, displayName: "Elephant Pomp", shortLabel: "Elephant",
      unlock: .baseFree
    ),

    // MARK: 2. Arms (4 Base Free Forever — sleeves follow Top color; appendages tintable!)
    CosmeticItem(
      id: "claws", slot: .arms, displayName: "Boar Brass Claws", shortLabel: "Claws",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "feathered_claws", slot: .arms, displayName: "Vulture Wing Claws",
      shortLabel: "Feathered",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "tentacles", slot: .arms, displayName: "Octopus Tentacles", shortLabel: "Tentacles",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "mechanical", slot: .arms, displayName: "Clockwork Gauntlets", shortLabel: "Clockwork",
      unlock: .baseFree
    ),

    // MARK: 3. Bottom / Legs (4 Base Free Forever — trousers + pelvis + footwear, tintable!)
    CosmeticItem(
      id: "spats", slot: .legs, displayName: "Pinstripe Spats", shortLabel: "Spats",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "talons", slot: .legs, displayName: "Vulture Talons", shortLabel: "Talons",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "coils", slot: .legs, displayName: "Octopus Coils", shortLabel: "Coils",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "pistons", slot: .legs, displayName: "Brass Pistons", shortLabel: "Pistons",
      unlock: .baseFree
    ),

    // MARK: 4. Neck / Body (4 Base Free + 3 Season 1 Neckwear)
    CosmeticItem(
      id: "boar_ruff", slot: .body, displayName: "Boar Ruff & Bowtie", shortLabel: "Boar Ruff",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "vulture_ruff", slot: .body, displayName: "Vulture Feather Ruff", shortLabel: "Plumage",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus_ruff", slot: .body, displayName: "Octopus Coral Collar", shortLabel: "Coral",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "elephant_ruff", slot: .body, displayName: "Elephant Brocade Neck",
      shortLabel: "Pachyderm",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "velvet_bow", slot: .body, displayName: "Oversized Velvet Bow", shortLabel: "Velvet Bow",
      unlock: .passLevel(seasonId: pass1Id, level: 4)
    ),
    CosmeticItem(
      id: "pleated_ascot", slot: .body, displayName: "Pleated Ascot Cravat", shortLabel: "Ascot",
      unlock: .passLevel(seasonId: pass1Id, level: 7)
    ),
    CosmeticItem(
      id: "satin_scarf", slot: .body, displayName: "Satin Ribbon Scarf", shortLabel: "Scarf",
      unlock: .passLevel(seasonId: pass1Id, level: 10)
    ),

    // MARK: 5. Top / Outfit — Tailored Coats (4 Base Free Forever — coats + sleeves tintable!)
    CosmeticItem(
      id: "morning_coat", slot: .outfit, displayName: "Morning Coat", shortLabel: "Morning",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "velvet_cape", slot: .outfit, displayName: "Senator Cape", shortLabel: "Cape",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "opera_tux", slot: .outfit, displayName: "Opera Tuxedo", shortLabel: "Opera Tux",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "brass_vest", slot: .outfit, displayName: "Brass Cutaway", shortLabel: "Cutaway",
      unlock: .baseFree
    ),

    // MARK: 6. Hair (Free: None + Pomade Wave; Season 1 Level 1: Powdered Barrister Wig)
    CosmeticItem(
      id: "none", slot: .hair, displayName: "No Hairpiece", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "slicked_part", slot: .hair, displayName: "Pomade Wave", shortLabel: "Pomade",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "powdered_wig", slot: .hair, displayName: "Powdered Barrister Wig",
      shortLabel: "Barrister",
      unlock: .passLevel(seasonId: pass1Id, level: 1)
    ),

    // MARK: 7. Hat / Bow (Free: None + 4 Classics; Season 1: Instant Fez + Levels 1, 2, 4, 6, 8, 9, 10, 11)
    CosmeticItem(
      id: "none", slot: .hat, displayName: "Bare Head", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "top_hat", slot: .hat, displayName: "Silk Top Hat", shortLabel: "Top Hat",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "bowler", slot: .hat, displayName: "City Bowler", shortLabel: "Bowler",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "homburg", slot: .hat, displayName: "Statesman Homburg", shortLabel: "Homburg",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "opera_plume", slot: .hat, displayName: "Opera Plume", shortLabel: "Plume",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "gilded_fez", slot: .hat, displayName: "Gilded Campaign Fez", shortLabel: "Fez",
      unlock: .passInstant(seasonId: pass1Id)
    ),
    CosmeticItem(
      id: "press_fedora", slot: .hat, displayName: "Press Pass Fedora", shortLabel: "Press Hat",
      unlock: .passLevel(seasonId: pass1Id, level: 1)
    ),
    CosmeticItem(
      id: "straw_boater", slot: .hat, displayName: "Straw Boater", shortLabel: "Boater",
      unlock: .passLevel(seasonId: pass1Id, level: 2)
    ),
    CosmeticItem(
      id: "jazz_cloche", slot: .hat, displayName: "Velvet Jazz Cloche", shortLabel: "Cloche",
      unlock: .passLevel(seasonId: pass1Id, level: 4)
    ),
    CosmeticItem(
      id: "giant_head_bow", slot: .hat, displayName: "Giant Satin Head Bow", shortLabel: "Head Bow",
      unlock: .passLevel(seasonId: pass1Id, level: 6)
    ),
    CosmeticItem(
      id: "surreal_birdcage", slot: .hat, displayName: "Gilded Songbird Cage",
      shortLabel: "Birdcage",
      unlock: .passLevel(seasonId: pass1Id, level: 8)
    ),
    CosmeticItem(
      id: "feather_fascinator", slot: .hat, displayName: "Feather Fascinator",
      shortLabel: "Fascinator",
      unlock: .passLevel(seasonId: pass1Id, level: 9)
    ),
    CosmeticItem(
      id: "opera_crown", slot: .hat, displayName: "Velvet Opera Crown",
      shortLabel: "Crown",
      unlock: .passLevel(seasonId: pass1Id, level: 10)
    ),
    CosmeticItem(
      id: "filibuster_laurel", slot: .hat, displayName: "Filibuster Laurel Crown",
      shortLabel: "Laurel",
      unlock: .passLevel(seasonId: pass1Id, level: 11)
    ),

    // MARK: 8. Glasses (Free: None; Season 1: Instant Cat-Eye + Levels 3, 7)
    CosmeticItem(
      id: "none", slot: .glasses, displayName: "No Eyewear", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "cat_eye", slot: .glasses, displayName: "Cat-Eye Sunglasses", shortLabel: "Cat-Eye",
      unlock: .passInstant(seasonId: pass1Id)
    ),
    CosmeticItem(
      id: "round_shades", slot: .glasses, displayName: "Round Dark Shades", shortLabel: "Shades",
      unlock: .passLevel(seasonId: pass1Id, level: 3)
    ),
    CosmeticItem(
      id: "brass_pince_nez", slot: .glasses, displayName: "Brass Pince-Nez",
      shortLabel: "Pince-Nez",
      unlock: .passLevel(seasonId: pass1Id, level: 3)
    ),
    CosmeticItem(
      id: "aviator_goggles", slot: .glasses, displayName: "Brass Aviator Goggles",
      shortLabel: "Goggles",
      unlock: .passLevel(seasonId: pass1Id, level: 7)
    ),

    // MARK: 9. Lapel (Free: None + Carnation; Season 1: Levels 2, 5, 8, 9, 10, 11)
    CosmeticItem(
      id: "none", slot: .lapel, displayName: "Plain Lapel", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "carnation", slot: .lapel, displayName: "Silk Carnation", shortLabel: "Carnation",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "brass_monocle_fob", slot: .lapel, displayName: "Pocket Watch Fob",
      shortLabel: "Watch Fob",
      unlock: .passLevel(seasonId: pass1Id, level: 2)
    ),
    CosmeticItem(
      id: "crescent_moon", slot: .lapel, displayName: "Crescent Moon Pin", shortLabel: "Moon Pin",
      unlock: .passLevel(seasonId: pass1Id, level: 5)
    ),
    CosmeticItem(
      id: "gilded_gavel", slot: .lapel, displayName: "Gilded Gavel Brooch", shortLabel: "Gavel",
      unlock: .passLevel(seasonId: pass1Id, level: 8)
    ),
    CosmeticItem(
      id: "brass_key", slot: .lapel, displayName: "Speakeasy Skeleton Key",
      shortLabel: "Jazz Key",
      unlock: .passLevel(seasonId: pass1Id, level: 9)
    ),
    CosmeticItem(
      id: "presidential_sash", slot: .lapel, displayName: "Presidential Gold Sash",
      shortLabel: "Gold Sash",
      unlock: .passLevel(seasonId: pass1Id, level: 10)
    ),
    CosmeticItem(
      id: "campaign_rosette", slot: .lapel, displayName: "Grand Campaign Rosette",
      shortLabel: "Rosette",
      unlock: .passLevel(seasonId: pass1Id, level: 11)
    ),
  ]

  /// Performance animations included in Base Free and semi-annual Content Passes.
  public static let allEmotes: [EmoteItem] = [
    // MARK: Celebrations (Match Victory & Win Flourish)
    EmoteItem(
      id: "classic_bow", slot: .celebration, displayName: "Classic Curtain Bow",
      shortLabel: "Classic Bow",
      unlock: .baseFree
    ),
    EmoteItem(
      id: "victorious_cakewalk", slot: .celebration, displayName: "Gilded Cakewalk",
      shortLabel: "Cakewalk",
      unlock: .passLevel(seasonId: pass1Id, level: 3)
    ),
    EmoteItem(
      id: "hat_flourish", slot: .celebration, displayName: "Statesman Hat Flourish",
      shortLabel: "Hat Tip",
      unlock: .passLevel(seasonId: pass1Id, level: 6)
    ),
    EmoteItem(
      id: "inaugural_salute", slot: .celebration, displayName: "Inaugural Salute",
      shortLabel: "Salute",
      unlock: .passLevel(seasonId: pass1Id, level: 8)
    ),
    EmoteItem(
      id: "vaudeville_cane_bow", slot: .celebration, displayName: "Vaudeville Cane Bow",
      shortLabel: "Cane Bow",
      unlock: .passLevel(seasonId: pass1Id, level: 9)
    ),
    EmoteItem(
      id: "grand_encore", slot: .celebration, displayName: "Grand Opera Encore",
      shortLabel: "Opera Encore",
      unlock: .passLevel(seasonId: pass1Id, level: 11)
    ),

    // MARK: Reactions (Turn Shock & Theatrical Gasps)
    EmoteItem(
      id: "classic_gasp", slot: .reaction, displayName: "Classic Gasp",
      shortLabel: "Classic Gasp",
      unlock: .baseFree
    ),
    EmoteItem(
      id: "dramatic_faint", slot: .reaction, displayName: "Dramatic Opera Swoon",
      shortLabel: "Swoon",
      unlock: .passInstant(seasonId: pass1Id)
    ),
    EmoteItem(
      id: "steam_kettle", slot: .reaction, displayName: "Teakettle Blowoff",
      shortLabel: "Blowoff",
      unlock: .passLevel(seasonId: pass1Id, level: 4)
    ),
    EmoteItem(
      id: "monocle_pop", slot: .reaction, displayName: "Triple Monocle Pop",
      shortLabel: "Monocle Pop",
      unlock: .passLevel(seasonId: pass1Id, level: 8)
    ),

    // MARK: Dances (Stage Loops & Podium Celebrations)
    EmoteItem(
      id: "gentle_sway", slot: .dance, displayName: "Parlor Sway",
      shortLabel: "Parlor Sway",
      unlock: .baseFree
    ),
    EmoteItem(
      id: "ragtime_strut", slot: .dance, displayName: "Ragtime High-Strut",
      shortLabel: "Ragtime",
      unlock: .passLevel(seasonId: pass1Id, level: 5)
    ),
    EmoteItem(
      id: "speakeasy_shimmy", slot: .dance, displayName: "Speakeasy Shimmy",
      shortLabel: "Shimmy",
      unlock: .passLevel(seasonId: pass1Id, level: 5)
    ),
    EmoteItem(
      id: "cape_flourish_waltz", slot: .dance, displayName: "Opera Cape Flourish",
      shortLabel: "Flourish",
      unlock: .passLevel(seasonId: pass1Id, level: 7)
    ),
    EmoteItem(
      id: "charleston", slot: .dance, displayName: "1920s Charleston",
      shortLabel: "Charleston",
      unlock: .passLevel(seasonId: pass1Id, level: 10)
    ),
  ]

  public static func items(for slot: CandidatePartSlot) -> [CosmeticItem] {
    allItems.filter { $0.slot == slot }
  }

  public static func item(slot: CandidatePartSlot, id: String) -> CosmeticItem? {
    allItems.first { $0.slot == slot && $0.id == id }
  }

  public static func emotes(for slot: CandidateEmoteSlot) -> [EmoteItem] {
    allEmotes.filter { $0.slot == slot }
  }

  public static func emote(slot: CandidateEmoteSlot, id: String) -> EmoteItem? {
    allEmotes.first { $0.slot == slot && $0.id == id }
  }

  public static func isFreeBase(slot: CandidatePartSlot, id: String) -> Bool {
    if slot == .silkColor {
      return AccessoryPalette(rawValue: id) != nil
    }
    return item(slot: slot, id: id)?.unlock.isFreeBase == true
  }

  public static func isFreeBase(emoteSlot: CandidateEmoteSlot, id: String) -> Bool {
    emote(slot: emoteSlot, id: id)?.unlock.isFreeBase == true
  }
}
