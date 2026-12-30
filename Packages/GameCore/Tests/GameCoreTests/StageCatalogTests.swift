import Foundation
import GameCore
import Testing

@Suite("StageCatalog, 5-Slot StageLook & UI/UX Theme Unlocks")
struct StageCatalogTests {
  @Test(
    "Standard Broadsheet is free forever and Midnight Grand Opera maps across Season 1 Levels 6, 8, 9 & 11"
  )
  func catalogUnlocks() {
    #expect(StageLook.standardBroadsheet.isValid)
    #expect(StageLook.standardBroadsheet.lockedCount == 0)

    #expect(StageLook.midnightGrandOpera.isValid)
    #expect(StageLook.midnightGrandOpera.lockedCount == 5)

    let lv6Entitlement = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 4_500
      )
    ]
    let parchmentMix = StageLook(
      themeId: StageCatalog.standardBroadsheetId,
      podiumId: StageCatalog.broadsheetLecternId,
      lightingId: StageCatalog.parlorDaylightId,
      chromeId: StageCatalog.parchmentGildedChromeId,
      pinwheelId: StageCatalog.brassFiligreePinwheelId
    )
    // Level 6 unlocks Gilded Parchment chrome; Antique Brass pinwheel remains locked until Level 8!
    #expect(parchmentMix.lockedStageUnlocks(entitlements: lv6Entitlement).count == 1)

    let lv9Entitlement = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 7_700
      )
    ]
    // Level 9 unlocks Grand Opera Podium; Theme, Footlights, Velvet Chrome & Opera Pinwheel unlock at Level 11!
    #expect(
      StageLook.midnightGrandOpera.lockedStageUnlocks(entitlements: lv9Entitlement).count == 4)

    let lv11Entitlement = [
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 10_000
      )
    ]
    #expect(StageLook.midnightGrandOpera.lockedStageUnlocks(entitlements: lv11Entitlement).isEmpty)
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
}
