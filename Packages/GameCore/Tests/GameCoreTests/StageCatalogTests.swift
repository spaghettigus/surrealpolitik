import Foundation
import GameCore
import Testing

@Suite("StageCatalog, 5-Slot StageLook & UI/UX Theme Unlocks")
struct StageCatalogTests {
  @Test(
    "Standard Broadsheet is free forever and Midnight Grand Opera / Parlor Emerald map across 20-stage Dual-Track Pass"
  )
  func catalogUnlocks() {
    #expect(StageLook.standardBroadsheet.isValid)
    #expect(StageLook.standardBroadsheet.lockedCount == 0)

    #expect(StageLook.midnightGrandOpera.isValid)
    #expect(StageLook.midnightGrandOpera.lockedCount == 6)

    #expect(StageLook.parlorEmeraldSpeakeasy.isValid)
    #expect(StageLook.parlorEmeraldSpeakeasy.lockedCount == 6)

    // Stage 10 Free unlocks Gilded Parchment chrome once claimed; Antique Brass pinwheel stays
    // locked until Stage 15 Free is claimed!
    let freeStage10Claimed = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: false, earnedPoints: 6_400,
        claimedFreeLevels: Set(1...10)
      )
    ]
    let parchmentMix = StageLook(
      themeId: StageCatalog.standardBroadsheetId,
      podiumId: StageCatalog.broadsheetLecternId,
      lightingId: StageCatalog.parlorDaylightId,
      chromeId: StageCatalog.parchmentGildedChromeId,
      pinwheelId: StageCatalog.brassFiligreePinwheelId
    )
    #expect(parchmentMix.lockedStageUnlocks(entitlements: freeStage10Claimed).count == 1)

    // Stage 15 Paid unlocks Grand Opera Podium once claimed; Theme, Footlights, Velvet Chrome &
    // Opera Pinwheel unlock at Stage 20 Paid!
    let paidStage15Claimed = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 12_600,
        claimedFreeLevels: Set(1...15), claimedPaidLevels: Set(1...15)
      )
    ]
    #expect(
      StageLook.midnightGrandOpera.lockedStageUnlocks(entitlements: paidStage15Claimed).count == 4)

    // Stage 20 Paid claimed unlocks every Midnight Grand Opera part!
    let paidStage20Claimed = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 20_000,
        claimedFreeLevels: Set(1...20), claimedPaidLevels: Set(1...20)
      )
    ]
    #expect(
      StageLook.midnightGrandOpera.lockedStageUnlocks(entitlements: paidStage20Claimed).isEmpty)

    // Exact Parlor Emerald Speakeasy dependency proof: Stage 4 Paid sign + Stage 5 Paid set +
    // Stage 10 Free chrome + Stage 15 Free pinwheel. Dropping ANY single stage breaks ownership!
    let exactSpeakeasy = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 12_600,
        claimedFreeLevels: [10, 15], claimedPaidLevels: [4, 5]
      )
    ]
    #expect(
      StageLook.parlorEmeraldSpeakeasy.lockedStageUnlocks(entitlements: exactSpeakeasy).isEmpty)

    let missingStage15Free = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 12_600,
        claimedFreeLevels: [10], claimedPaidLevels: [4, 5]
      )
    ]
    #expect(
      StageLook.parlorEmeraldSpeakeasy.lockedStageUnlocks(entitlements: missingStage15Free).count
        == 1
    )
  }

  @Test(
    "TintGamut curtain gamut guarantees WCAG AAA (>= 7.0:1) contrast for all curated and clamped RGBs"
  )
  func curtainGamutGuaranteesWCAGAAA() {
    // Every curated curtain swatch is strictly allowed and >= 7.0:1 AAA (in fact >= 9.0:1)
    #expect(CandidateColorSwatch.curatedCurtainSwatches.count == 12)
    for swatch in CandidateColorSwatch.curatedCurtainSwatches {
      #expect(
        TintGamut.isAllowedCurtainRGB(swatch.rgb),
        "Curated swatch \(swatch.id) must pass curtain gamut")
      #expect(TintGamut.clampCurtainRGB(swatch.rgb) == swatch.rgb)
      let ink = TintGamut.curtainContrastingInkRGB(for: swatch.rgb)
      let contrast = TintGamut.wcagContrastMilli(fg: ink, bg: swatch.rgb)
      #expect(contrast >= 7_000, "Curated swatch \(swatch.id) contrast \(contrast) < 7000")
    }

    // Extremes, mid-gray dead zone, and saturated neons all clamp deterministically into AAA (>= 7.0:1)
    let probes: [Int] = [
      0x000000, 0x050505, 0xFFFFFF, 0xFAFAFA, 0x808080, 0x777777, 0x999999,
      0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF, 0xFF7700,
      0x5588AA, 0xAA6644, 0x66AA55, 0x9955CC, 0xCC4466, 0x337766,
    ]
    for raw in probes {
      let clamped = TintGamut.clampCurtainRGB(raw)
      #expect(
        TintGamut.isAllowedCurtainRGB(clamped),
        "Clamped \(TintGamut.hexString(for: clamped)) from \(TintGamut.hexString(for: raw)) must be allowed"
      )
      #expect(TintGamut.clampCurtainRGB(clamped) == clamped, "Clamp must be idempotent")
      let ink = TintGamut.curtainContrastingInkRGB(for: clamped)
      let contrast = TintGamut.wcagContrastMilli(fg: ink, bg: clamped)
      #expect(contrast >= 7_000, "Clamped \(TintGamut.hexString(for: clamped)) contrast < 7.0:1")
    }

    // Sweep HSL mixer across all hues, saturations, and lightness steps
    for h in stride(from: 0, to: 360, by: 30) {
      for s in [0, 35, 70, 100] {
        for l in [0, 15, 35, 50, 65, 85, 100] {
          let rgb = TintGamut.clampedCurtainRGB(
            hueDegrees: h, saturationPercent: s, lightnessPercent: l)
          #expect(TintGamut.isAllowedCurtainRGB(rgb))
          let ink = TintGamut.curtainContrastingInkRGB(for: rgb)
          #expect(TintGamut.wcagContrastMilli(fg: ink, bg: rgb) >= 7_000)
        }
      }
    }
  }

  @Test(
    "StageLook decodes legacy 5-key JSON cleanly with zero migration and validates signStyle + curtainColor"
  )
  func additiveCurtainAndSignStyleBackwardCompatibility() throws {
    let legacyJSON = """
      {"themeId":"midnight_grand_opera","podiumId":"grand_opera_podium","lightingId":"gilded_footlights","chromeId":"velvet_playbill","pinwheelId":"gilded_opera"}
      """
    let decoded = try JSONDecoder().decode(StageLook.self, from: Data(legacyJSON.utf8))
    #expect(decoded.themeId == StageCatalog.midnightGrandOperaId)
    #expect(decoded.curtainColor == nil)
    #expect(decoded.signStyleId == StageCatalog.hangingSignId)
    #expect(decoded.isValid)

    // Mid-gray 0x808080 fails AAA curtain gamut and unknown sign style is reported honestly
    let invalid = StageLook(
      curtainColor: 0x808080,
      signStyleId: "neon_billboard"
    )
    #expect(!invalid.isValid)
    #expect(invalid.unknownParts["stage.curtainColor"] == "#808080")
    #expect(invalid.unknownParts["stage.signStyle"] == "neon_billboard")

    let sanitized = invalid.sanitizedForUnknownParts()
    #expect(sanitized.isValid)
    #expect(sanitized.signStyleId == StageCatalog.hangingSignId)
    #expect(sanitized.curtainColor.map { TintGamut.isAllowedCurtainRGB($0) } == true)

    // Unowned unlockable sign style is caught by unownedStageReasons (Stage 4 Paid).
    let lockedSign = StageLook(signStyleId: StageCatalog.expandingCurtainSignId)
    #expect(
      lockedSign.unownedStageReasons()["stage.signStyle"] == StageCatalog.expandingCurtainSignId)
    let lv4Claimed = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 1_100,
        claimedPaidLevels: [4]
      )
    ]
    #expect(lockedSign.unownedStageReasons(entitlements: lv4Claimed).isEmpty)
  }

  @Test("StageLook decodes partial/empty JSON with defaults and reports unknown IDs honestly")
  func forwardCompatibleStageLook() throws {
    let empty = try JSONDecoder().decode(StageLook.self, from: Data("{}".utf8))
    #expect(empty == .standardBroadsheet)

    let bad = StageLook(
      themeId: "future_moon_base",
      podiumId: "crystal_desk",
      lightingId: "laser",
      chromeId: "hologram_ink",
      pinwheelId: "neon_wheel"
    )
    #expect(!bad.isValid)
    #expect(
      bad.unknownParts
        == [
          "stage.theme": "future_moon_base",
          "stage.podium": "crystal_desk",
          "stage.lighting": "laser",
          "stage.chrome": "hologram_ink",
          "stage.pinwheel": "neon_wheel",
        ]
    )
    #expect(bad.resolvedThemeForRendering.id == StageCatalog.standardBroadsheetId)
    #expect(bad.resolvedPodiumForRendering.id == StageCatalog.broadsheetLecternId)
    #expect(bad.resolvedLightingForRendering.id == StageCatalog.parlorDaylightId)
    #expect(bad.resolvedChromeForRendering.id == StageCatalog.fineCottonChromeId)
    #expect(bad.resolvedPinwheelForRendering.id == StageCatalog.classicVellumPinwheelId)
  }

  @Test("50/50 Home/Away host coin flip is fair and seat-relative projection mirrors cleanly")
  func fairHostCoinFlip() {
    var rng = SeededRandomNumberGenerator(seed: 1924)
    var p1Count = 0
    for _ in 0..<400 {
      let host = StageHostCoinFlip.pickHost(using: &rng)
      if host == .playerOne { p1Count += 1 }
      let v1 = StageHostCoinFlip.relativeHost(hostSeat: host, viewer: .playerOne)
      let v2 = StageHostCoinFlip.relativeHost(hostSeat: host, viewer: .playerTwo)
      #expect(v1 != v2)
    }
    #expect((160...240).contains(p1Count), "Expected ~50/50 coin flip, got \(p1Count)/400")
  }

  @Test("Stage presets expose distinct short labels across theme, podium, lighting, and pinwheel")
  func stagePresetsHaveDistinctShortLabels() {
    for preset in StageCatalog.allPresets {
      let look = preset.look
      let labels = [
        look.resolvedThemeForRendering.shortLabel,
        look.resolvedPodiumForRendering.shortLabel,
        look.resolvedLightingForRendering.shortLabel,
        look.resolvedPinwheelForRendering.shortLabel,
      ].map { $0.lowercased() }
      #expect(
        Set(labels).count == labels.count,
        "Preset \(preset.id) has duplicate stage short labels: \(labels)"
      )
    }
  }
}
