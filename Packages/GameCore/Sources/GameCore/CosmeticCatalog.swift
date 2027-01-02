/// Flat, open-kind unlock descriptor so new unlock types (events, milestones, legacy rewards)
/// can be added without breaking decoders or forcing wire protocol bumps.
public struct CosmeticUnlock: Equatable, Hashable, Codable, Sendable {
  public enum Kind {
    public static let baseFree = "baseFree"
    public static let passInstant = "passInstant"
    /// Free-track stage unlock (claimable in-season or anytime once the Paid Pass is owned).
    public static let passFreeLevel = "passFreeLevel"
    /// Paid-track stage unlock (requires Paid Pass; never expires).
    public static let passPaidLevel = "passPaidLevel"
    /// Legacy alias preserved for backward-compatible decoding (equivalent to `passPaidLevel`).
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

  public static func passFreeLevel(seasonId: String, level: Int) -> CosmeticUnlock {
    CosmeticUnlock(kind: Kind.passFreeLevel, seasonId: seasonId, level: level)
  }

  public static func passPaidLevel(seasonId: String, level: Int) -> CosmeticUnlock {
    CosmeticUnlock(kind: Kind.passPaidLevel, seasonId: seasonId, level: level)
  }

  /// Backward-compatible alias mapping directly to the Paid track.
  public static func passLevel(seasonId: String, level: Int) -> CosmeticUnlock {
    CosmeticUnlock(kind: Kind.passPaidLevel, seasonId: seasonId, level: level)
  }

  public var isFreeBase: Bool {
    kind == Kind.baseFree
  }

  public var isInstantPackage: Bool {
    kind == Kind.passInstant
  }

  public var isCapstone: Bool {
    guard
      kind == Kind.passFreeLevel || kind == Kind.passPaidLevel || kind == Kind.passLevel,
      let seasonId, let level,
      let season = PassCatalog.season(id: seasonId)
    else {
      return false
    }
    return level == season.maxLevel
  }
}

/// Curated artist-authored default colorway for a skin/element (up to 3 per item, plus 1 Custom).
public struct CosmeticColorPreset: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let shortLabel: String
  /// Optional base pigment `0xRRGGBB` (`nil` = artist original or live Match-Head inheritance).
  public let primaryRGB: Int?
  /// Optional shading/trim pigment `0xRRGGBB` (`nil` = auto-harmonized from base).
  public let shadingRGB: Int?
  /// Preview dot color shown in the Wardrobe chip when `primaryRGB` is `nil`.
  public let previewRGB: Int
  /// When `true`, inherits the active Head Dome's native or custom color automatically.
  public let isMatchHead: Bool

  public init(
    id: String,
    shortLabel: String,
    primaryRGB: Int?,
    shadingRGB: Int? = nil,
    previewRGB: Int,
    isMatchHead: Bool = false
  ) {
    self.id = id
    self.shortLabel = shortLabel
    self.primaryRGB = primaryRGB.map { TintGamut.clamp($0) }
    self.shadingRGB = shadingRGB.map { TintGamut.clamp($0) }
    self.previewRGB = TintGamut.clamp(previewRGB)
    self.isMatchHead = isMatchHead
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
    // MARK: 1. Head Domes (6 Shared Base Domes — Free Forever, all tintable!)
    CosmeticItem(
      id: "boar", slot: .head, displayName: "Shaggy Fur (Boar / Bear)", shortLabel: "Boar / Bear",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "vulture", slot: .head, displayName: "Avian Bald Skull", shortLabel: "Vulture",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus", slot: .head, displayName: "Octopus Mantle", shortLabel: "Octopus",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "elephant", slot: .head, displayName: "Pachyderm Dome", shortLabel: "Elephant",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "human", slot: .head, displayName: "Human Caricature", shortLabel: "Human",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "equine", slot: .head, displayName: "Equine Dome (Donkey / Horse)",
      shortLabel: "Donkey / Horse",
      unlock: .baseFree
    ),

    // MARK: 1b. Modular Animated Ears (None + 7 Base Free Forever + Season 1 Level 8 Clockwork Antlers)
    CosmeticItem(
      id: "none", slot: .ears, displayName: "No Ears", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "boar_ears", slot: .ears, displayName: "Boar Pointed Ears", shortLabel: "Boar",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "bear_ears", slot: .ears, displayName: "Bear Round Ears", shortLabel: "Bear",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "donkey_ears", slot: .ears, displayName: "Tall Donkey Ears", shortLabel: "Donkey",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "human_ears", slot: .ears, displayName: "Human Ears", shortLabel: "Human",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "elephant_fans", slot: .ears, displayName: "Elephant Fan Ears", shortLabel: "Elephant",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus_frills", slot: .ears, displayName: "Octopus Mantle Frills", shortLabel: "Frills",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "vulture_tufts", slot: .ears, displayName: "Vulture Feather Tufts", shortLabel: "Tufts",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "clockwork_antlers", slot: .ears, displayName: "Clockwork Brass Antlers",
      shortLabel: "Clockwork",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 8)
    ),

