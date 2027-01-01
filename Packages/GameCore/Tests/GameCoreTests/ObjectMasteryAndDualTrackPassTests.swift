import Foundation
import GameCore
import Testing

@Suite("Dual-Track 20-Stage Pass, Object Mastery & Parametric Body Builds")
struct ObjectMasteryAndDualTrackPassTests {
  @Test(
    "Free track expires on vaultClosed unless claimed or Pass owned, and reopens on Vault Special purchase"
  )
  func freeTrackExpiryAndVaultSpecialReopen() {
    let season = PassCatalog.season1
    let freeStage3 = CosmeticUnlock.passFreeLevel(seasonId: season.id, level: 3)
    let freeStage1 = CosmeticUnlock.passFreeLevel(seasonId: season.id, level: 1)

    // Season closed: player earned Stage 3 (750 EXP), claimed Stage 1 while active, left Stage 3 unclaimed.
    let closedFree = PassEntitlement(
      seasonId: season.id,
      ownsPass: false,
      earnedPoints: 750,
      claimedFreeLevels: [1],
      offerState: .vaultClosed
    )
    #expect(PassProgressEngine.isOwned(unlock: freeStage1, entitlements: [season.id: closedFree]))
    #expect(!PassProgressEngine.isOwned(unlock: freeStage3, entitlements: [season.id: closedFree]))
    #expect(!PassProgressEngine.canClaim(track: .free, level: 3, entitlement: closedFree))
    #expect(PassProgressEngine.isExpiredFreeStage(level: 3, entitlement: closedFree))
    #expect(!PassProgressEngine.isExpiredFreeStage(level: 1, entitlement: closedFree))
    #expect(PassProgressEngine.claimableRewards(for: closedFree).isEmpty)

    // Vault Special opens: without owning Paid Pass, expired free stage still cannot be claimed.
    var specialUnowned = closedFree
    specialUnowned.offerState = .specialReoffer
    #expect(specialUnowned.offerState.allowsPassPurchase)
    #expect(!PassProgressEngine.canClaim(track: .free, level: 3, entitlement: specialUnowned))
    #expect(PassProgressEngine.isExpiredFreeStage(level: 3, entitlement: specialUnowned))

    // Once player purchases the Pass during Vault Special, all earned Free + Paid stages reopen!
    var specialBought = specialUnowned
    specialBought.ownsPass = true
    #expect(!PassProgressEngine.isExpiredFreeStage(level: 3, entitlement: specialBought))
    #expect(PassProgressEngine.canClaim(track: .free, level: 2, entitlement: specialBought))
    #expect(PassProgressEngine.canClaim(track: .free, level: 3, entitlement: specialBought))
    #expect(PassProgressEngine.canClaim(track: .paid, level: 1, entitlement: specialBought))
    #expect(PassProgressEngine.canClaim(track: .paid, level: 3, entitlement: specialBought))
    #expect(PassProgressEngine.claimableRewards(for: specialBought).count == 5)
  }

  @Test("Legacy PassEntitlement JSON decodes cleanly and omits default fields on encode")
  func passEntitlementBackwardCompatibility() throws {
    let legacyJSON = Data(
      """
      {"seasonId":"2027-s1","ownsPass":true,"ownsCompletion":false,"earnedPoints":1500}
      """.utf8
    )
    let decoded = try JSONDecoder().decode(PassEntitlement.self, from: legacyJSON)
    #expect(decoded.seasonId == "2027-s1")
    #expect(decoded.ownsPass)
    #expect(!decoded.ownsCompletion)
    #expect(decoded.earnedPoints == 1_500)
    #expect(decoded.claimedFreeLevels.isEmpty)
    #expect(decoded.claimedPaidLevels.isEmpty)
    #expect(decoded.offerState == .active)
    #expect(decoded.specialOfferEndsAt == nil)
    #expect(!decoded.dailyBonusClaimedToday)

    // Rich entitlement round-trips cleanly
    let endDate = Date(timeIntervalSince1970: 1_800_000_000)
    let rich = PassEntitlement(
      seasonId: "2027-s1",
      ownsPass: true,
      ownsCompletion: false,
      earnedPoints: 6_400,
      claimedFreeLevels: [1, 5, 10],
      claimedPaidLevels: [1, 2],
      offerState: .specialReoffer,
      specialOfferEndsAt: endDate,
      dailyBonusClaimedToday: true
    )
    let encoded = try JSONEncoder().encode(rich)
    let roundTripped = try JSONDecoder().decode(PassEntitlement.self, from: encoded)
    #expect(roundTripped == rich)
  }

