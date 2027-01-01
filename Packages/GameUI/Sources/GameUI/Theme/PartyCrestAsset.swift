import GameCore
import SwiftUI
import UIKit

/// Hand-inked 1920s gouache wax-seal & engraved brass Party Crest WebP asset registry.
/// Maps 1:1 to `PoliticalPartyCatalog.all` with bounded `NSCache` storage and a strict
/// `20 KB` production byte ceiling per emblem (`<= 160 KB` combined across all 8 parties).
public enum PartyCrestAsset: String, CaseIterable, Sendable {
  case witchesAndStitches = "party_crest_witches_and_stitches"
  case taurineThicknecks = "party_crest_taurine_thicknecks"
  case honestHairplugs = "party_crest_honest_hairplugs"
  case bleachedBrass = "party_crest_bleached_brass"
  case eyesWideShut = "party_crest_eyes_wide_shut"
  case prairiePansies = "party_crest_prairie_pansies"
  case cryptoKeepers = "party_crest_crypto_keepers"
  case hornedUp = "party_crest_horned_up"

  /// Production byte ceiling per hand-inked Party Crest WebP asset (20 KB).
  public static let maxCrestBytes = 20_480

  private static let cache: NSCache<NSString, UIImage> = {
    let store = NSCache<NSString, UIImage>()
    store.countLimit = 10
    store.totalCostLimit = 4 * 1024 * 1024
    return store
  }()

  /// Resolves the bespoke 1920s wax-seal crest for a `PoliticalParty.id`.
  public static func asset(forPartyId partyId: String) -> PartyCrestAsset? {
    switch partyId {
    case PoliticalPartyCatalog.witchesAndStitchesID: .witchesAndStitches
    case PoliticalPartyCatalog.taurineThicknecksID: .taurineThicknecks
    case PoliticalPartyCatalog.honestHairplugsID: .honestHairplugs
    case PoliticalPartyCatalog.bleachedBrassID: .bleachedBrass
    case PoliticalPartyCatalog.eyesWideShutID: .eyesWideShut
    case PoliticalPartyCatalog.prairiePansiesID: .prairiePansies
    case PoliticalPartyCatalog.cryptoKeepersID: .cryptoKeepers
    case PoliticalPartyCatalog.hornedUpID: .hornedUp
    default: nil
    }
  }

  public static func url(for asset: PartyCrestAsset) -> URL? {
    Bundle.module.url(forResource: asset.rawValue, withExtension: "webp")
      ?? Bundle.module.url(forResource: asset.rawValue, withExtension: "png")
  }

  public static func image(for asset: PartyCrestAsset) -> UIImage? {
    let key = asset.rawValue as NSString
    if let cached = cache.object(forKey: key) {
      return cached
    }
    guard let fileURL = url(for: asset), let loaded = UIImage(contentsOfFile: fileURL.path) else {
      return nil
    }
    let cost = Int(loaded.size.width * loaded.size.height * loaded.scale * loaded.scale * 4)
    cache.setObject(loaded, forKey: key, cost: max(1, cost))
    return loaded
  }

  public static func image(forPartyId partyId: String) -> UIImage? {
    guard let asset = asset(forPartyId: partyId) else { return nil }
    return image(for: asset)
  }
}

/// Reusable 1920s wax-seal Party Crest emblem view for Party HQ, Election Tab, Party Reveal,
/// Account Sheet, and Party Boss Dispatch cards. Falls back cleanly to the party's SF Symbol
/// if an unrecognized future party ID is encountered.
public struct PartyCrestBadgeView: View {
  public let partyId: String
  public let fallbackSymbol: String
  public let size: CGFloat

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    partyId: String,
    fallbackSymbol: String = "seal.fill",
    size: CGFloat = 40
  ) {
    self.partyId = partyId
    self.fallbackSymbol = fallbackSymbol
    self.size = size
  }

  public init(party: PoliticalParty, size: CGFloat = 40) {
    self.partyId = party.id
    self.fallbackSymbol = party.crestSymbol
    self.size = size
  }

  public var body: some View {
    Group {
      if let crestImage = PartyCrestAsset.image(forPartyId: partyId) {
        Image(uiImage: crestImage)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
      } else {
        Image(systemName: fallbackSymbol)
          .resizable()
          .scaledToFit()
          .padding(size * 0.22)
          .foregroundStyle(theme.palette.brassAccent)
          .background(theme.palette.vellumElevated, in: Circle())
          .overlay {
            Circle()
              .stroke(theme.palette.brassAccent, lineWidth: 1.5)
          }
      }
    }
    .frame(width: size, height: size)
    .accessibilityLabel(accessibilityLabelText)
  }

  private var accessibilityLabelText: String {
    if let party = PoliticalPartyCatalog.party(id: partyId) {
      return "\(party.name) crest"
    }
    return "Political party crest"
  }
}