    // MARK: 1c. 1920s Editorial Eye Styles (5 Base Free Forever — keep archival parchment sclera)
    CosmeticItem(
      id: "fleischer_pie", slot: .eyes, displayName: "1928 Pie-Cut",
      shortLabel: "Pie-Cut",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "vanity_heavy", slot: .eyes, displayName: "Noir Half-Lid",
      shortLabel: "Noir Lid",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "tammany_schemer", slot: .eyes, displayName: "Ransom Cutout",
      shortLabel: "Ransom",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "vaudeville_starlet", slot: .eyes, displayName: "Vaudeville Starlet",
      shortLabel: "Starlet",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "unhinged_dada", slot: .eyes, displayName: "Dada Hypno-Manic",
      shortLabel: "Dada",
      unlock: .baseFree, supportsCustomColor: false
    ),

    // MARK: 1d. Independent Noses, Trunks & Full Beak (None + 7 Base Free + Season 1 Gramophone & Pinocchio)
    CosmeticItem(
      id: "none", slot: .nose, displayName: "No Nose", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
    CosmeticItem(
      id: "boar_snout", slot: .nose, displayName: "Boar Snout", shortLabel: "Boar",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "bear_snout", slot: .nose, displayName: "Bear Wet Nose", shortLabel: "Bear",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "equine_nostrils", slot: .nose, displayName: "Equine Nostrils", shortLabel: "Donkey",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "human_bulbous", slot: .nose, displayName: "Politician Bulbous Nose",
      shortLabel: "Human",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus_snub", slot: .nose, displayName: "Octopus Coral Snub", shortLabel: "Octopus",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "elephant_trunk", slot: .nose, displayName: "Elephant Curled Trunk", shortLabel: "Trunk",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "vulture_beak", slot: .nose, displayName: "Hooked Vulture Beak (Full)",
      shortLabel: "Vult. Beak",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "gramophone_horn", slot: .nose, displayName: "Brass Gramophone Horn",
      shortLabel: "Gramophone",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 18)
    ),
    CosmeticItem(
      id: "pinocchio_nose", slot: .nose, displayName: "Pinocchio Lie-Meter",
      shortLabel: "Lie-Meter",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 11)
    ),

    // MARK: 1e. Standalone Expressive Mouths & Teeth (6 Base Free Forever)
    CosmeticItem(
      id: "magnate_grin", slot: .mouth, displayName: "Ransom Grin", shortLabel: "Ransom",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "donkey_buck", slot: .mouth, displayName: "Donkey Buck-Tooth Grin",
      shortLabel: "Buck-Teeth",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "boar_tusks", slot: .mouth, displayName: "Boar Tusked Jaw", shortLabel: "Tusks",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "octopus_tentacles", slot: .mouth, displayName: "Octopus Tentacle-Mustache",
      shortLabel: "Tentacles",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "cigar_smirk", slot: .mouth, displayName: "Cigar-Chomping Smirk", shortLabel: "Cigar",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "gold_smirk", slot: .mouth, displayName: "Gold-Tooth Sly Smirk", shortLabel: "Gold Smirk",
      unlock: .baseFree
    ),

    // MARK: 2. Arms (5 Base Free Forever + Season 1 Stage 16 Accordion Boxing Glove)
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
    CosmeticItem(
      id: "white_gloves", slot: .arms, displayName: "Formal White Opera Gloves",
      shortLabel: "Gloves",
      unlock: .baseFree
    ),
    CosmeticItem(
      id: "accordion_boxing_arm", slot: .arms, displayName: "Scissor Boxing Glove",
      shortLabel: "Boxing Arm",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 16)
    ),

    // MARK: 3. Bottom / Legs (4 Base Free Forever + Season 1 Wave 2C Locomotion Gags)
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
    CosmeticItem(
      id: "circus_stilts", slot: .legs, displayName: "Striped Circus Stilts",
      shortLabel: "Stilts",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 16)
    ),
    CosmeticItem(
      id: "pogo_spring_legs", slot: .legs, displayName: "Vaudeville Pogo-Spring",
      shortLabel: "Pogo Legs",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 17)
    ),
    CosmeticItem(
      id: "penny_farthing_legs", slot: .legs, displayName: "Penny-Farthing Unicycle",
      shortLabel: "Unicycle",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 19)
    ),

    // MARK: 4. Neck / Body (None Open Collar + 4 Base Free + 3 Season 1 Free-Track Neckwear)
    CosmeticItem(
      id: "none", slot: .body, displayName: "Open Collar", shortLabel: "None",
      unlock: .baseFree, supportsCustomColor: false
    ),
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
      unlock: .passFreeLevel(seasonId: pass1Id, level: 4)
    ),
    CosmeticItem(
      id: "pleated_ascot", slot: .body, displayName: "Pleated Ascot Cravat", shortLabel: "Ascot",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 9)
    ),
    CosmeticItem(
      id: "satin_scarf", slot: .body, displayName: "Satin Ribbon Scarf", shortLabel: "Scarf",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 18)
    ),

    // MARK: 5. Top / Outfit (4 Base Tailored Coats + 3 Wave 2B/2C Satirical Silhouettes)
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
    CosmeticItem(
      id: "sandwich_board", slot: .outfit, displayName: "VOTE FOR ME! Sandwich Board",
      shortLabel: "Placard",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 13)
    ),
    CosmeticItem(
      id: "pork_barrel", slot: .outfit, displayName: "Tammany Barrel of Pork",
      shortLabel: "Pork Barrel",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 15)
    ),
    CosmeticItem(
      id: "bank_vault_chest", slot: .outfit, displayName: "Brass Bank-Vault Chest",
      shortLabel: "Bank Vault",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 18)
    ),

    // MARK: 6. Hair (Free: None + Pomade Wave; Season 1 Stage 1 Paid: Powdered Barrister Wig)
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
      unlock: .passPaidLevel(seasonId: pass1Id, level: 1)
    ),

    // MARK: 7. Hat / Bow (Free: None + 4 Classics; Season 1 Dual-Track + Wave 2B/2C Hats)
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
      unlock: .passFreeLevel(seasonId: pass1Id, level: 1)
    ),
    CosmeticItem(
      id: "straw_boater", slot: .hat, displayName: "Straw Boater", shortLabel: "Boater",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 2)
    ),
    CosmeticItem(
      id: "jazz_cloche", slot: .hat, displayName: "Velvet Jazz Cloche", shortLabel: "Cloche",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 4)
    ),
    CosmeticItem(
      id: "giant_head_bow", slot: .hat, displayName: "Giant Satin Head Bow", shortLabel: "Head Bow",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 8)
    ),
    CosmeticItem(
      id: "ransom_bowler", slot: .hat, displayName: "Ransom-Note Bowler", shortLabel: "Ransom Hat",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 10)
    ),
    CosmeticItem(
      id: "surreal_birdcage", slot: .hat, displayName: "Gilded Songbird Cage",
      shortLabel: "Birdcage",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 14)
    ),
    CosmeticItem(
      id: "feather_fascinator", slot: .hat, displayName: "Feather Fascinator",
      shortLabel: "Fascinator",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 16)
    ),
    CosmeticItem(
      id: "cuckoo_stovepipe", slot: .hat, displayName: "Clockwork Cuckoo Topper",
      shortLabel: "Cuckoo Hat",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 18)
    ),
    CosmeticItem(
      id: "opera_crown", slot: .hat, displayName: "Velvet Opera Crown",
      shortLabel: "Crown",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 19)
    ),
    CosmeticItem(
      id: "marionette_crossbar", slot: .hat, displayName: "Puppet-String Crossbar",
      shortLabel: "Puppet Bar",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 19)
    ),
    CosmeticItem(
      id: "filibuster_laurel", slot: .hat, displayName: "Filibuster Laurel Crown",
      shortLabel: "Laurel",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 20)
    ),

    // MARK: 8. Glasses (Free: None; Season 1 Dual-Track + Wave 2B Eyewear)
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
      unlock: .passFreeLevel(seasonId: pass1Id, level: 3)
    ),
    CosmeticItem(
      id: "brass_pince_nez", slot: .glasses, displayName: "Brass Pince-Nez",
      shortLabel: "Pince-Nez",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 7)
    ),
    CosmeticItem(
      id: "chain_monocle", slot: .glasses, displayName: "Pop-Off Chain Monocle",
      shortLabel: "Monocle",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 9)
    ),
    CosmeticItem(
      id: "aviator_goggles", slot: .glasses, displayName: "Brass Aviator Goggles",
      shortLabel: "Goggles",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 11)
    ),
    CosmeticItem(
      id: "hypno_specs", slot: .glasses, displayName: "Hypno-Swirl Campaign Specs",
      shortLabel: "Hypno Specs",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 12)
    ),

    // MARK: 9. Lapel (Free: None + Carnation; Season 1 Dual-Track + Wave 2B Flip-Flop Pinwheel)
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
      unlock: .passPaidLevel(seasonId: pass1Id, level: 2)
    ),
    CosmeticItem(
      id: "crescent_moon", slot: .lapel, displayName: "Crescent Moon Pin", shortLabel: "Moon Pin",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 5)
    ),
    CosmeticItem(
      id: "flip_flop_pinwheel", slot: .lapel, displayName: "Spinning YES/NO Pinwheel",
      shortLabel: "Flip-Flop",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 6)
    ),
    CosmeticItem(
      id: "gilded_gavel", slot: .lapel, displayName: "Gilded Gavel Brooch", shortLabel: "Gavel",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 13)
    ),
    CosmeticItem(
      id: "brass_key", slot: .lapel, displayName: "Speakeasy Skeleton Key",
      shortLabel: "Jazz Key",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 15)
    ),
    CosmeticItem(
      id: "presidential_sash", slot: .lapel, displayName: "Presidential Gold Sash",
      shortLabel: "Gold Sash",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 20)
    ),
    CosmeticItem(
      id: "campaign_rosette", slot: .lapel, displayName: "Grand Campaign Rosette",
      shortLabel: "Rosette",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 20)
    ),
  ]

  /// Performance animations included in Base Free and semi-annual 20-stage Election Passes (19 total).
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
      unlock: .passPaidLevel(seasonId: pass1Id, level: 3)
    ),
    EmoteItem(
      id: "hat_flourish", slot: .celebration, displayName: "Statesman Hat Flourish",
      shortLabel: "Hat Tip",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 12)
    ),
    EmoteItem(
      id: "vaudeville_cane_bow", slot: .celebration, displayName: "Vaudeville Cane Bow",
      shortLabel: "Cane Bow",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 18)
    ),
    EmoteItem(
      id: "inaugural_salute", slot: .celebration, displayName: "Inaugural Salute",
      shortLabel: "Salute",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 19)
    ),
    EmoteItem(
      id: "grand_encore", slot: .celebration, displayName: "Grand Opera Encore",
      shortLabel: "Opera Encore",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 20)
    ),
    EmoteItem(
      id: "champagne_pop", slot: .celebration, displayName: "Champagne Cork Pop",
      shortLabel: "Champagne",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 20)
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
      unlock: .passPaidLevel(seasonId: pass1Id, level: 7)
    ),
    EmoteItem(
      id: "monocle_shatter", slot: .reaction, displayName: "Monocle Shatter Recoil",
      shortLabel: "Shatter",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 13)
    ),
    EmoteItem(
      id: "monocle_pop", slot: .reaction, displayName: "Triple Monocle Pop",
      shortLabel: "Monocle Pop",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 17)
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
      unlock: .passFreeLevel(seasonId: pass1Id, level: 6)
    ),
    EmoteItem(
      id: "speakeasy_shimmy", slot: .dance, displayName: "Speakeasy Shimmy",
      shortLabel: "Shimmy",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 10)
    ),
    EmoteItem(
      id: "filibuster_rant", slot: .dance, displayName: "Filibuster Finger-Wag Rant",
      shortLabel: "Filibuster",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 11)
    ),
    EmoteItem(
      id: "cape_flourish_waltz", slot: .dance, displayName: "Opera Cape Flourish",
      shortLabel: "Flourish",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 14)
    ),
    EmoteItem(
      id: "ballot_stuff_shuffle", slot: .dance, displayName: "Ballot-Stuff Coat Shuffle",
      shortLabel: "Ballot Shuffle",
      unlock: .passPaidLevel(seasonId: pass1Id, level: 17)
    ),
    EmoteItem(
      id: "charleston", slot: .dance, displayName: "1920s Charleston",
      shortLabel: "Charleston",
      unlock: .passFreeLevel(seasonId: pass1Id, level: 19)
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

  /// Returns `true` for full beaks (such as the Hooked Vulture Beak) that span both nose and jaw,
  /// automatically tucking away the standalone Mouth slot while flexing their own hinged lower beak.
  public static func isFullBeak(noseId: String) -> Bool {
    noseId == "vulture_beak"
  }

  /// Canonical native base skin RGB for each shared Head Dome (used by `Match Head` on cross-species
  /// ears/noses and as the preview dot for Default #1 in Wardrobe).
  public static func nativeHeadSkinRGB(for headId: String) -> Int {
    switch headId {
    case "boar": 0x9E6B47
    case "vulture": 0xCFA5A9
    case "octopus": 0xDE7C82
    case "elephant": 0xA49F98
    case "human": 0xD8B094
    case "equine": 0xA6927E
    default: 0x9E6B47
    }
  }

  /// Returns the canonical native head dome that owns an ear or nose part (`nil` for universal props).
  public static func nativeHeadId(for slot: CandidatePartSlot, itemId: String) -> String? {
    switch (slot, itemId) {
    case (.ears, "boar_ears"), (.ears, "bear_ears"), (.nose, "boar_snout"), (.nose, "bear_snout"):
      "boar"
    case (.ears, "vulture_tufts"), (.nose, "vulture_beak"):
      "vulture"
    case (.ears, "octopus_frills"), (.nose, "octopus_snub"):
      "octopus"
    case (.ears, "elephant_fans"), (.nose, "elephant_trunk"):
      "elephant"
    case (.ears, "human_ears"), (.nose, "human_bulbous"):
      "human"
    case (.ears, "donkey_ears"), (.nose, "equine_nostrils"):
      "equine"
    default:
      nil
    }
  }

  /// Up to 3 curated artist default colorways for any wearable slot/item (plus 1 Custom Ink option).
  /// Every primary and shading RGB is guaranteed inside `TintGamut`.
  public static func defaultPalettes(
    for slot: CandidatePartSlot,
    itemId: String,
    headId: String = "boar",
    headCustomRGB: Int? = nil
  ) -> [CosmeticColorPreset] {
    guard item(slot: slot, id: itemId)?.supportsCustomColor != false else {
      return []
    }
    let resolvedHeadPreview = headCustomRGB ?? nativeHeadSkinRGB(for: headId)

    switch slot {
    case .head:
      switch itemId {
      case "human":
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Porcelain", primaryRGB: nil, previewRGB: 0xD8B094),
          CosmeticColorPreset(
            id: "warm_ochre", shortLabel: "Ochre", primaryRGB: 0xC69362, shadingRGB: 0x845434,
            previewRGB: 0xC69362),
          CosmeticColorPreset(
            id: "chestnut", shortLabel: "Chestnut", primaryRGB: 0x8A5B40, shadingRGB: 0x5C3B28,
            previewRGB: 0x8A5B40),
        ]
      case "equine":
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Taupe", primaryRGB: nil, previewRGB: 0xA6927E),
          CosmeticColorPreset(
            id: "warm_ochre", shortLabel: "Ochre", primaryRGB: 0xD4A564, shadingRGB: 0x8C582B,
            previewRGB: 0xD4A564),
          CosmeticColorPreset(
            id: "slate", shortLabel: "Slate", primaryRGB: 0x5B6A88, shadingRGB: 0x3A4766,
            previewRGB: 0x5B6A88),
        ]
      case "boar":
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Russet", primaryRGB: nil, previewRGB: 0x9E6B47),
          CosmeticColorPreset(
            id: "grizzly", shortLabel: "Grizzly", primaryRGB: 0x7A5742, shadingRGB: 0x4E372A,
            previewRGB: 0x7A5742),
          CosmeticColorPreset(
            id: "ivory_bear", shortLabel: "Polar", primaryRGB: 0xDCD2B6, shadingRGB: 0x9A8E74,
            previewRGB: 0xDCD2B6),
        ]
      case "elephant":
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Grey", primaryRGB: nil, previewRGB: 0xA49F98),
          CosmeticColorPreset(
            id: "ochre", shortLabel: "Ochre", primaryRGB: 0xD2A96E, shadingRGB: 0x8E6034,
            previewRGB: 0xD2A96E),
          CosmeticColorPreset(
            id: "prussian", shortLabel: "Slate", primaryRGB: 0x4F6896, shadingRGB: 0x34466B,
            previewRGB: 0x4F6896),
        ]
      case "octopus":
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Coral", primaryRGB: nil, previewRGB: 0xDE7C82),
          CosmeticColorPreset(
            id: "verdigris", shortLabel: "Seafoam", primaryRGB: 0x3D8F82, shadingRGB: 0x265C56,
            previewRGB: 0x3D8F82),
          CosmeticColorPreset(
            id: "plum", shortLabel: "Plum", primaryRGB: 0x7A388C, shadingRGB: 0x502863,
            previewRGB: 0x7A388C),
        ]
      default:  // vulture
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Rose", primaryRGB: nil, previewRGB: 0xCFA5A9),
          CosmeticColorPreset(
            id: "parchment", shortLabel: "Ivory", primaryRGB: 0xDCD2B6, shadingRGB: 0x9C8D70,
            previewRGB: 0xDCD2B6),
          CosmeticColorPreset(
            id: "slate", shortLabel: "Slate", primaryRGB: 0x626A78, shadingRGB: 0x414854,
            previewRGB: 0x626A78),
        ]
      }
    case .ears, .nose:
      if itemId == "gramophone_horn" || itemId == "clockwork_antlers" || itemId == "vulture_beak"
        || itemId == "pinocchio_nose"
      {
        return [
          CosmeticColorPreset(
            id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0xC89A46),
          CosmeticColorPreset(
            id: "verdigris", shortLabel: "Patina", primaryRGB: 0x3D8F82, shadingRGB: 0x285B54,
            previewRGB: 0x3D8F82),
          CosmeticColorPreset(
            id: "oxblood", shortLabel: "Oxblood", primaryRGB: 0x993440, shadingRGB: 0x662430,
            previewRGB: 0x993440),
        ]
      }
      return [
        CosmeticColorPreset(
          id: "match_head", shortLabel: "Match Head", primaryRGB: nil,
          previewRGB: resolvedHeadPreview, isMatchHead: true),
        CosmeticColorPreset(
          id: "ochre", shortLabel: "Ochre", primaryRGB: 0xC99852, shadingRGB: 0x8A5C2C,
          previewRGB: 0xC99852),
        CosmeticColorPreset(
          id: "cobalt", shortLabel: "Cobalt", primaryRGB: 0x3A5B82, shadingRGB: 0x283D5C,
          previewRGB: 0x3A5B82),
      ]
    case .mouth:
      return [
        CosmeticColorPreset(
          id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0xC87A72),
        CosmeticColorPreset(
          id: "gold", shortLabel: "Gilded", primaryRGB: 0xD49A2A, shadingRGB: 0x8E5E1E,
          previewRGB: 0xD49A2A),
        CosmeticColorPreset(
          id: "plum", shortLabel: "Plum", primaryRGB: 0x7A388C, shadingRGB: 0x4E2460,
          previewRGB: 0x7A388C),
      ]
    case .hat, .lapel, .body:
      return [
        CosmeticColorPreset(
          id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0x5B626D),
        CosmeticColorPreset(
          id: "vermilion", shortLabel: "Vermilion", primaryRGB: 0xD93829, shadingRGB: 0x8A2622,
          previewRGB: 0xD93829),
        CosmeticColorPreset(
          id: "cobalt", shortLabel: "Cobalt", primaryRGB: 0x2855C7, shadingRGB: 0x1F3A82,
          previewRGB: 0x2855C7),
      ]
    case .outfit, .legs:
      return [
        CosmeticColorPreset(
          id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0x4A534E),
        CosmeticColorPreset(
          id: "oxblood", shortLabel: "Oxblood", primaryRGB: 0x993440, shadingRGB: 0x62242E,
          previewRGB: 0x993440),
        CosmeticColorPreset(
          id: "prussian", shortLabel: "Prussian", primaryRGB: 0x3A5B82, shadingRGB: 0x253B58,
          previewRGB: 0x3A5B82),
      ]
    case .hair:
      return [
        CosmeticColorPreset(
          id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0xDCD2B6),
        CosmeticColorPreset(
          id: "gold", shortLabel: "Auburn", primaryRGB: 0xB56834, shadingRGB: 0x743D22,
          previewRGB: 0xB56834),
        CosmeticColorPreset(
          id: "slate", shortLabel: "Silver", primaryRGB: 0x8E95A0, shadingRGB: 0x565D68,
          previewRGB: 0x8E95A0),
      ]
    default:  // arms, glasses, silkColor
      return [
        CosmeticColorPreset(
          id: "original", shortLabel: "Original", primaryRGB: nil, previewRGB: 0xB58234),
        CosmeticColorPreset(
          id: "emerald", shortLabel: "Emerald", primaryRGB: 0x2A7D52, shadingRGB: 0x1E523A,
          previewRGB: 0x2A7D52),
        CosmeticColorPreset(
          id: "gold", shortLabel: "Marigold", primaryRGB: 0xD49A2A, shadingRGB: 0x8C5E1C,
          previewRGB: 0xD49A2A),
      ]
    }
  }
}