  @Test(
    "ObjectMasteryEngine tiers progress at 0/3/8/15 debates and Stage Curtain Ink unlocks at 10")
  func objectMasteryLadderInvariants() {
    #expect(ObjectMasteryEngine.tier(forDebates: -2) == .proofSheet)
    #expect(ObjectMasteryEngine.tier(forDebates: 0) == .proofSheet)
    #expect(ObjectMasteryEngine.tier(forDebates: 2) == .proofSheet)
    #expect(ObjectMasteryEngine.tier(forDebates: 3) == .secondEdition)
    #expect(ObjectMasteryEngine.tier(forDebates: 7) == .secondEdition)
    #expect(ObjectMasteryEngine.tier(forDebates: 8) == .rotogravure)
    #expect(ObjectMasteryEngine.tier(forDebates: 14) == .rotogravure)
    #expect(ObjectMasteryEngine.tier(forDebates: 15) == .handInkedOriginal)
    #expect(ObjectMasteryEngine.tier(forDebates: 99) == .handInkedOriginal)

    // Artist presets 0/1/2 + Custom Ink gating
    #expect(ObjectMasteryEngine.isPresetUnlocked(presetIndex: 0, debates: 0))
    #expect(!ObjectMasteryEngine.isPresetUnlocked(presetIndex: 1, debates: 2))
    #expect(ObjectMasteryEngine.isPresetUnlocked(presetIndex: 1, debates: 3))
    #expect(!ObjectMasteryEngine.isPresetUnlocked(presetIndex: 2, debates: 7))
    #expect(ObjectMasteryEngine.isPresetUnlocked(presetIndex: 2, debates: 8))
    #expect(!ObjectMasteryEngine.isCustomInkUnlocked(debates: 14))
    #expect(ObjectMasteryEngine.isCustomInkUnlocked(debates: 15))

    // Stage Curtain Ink unlocks at 10 debates on that stage
    #expect(!ObjectMasteryEngine.isStageCurtainInkUnlocked(debates: 9))
    #expect(ObjectMasteryEngine.isStageCurtainInkUnlocked(debates: 10))

    // Equipped keys omit "none" slots and include stage theme
    let keys = ObjectMasteryEngine.equippedKeys(
      look: .boarMagnate, stageLook: .standardBroadsheet)
    #expect(keys.contains("head:boar"))
    #expect(keys.contains("outfit:morning_coat"))
    #expect(keys.contains("stage:standard_broadsheet"))
    #expect(!keys.contains("hair:none"))
    #expect(!keys.contains("lapel:none"))

    // Authoritative unmasteredInkReasons enforcement across wearables & custom curtain ink
    var customLook = CandidateLook.boarMagnate
    customLook.setTintRGB(0x2855C7, for: .head)
    var customStage = StageLook.standardBroadsheet
    customStage.curtainColor = 0x6A1624

    let unmastered = ObjectMasteryEngine.unmasteredInkReasons(
      look: customLook, stageLook: customStage, mastery: [:])
    #expect(unmastered["head.ink"] == "boar")
    #expect(unmastered["stage.curtainColor"] == StageCatalog.standardBroadsheetId)

    // Preset #1 (Second Edition) unlocks at 3 debates, Preset #2 (Rotogravure) at 8, Custom at 15
    let headPresets = CosmeticCatalog.defaultPalettes(for: .head, itemId: "boar")
    if headPresets.count >= 3 {
      var preset1Look = CandidateLook.boarMagnate
      preset1Look.setTintRGB(headPresets[1].primaryRGB, for: .head)
      preset1Look.setShadingTintRGB(headPresets[1].shadingRGB, for: .head)
      #expect(
        !ObjectMasteryEngine.unmasteredInkReasons(
          look: preset1Look, stageLook: .standardBroadsheet, mastery: ["head:boar": 2]
        ).isEmpty)
      #expect(
        ObjectMasteryEngine.unmasteredInkReasons(
          look: preset1Look, stageLook: .standardBroadsheet, mastery: ["head:boar": 3]
        ).isEmpty)
    }

    // Native signature drape baked into Parlor Emerald Speakeasy does not require extra mastery
    #expect(
      ObjectMasteryEngine.isStageCurtainInkMastered(
        stageLook: .parlorEmeraldSpeakeasy, mastery: [:]))

    // Once mastered (15 head / 10 stage), custom ink + custom curtain pass cleanly
    #expect(
      ObjectMasteryEngine.unmasteredInkReasons(
        look: customLook,
        stageLook: customStage,
        mastery: ["head:boar": 15, "stage:standard_broadsheet": 10]
      ).isEmpty)

    // Forward-compatible decode: unknown future offerState degrades fail-safe to .vaultClosed
    let futureOfferJSON = Data(
      #"{"seasonId":"2027-s1","ownsPass":false,"earnedPoints":0,"offerState":"future_flash_sale"}"#
        .utf8)
    let decodedFuture = try? JSONDecoder().decode(PassEntitlement.self, from: futureOfferJSON)
    #expect(decodedFuture?.offerState == .vaultClosed)

    // All 8 free Archetype Presets (including horseAristocrat) and 50 seeds of unhingedRandom
    // MUST pass ObjectMasteryEngine.unmasteredInkReasons at 0 debates so free buttons never save
    // looks that the server rejects!
    for preset in CandidateLook.archetypePresets {
      let reasons = ObjectMasteryEngine.unmasteredInkReasons(
        look: preset.look, stageLook: .standardBroadsheet, mastery: [:]
      )
      #expect(reasons.isEmpty, "Preset \(preset.id) must have 0 unmastered inks: \(reasons)")
    }
    var rng = SeededRandomNumberGenerator(seed: 2027)
    for idx in 0..<50 {
      let randomLook = CandidateLook.unhingedRandom(entitlements: [:], mastery: [:], using: &rng)
      let reasons = ObjectMasteryEngine.unmasteredInkReasons(
        look: randomLook, stageLook: .standardBroadsheet, mastery: [:]
      )
      #expect(reasons.isEmpty, "Unhinged Random #\(idx) had unmastered inks at 0D: \(reasons)")
    }
  }

  @Test("Parametric Body Builds validate cleanly and preserve wire backward compatibility")
  func bodyBuildsAndPromotedWave2Items() throws {
    #expect(CandidateBodyBuild.allCases.map(\.rawValue) == ["lanky", "classic", "stout"])

    // Classic bodyBuild omits key from encoded JSON to keep legacy golden payloads byte-identical.
    let classicJSON = String(
      decoding: try JSONEncoder().encode(CandidateLook.boarMagnate), as: UTF8.self)
    #expect(!classicJSON.contains("bodyBuild"))

    // Non-classic bodyBuild serializes and round-trips cleanly.
    var stoutLook = CandidateLook.bearIndustrialist
    #expect(stoutLook.bodyBuild == "stout")
    #expect(stoutLook.isValid)
    let stoutData = try JSONEncoder().encode(stoutLook)
    #expect(String(decoding: stoutData, as: UTF8.self).contains("\"bodyBuild\":\"stout\""))
    #expect(try JSONDecoder().decode(CandidateLook.self, from: stoutData) == stoutLook)

    // Unknown bodyBuild is flagged honestly in validationIssues while resolving safely to "classic".
    stoutLook.bodyBuild = "colossal"
    #expect(!stoutLook.isValid)
    #expect(stoutLook.validationIssues["bodyBuild"] == "colossal")
    #expect(stoutLook.resolvedBodyBuildForRendering == "classic")

    // Promoted Free Base white_gloves + all 14 Wave 2B/2C items + 4 new 15-bone emotes exist!
    #expect(CosmeticCatalog.item(slot: .arms, id: "white_gloves")?.unlock.isFreeBase == true)
    let wave2Pairs: [(CandidatePartSlot, String)] = [
      (.nose, "pinocchio_nose"),
      (.arms, "accordion_boxing_arm"),
      (.legs, "circus_stilts"),
      (.legs, "pogo_spring_legs"),
      (.legs, "penny_farthing_legs"),
      (.outfit, "sandwich_board"),
      (.outfit, "pork_barrel"),
      (.outfit, "bank_vault_chest"),
      (.hat, "ransom_bowler"),
      (.hat, "cuckoo_stovepipe"),
      (.hat, "marionette_crossbar"),
      (.glasses, "chain_monocle"),
      (.glasses, "hypno_specs"),
      (.lapel, "flip_flop_pinwheel"),
    ]
    for (slot, id) in wave2Pairs {
      let item = CosmeticCatalog.item(slot: slot, id: id)
      #expect(item != nil, "Missing promoted Wave 2 item \(slot.rawValue).\(id)")
      #expect(item?.supportsCustomColor == true)
    }

    let newEmotes: [(CandidateEmoteSlot, String)] = [
      (.celebration, "champagne_pop"),
      (.reaction, "monocle_shatter"),
      (.dance, "filibuster_rant"),
      (.dance, "ballot_stuff_shuffle"),
    ]
    for (slot, id) in newEmotes {
      #expect(
        CosmeticCatalog.emote(slot: slot, id: id) != nil,
        "Missing promoted emote \(slot.rawValue).\(id)")
    }
  }
}
