import GameCore
import SwiftUI
import UIKit

/// Bounded process-wide cache for crisp 120×120 hand-inked Wardrobe part thumbnails bundled in
/// `Resources/PartThumbs/thumb_<slot>_<id>.png`.
@MainActor
public enum WardrobeThumbnailAsset {
  private static let cache: NSCache<NSString, UIImage> = {
    let c = NSCache<NSString, UIImage>()
    c.countLimit = 96
    return c
  }()

  public static func image(slot: CandidatePartSlot, itemId: String) -> UIImage? {
    guard itemId != "none" else { return nil }
    let resourceName = "thumb_\(slot.rawValue)_\(itemId)"
    let key = resourceName as NSString
    if let cached = cache.object(forKey: key) {
      return cached
    }
    let url =
      Bundle.module.url(forResource: resourceName, withExtension: "png")
      ?? Bundle.module.url(
        forResource: resourceName, withExtension: "png", subdirectory: "PartThumbs")
    guard let url, let uiImage = UIImage(contentsOfFile: url.path) else {
      return nil
    }
    cache.setObject(uiImage, forKey: key)
    return uiImage
  }
}

/// Renders one hand-inked Wardrobe part thumbnail (or a clean archival slash glyph for `"none"`).
struct WardrobePartThumbnailView: View {
  let slot: CandidatePartSlot
  let itemId: String
  let size: CGFloat

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    if let uiImage = WardrobeThumbnailAsset.image(slot: slot, itemId: itemId) {
      Image(uiImage: uiImage)
        .resizable()
        .interpolation(.high)
        .scaledToFit()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    } else {
      Image(systemName: itemId == "none" ? "circle.slash" : "theatermasks")
        .font(.callout.weight(.semibold))
        .foregroundStyle(theme.palette.inkSecondary)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
  }
}
