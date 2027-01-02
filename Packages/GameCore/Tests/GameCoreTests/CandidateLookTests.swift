import Foundation
import GameCore
import Testing

@Suite("CandidateLook, CosmeticCatalog, TintGamut & PassProgress")
struct CandidateLookTests {
  @Test("All 14 live wearable/silk slots and 3 emote slots expose unique allowed values")
  func canonicalPartsAndEmotes() {
    #expect(CandidatePartSlot.allCases.count == 14)
    #expect(CandidatePartSlot.wearableSlots.count == 13)
    #expect(CandidatePartSlot.faceSlots.count == 8)
    #expect(CandidatePartSlot.bodySlots.count == 5)
    #expect(CandidateEmoteSlot.allCases == [.celebration, .reaction, .dance])
    #expect(
      AccessoryPalette.allCases.map(\.rawValue)
        == ["vermilion", "gold", "cobalt", "emerald", "plum", "ivory"]
    )
    #expect(CandidateLook.silkColors == AccessoryPalette.allCases.map(\.rawValue))

    for slot in CandidatePartSlot.allCases {
      let allowed = CandidateLook.allowedValues(for: slot)
      #expect(!allowed.isEmpty)
      #expect(Set(allowed).count == allowed.count)
    }
    for emoteSlot in CandidateEmoteSlot.allCases {
      let allowed = CandidateLook.allowedValues(for: emoteSlot)
      #expect(!allowed.isEmpty)
      #expect(Set(allowed).count == allowed.count)
      #expect(allowed.contains(emoteSlot.defaultEmoteId))
    }
  }

  @Test("Every non-'none' wearable item (except archival eyes) supports custom color by default")
  func customColorDefaultOnAllElements() {
    for item in CosmeticCatalog.allItems where item.id != "none" && item.slot != .eyes {
      #expect(
        item.supportsCustomColor,
        "Expected \(item.slot.rawValue).\(item.id) to support custom color")
    }
  }

  @Test("All 4 base presets are distinct, valid, and 100% free base")
  func presets() {
    let presets: [CandidateLook] = [
      .boarMagnate,
      .vultureSenator,
      .octopusDiva,
      .elephantPomp,
    ]
    #expect(Set(presets).count == 4)
    for preset in presets {
      #expect(preset.isValid)
      #expect(preset.unknownParts.isEmpty)
      #expect(preset.unknownEmotes.isEmpty)
      #expect(preset.disallowedColors.isEmpty)
      #expect(preset.lockedPassCount() == 0)
    }
  }

  @Test("Unhinged cross-species mix + per-slot custom colors + Pass #1 emotes validate cleanly")
  func unhingedMixWithColorsAndEmotes() {
    let unhinged = CandidateLook(
      head: "boar",
      arms: "tentacles",
      legs: "talons",
      body: "velvet_bow",
      outfit: "velvet_cape",
      hair: "powdered_wig",
      hat: "gilded_fez",
      glasses: "cat_eye",
      lapel: "gilded_gavel",
      silkColor: AccessoryPalette.emerald.rawValue,
      slotColors: [
        .head: 0x2855C7,
        .outfit: 0x993440,
        .arms: 0x96B82E,
        .hat: 0xCF387A,
      ],
      celebration: "grand_encore",
      reaction: "dramatic_faint",
      dance: "charleston"
    )
    #expect(unhinged.isValid)
    #expect(unhinged.hasAnyCustomColor)
    #expect(unhinged.tintRGB(for: .head) == 0x2855C7)
    #expect(unhinged.tintRGB(for: .legs) == nil)
    #expect(
      Set(unhinged.lockedPassItems.map(\.id))
        == ["velvet_bow", "powdered_wig", "gilded_fez", "cat_eye", "gilded_gavel"]
    )
    #expect(
      Set(unhinged.lockedPassEmotes.map(\.id))
        == ["grand_encore", "dramatic_faint", "charleston"]
    )
    #expect(unhinged.lockedPassCount() == 8)
  }

  @Test(
    "JSON Codable round-trips open parts, colors, emotes, unknown future keys, and legacy flat payloads"
  )
  func forwardCompatibleCodable() throws {
    var rich = CandidateLook.boarMagnate
    rich.setTintRGB(0x2855C7, for: .head)
    rich.setTintRGB(0x96B82E, for: .arms)
    rich.dance = "charleston"
    rich.parts["footwear"] = CandidatePartSelection(
      item: "tap_shoes", colors: ["primary": 0xD93829])
    rich.emotes["taunt"] = "monocle_wink"

    let encoded = try JSONEncoder().encode(rich)
    let decoded = try JSONDecoder().decode(CandidateLook.self, from: encoded)
    #expect(decoded == rich)
    #expect(decoded.parts["footwear"]?.item == "tap_shoes")
    #expect(decoded.emotes["taunt"] == "monocle_wink")

    // Legacy flat JSON payload decodes cleanly without failing on missing emotes or newer fields.
    let legacyJSON = Data(
      """
      {"head":"octopus","arms":"tentacles","legs":"coils","outfit":"opera_tux","silkColor":"plum"}
      """.utf8
    )
    let migrated = try JSONDecoder().decode(CandidateLook.self, from: legacyJSON)
    #expect(migrated.head == "octopus")
    #expect(migrated.arms == "tentacles")
    #expect(migrated.legs == "coils")
    #expect(migrated.outfit == "opera_tux")
    #expect(migrated.hat == "none")
    #expect(migrated.celebration == "classic_bow")
    #expect(migrated.dance == "gentle_sway")
    #expect(migrated.isValid)
  }

  @Test(
    "unknownParts, unknownEmotes, and disallowedColors report issues honestly without silent mutation"
  )
  func honestValidationAndPerSlotFallback() {
    var look = CandidateLook.boarMagnate
    look.head = "kraken"
    look.dance = "moonwalk"
    look.setTintRGB(0x000000, for: .outfit)  // pitch black erased outlines -> rejected!
    look.setTintRGB(0x00FF00, for: .hat)  // raw neon green -> rejected!

    #expect(look.unknownParts == [.head: "kraken"])
    #expect(look.unknownEmotes == [.dance: "moonwalk"])
    #expect(look.disallowedColors == [.outfit: 0x000000, .hat: 0x00FF00])
    #expect(!look.isValid)
    #expect(look.validationIssues["head"] == "kraken")
    #expect(look.validationIssues["dance"] == "moonwalk")
    #expect(look.validationIssues["outfit.color"] == "#000000")
    #expect(look.validationIssues["hat.color"] == "#00FF00")

    // Per-slot rendering fallback keeps valid slots intact while safely replacing only the unknown slot.
    #expect(look.resolvedItemForRendering(slot: .head) == "boar")
    #expect(look.resolvedItemForRendering(slot: .outfit) == "morning_coat")
    #expect(look.resolvedEmoteForRendering(slot: .dance) == "gentle_sway")
  }

  @Test(
    "TintGamut accepts all curated swatches unchanged, rejects pitch black/neon, and clamps deterministically"
  )
  func tintGamutInvariants() {
    for swatch in CandidateColorSwatch.curatedSwatches {
      #expect(TintGamut.isAllowed(swatch.rgb), "Curated swatch \(swatch.id) must be allowed")
      #expect(TintGamut.clamp(swatch.rgb) == swatch.rgb)
    }
    for silk in AccessoryPalette.allCases {
      #expect(TintGamut.isAllowed(silk.rgb), "AccessoryPalette \(silk.rawValue) must be allowed")
      #expect(TintGamut.clamp(silk.rgb) == silk.rgb)
    }

    // Disallowed extremes
    for bad in [
      -1, 0x100_0000, 0x000000, 0x0A0A0A, 0xFFFFFF, 0xFAFAFA, 0x00FF00, 0xFF00FF, 0x00FFFF,
    ] {
      #expect(!TintGamut.isAllowed(bad), "Expected \(bad) to be rejected by TintGamut")
    }

    // Dense 3D cube sweep (every 8th step across R, G, B + all 8 cube corners)
    let samples = Array(stride(from: 0, through: 255, by: 8)) + [255]
    for r in samples {
      for g in samples {
        for b in samples {
          let rgb = TintGamut.pack(r: r, g: g, b: b)
          let clamped = TintGamut.clamp(rgb)
          #expect(TintGamut.isAllowed(clamped))
          #expect(TintGamut.clamp(clamped) == clamped)
        }
      }
    }

    // Hue/Saturation/Lightness mixer always outputs allowed colors
    for h in stride(from: 0, to: 360, by: 15) {
      for s in [0, 35, 70, 100] {
        for l in [0, 25, 50, 75, 100] {
          let rgb = TintGamut.clampedRGB(hueDegrees: h, saturationPercent: s, lightnessPercent: l)
          #expect(TintGamut.isAllowed(rgb))
        }
      }
    }
  }

  @Test(
    "Season 1 Pass has 20 dual-track stages (20,000 EXP), Instant Package, explicit claiming, and $9.99 Completion"
  )
  func passCatalogAndDerivedOwnership() {
    let season = PassCatalog.season1
    #expect(season.id == "2027-s1")
    #expect(season.maxLevel == 20)
    #expect(season.passPriceDisplay == "$2.99")
    #expect(season.completionPriceDisplay == "$9.99")
    #expect(season.capstonePoints == 20_000)
    #expect(season.basePointsPerMatch == 50)
    #expect(season.passPointsPerMatch == 100)

    // Strictly increasing thresholds
    for i in 1..<season.levelThresholds.count {
      #expect(season.levelThresholds[i] > season.levelThresholds[i - 1])
    }

    // Every stage 1...20 has at least one Free reward AND at least one Paid reward across
    // wearables, emotes, and stage unlocks!
    let allSeasonUnlocks: [CosmeticUnlock] =
      CosmeticCatalog.allItems.map(\.unlock)
      + CosmeticCatalog.allEmotes.map(\.unlock)
      + StageCatalog.allThemes.map(\.unlock)
      + StageCatalog.allPodiums.map(\.unlock)
      + StageCatalog.allLighting.map(\.unlock)
      + StageCatalog.allSignStyles.map(\.unlock)
      + StageCatalog.allChromes.map(\.unlock)
      + StageCatalog.allPinwheels.map(\.unlock)

    for stage in 1...season.maxLevel {
      let hasFree = allSeasonUnlocks.contains { unlock in
        unlock.seasonId == season.id
          && unlock.kind == CosmeticUnlock.Kind.passFreeLevel
          && unlock.level == stage
      }
      let hasPaid = allSeasonUnlocks.contains { unlock in
        let isPaid =
          unlock.kind == CosmeticUnlock.Kind.passPaidLevel
          || unlock.kind == CosmeticUnlock.Kind.passLevel
        return unlock.seasonId == season.id && isPaid && unlock.level == stage
      }
      #expect(hasFree, "Season 1 Stage \(stage) must include at least one Free Track reward")
      #expect(hasPaid, "Season 1 Stage \(stage) must include at least one Paid Track reward")
    }

    // Instant Opening Night Package includes wearables + an instant reaction emote
    let s1InstantWearables = CosmeticCatalog.allItems.filter {
      $0.unlock == .passInstant(seasonId: season.id)
    }
    let s1InstantEmotes = CosmeticCatalog.allEmotes.filter {
      $0.unlock == .passInstant(seasonId: season.id)
    }
    #expect(Set(s1InstantWearables.map(\.id)) == ["gilded_fez", "cat_eye"])
    #expect(Set(s1InstantEmotes.map(\.id)) == ["dramatic_faint"])

    // Points rules: losses == wins, quits == 0, bots == 0, 2x only for Pass holders,
    // plus Morning Edition daily bonus & Double Down / REALPOLITIK series bonuses.
    #expect(PassProgressEngine.pointsAwarded(for: .completedHumanMatch, ownsPass: false) == 50)
    #expect(PassProgressEngine.pointsAwarded(for: .completedHumanMatch, ownsPass: true) == 100)
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .completedHumanMatch, ownsPass: false, isDailyFirstMatch: true) == 100)
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .completedHumanMatch, ownsPass: true, isDailyFirstMatch: true) == 200)
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .completedHumanMatch, ownsPass: true, isDailyFirstMatch: false, seriesGame: 2) == 150)
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .completedHumanMatch, ownsPass: true, isDailyFirstMatch: true, seriesGame: 3) == 300)
    #expect(
      PassProgressEngine.pointsAwarded(for: .opponentForfeitedAfterOpening, ownsPass: true) == 100)
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .selfForfeitedOrAbandoned, ownsPass: true, isDailyFirstMatch: true, seriesGame: 3) == 0
    )
    #expect(
      PassProgressEngine.pointsAwarded(
        for: .botPractice, ownsPass: true, isDailyFirstMatch: true, seriesGame: 3) == 0)

    // Derived ownership across free -> explicit claim -> pass -> 20k grind -> $9.99 completion
    let instantUnlock = CosmeticUnlock.passInstant(seasonId: season.id)
    let freeStage1Unlock = CosmeticUnlock.passFreeLevel(seasonId: season.id, level: 1)
    let paidStage1Unlock = CosmeticUnlock.passPaidLevel(seasonId: season.id, level: 1)
    let paidCapstoneUnlock = CosmeticUnlock.passPaidLevel(seasonId: season.id, level: 20)

    let freeEntitlement: [String: PassEntitlement] = [:]
    #expect(!PassProgressEngine.isOwned(unlock: instantUnlock, entitlements: freeEntitlement))
    #expect(!PassProgressEngine.isOwned(unlock: freeStage1Unlock, entitlements: freeEntitlement))
    #expect(!PassProgressEngine.canOfferCompletion(for: season.id, entitlements: freeEntitlement))

    // Earning 200 EXP makes Free Stage 1 claimable, not auto-owned until claimed.
    let earnedFreeUnclaimed = [
      season.id: PassEntitlement(seasonId: season.id, ownsPass: false, earnedPoints: 200)
    ]
    #expect(
      PassProgressEngine.canClaim(
        track: .free, level: 1, entitlement: earnedFreeUnclaimed[season.id]!))
    #expect(
      !PassProgressEngine.canClaim(
        track: .paid, level: 1, entitlement: earnedFreeUnclaimed[season.id]!))
    #expect(
      !PassProgressEngine.isOwned(unlock: freeStage1Unlock, entitlements: earnedFreeUnclaimed))

    let claimedFreeStage1 = [
      season.id: PassEntitlement(
        seasonId: season.id, ownsPass: false, earnedPoints: 200, claimedFreeLevels: [1]
      )
    ]
    #expect(PassProgressEngine.isOwned(unlock: freeStage1Unlock, entitlements: claimedFreeStage1))
    #expect(
      !PassProgressEngine.canClaim(
        track: .free, level: 1, entitlement: claimedFreeStage1[season.id]!))

    let justBoughtPass = [
      season.id: PassEntitlement(seasonId: season.id, ownsPass: true, earnedPoints: 0)
    ]
    #expect(PassProgressEngine.isOwned(unlock: instantUnlock, entitlements: justBoughtPass))
    #expect(!PassProgressEngine.isOwned(unlock: paidStage1Unlock, entitlements: justBoughtPass))
    #expect(!PassProgressEngine.isOwned(unlock: paidCapstoneUnlock, entitlements: justBoughtPass))
    #expect(PassProgressEngine.canOfferCompletion(for: season.id, entitlements: justBoughtPass))

    let claimedCapstone = [
      season.id: PassEntitlement(
        seasonId: season.id, ownsPass: true, earnedPoints: 20_000,
        claimedFreeLevels: Set(1...20), claimedPaidLevels: Set(1...20)
      )
    ]
    #expect(PassProgressEngine.isOwned(unlock: paidCapstoneUnlock, entitlements: claimedCapstone))
    #expect(!PassProgressEngine.canOfferCompletion(for: season.id, entitlements: claimedCapstone))

    let boughtCompletion = [
      season.id: PassEntitlement(
        seasonId: season.id, ownsPass: true, ownsCompletion: true, earnedPoints: 500
      )
    ]
    #expect(PassProgressEngine.isOwned(unlock: paidCapstoneUnlock, entitlements: boughtCompletion))
    #expect(PassProgressEngine.isOwned(unlock: freeStage1Unlock, entitlements: boughtCompletion))
    #expect(!PassProgressEngine.canOfferCompletion(for: season.id, entitlements: boughtCompletion))
  }

  @Test("sanitizedToKnownSlots strips unknown extra keys while preserving silkColor and slot tints")
  func sanitizedToKnownSlotsPreservesSilkColorAndTints() {
    var parts = CandidateLook.octopusDiva.parts
    parts["future_footwear"] = CandidatePartSelection(item: "moon_boots")
    var emotes = CandidateLook.octopusDiva.emotes
    emotes["future_taunt"] = "golf_clap"
    var dirty = CandidateLook(
      parts: parts,
      emotes: emotes,
      silkColor: AccessoryPalette.plum.rawValue
    )
    dirty.setTintRGB(0x2F855A, for: .head)

    let cleaned = dirty.sanitizedToKnownSlots()
    #expect(cleaned.silkColor == AccessoryPalette.plum.rawValue)
    #expect(cleaned.tintRGB(for: .head) == 0x2F855A)
    #expect(cleaned.parts["future_footwear"] == nil)
    #expect(cleaned.emotes["future_taunt"] == nil)
    #expect(cleaned.head == "octopus")
    #expect(cleaned.hat == "opera_plume")
  }

  @Test(
    "Hand-inked surreal headwear, watch fob lapel, and Looney emotes validate with Pass ownership")
  func surrealCosmeticsAndLooneyEmotesCatalog() {
    var look = CandidateLook.boarMagnate
    look.hat = "surreal_birdcage"
    look.lapel = "brass_monocle_fob"
    look.celebration = "victorious_cakewalk"
    look.reaction = "steam_kettle"
    look.setTintRGB(0x7A388C, for: .hat)
    #expect(look.isValid)
    #expect(
      Set(look.lockedPassItems.map(\.id)) == ["surreal_birdcage", "brass_monocle_fob"]
    )
    #expect(
      Set(look.lockedPassEmotes.map(\.id)) == ["victorious_cakewalk", "steam_kettle"]
    )

    look.hat = "jazz_cloche"
    look.celebration = "vaudeville_cane_bow"
    look.dance = "cape_flourish_waltz"
    #expect(look.isValid)
    #expect(
      Set(look.lockedPassEmotes.map(\.id))
        == ["vaudeville_cane_bow", "steam_kettle", "cape_flourish_waltz"]
    )
    #expect(CosmeticCatalog.item(slot: .hat, id: "jazz_cloche")?.supportsCustomColor == true)
    #expect(CosmeticCatalog.item(slot: .hat, id: "surreal_birdcage")?.supportsCustomColor == true)
    #expect(
      CosmeticCatalog.item(slot: .lapel, id: "brass_monocle_fob")?.supportsCustomColor == true
    )
  }

  @Test(
    "Presidential & 1920s Election wearables and Inaugural Salute validate with custom colors and Pass levels"
  )
  func electionCosmeticsAndInauguralSaluteCatalog() {
    var look = CandidateLook.elephantPomp
    look.hat = "press_fedora"
    look.lapel = "presidential_sash"
    look.celebration = "inaugural_salute"
    look.setTintRGB(0x2855C7, for: .hat)
    look.setTintRGB(0x7A388C, for: .lapel)
    #expect(look.isValid)
    #expect(Set(look.lockedPassItems.map(\.id)) == ["press_fedora", "presidential_sash"])
    #expect(Set(look.lockedPassEmotes.map(\.id)) == ["inaugural_salute"])

    look.hat = "filibuster_laurel"
    look.setTintRGB(0x2F855A, for: .hat)
    #expect(look.isValid)
    #expect(Set(look.lockedPassItems.map(\.id)) == ["filibuster_laurel", "presidential_sash"])
    #expect(CosmeticCatalog.item(slot: .hat, id: "press_fedora")?.supportsCustomColor == true)
    #expect(CosmeticCatalog.item(slot: .hat, id: "filibuster_laurel")?.supportsCustomColor == true)
    #expect(CosmeticCatalog.item(slot: .hat, id: "filibuster_laurel")?.unlock.isCapstone == true)
    #expect(
      CosmeticCatalog.item(slot: .lapel, id: "presidential_sash")?.supportsCustomColor == true
    )
  }

  @Test(
    "Modular 5-socket head slots, 8 archetype presets, 3 artist defaults, shading & Full Beak validate cleanly"
  )
  func modularHeadAndDefaultPalettes() throws {
    #expect(CandidateLook.archetypePresets.count == 8)
    for preset in CandidateLook.archetypePresets {
      #expect(preset.look.isValid, "Preset \(preset.id) must be valid")
      #expect(preset.look.lockedPassCount() == 0, "Preset \(preset.id) must be 100% free base")
    }

    // Classic looks inherit species-matched sub-features without inflating legacy serialized parts keys!
    #expect(CandidateLook.boarMagnate.parts.count == 9)
    #expect(CandidateLook.boarMagnate.ears == "boar_ears")
    #expect(CandidateLook.boarMagnate.eyes == "tammany_schemer")
    #expect(CandidateLook.boarMagnate.nose == "boar_snout")
    #expect(CandidateLook.boarMagnate.mouth == "boar_tusks")

    #expect(CandidateLook.vultureSenator.nose == "vulture_beak")
    #expect(CosmeticCatalog.isFullBeak(noseId: CandidateLook.vultureSenator.nose))
    #expect(!CosmeticCatalog.isFullBeak(noseId: CandidateLook.octopusDiva.nose))
    #expect(CandidateLook.octopusDiva.nose == "octopus_snub")
    #expect(CandidateLook.octopusDiva.mouth == "octopus_tentacles")

    // Unhinged cross-species modular head + custom base & shading round-trips cleanly
    var unhinged = CandidateLook.humanMayor
    unhinged.ears = "bear_ears"
    unhinged.eyes = "unhinged_dada"
    unhinged.nose = "elephant_trunk"
    unhinged.mouth = "donkey_buck"
    unhinged.setTintRGB(0x2855C7, for: .head)
    unhinged.setShadingTintRGB(0xCF387A, for: .head)
    #expect(unhinged.isValid)
    #expect(unhinged.shadingTintRGB(for: .head) == 0xCF387A)

    let data = try JSONEncoder().encode(unhinged)
    let roundTripped = try JSONDecoder().decode(CandidateLook.self, from: data)
    #expect(roundTripped == unhinged)

    // Every single curated default palette across every wearable item stays strictly inside TintGamut
    for item in CosmeticCatalog.allItems where item.supportsCustomColor {
      let palettes = CosmeticCatalog.defaultPalettes(for: item.slot, itemId: item.id)
      #expect(
        palettes.count == 3, "Expected 3 artist defaults for \(item.slot.rawValue).\(item.id)")
      for p in palettes {
        if let primary = p.primaryRGB {
          #expect(TintGamut.isAllowed(primary), "Invalid default primary for \(item.id).\(p.id)")
          #expect(TintGamut.isAllowed(TintGamut.harmonizedShadingRGB(forBaseRGB: primary)))
        }
        if let shade = p.shadingRGB {
          #expect(TintGamut.isAllowed(shade), "Invalid default shading for \(item.id).\(p.id)")
        }
      }
    }

    // Seeded Unhinged Randomize always produces valid, 100%-owned free looks
    var rng = SeededRandomNumberGenerator(seed: 1924)
    for _ in 0..<24 {
      let chaotic = CandidateLook.unhingedRandom(using: &rng)
      #expect(chaotic.isValid)
      #expect(chaotic.lockedPassCount() == 0)
      if chaotic.nose == "none" {
        #expect(chaotic.tintRGB(for: .nose) == nil)
      }
    }
  }

  @Test(
    "Build 5 None options for neckwear (body), ears, and nose validate, stay free, and skip mastery"
  )
  func build5NoneOptionsForNeckwearEarsAndNose() throws {
    for slot: CandidatePartSlot in [.body, .ears, .nose, .hair, .hat, .glasses, .lapel] {
      let items = CosmeticCatalog.items(for: slot)
      let noneItem = try #require(
        items.first, "Expected items for \(slot.rawValue)"
      )
      #expect(noneItem.id == "none", "Expected None first in \(slot.rawValue)")
      #expect(noneItem.unlock.isFreeBase)
      #expect(!noneItem.supportsCustomColor)
    }

    var minimalist = CandidateLook.octopusDiva
    minimalist.body = "none"
    minimalist.ears = "none"
    minimalist.nose = "none"
    minimalist.hair = "none"
    minimalist.hat = "none"
    minimalist.glasses = "none"
    minimalist.lapel = "none"
    #expect(minimalist.isValid)
    #expect(minimalist.validationIssues.isEmpty)
    #expect(minimalist.lockedPassCount() == 0)
    #expect(!CosmeticCatalog.isFullBeak(noseId: minimalist.nose))

    let masteryKeys = ObjectMasteryEngine.equippedKeys(
      look: minimalist, stageLook: .standardBroadsheet)
    #expect(!masteryKeys.contains(ObjectMasteryEngine.wearableKey(slot: .body, itemId: "none")))
    #expect(!masteryKeys.contains(ObjectMasteryEngine.wearableKey(slot: .ears, itemId: "none")))
    #expect(!masteryKeys.contains(ObjectMasteryEngine.wearableKey(slot: .nose, itemId: "none")))

    let encoded = try JSONEncoder().encode(minimalist)
    let decoded = try JSONDecoder().decode(CandidateLook.self, from: encoded)
    #expect(decoded == minimalist)
  }
}
