import GameCore
import GameUI
import Testing

@Suite("HalfPointFormatter & Theme")
struct GameUITests {
  @Test("Exact integer half-point formatting avoids floating point")
  func halfPointFormatting() {
    #expect(HalfPointFormatter.formatScore(0) == "0.0")
    #expect(HalfPointFormatter.formatScore(1) == "0.5")
    #expect(HalfPointFormatter.formatScore(4) == "2.0")
    #expect(HalfPointFormatter.formatDelta(0) == "0.0")
    #expect(HalfPointFormatter.formatDelta(4) == "+2.0")
    #expect(HalfPointFormatter.formatDelta(1) == "+0.5")
    #expect(HalfPointFormatter.formatCompactWin(4) == "+2")
    #expect(HalfPointFormatter.formatCompactWin(2) == "+1")
    #expect(HalfPointFormatter.formatCompactWin(1) == "+0.5")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 4) == "2×")
    #expect(HalfPointFormatter.formatMultiplier(halfPoints: 1) == "0.5×")
  }

  @Test("SurrealpolitikTheme maps every AccessoryPalette value to a distinct ARGB color")
  func paletteMappingCoversAllAccessoryColors() {
    let palette = SurrealpolitikTheme.lightSurreal.palette
    let argbs = Set(AccessoryPalette.allCases.map { palette.accessoryARGB(for: $0.rawValue) })
    #expect(argbs.count == AccessoryPalette.allCases.count)
  }

  @Test("All five Fine Cotton Broadsheet stage PNGs load cleanly from Bundle.module")
  func broadsheetArtAssetsLoadFromModuleBundle() {
    #expect(BroadsheetArtAsset.allCases.count == 5)
    for asset in BroadsheetArtAsset.allCases {
      let image = BroadsheetArtAsset.image(for: asset)
      #expect(image != nil, "Missing bundled asset: \(asset.rawValue)")
      if let image {
        #expect(image.size.width > 0 && image.size.height > 0)
      }
    }
  }
}
