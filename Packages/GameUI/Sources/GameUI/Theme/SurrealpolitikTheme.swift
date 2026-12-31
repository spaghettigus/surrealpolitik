import GameCore
import SwiftUI

/// High-level route identity for route-aware chrome across the Surrealpolitik theater.
public nonisolated enum SurrealpolitikRoute: Equatable, Hashable, Sendable {
  case home
  case quiz
  case customizer
  case debate
  case reveal
  case roadmap
  case result
  case league
  case passHub
}

/// Customizable 1920s theater curtain & trim color system shared across top and bottom debate curtains.
/// Bridges directly to 5-slot `StageLook` chrome themes and custom `TintGamut` ink colors while
/// mathematically enforcing WCAG AAA (`>= 7.0:1`) foreground contrast across every fabric swatch.
public nonisolated struct DebateCurtainPalette: Equatable, Sendable {
  public let id: String
  public let isDarkFabric: Bool
  public let fabricBase: Color
  public let fabricPleat: Color
  public let fabricDeep: Color
  public let fabricHighlight: Color
  public let trimBright: Color
  public let trimMid: Color
  public let trimDeep: Color
  public let inkPrimary: Color
  public let inkMuted: Color
  public let inkSecondary: Color
  public let inkOrnament: Color
  public let inkAccent: Color
  public let inkError: Color
  public let inkWin: Color
  public let ctaStart: Color
  public let ctaEnd: Color
  public let ctaInk: Color

  public init(
    id: String,
    isDarkFabric: Bool,
    fabricBase: Color,
    fabricPleat: Color,
    fabricDeep: Color,
    fabricHighlight: Color,
    trimBright: Color,
    trimMid: Color,
    trimDeep: Color,
    inkPrimary: Color,
    inkMuted: Color,
    inkSecondary: Color,
    inkOrnament: Color,
    inkAccent: Color,
    inkError: Color,
    inkWin: Color,
    ctaStart: Color,
    ctaEnd: Color,
    ctaInk: Color
  ) {
    self.id = id
    self.isDarkFabric = isDarkFabric
    self.fabricBase = fabricBase
    self.fabricPleat = fabricPleat
    self.fabricDeep = fabricDeep
    self.fabricHighlight = fabricHighlight
    self.trimBright = trimBright
    self.trimMid = trimMid
    self.trimDeep = trimDeep
    self.inkPrimary = inkPrimary
    self.inkMuted = inkMuted
    self.inkSecondary = inkSecondary
    self.inkOrnament = inkOrnament
    self.inkAccent = inkAccent
    self.inkError = inkError
    self.inkWin = inkWin
    self.ctaStart = ctaStart
    self.ctaEnd = ctaEnd
    self.ctaInk = ctaInk
  }

  /// Exact WCAG 2.1 sRGB relative luminance helper used to clamp custom fabrics for AAA contrast.
  public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
    func linear(_ c: Double) -> Double {
      let v = min(1, max(0, c))
      return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }

  /// Warm archival cotton-linen drapery (matches `fine_cotton` Broadsheet chrome; AAA `>= 7.0:1`).
  public static let archivalLinen = DebateCurtainPalette(
    id: "linen",
    isDarkFabric: false,
    fabricBase: Color(red: 0.976, green: 0.961, blue: 0.929),
    fabricPleat: Color(red: 0.906, green: 0.878, blue: 0.824),
    fabricDeep: Color(red: 0.957, green: 0.937, blue: 0.898),
    fabricHighlight: Color(red: 1.0, green: 0.996, blue: 0.984),
    trimBright: Color(red: 0.878, green: 0.741, blue: 0.412),
    trimMid: Color(red: 0.714, green: 0.545, blue: 0.204),
    trimDeep: Color(red: 0.365, green: 0.243, blue: 0.047),
    inkPrimary: Color(red: 0.067, green: 0.071, blue: 0.082),
    inkMuted: Color(red: 0.227, green: 0.243, blue: 0.275),
    inkSecondary: Color(red: 0.176, green: 0.188, blue: 0.216),
    inkOrnament: Color(red: 0.353, green: 0.231, blue: 0.039),
    inkAccent: Color(red: 0.420, green: 0.145, blue: 0.020),
    inkError: Color(red: 0.525, green: 0.047, blue: 0.047),
    inkWin: Color(red: 0.027, green: 0.294, blue: 0.122),
    ctaStart: Color(red: 0.118, green: 0.122, blue: 0.137),
    ctaEnd: Color(red: 0.067, green: 0.071, blue: 0.082),
    ctaInk: Color(red: 1.0, green: 1.0, blue: 1.0)
  )

  /// Warm antiqued broadsheet parchment drapery (matches `parchment_gilded` Pass Lv 6; AAA `>= 7.0:1`).
  public static let gildedParchment = DebateCurtainPalette(
    id: "parchment",
    isDarkFabric: false,
    fabricBase: Color(red: 0.965, green: 0.933, blue: 0.867),
    fabricPleat: Color(red: 0.898, green: 0.855, blue: 0.776),
    fabricDeep: Color(red: 0.941, green: 0.902, blue: 0.824),
    fabricHighlight: Color(red: 0.996, green: 0.980, blue: 0.941),
    trimBright: Color(red: 0.890, green: 0.745, blue: 0.384),
    trimMid: Color(red: 0.714, green: 0.545, blue: 0.196),
    trimDeep: Color(red: 0.345, green: 0.224, blue: 0.039),
    inkPrimary: Color(red: 0.094, green: 0.067, blue: 0.043),
    inkMuted: Color(red: 0.239, green: 0.196, blue: 0.145),
    inkSecondary: Color(red: 0.188, green: 0.149, blue: 0.106),
    inkOrnament: Color(red: 0.345, green: 0.220, blue: 0.035),
    inkAccent: Color(red: 0.404, green: 0.141, blue: 0.016),
    inkError: Color(red: 0.510, green: 0.043, blue: 0.043),
    inkWin: Color(red: 0.024, green: 0.282, blue: 0.114),
    ctaStart: Color(red: 0.157, green: 0.114, blue: 0.075),
    ctaEnd: Color(red: 0.098, green: 0.071, blue: 0.047),
    ctaInk: Color(red: 0.996, green: 0.980, blue: 0.941)
  )

  /// Deep burgundy-crimson opera velvet drapery (matches `velvet_playbill` Pass Lv 11; AAA `>= 7.0:1`).
  public static let operaCrimson = DebateCurtainPalette.tinted(
    id: "crimson",
    red: 0.345,
    green: 0.098,
    blue: 0.141,
    isDarkFabric: true
  )

  /// Rich 1920s parlour billiard-emerald velvet drapery (AAA `>= 7.0:1`).
  public static let parlorEmerald = DebateCurtainPalette.tinted(
    id: "emerald",
    red: 0.090,
    green: 0.251,
    blue: 0.204,
    isDarkFabric: true
  )

  /// Deep midnight-cobalt royal opera velvet drapery (AAA `>= 7.0:1`).
  public static let midnightCobalt = DebateCurtainPalette.tinted(
    id: "cobalt",
    red: 0.106,
    green: 0.173,
    blue: 0.314,
    isDarkFabric: true
  )

  /// Derives a complete, WCAG AAA (`>= 7.0:1`) theater curtain palette from any customizable RGB tint.
  /// Automatically clamps dark fabric luminance `<= 0.052` (or lifts light fabric `>= 0.80`) so no
  /// player-picked custom color can degrade text legibility.
  public static func tinted(
    id: String = "custom",
    red: Double,
    green: Double,
    blue: Double,
    isDarkFabric: Bool = true
  ) -> DebateCurtainPalette {
    var r = min(1, max(0, red))
    var g = min(1, max(0, green))
    var b = min(1, max(0, blue))

    if isDarkFabric {
      // Scale luminance smoothly down until fabricBase luminance <= 0.040 and highlight <= 0.052
      // so every bright editorial ink stays >= 7.0:1 AAA even across highlight drapery crests.
      let maxDarkLuma = 0.040
      var luma = relativeLuminance(red: r, green: g, blue: b)
      if luma > maxDarkLuma {
        for _ in 0..<14 where luma > maxDarkLuma {
          let factor = max(0.35, sqrt(maxDarkLuma / max(luma, 0.0001)))
          r *= factor
          g *= factor
          b *= factor
          luma = relativeLuminance(red: r, green: g, blue: b)
        }
      }
      var hr = min(1, r + 0.060)
      var hg = min(1, g + 0.052)
      var hb = min(1, b + 0.052)
      let maxHighlightLuma = 0.052
      var hLuma = relativeLuminance(red: hr, green: hg, blue: hb)
      if hLuma > maxHighlightLuma {
        for _ in 0..<14 where hLuma > maxHighlightLuma {
          let factor = max(0.40, sqrt(maxHighlightLuma / max(hLuma, 0.0001)))
          hr *= factor
          hg *= factor
          hb *= factor
          hLuma = relativeLuminance(red: hr, green: hg, blue: hb)
        }
      }

      return DebateCurtainPalette(
        id: id,
        isDarkFabric: true,
        fabricBase: Color(red: r, green: g, blue: b),
        fabricPleat: Color(red: r * 0.66, green: g * 0.66, blue: b * 0.66),
        fabricDeep: Color(red: r * 0.42, green: g * 0.42, blue: b * 0.42),
        fabricHighlight: Color(red: hr, green: hg, blue: hb),
        trimBright: Color(red: 0.945, green: 0.816, blue: 0.486),
        trimMid: Color(red: 0.769, green: 0.600, blue: 0.247),
        trimDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
        inkPrimary: Color(red: 0.988, green: 0.969, blue: 0.929),
        inkMuted: Color(red: 0.922, green: 0.890, blue: 0.835),
        inkSecondary: Color(red: 0.949, green: 0.922, blue: 0.871),
        inkOrnament: Color(red: 0.984, green: 0.886, blue: 0.616),
        inkAccent: Color(red: 0.984, green: 0.886, blue: 0.616),
        inkError: Color(red: 1.000, green: 0.839, blue: 0.824),
        inkWin: Color(red: 0.678, green: 0.976, blue: 0.796),
        ctaStart: Color(red: 0.945, green: 0.816, blue: 0.486),
        ctaEnd: Color(red: 0.831, green: 0.675, blue: 0.322),
        ctaInk: Color(red: 0.055, green: 0.059, blue: 0.071)
      )
    }

    // Light pastel fabric: lift smoothly toward warm cotton ivory so even darkest pleats stay >= 0.75 luma
    let minLightLuma = 0.86
    var luma = relativeLuminance(red: r, green: g, blue: b)
    for _ in 0..<14 where luma < minLightLuma {
      r = r * 0.70 + 0.988 * 0.30
      g = g * 0.70 + 0.976 * 0.30
      b = b * 0.70 + 0.953 * 0.30
      luma = relativeLuminance(red: r, green: g, blue: b)
    }

    return DebateCurtainPalette(
      id: id,
      isDarkFabric: false,
      fabricBase: Color(red: r, green: g, blue: b),
      fabricPleat: Color(red: r * 0.94, green: g * 0.925, blue: b * 0.90),
      fabricDeep: Color(red: r * 0.97, green: g * 0.96, blue: b * 0.94),
      fabricHighlight: Color(
        red: min(1, r + 0.04), green: min(1, g + 0.04), blue: min(1, b + 0.04)),
      trimBright: Color(red: 0.878, green: 0.741, blue: 0.412),
      trimMid: Color(red: 0.714, green: 0.545, blue: 0.204),
      trimDeep: Color(red: 0.353, green: 0.231, blue: 0.039),
      inkPrimary: Color(red: 0.067, green: 0.071, blue: 0.082),
      inkMuted: Color(red: 0.227, green: 0.243, blue: 0.275),
      inkSecondary: Color(red: 0.176, green: 0.188, blue: 0.216),
      inkOrnament: Color(red: 0.353, green: 0.231, blue: 0.039),
      inkAccent: Color(red: 0.420, green: 0.145, blue: 0.020),
      inkError: Color(red: 0.510, green: 0.043, blue: 0.043),
      inkWin: Color(red: 0.024, green: 0.282, blue: 0.114),
      ctaStart: Color(red: 0.118, green: 0.122, blue: 0.137),
      ctaEnd: Color(red: 0.067, green: 0.071, blue: 0.082),
      ctaInk: Color(red: 1.0, green: 1.0, blue: 1.0)
    )
  }

  /// Derives an AAA-safe curtain palette from a 24-bit `TintGamut` RGB integer (for Wardrobe stage ink picks).
  public static func fromRGB(_ rgb: Int, id: String = "custom") -> DebateCurtainPalette {
    let c = TintGamut.channels(rgb)
    let isDark = TintGamut.luma(of: rgb) <= 170
    return tinted(
      id: id,
      red: Double(c.r) / 255.0,
      green: Double(c.g) / 255.0,
      blue: Double(c.b) / 255.0,
      isDarkFabric: isDark
    )
  }
}

/// Tunable layout, proscenium curtain structure, and customizable fabric tokens for the Debate arena.
public nonisolated struct DebateArenaMetrics: Equatable, Sendable {
  public nonisolated enum TopCurtainPresentation: String, Equatable, Sendable {
    /// Base top pleated curtain holds the HUD and smoothly unfurls downward to reveal the prompt.
    case expandingCurtain
    /// Base top proscenium curtain holds the HUD and lowers a brass-roped 1920s vaudeville placard.
    case hangingSign
    /// Base top proscenium curtain holds the HUD and unfurls a swallowtail broadsheet marquee ribbon.
    case marqueeBanner
    /// Prompt stays inside the lower rising curtain while top HUD floats separately.
    case lowerCurtainOnly
  }

  public nonisolated enum CurtainStyle: String, Equatable, Sendable {
    /// Scalloped engraved-linen broadsheet curtain rising from the bottom with brass pelmet.
    case broadsheetCurtain
    /// Dual rising/falling theater curtains: top proscenium curtain/sign + compact lower apron.
    case dualCurtain
    /// Deep jewel-toned pleated velvet opera curtain with burnished gold trim & cream type.
    case velvetCurtain
  }

  public nonisolated enum QuotePlacement: String, Equatable, Sendable {
    case aboveDial
    case belowDial
  }

  public nonisolated enum RevealBubbleStyle: String, Equatable, Sendable {
    case winnerOnStage
    case inFooter
  }

  public let curtainStyle: CurtainStyle
  public let topPresentation: TopCurtainPresentation
  public let curtainPalette: DebateCurtainPalette
  public let trayBackgroundOpacity: Double
  public let trayMaterialOpacity: Double
  public let trayUsesMaterialBlur: Bool
  public let floorHeightFraction: CGFloat
  public let avatarHeightFractionSE: CGFloat
  public let avatarHeightFractionPhone: CGFloat
  public let avatarHeightFractionRegular: CGFloat
  public let avatarStandBottomFractionSE: CGFloat
  public let avatarStandBottomFractionPhone: CGFloat
  public let avatarStandBottomFractionRegular: CGFloat
  public let avatarOverlapFraction: CGFloat
  public let wheelMaxDiameterPhone: CGFloat
  public let wheelMaxDiameterRegular: CGFloat
  public let quotePlacement: QuotePlacement
  public let revealBubbleStyle: RevealBubbleStyle

  public init(
    curtainStyle: CurtainStyle = .dualCurtain,
    topPresentation: TopCurtainPresentation = .hangingSign,
    curtainPalette: DebateCurtainPalette = .archivalLinen,
    trayBackgroundOpacity: Double = 0.82,
    trayMaterialOpacity: Double = 0.26,
    trayUsesMaterialBlur: Bool = true,
    floorHeightFraction: CGFloat = 0.56,
    avatarHeightFractionSE: CGFloat = 0.45,
    avatarHeightFractionPhone: CGFloat = 0.48,
    avatarHeightFractionRegular: CGFloat = 0.62,
    avatarStandBottomFractionSE: CGFloat = 0.46,
    avatarStandBottomFractionPhone: CGFloat = 0.43,
    avatarStandBottomFractionRegular: CGFloat = 0.27,
    avatarOverlapFraction: CGFloat = 0.30,
    wheelMaxDiameterPhone: CGFloat = 260,
    wheelMaxDiameterRegular: CGFloat = 384,
    quotePlacement: QuotePlacement = .aboveDial,
    revealBubbleStyle: RevealBubbleStyle = .winnerOnStage
  ) {
    self.curtainStyle = curtainStyle
    self.topPresentation = topPresentation
    self.curtainPalette = curtainPalette
    self.trayBackgroundOpacity = trayBackgroundOpacity
    self.trayMaterialOpacity = trayMaterialOpacity
    self.trayUsesMaterialBlur = trayUsesMaterialBlur
    self.floorHeightFraction = floorHeightFraction
    self.avatarHeightFractionSE = avatarHeightFractionSE
    self.avatarHeightFractionPhone = avatarHeightFractionPhone
    self.avatarHeightFractionRegular = avatarHeightFractionRegular
    self.avatarStandBottomFractionSE = avatarStandBottomFractionSE
    self.avatarStandBottomFractionPhone = avatarStandBottomFractionPhone
    self.avatarStandBottomFractionRegular = avatarStandBottomFractionRegular
    self.avatarOverlapFraction = avatarOverlapFraction
    self.wheelMaxDiameterPhone = wheelMaxDiameterPhone
    self.wheelMaxDiameterRegular = wheelMaxDiameterRegular
    self.quotePlacement = quotePlacement
    self.revealBubbleStyle = revealBubbleStyle
  }

  /// Returns a copy tinted with any customizable theater curtain palette and optional top presentation.
  public func withCurtainPalette(
    _ palette: DebateCurtainPalette,
    topPresentation: TopCurtainPresentation? = nil
  ) -> DebateArenaMetrics {
    DebateArenaMetrics(
      curtainStyle: palette.isDarkFabric ? .velvetCurtain : curtainStyle,
      topPresentation: topPresentation ?? self.topPresentation,
      curtainPalette: palette,
      trayBackgroundOpacity: palette.isDarkFabric ? 0.80 : 0.82,
      trayMaterialOpacity: palette.isDarkFabric ? 0.22 : 0.26,
      trayUsesMaterialBlur: trayUsesMaterialBlur,
      floorHeightFraction: floorHeightFraction,
      avatarHeightFractionSE: avatarHeightFractionSE,
      avatarHeightFractionPhone: avatarHeightFractionPhone,
      avatarHeightFractionRegular: avatarHeightFractionRegular,
      avatarStandBottomFractionSE: avatarStandBottomFractionSE,
      avatarStandBottomFractionPhone: avatarStandBottomFractionPhone,
      avatarStandBottomFractionRegular: avatarStandBottomFractionRegular,
      avatarOverlapFraction: avatarOverlapFraction,
      wheelMaxDiameterPhone: wheelMaxDiameterPhone,
      wheelMaxDiameterRegular: wheelMaxDiameterRegular,
      quotePlacement: quotePlacement,
      revealBubbleStyle: revealBubbleStyle
    )
  }

  /// Settled Default (Concept B · Linen): Top proscenium curtain holds HUD and lowers a brass-roped vaudeville sign.
  public static let hangingLinenSign = DebateArenaMetrics(
    curtainStyle: .dualCurtain,
    topPresentation: .hangingSign,
    curtainPalette: .archivalLinen,
    trayBackgroundOpacity: 0.82,
    trayMaterialOpacity: 0.26
  )

  /// Concept B · Crimson Velvet: Top crimson opera curtain holds HUD and lowers a brass-roped vaudeville placard.
  public static let hangingSign = DebateArenaMetrics(
    curtainStyle: .velvetCurtain,
    topPresentation: .hangingSign,
    curtainPalette: .operaCrimson,
    trayBackgroundOpacity: 0.80,
    trayMaterialOpacity: 0.22
  )

  /// Concept A (Unlockable): Top pleated curtain holds HUD and unfurls downward to reveal the prompt.
  public static let expandingCurtain = DebateArenaMetrics(
    curtainStyle: .dualCurtain,
    topPresentation: .expandingCurtain,
    curtainPalette: .archivalLinen,
    trayBackgroundOpacity: 0.82,
    trayMaterialOpacity: 0.26
  )

  /// Concept C (Unlockable): Top proscenium valance holds HUD and unfurls a swallowtail broadsheet marquee ribbon.
  public static let marqueeBanner = DebateArenaMetrics(
    curtainStyle: .velvetCurtain,
    topPresentation: .marqueeBanner,
    curtainPalette: .parlorEmerald,
    trayBackgroundOpacity: 0.80,
    trayMaterialOpacity: 0.22
  )

  /// Compatibility presets preserved for existing tests & staging harnesses.
  public static let broadsheetCurtain = DebateArenaMetrics(
    curtainStyle: .broadsheetCurtain,
    topPresentation: .lowerCurtainOnly,
    curtainPalette: .archivalLinen,
    trayBackgroundOpacity: 0.82,
    trayMaterialOpacity: 0.28,
    avatarStandBottomFractionSE: 0.37,
    avatarStandBottomFractionPhone: 0.39
  )

  public static let dualCurtain = expandingCurtain

  public static let velvetCurtain = DebateArenaMetrics(
    curtainStyle: .velvetCurtain,
    topPresentation: .lowerCurtainOnly,
    curtainPalette: .operaCrimson,
    trayBackgroundOpacity: 0.78,
    trayMaterialOpacity: 0.24,
    avatarStandBottomFractionSE: 0.37,
    avatarStandBottomFractionPhone: 0.39
  )

  public static let frostedEditorial = hangingLinenSign
  public static let sheerStage = dualCurtain
  public static let belowDialFooter = velvetCurtain
}

/// Resolved WCAG AAA (`>= 7.0:1`) party pigment bundle for chrome fills (bars, plaques, crests,
/// nameplates), dial bezel inlays (following dial polarity), and high-contrast wheel/roadmap numbers.
public nonisolated struct PartyColorSwatch: Equatable, Sendable {
  public let partyId: String
  public let label: String
  public let fill: Color
  public let dialInlay: Color
  public let wheelInk: Color
  public let isRivalVariant: Bool

  public init(
    partyId: String,
    label: String,
    fill: Color,
    dialInlay: Color? = nil,
    wheelInk: Color,
    isRivalVariant: Bool = false
  ) {
    self.partyId = partyId
    self.label = label
    self.fill = fill
    self.dialInlay = dialInlay ?? fill
    self.wheelInk = wheelInk
    self.isRivalVariant = isRivalVariant
  }
}

/// Resolved seat-pair party pigments for a debate matchup. When both players represent the same
/// political party, every client renders seat-relatively with the player in their party's true
/// primary color and the same-team rival in that party's exact color-wheel opposite variant.
public nonisolated struct MatchupPartyColors: Equatable, Sendable {
  public let you: PartyColorSwatch
  public let opponent: PartyColorSwatch

  public init(you: PartyColorSwatch, opponent: PartyColorSwatch) {
    self.you = you
    self.opponent = opponent
  }
}

/// Distinct 8-party print palette with dedicated complementary opposite variants for same-team
/// matchups. Every primary pigment and same-team opposite variant is mathematically verified
/// `>= 7.0:1` WCAG AAA across all 9 Chrome × Pinwheel combos, Horseshoe wedges, and hatched shutters.
public nonisolated enum PartyColorPalette {
  private struct Pigment: Sendable {
    let label: String
    let lightFill: Color
    let lightWheelInk: Color
    let darkFill: Color
    let darkWheelInk: Color
  }

  private struct Spec: Sendable {
    let primary: Pigment
    let opposite: Pigment
  }

  private static let specs: [String: Spec] = [
    PoliticalPartyCatalog.witchesAndStitchesID: Spec(
      primary: Pigment(
        label: "Royal Purple",
        lightFill: Color(red: 0.298, green: 0.125, blue: 0.478),
        lightWheelInk: Color(red: 0.204, green: 0.067, blue: 0.341),
        darkFill: Color(red: 0.808, green: 0.682, blue: 0.996),
        darkWheelInk: Color(red: 0.875, green: 0.784, blue: 1.000)
      ),
      opposite: Pigment(
        label: "Antique Olive-Gold",
        lightFill: Color(red: 0.322, green: 0.278, blue: 0.024),
        lightWheelInk: Color(red: 0.204, green: 0.173, blue: 0.004),
        darkFill: Color(red: 0.875, green: 0.855, blue: 0.396),
        darkWheelInk: Color(red: 0.914, green: 0.898, blue: 0.525)
      )
    ),
    PoliticalPartyCatalog.taurineThicknecksID: Spec(
      primary: Pigment(
        label: "Bull Crimson Red",
        lightFill: Color(red: 0.569, green: 0.086, blue: 0.075),
        lightWheelInk: Color(red: 0.365, green: 0.031, blue: 0.027),
        darkFill: Color(red: 0.996, green: 0.627, blue: 0.616),
        darkWheelInk: Color(red: 1.000, green: 0.757, blue: 0.749)
      ),
      opposite: Pigment(
        label: "Harbor Teal-Cyan",
        lightFill: Color(red: 0.020, green: 0.294, blue: 0.333),
        lightWheelInk: Color(red: 0.004, green: 0.192, blue: 0.224),
        darkFill: Color(red: 0.471, green: 0.890, blue: 0.941),
        darkWheelInk: Color(red: 0.592, green: 0.933, blue: 0.969)
      )
    ),
    PoliticalPartyCatalog.prairiePansiesID: Spec(
      primary: Pigment(
        label: "Prairie Teal",
        lightFill: Color(red: 0.016, green: 0.286, blue: 0.329),
        lightWheelInk: Color(red: 0.004, green: 0.188, blue: 0.220),
        darkFill: Color(red: 0.455, green: 0.882, blue: 0.937),
        darkWheelInk: Color(red: 0.580, green: 0.925, blue: 0.965)
      ),
      opposite: Pigment(
        label: "Terracotta Coral",
        lightFill: Color(red: 0.506, green: 0.157, blue: 0.051),
        lightWheelInk: Color(red: 0.345, green: 0.086, blue: 0.020),
        darkFill: Color(red: 0.996, green: 0.706, blue: 0.525),
        darkWheelInk: Color(red: 1.000, green: 0.788, blue: 0.635)
      )
    ),
    PoliticalPartyCatalog.honestHairplugsID: Spec(
      primary: Pigment(
        label: "Presidential Blue",
        lightFill: Color(red: 0.067, green: 0.227, blue: 0.514),
        lightWheelInk: Color(red: 0.031, green: 0.145, blue: 0.369),
        darkFill: Color(red: 0.588, green: 0.804, blue: 1.000),
        darkWheelInk: Color(red: 0.698, green: 0.859, blue: 1.000)
      ),
      opposite: Pigment(
        label: "Burnished Copper",
        lightFill: Color(red: 0.451, green: 0.200, blue: 0.024),
        lightWheelInk: Color(red: 0.306, green: 0.125, blue: 0.008),
        darkFill: Color(red: 0.996, green: 0.753, blue: 0.443),
        darkWheelInk: Color(red: 1.000, green: 0.824, blue: 0.569)
      )
    ),
    PoliticalPartyCatalog.cryptoKeepersID: Spec(
      primary: Pigment(
        label: "Ledger Emerald",
        lightFill: Color(red: 0.043, green: 0.318, blue: 0.125),
        lightWheelInk: Color(red: 0.012, green: 0.208, blue: 0.075),
        darkFill: Color(red: 0.525, green: 0.918, blue: 0.635),
        darkWheelInk: Color(red: 0.643, green: 0.949, blue: 0.729)
      ),
      opposite: Pigment(
        label: "Deep Mulberry",
        lightFill: Color(red: 0.467, green: 0.094, blue: 0.310),
        lightWheelInk: Color(red: 0.318, green: 0.043, blue: 0.204),
        darkFill: Color(red: 0.980, green: 0.635, blue: 0.847),
        darkWheelInk: Color(red: 0.996, green: 0.757, blue: 0.902)
      )
    ),
    PoliticalPartyCatalog.bleachedBrassID: Spec(
      primary: Pigment(
        label: "Burnished Brass Gold",
        lightFill: Color(red: 0.392, green: 0.263, blue: 0.008),
        lightWheelInk: Color(red: 0.247, green: 0.161, blue: 0.000),
        darkFill: Color(red: 0.976, green: 0.827, blue: 0.365),
        darkWheelInk: Color(red: 0.988, green: 0.875, blue: 0.494)
      ),
      opposite: Pigment(
        label: "Royal Indigo",
        lightFill: Color(red: 0.149, green: 0.180, blue: 0.518),
        lightWheelInk: Color(red: 0.086, green: 0.106, blue: 0.373),
        darkFill: Color(red: 0.682, green: 0.753, blue: 1.000),
        darkWheelInk: Color(red: 0.784, green: 0.835, blue: 1.000)
      )
    ),
    PoliticalPartyCatalog.eyesWideShutID: Spec(
      primary: Pigment(
        label: "Black-Tie Charcoal",
        lightFill: Color(red: 0.165, green: 0.173, blue: 0.192),
        lightWheelInk: Color(red: 0.098, green: 0.106, blue: 0.122),
        darkFill: Color(red: 0.796, green: 0.812, blue: 0.843),
        darkWheelInk: Color(red: 0.863, green: 0.875, blue: 0.902)
      ),
      opposite: Pigment(
        label: "Champagne Bronze",
        lightFill: Color(red: 0.388, green: 0.247, blue: 0.067),
        lightWheelInk: Color(red: 0.251, green: 0.153, blue: 0.027),
        darkFill: Color(red: 0.969, green: 0.824, blue: 0.561),
        darkWheelInk: Color(red: 0.984, green: 0.878, blue: 0.675)
      )
    ),
    PoliticalPartyCatalog.hornedUpID: Spec(
      primary: Pigment(
        label: "Theatrical Rose-Pink",
        lightFill: Color(red: 0.529, green: 0.071, blue: 0.345),
        lightWheelInk: Color(red: 0.345, green: 0.024, blue: 0.212),
        darkFill: Color(red: 1.000, green: 0.624, blue: 0.855),
        darkWheelInk: Color(red: 1.000, green: 0.757, blue: 0.914)
      ),
      opposite: Pigment(
        label: "Deep Viridian",
        lightFill: Color(red: 0.024, green: 0.310, blue: 0.212),
        lightWheelInk: Color(red: 0.008, green: 0.204, blue: 0.137),
        darkFill: Color(red: 0.486, green: 0.910, blue: 0.761),
        darkWheelInk: Color(red: 0.608, green: 0.945, blue: 0.831)
      )
    ),
  ]

  private static let fallbackSpec = specs[PoliticalPartyCatalog.hornedUpID]!

  public static func swatch(
    for partyId: String,
    isDarkChrome: Bool,
    isDarkDial: Bool,
    useRivalVariant: Bool = false
  ) -> PartyColorSwatch {
    let spec = specs[partyId] ?? fallbackSpec
    let pigment = useRivalVariant ? spec.opposite : spec.primary
    return PartyColorSwatch(
      partyId: partyId,
      label: pigment.label,
      fill: isDarkChrome ? pigment.darkFill : pigment.lightFill,
      dialInlay: isDarkDial ? pigment.darkFill : pigment.lightFill,
      wheelInk: isDarkDial ? pigment.darkWheelInk : pigment.lightWheelInk,
      isRivalVariant: useRivalVariant
    )
  }

  public static func resolveMatchup(
    yourPartyId: String,
    opponentPartyId: String?,
    isDarkChrome: Bool,
    isDarkDial: Bool
  ) -> MatchupPartyColors {
    let oppId = opponentPartyId ?? yourPartyId
    let isSameTeam = oppId == yourPartyId
    return MatchupPartyColors(
      you: swatch(
        for: yourPartyId,
        isDarkChrome: isDarkChrome,
        isDarkDial: isDarkDial,
        useRivalVariant: false
      ),
      opponent: swatch(
        for: oppId,
        isDarkChrome: isDarkChrome,
        isDarkDial: isDarkDial,
        useRivalVariant: isSameTeam
      )
    )
  }
}

/// Abstracted theme tokens for Surrealpolitik V2 (Modular Stage & UI/UX Chrome + Pinwheel Finishes + Debate Curtains).
/// Driven cleanly via SwiftUI `EnvironmentValues` from the active player's `StageLook`.
public struct SurrealpolitikTheme: Equatable, Sendable {
  public struct Palette: Equatable, Sendable {
    // Global semantic color law (consistent on every screen, calibrated for WCAG AAA per chrome)
    public let youGold: Color
    public let youGoldDeep: Color
    public let youGoldSurface: Color
    public let youOxblood: Color
    public let partyBrass: Color
    public let oppCobalt: Color
    public let oppCobaltDeep: Color
    public let oppCobaltSurface: Color
    public let winEmerald: Color
    public let loseCrimson: Color
    public let urgentCrimson: Color

    // Fine Cotton Broadsheet theater surfaces
    public let curtainRed: Color
    public let curtainShadow: Color
    public let stageSunlitTop: Color
    public let stageSunlitMid: Color
    public let stageSunlitBottom: Color
    public let stageBoards: Color
    public let stageBoardsLine: Color
    public let spotlightWarm: Color

    // Midnight Grand Opera dark-stage & Gilded Footlights tokens
    public let operaNightTop: Color
    public let operaNightMid: Color
    public let operaNightBottom: Color
    public let operaBrassRule: Color
    public let operaDaylightAmbient: Color
    public let footlightGlowMid: Color
    public let footlightGlowBase: Color
    public let footlightBeamGold: Color
    public let footlightMoteGold: Color
    public let darkStageYouSpotlight: Color
    public let darkStageOppSpotlight: Color
    public let darkStageSoloSpotlight: Color
    public let darkStageRevealStar: Color

    // Parlor Emerald Speakeasy dark-stage & Emerald Gaslight tokens
    public let speakeasyTop: Color
    public let speakeasyMid: Color
    public let speakeasyBottom: Color
    public let gaslightBeamEmerald: Color
    public let gaslightMoteChampagne: Color

    // Interactive control elevation tokens: quiet recessed inactive -> bright lifted selected (strict WCAG AAA)
    public let controlInactiveFill: Color
    public let controlSelectedFill: Color
    public let controlSelectedTabFill: Color
    public let controlSelectedTabInk: Color
    public let controlSelectedBorder: Color

    // Editorial iOS chrome (headers, sheets, pills, primary CTAs, typography)
    public let vellumSheet: Color
    public let vellumElevated: Color
    public let lockedStone: Color
    public let hudEspresso: Color
    public let hudBorder: Color
    public let brassAccent: Color
    public let brassSoft: Color
    public let inkPrimary: Color
    public let inkSecondary: Color
    public let inkMuted: Color
    public let inkOnDark: Color
    public let hairline: Color
    public let doubleRule: Color
    public let paperGrainOpacity: Double

    // Unified WCAG AAA rank seals (Standings, Hall of Fame, Season Badges)
    public let medalGold: Color
    public let medalGoldSurface: Color
    public let medalSilver: Color
    public let medalSilverSurface: Color
    public let medalBronze: Color
    public let medalBronzeSurface: Color
    public let medalBronzeBorder: Color
    public let medalSlate: Color
    public let medalSlateSurface: Color
    public let medalSlateBorder: Color

    // Neutral archival ink ramp for global Meta Reports charts (never borrows semantic colors)
    public let chartInkStrong: Color
    public let chartInkMid: Color
    public let chartInkLight: Color
    public let chartTrack: Color

    // Art Deco brass bezel & debate curtain accents
    public let brassGoldBright: Color
    public let brassGoldMid: Color
    public let brassGoldDeep: Color
    public let curtainLinenBase: Color
    public let curtainLinenPleat: Color

    // Old-school 1920s movie-palace marquee CTA tokens (strictly WCAG AAA >= 7.0:1 across all chromes)
    public let primaryActionFill: Color
    public let primaryActionInk: Color
    public let primaryActionBorder: Color
    public let primaryActionInnerRule: Color
    public let escalationActionFill: Color
    public let escalationActionInk: Color
    public let escalationActionBorder: Color
    public let destructiveActionFill: Color
    public let destructiveActionInk: Color

    public static let lightSurrealTheater = Palette(
      youGold: Color(red: 0.541, green: 0.200, blue: 0.031),
      youGoldDeep: Color(red: 0.451, green: 0.161, blue: 0.024),
      youGoldSurface: Color(red: 0.996, green: 0.953, blue: 0.918),
      youOxblood: Color(red: 0.125, green: 0.114, blue: 0.106),
      partyBrass: Color(red: 0.345, green: 0.216, blue: 0.012),
      oppCobalt: Color(red: 0.043, green: 0.255, blue: 0.294),
      oppCobaltDeep: Color(red: 0.027, green: 0.200, blue: 0.235),
      oppCobaltSurface: Color(red: 0.914, green: 0.961, blue: 0.965),
      winEmerald: Color(red: 0.035, green: 0.335, blue: 0.145),
      loseCrimson: Color(red: 0.580, green: 0.067, blue: 0.067),
      urgentCrimson: Color(red: 0.569, green: 0.063, blue: 0.063),
      curtainRed: Color(red: 0.918, green: 0.910, blue: 0.882),
      curtainShadow: Color(red: 0.839, green: 0.827, blue: 0.788),
      stageSunlitTop: Color(red: 1.0, green: 1.0, blue: 1.0),
      stageSunlitMid: Color(red: 0.988, green: 0.984, blue: 0.973),
      stageSunlitBottom: Color(red: 0.965, green: 0.961, blue: 0.941),
      stageBoards: Color(red: 0.957, green: 0.949, blue: 0.925),
      stageBoardsLine: Color(red: 0.784, green: 0.769, blue: 0.729),
      spotlightWarm: Color(red: 1.0, green: 0.976, blue: 0.922),
      operaNightTop: Color(red: 0.055, green: 0.067, blue: 0.145),
      operaNightMid: Color(red: 0.086, green: 0.098, blue: 0.200),
      operaNightBottom: Color(red: 0.125, green: 0.114, blue: 0.192),
      operaBrassRule: Color(red: 0.86, green: 0.68, blue: 0.30),
      operaDaylightAmbient: Color(red: 0.64, green: 0.74, blue: 0.95),
      footlightGlowMid: Color(red: 0.94, green: 0.74, blue: 0.34),
      footlightGlowBase: Color(red: 0.98, green: 0.80, blue: 0.40),
      footlightBeamGold: Color(red: 0.98, green: 0.84, blue: 0.48),
      footlightMoteGold: Color(red: 0.99, green: 0.87, blue: 0.54),
      darkStageYouSpotlight: Color(red: 0.96, green: 0.76, blue: 0.36),
      darkStageOppSpotlight: Color(red: 0.45, green: 0.66, blue: 0.98),
      darkStageSoloSpotlight: Color(red: 0.98, green: 0.85, blue: 0.52),
      darkStageRevealStar: Color(red: 1.0, green: 0.949, blue: 0.761),
      speakeasyTop: Color(red: 0.027, green: 0.118, blue: 0.090),
      speakeasyMid: Color(red: 0.047, green: 0.176, blue: 0.133),
      speakeasyBottom: Color(red: 0.075, green: 0.212, blue: 0.149),
      gaslightBeamEmerald: Color(red: 0.565, green: 0.894, blue: 0.682),
      gaslightMoteChampagne: Color(red: 0.984, green: 0.914, blue: 0.659),
      controlInactiveFill: Color(red: 0.918, green: 0.910, blue: 0.886),
      controlSelectedFill: Color(red: 1.0, green: 1.0, blue: 1.0),
      controlSelectedTabFill: Color(red: 1.0, green: 1.0, blue: 1.0),
      controlSelectedTabInk: Color(red: 0.078, green: 0.082, blue: 0.094),
      controlSelectedBorder: Color(red: 0.451, green: 0.161, blue: 0.024),
      vellumSheet: Color(red: 0.988, green: 0.984, blue: 0.973),
      vellumElevated: Color(red: 1.0, green: 1.0, blue: 1.0),
      lockedStone: Color(red: 0.945, green: 0.941, blue: 0.925),
      hudEspresso: Color(red: 0.078, green: 0.082, blue: 0.094),
      hudBorder: Color(red: 0.839, green: 0.831, blue: 0.808),
      brassAccent: Color(red: 0.188, green: 0.196, blue: 0.220),
      brassSoft: Color(red: 0.910, green: 0.902, blue: 0.875),
      inkPrimary: Color(red: 0.078, green: 0.082, blue: 0.094),
      inkSecondary: Color(red: 0.215, green: 0.227, blue: 0.255),
      inkMuted: Color(red: 0.298, green: 0.314, blue: 0.341),
      inkOnDark: Color(red: 1.0, green: 1.0, blue: 1.0),
      hairline: Color(red: 0.839, green: 0.831, blue: 0.808),
      doubleRule: Color(red: 0.729, green: 0.714, blue: 0.682),
      paperGrainOpacity: 0.22,
      medalGold: Color(red: 0.420, green: 0.282, blue: 0.020),
      medalGoldSurface: Color(red: 0.992, green: 0.961, blue: 0.875),
      medalSilver: Color(red: 0.255, green: 0.286, blue: 0.333),
      medalSilverSurface: Color(red: 0.937, green: 0.945, blue: 0.957),
      medalBronze: Color(red: 0.369, green: 0.271, blue: 0.145),
      medalBronzeSurface: Color(red: 0.941, green: 0.910, blue: 0.855),
      medalBronzeBorder: Color(red: 0.796, green: 0.718, blue: 0.596),
      medalSlate: Color(red: 0.263, green: 0.290, blue: 0.325),
      medalSlateSurface: Color(red: 0.925, green: 0.933, blue: 0.945),
      medalSlateBorder: Color(red: 0.788, green: 0.808, blue: 0.839),
      chartInkStrong: Color(red: 0.165, green: 0.176, blue: 0.200),
      chartInkMid: Color(red: 0.341, green: 0.361, blue: 0.396),
      chartInkLight: Color(red: 0.553, green: 0.569, blue: 0.596),
      chartTrack: Color(red: 0.922, green: 0.918, blue: 0.902),
      brassGoldBright: Color(red: 0.878, green: 0.741, blue: 0.412),
      brassGoldMid: Color(red: 0.714, green: 0.545, blue: 0.204),
      brassGoldDeep: Color(red: 0.353, green: 0.231, blue: 0.039),
      curtainLinenBase: Color(red: 0.976, green: 0.961, blue: 0.929),
      curtainLinenPleat: Color(red: 0.906, green: 0.878, blue: 0.824),
      primaryActionFill: Color(red: 0.400, green: 0.059, blue: 0.090),
      primaryActionInk: Color(red: 1.0, green: 0.984, blue: 0.945),
      primaryActionBorder: Color(red: 0.855, green: 0.675, blue: 0.255),
      primaryActionInnerRule: Color(red: 0.945, green: 0.808, blue: 0.431),
      escalationActionFill: Color(red: 0.898, green: 0.729, blue: 0.298),
      escalationActionInk: Color(red: 0.082, green: 0.055, blue: 0.039),
      escalationActionBorder: Color(red: 0.400, green: 0.059, blue: 0.090),
      destructiveActionFill: Color(red: 0.580, green: 0.067, blue: 0.067),
      destructiveActionInk: Color(red: 1.0, green: 0.992, blue: 0.980)
    )

    /// Warm antiqued parchment broadsheet with burnished brass double-rules (Pass Lv 6).
    /// Calibrated strictly to WCAG AAA (>= 7.0:1) across every foreground/background surface.
    public static let parchmentGildedTheater = Palette(
      youGold: Color(red: 0.502, green: 0.196, blue: 0.024),
      youGoldDeep: Color(red: 0.420, green: 0.161, blue: 0.020),
      youGoldSurface: Color(red: 0.984, green: 0.929, blue: 0.824),
      youOxblood: Color(red: 0.125, green: 0.114, blue: 0.106),
      partyBrass: Color(red: 0.345, green: 0.216, blue: 0.012),
      oppCobalt: Color(red: 0.035, green: 0.235, blue: 0.275),
      oppCobaltDeep: Color(red: 0.024, green: 0.184, blue: 0.216),
      oppCobaltSurface: Color(red: 0.902, green: 0.945, blue: 0.937),
      winEmerald: Color(red: 0.031, green: 0.310, blue: 0.135),
      loseCrimson: Color(red: 0.561, green: 0.063, blue: 0.063),
      urgentCrimson: Color(red: 0.549, green: 0.059, blue: 0.059),
      curtainRed: Color(red: 0.918, green: 0.910, blue: 0.882),
      curtainShadow: Color(red: 0.839, green: 0.827, blue: 0.788),
      stageSunlitTop: Color(red: 0.992, green: 0.973, blue: 0.929),
      stageSunlitMid: Color(red: 0.976, green: 0.949, blue: 0.894),
      stageSunlitBottom: Color(red: 0.945, green: 0.910, blue: 0.839),
      stageBoards: Color(red: 0.933, green: 0.898, blue: 0.824),
      stageBoardsLine: Color(red: 0.745, green: 0.663, blue: 0.494),
      spotlightWarm: Color(red: 1.0, green: 0.961, blue: 0.863),
      operaNightTop: Color(red: 0.055, green: 0.067, blue: 0.145),
      operaNightMid: Color(red: 0.086, green: 0.098, blue: 0.200),
      operaNightBottom: Color(red: 0.125, green: 0.114, blue: 0.192),
      operaBrassRule: Color(red: 0.86, green: 0.68, blue: 0.30),
      operaDaylightAmbient: Color(red: 0.64, green: 0.74, blue: 0.95),
      footlightGlowMid: Color(red: 0.94, green: 0.74, blue: 0.34),
      footlightGlowBase: Color(red: 0.98, green: 0.80, blue: 0.40),
      footlightBeamGold: Color(red: 0.98, green: 0.84, blue: 0.48),
      footlightMoteGold: Color(red: 0.99, green: 0.87, blue: 0.54),
      darkStageYouSpotlight: Color(red: 0.96, green: 0.76, blue: 0.36),
      darkStageOppSpotlight: Color(red: 0.45, green: 0.66, blue: 0.98),
      darkStageSoloSpotlight: Color(red: 0.98, green: 0.85, blue: 0.52),
      darkStageRevealStar: Color(red: 1.0, green: 0.949, blue: 0.761),
      speakeasyTop: Color(red: 0.027, green: 0.118, blue: 0.090),
      speakeasyMid: Color(red: 0.047, green: 0.176, blue: 0.133),
      speakeasyBottom: Color(red: 0.075, green: 0.212, blue: 0.149),
      gaslightBeamEmerald: Color(red: 0.565, green: 0.894, blue: 0.682),
      gaslightMoteChampagne: Color(red: 0.984, green: 0.914, blue: 0.659),
      controlInactiveFill: Color(red: 0.902, green: 0.863, blue: 0.784),
      controlSelectedFill: Color(red: 1.0, green: 0.992, blue: 0.965),
      controlSelectedTabFill: Color(red: 1.0, green: 0.992, blue: 0.965),
      controlSelectedTabInk: Color(red: 0.118, green: 0.086, blue: 0.059),
      controlSelectedBorder: Color(red: 0.420, green: 0.161, blue: 0.020),
      vellumSheet: Color(red: 0.969, green: 0.941, blue: 0.882),
      vellumElevated: Color(red: 0.992, green: 0.973, blue: 0.925),
      lockedStone: Color(red: 0.918, green: 0.882, blue: 0.808),
      hudEspresso: Color(red: 0.157, green: 0.114, blue: 0.075),
      hudBorder: Color(red: 0.769, green: 0.678, blue: 0.494),
      brassAccent: Color(red: 0.451, green: 0.314, blue: 0.075),
      brassSoft: Color(red: 0.937, green: 0.882, blue: 0.741),
      inkPrimary: Color(red: 0.118, green: 0.086, blue: 0.059),
      inkSecondary: Color(red: 0.220, green: 0.172, blue: 0.120),
      inkMuted: Color(red: 0.314, green: 0.251, blue: 0.184),
      inkOnDark: Color(red: 0.996, green: 0.980, blue: 0.941),
      hairline: Color(red: 0.788, green: 0.698, blue: 0.510),
      doubleRule: Color(red: 0.698, green: 0.561, blue: 0.286),
      paperGrainOpacity: 0.28,
      medalGold: Color(red: 0.400, green: 0.263, blue: 0.016),
      medalGoldSurface: Color(red: 0.980, green: 0.933, blue: 0.800),
      medalSilver: Color(red: 0.251, green: 0.275, blue: 0.314),
      medalSilverSurface: Color(red: 0.925, green: 0.918, blue: 0.898),
      medalBronze: Color(red: 0.353, green: 0.251, blue: 0.125),
      medalBronzeSurface: Color(red: 0.933, green: 0.882, blue: 0.804),
      medalBronzeBorder: Color(red: 0.761, green: 0.659, blue: 0.494),
      medalSlate: Color(red: 0.267, green: 0.251, blue: 0.239),
      medalSlateSurface: Color(red: 0.918, green: 0.902, blue: 0.871),
      medalSlateBorder: Color(red: 0.765, green: 0.729, blue: 0.659),
      chartInkStrong: Color(red: 0.196, green: 0.153, blue: 0.106),
      chartInkMid: Color(red: 0.376, green: 0.314, blue: 0.239),
      chartInkLight: Color(red: 0.569, green: 0.494, blue: 0.400),
      chartTrack: Color(red: 0.898, green: 0.859, blue: 0.780),
      brassGoldBright: Color(red: 0.890, green: 0.745, blue: 0.384),
      brassGoldMid: Color(red: 0.714, green: 0.545, blue: 0.196),
      brassGoldDeep: Color(red: 0.345, green: 0.220, blue: 0.035),
      curtainLinenBase: Color(red: 0.965, green: 0.933, blue: 0.867),
      curtainLinenPleat: Color(red: 0.898, green: 0.855, blue: 0.776),
      primaryActionFill: Color(red: 0.400, green: 0.059, blue: 0.090),
      primaryActionInk: Color(red: 1.0, green: 0.984, blue: 0.945),
      primaryActionBorder: Color(red: 0.855, green: 0.675, blue: 0.255),
      primaryActionInnerRule: Color(red: 0.945, green: 0.808, blue: 0.431),
      escalationActionFill: Color(red: 0.898, green: 0.729, blue: 0.298),
      escalationActionInk: Color(red: 0.082, green: 0.055, blue: 0.039),
      escalationActionBorder: Color(red: 0.400, green: 0.059, blue: 0.090),
      destructiveActionFill: Color(red: 0.561, green: 0.063, blue: 0.063),
      destructiveActionInk: Color(red: 0.996, green: 0.980, blue: 0.941)
    )

    /// Lacquered midnight-velvet playbill chrome with champagne-gold brass CTAs (Pass Lv 11 Capstone).
    /// Every foreground/background pair is calibrated strictly to WCAG AAA (>= 7.0:1).
    public static let velvetPlaybillTheater = Palette(
      youGold: Color(red: 0.961, green: 0.765, blue: 0.373),
      youGoldDeep: Color(red: 0.988, green: 0.863, blue: 0.580),
      youGoldSurface: Color(red: 0.145, green: 0.118, blue: 0.078),
      youOxblood: Color(red: 0.945, green: 0.914, blue: 0.843),
      partyBrass: Color(red: 0.945, green: 0.788, blue: 0.384),
      oppCobalt: Color(red: 0.502, green: 0.859, blue: 0.902),
      oppCobaltDeep: Color(red: 0.659, green: 0.925, blue: 0.953),
      oppCobaltSurface: Color(red: 0.059, green: 0.149, blue: 0.173),
      winEmerald: Color(red: 0.478, green: 0.914, blue: 0.659),
      loseCrimson: Color(red: 1.000, green: 0.635, blue: 0.635),
      urgentCrimson: Color(red: 1.000, green: 0.600, blue: 0.600),
      curtainRed: Color(red: 0.196, green: 0.086, blue: 0.118),
      curtainShadow: Color(red: 0.118, green: 0.051, blue: 0.075),
      stageSunlitTop: Color(red: 1.0, green: 1.0, blue: 1.0),
      stageSunlitMid: Color(red: 0.988, green: 0.984, blue: 0.973),
      stageSunlitBottom: Color(red: 0.965, green: 0.961, blue: 0.941),
      stageBoards: Color(red: 0.157, green: 0.125, blue: 0.118),
      stageBoardsLine: Color(red: 0.494, green: 0.388, blue: 0.212),
      spotlightWarm: Color(red: 1.0, green: 0.914, blue: 0.710),
      operaNightTop: Color(red: 0.055, green: 0.067, blue: 0.145),
      operaNightMid: Color(red: 0.086, green: 0.098, blue: 0.200),
      operaNightBottom: Color(red: 0.125, green: 0.114, blue: 0.192),
      operaBrassRule: Color(red: 0.86, green: 0.68, blue: 0.30),
      operaDaylightAmbient: Color(red: 0.64, green: 0.74, blue: 0.95),
      footlightGlowMid: Color(red: 0.94, green: 0.74, blue: 0.34),
      footlightGlowBase: Color(red: 0.98, green: 0.80, blue: 0.40),
      footlightBeamGold: Color(red: 0.98, green: 0.84, blue: 0.48),
      footlightMoteGold: Color(red: 0.99, green: 0.87, blue: 0.54),
      darkStageYouSpotlight: Color(red: 0.96, green: 0.76, blue: 0.36),
      darkStageOppSpotlight: Color(red: 0.45, green: 0.66, blue: 0.98),
      darkStageSoloSpotlight: Color(red: 0.98, green: 0.85, blue: 0.52),
      darkStageRevealStar: Color(red: 1.0, green: 0.949, blue: 0.761),
      speakeasyTop: Color(red: 0.027, green: 0.118, blue: 0.090),
      speakeasyMid: Color(red: 0.047, green: 0.176, blue: 0.133),
      speakeasyBottom: Color(red: 0.075, green: 0.212, blue: 0.149),
      gaslightBeamEmerald: Color(red: 0.565, green: 0.894, blue: 0.682),
      gaslightMoteChampagne: Color(red: 0.984, green: 0.914, blue: 0.659),
      controlInactiveFill: Color(red: 0.067, green: 0.078, blue: 0.141),
      controlSelectedFill: Color(red: 0.196, green: 0.227, blue: 0.365),
      controlSelectedTabFill: Color(red: 0.886, green: 0.725, blue: 0.353),
      controlSelectedTabInk: Color(red: 0.067, green: 0.075, blue: 0.125),
      controlSelectedBorder: Color(red: 0.941, green: 0.788, blue: 0.420),
      vellumSheet: Color(red: 0.071, green: 0.082, blue: 0.149),
      vellumElevated: Color(red: 0.106, green: 0.125, blue: 0.220),
      lockedStone: Color(red: 0.137, green: 0.157, blue: 0.259),
      hudEspresso: Color(red: 0.886, green: 0.725, blue: 0.353),
      hudBorder: Color(red: 0.314, green: 0.286, blue: 0.388),
      brassAccent: Color(red: 0.886, green: 0.725, blue: 0.353),
      brassSoft: Color(red: 0.220, green: 0.188, blue: 0.141),
      inkPrimary: Color(red: 0.980, green: 0.961, blue: 0.914),
      inkSecondary: Color(red: 0.875, green: 0.831, blue: 0.749),
      inkMuted: Color(red: 0.769, green: 0.729, blue: 0.659),
      inkOnDark: Color(red: 0.055, green: 0.063, blue: 0.106),
      hairline: Color(red: 0.255, green: 0.247, blue: 0.353),
      doubleRule: Color(red: 0.722, green: 0.576, blue: 0.282),
      paperGrainOpacity: 0.0,
      medalGold: Color(red: 0.980, green: 0.839, blue: 0.478),
      medalGoldSurface: Color(red: 0.180, green: 0.149, blue: 0.102),
      medalSilver: Color(red: 0.831, green: 0.867, blue: 0.910),
      medalSilverSurface: Color(red: 0.137, green: 0.165, blue: 0.239),
      medalBronze: Color(red: 0.933, green: 0.745, blue: 0.561),
      medalBronzeSurface: Color(red: 0.180, green: 0.137, blue: 0.110),
      medalBronzeBorder: Color(red: 0.541, green: 0.396, blue: 0.263),
      medalSlate: Color(red: 0.784, green: 0.820, blue: 0.875),
      medalSlateSurface: Color(red: 0.137, green: 0.157, blue: 0.220),
      medalSlateBorder: Color(red: 0.286, green: 0.322, blue: 0.400),
      chartInkStrong: Color(red: 0.937, green: 0.906, blue: 0.839),
      chartInkMid: Color(red: 0.722, green: 0.690, blue: 0.627),
      chartInkLight: Color(red: 0.486, green: 0.471, blue: 0.549),
      chartTrack: Color(red: 0.149, green: 0.169, blue: 0.271),
      brassGoldBright: Color(red: 0.945, green: 0.816, blue: 0.486),
      brassGoldMid: Color(red: 0.769, green: 0.600, blue: 0.247),
      brassGoldDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
      curtainLinenBase: Color(red: 0.976, green: 0.961, blue: 0.929),
      curtainLinenPleat: Color(red: 0.906, green: 0.878, blue: 0.824),
      primaryActionFill: Color(red: 0.400, green: 0.059, blue: 0.090),
      primaryActionInk: Color(red: 1.0, green: 0.984, blue: 0.945),
      primaryActionBorder: Color(red: 0.933, green: 0.776, blue: 0.369),
      primaryActionInnerRule: Color(red: 0.965, green: 0.847, blue: 0.494),
      escalationActionFill: Color(red: 0.925, green: 0.769, blue: 0.345),
      escalationActionInk: Color(red: 0.082, green: 0.055, blue: 0.039),
      escalationActionBorder: Color(red: 0.510, green: 0.090, blue: 0.125),
      destructiveActionFill: Color(red: 0.580, green: 0.067, blue: 0.067),
      destructiveActionInk: Color(red: 1.0, green: 0.992, blue: 0.980)
    )

    public func color(forRGB rgb: Int) -> Color {
      let c = TintGamut.channels(rgb)
      return Color(
        red: Double(c.r) / 255.0,
        green: Double(c.g) / 255.0,
        blue: Double(c.b) / 255.0
      )
    }

    public func contrastingInk(forRGB rgb: Int) -> Color {
      TintGamut.luma(of: rgb) > 155
        ? Color(red: 0.078, green: 0.082, blue: 0.094)
        : Color(red: 1.0, green: 1.0, blue: 1.0)
    }

    /// Returns the paired WCAG AAA (`>= 7.0:1`) light ivory or deep espresso text color for any
    /// custom curtain RGB clamped via `TintGamut`.
    public func curtainContrastingInk(forRGB rgb: Int) -> Color {
      let clamped = TintGamut.clampCurtainRGB(rgb)
      return color(forRGB: TintGamut.curtainContrastingInkRGB(for: clamped))
    }

    public func accessoryColor(for name: String) -> Color {
      if let preset = AccessoryPalette(rawValue: name) {
        return color(forRGB: preset.rgb)
      }
      return brassAccent
    }

    public func accessoryARGB(for name: String) -> UInt32 {
      let rgb = AccessoryPalette(rawValue: name)?.rgb ?? AccessoryPalette.vermilion.rgb
      return 0xFF00_0000 | UInt32(rgb & 0xFF_FFFF)
    }
  }

  /// Independent visual finish for the Brass Pinwheel dial so players can mix & match any
  /// Pinwheel Finish with any UI Chrome while keeping strict WCAG AAA (`>= 7.0:1`) legibility.
  public struct PinwheelStyle: Equatable, Sendable {
    public let id: String
    public let isDarkDial: Bool
    public let activeWedgeFill: Color
    public let baseWedgeFill: Color
    public let focusedWedgeFill: Color
    public let lockedWedgeFill: Color
    public let shutterFill: Color
    public let shutterHatchInk: Color
    public let spokeStroke: Color
    public let focusedStroke: Color
    public let outerRimStroke: Color
    public let innerFiligreeStroke: Color
    public let activeArcStroke: Color
    public let activeTitleInk: Color
    public let lockedTitleInk: Color
    public let metaInk: Color
    public let baseMetaInk: Color
    public let partyMetaInk: Color
    public let winInk: Color
    public let loseInk: Color
    public let castPillBackground: Color
    public let castPillInk: Color
    public let hubOuterFill: Color
    public let hubOuterStroke: Color
    public let hubInnerFill: Color
    public let hubInnerStroke: Color
    public let hubIconInk: Color
    public let hubHoldInk: Color
    public let hubSparkleInk: Color
    public let jewelYouFill: Color
    public let jewelPartyFill: Color
    public let jewelOppFill: Color
    public let jewelInk: Color
    public let jewelBorder: Color

    public init(
      id: String,
      isDarkDial: Bool,
      activeWedgeFill: Color,
      baseWedgeFill: Color,
      focusedWedgeFill: Color,
      lockedWedgeFill: Color,
      shutterFill: Color? = nil,
      shutterHatchInk: Color? = nil,
      spokeStroke: Color,
      focusedStroke: Color,
      outerRimStroke: Color,
      innerFiligreeStroke: Color,
      activeArcStroke: Color,
      activeTitleInk: Color,
      lockedTitleInk: Color,
      metaInk: Color,
      baseMetaInk: Color,
      partyMetaInk: Color? = nil,
      winInk: Color,
      loseInk: Color,
      castPillBackground: Color,
      castPillInk: Color,
      hubOuterFill: Color,
      hubOuterStroke: Color,
      hubInnerFill: Color,
      hubInnerStroke: Color,
      hubIconInk: Color,
      hubHoldInk: Color,
      hubSparkleInk: Color,
      jewelYouFill: Color,
      jewelPartyFill: Color? = nil,
      jewelOppFill: Color,
      jewelInk: Color,
      jewelBorder: Color
    ) {
      self.id = id
      self.isDarkDial = isDarkDial
      self.activeWedgeFill = activeWedgeFill
      self.baseWedgeFill = baseWedgeFill
      self.focusedWedgeFill = focusedWedgeFill
      self.lockedWedgeFill = lockedWedgeFill
      self.shutterFill = shutterFill ?? lockedWedgeFill
      self.shutterHatchInk = shutterHatchInk ?? lockedTitleInk
      self.spokeStroke = spokeStroke
      self.focusedStroke = focusedStroke
      self.outerRimStroke = outerRimStroke
      self.innerFiligreeStroke = innerFiligreeStroke
      self.activeArcStroke = activeArcStroke
      self.activeTitleInk = activeTitleInk
      self.lockedTitleInk = lockedTitleInk
      self.metaInk = metaInk
      self.baseMetaInk = baseMetaInk
      self.partyMetaInk = partyMetaInk ?? baseMetaInk
      self.winInk = winInk
      self.loseInk = loseInk
      self.castPillBackground = castPillBackground
      self.castPillInk = castPillInk
      self.hubOuterFill = hubOuterFill
      self.hubOuterStroke = hubOuterStroke
      self.hubInnerFill = hubInnerFill
      self.hubInnerStroke = hubInnerStroke
      self.hubIconInk = hubIconInk
      self.hubHoldInk = hubHoldInk
      self.hubSparkleInk = hubSparkleInk
      self.jewelYouFill = jewelYouFill
      self.jewelPartyFill = jewelPartyFill ?? jewelYouFill
      self.jewelOppFill = jewelOppFill
      self.jewelInk = jewelInk
      self.jewelBorder = jewelBorder
    }

    public static let classicVellum = PinwheelStyle(
      id: StageCatalog.classicVellumPinwheelId,
      isDarkDial: false,
      activeWedgeFill: Color(red: 0.998, green: 0.994, blue: 0.984),
      baseWedgeFill: Color(red: 0.996, green: 0.984, blue: 0.965),
      focusedWedgeFill: Color(red: 0.988, green: 0.961, blue: 0.902),
      lockedWedgeFill: Color(red: 0.875, green: 0.867, blue: 0.843),
      shutterFill: Color(red: 0.875, green: 0.867, blue: 0.843),
      shutterHatchInk: Color(red: 0.212, green: 0.220, blue: 0.243),
      spokeStroke: Color(red: 0.267, green: 0.282, blue: 0.314).opacity(0.55),
      focusedStroke: Color(red: 0.078, green: 0.082, blue: 0.094),
      outerRimStroke: Color(red: 0.267, green: 0.282, blue: 0.314).opacity(0.60),
      innerFiligreeStroke: Color(red: 0.729, green: 0.714, blue: 0.682).opacity(0.75),
      activeArcStroke: Color(red: 0.078, green: 0.082, blue: 0.094),
      activeTitleInk: Color(red: 0.067, green: 0.071, blue: 0.082),
      lockedTitleInk: Color(red: 0.110, green: 0.118, blue: 0.137),
      metaInk: Color(red: 0.157, green: 0.169, blue: 0.196),
      baseMetaInk: Color(red: 0.125, green: 0.114, blue: 0.106),
      partyMetaInk: Color(red: 0.345, green: 0.216, blue: 0.012),
      winInk: Color(red: 0.012, green: 0.192, blue: 0.082),
      loseInk: Color(red: 0.145, green: 0.118, blue: 0.098),
      castPillBackground: Color(red: 0.067, green: 0.071, blue: 0.082),
      castPillInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      hubOuterFill: Color(red: 1.0, green: 1.0, blue: 1.0),
      hubOuterStroke: Color(red: 0.078, green: 0.082, blue: 0.094).opacity(0.78),
      hubInnerFill: Color(red: 0.988, green: 0.984, blue: 0.973),
      hubInnerStroke: Color(red: 0.353, green: 0.231, blue: 0.039),
      hubIconInk: Color(red: 0.067, green: 0.071, blue: 0.082),
      hubHoldInk: Color(red: 0.125, green: 0.114, blue: 0.106),
      hubSparkleInk: Color(red: 0.353, green: 0.231, blue: 0.039),
      jewelYouFill: Color(red: 0.125, green: 0.114, blue: 0.106),
      jewelPartyFill: Color(red: 0.345, green: 0.216, blue: 0.012),
      jewelOppFill: Color(red: 0.020, green: 0.204, blue: 0.243),
      jewelInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      jewelBorder: Color(red: 1.0, green: 1.0, blue: 1.0)
    )

    public static let brassFiligree = PinwheelStyle(
      id: StageCatalog.brassFiligreePinwheelId,
      isDarkDial: false,
      activeWedgeFill: Color(red: 0.992, green: 0.969, blue: 0.910),
      baseWedgeFill: Color(red: 0.984, green: 0.945, blue: 0.859),
      focusedWedgeFill: Color(red: 0.973, green: 0.918, blue: 0.788),
      lockedWedgeFill: Color(red: 0.875, green: 0.843, blue: 0.776),
      shutterFill: Color(red: 0.875, green: 0.843, blue: 0.776),
      shutterHatchInk: Color(red: 0.235, green: 0.184, blue: 0.118),
      spokeStroke: Color(red: 0.569, green: 0.424, blue: 0.165).opacity(0.70),
      focusedStroke: Color(red: 0.157, green: 0.114, blue: 0.075),
      outerRimStroke: Color(red: 0.569, green: 0.424, blue: 0.165),
      innerFiligreeStroke: Color(red: 0.745, green: 0.576, blue: 0.243),
      activeArcStroke: Color(red: 0.420, green: 0.282, blue: 0.047),
      activeTitleInk: Color(red: 0.086, green: 0.063, blue: 0.039),
      lockedTitleInk: Color(red: 0.114, green: 0.086, blue: 0.055),
      metaInk: Color(red: 0.176, green: 0.137, blue: 0.086),
      baseMetaInk: Color(red: 0.125, green: 0.114, blue: 0.106),
      partyMetaInk: Color(red: 0.345, green: 0.216, blue: 0.012),
      winInk: Color(red: 0.012, green: 0.192, blue: 0.082),
      loseInk: Color(red: 0.145, green: 0.118, blue: 0.098),
      castPillBackground: Color(red: 0.141, green: 0.098, blue: 0.051),
      castPillInk: Color(red: 0.996, green: 0.976, blue: 0.918),
      hubOuterFill: Color(red: 0.980, green: 0.941, blue: 0.843),
      hubOuterStroke: Color(red: 0.451, green: 0.306, blue: 0.055),
      hubInnerFill: Color(red: 0.965, green: 0.922, blue: 0.816),
      hubInnerStroke: Color(red: 0.451, green: 0.306, blue: 0.055),
      hubIconInk: Color(red: 0.118, green: 0.082, blue: 0.039),
      hubHoldInk: Color(red: 0.125, green: 0.114, blue: 0.106),
      hubSparkleInk: Color(red: 0.420, green: 0.282, blue: 0.047),
      jewelYouFill: Color(red: 0.125, green: 0.114, blue: 0.106),
      jewelPartyFill: Color(red: 0.345, green: 0.216, blue: 0.012),
      jewelOppFill: Color(red: 0.020, green: 0.196, blue: 0.235),
      jewelInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      jewelBorder: Color(red: 0.992, green: 0.969, blue: 0.910)
    )

    public static let gildedOpera = PinwheelStyle(
      id: StageCatalog.gildedOperaPinwheelId,
      isDarkDial: true,
      activeWedgeFill: Color(red: 0.145, green: 0.173, blue: 0.294),
      baseWedgeFill: Color(red: 0.165, green: 0.184, blue: 0.302),
      focusedWedgeFill: Color(red: 0.180, green: 0.196, blue: 0.310),
      lockedWedgeFill: Color(red: 0.051, green: 0.059, blue: 0.110),
      shutterFill: Color(red: 0.051, green: 0.059, blue: 0.110),
      shutterHatchInk: Color(red: 0.722, green: 0.624, blue: 0.388),
      spokeStroke: Color(red: 0.784, green: 0.624, blue: 0.298).opacity(0.65),
      focusedStroke: Color(red: 0.969, green: 0.808, blue: 0.427),
      outerRimStroke: Color(red: 0.847, green: 0.678, blue: 0.322),
      innerFiligreeStroke: Color(red: 0.941, green: 0.788, blue: 0.443).opacity(0.75),
      activeArcStroke: Color(red: 0.957, green: 0.788, blue: 0.400),
      activeTitleInk: Color(red: 0.984, green: 0.965, blue: 0.918),
      lockedTitleInk: Color(red: 0.863, green: 0.855, blue: 0.894),
      metaInk: Color(red: 0.922, green: 0.886, blue: 0.816),
      baseMetaInk: Color(red: 0.965, green: 0.941, blue: 0.886),
      partyMetaInk: Color(red: 0.961, green: 0.824, blue: 0.451),
      winInk: Color(red: 0.643, green: 0.965, blue: 0.773),
      loseInk: Color(red: 0.875, green: 0.847, blue: 0.804),
      castPillBackground: Color(red: 0.941, green: 0.792, blue: 0.435),
      castPillInk: Color(red: 0.055, green: 0.063, blue: 0.106),
      hubOuterFill: Color(red: 0.094, green: 0.110, blue: 0.196),
      hubOuterStroke: Color(red: 0.886, green: 0.725, blue: 0.353),
      hubInnerFill: Color(red: 0.157, green: 0.133, blue: 0.106),
      hubInnerStroke: Color(red: 0.941, green: 0.784, blue: 0.412),
      hubIconInk: Color(red: 0.984, green: 0.965, blue: 0.918),
      hubHoldInk: Color(red: 0.945, green: 0.914, blue: 0.843),
      hubSparkleInk: Color(red: 0.969, green: 0.835, blue: 0.494),
      jewelYouFill: Color(red: 0.945, green: 0.914, blue: 0.843),
      jewelPartyFill: Color(red: 0.945, green: 0.788, blue: 0.384),
      jewelOppFill: Color(red: 0.502, green: 0.859, blue: 0.902),
      jewelInk: Color(red: 0.055, green: 0.063, blue: 0.106),
      jewelBorder: Color(red: 0.145, green: 0.173, blue: 0.294)
    )

    /// Newsprint Horseshoe ideology wash for lit (open) and selected (focused/locked-in) wedges:
    /// - Moderate (bottom): sunlit butter-yellow -> deeper warm gold-yellow
    /// - Liberal (lower-left): sky-blue -> deeper slate blue
    /// - Radical (upper-left): blue-violet (mostly blue + touch of red-purple) -> deeper violet
    /// - Reactionary (upper-right): red-plum (mostly red + touch of blue-purple) -> deeper plum
    /// - Conservative (lower-right): rose terracotta-red -> deeper warm red
    /// Every light & dark shade is verified >= 7.76:1 WCAG AAA against all active wedge inks.
    public func wedgeFill(for ideology: Ideology, isSelected: Bool) -> Color {
      if isDarkDial {
        return switch (ideology, isSelected) {
        case (.radical, false): Color(red: 0.114, green: 0.110, blue: 0.251)
        case (.radical, true): Color(red: 0.149, green: 0.145, blue: 0.314)
        case (.liberal, false): Color(red: 0.075, green: 0.149, blue: 0.243)
        case (.liberal, true): Color(red: 0.102, green: 0.192, blue: 0.302)
        case (.moderate, false): Color(red: 0.200, green: 0.161, blue: 0.055)
        case (.moderate, true): Color(red: 0.251, green: 0.200, blue: 0.071)
        case (.conservative, false): Color(red: 0.235, green: 0.094, blue: 0.098)
        case (.conservative, true): Color(red: 0.290, green: 0.118, blue: 0.122)
        case (.reactionary, false): Color(red: 0.235, green: 0.082, blue: 0.149)
        case (.reactionary, true): Color(red: 0.290, green: 0.102, blue: 0.184)
        }
      }
      return switch (ideology, isSelected) {
      case (.radical, false): Color(red: 0.875, green: 0.886, blue: 0.980)
      case (.radical, true): Color(red: 0.816, green: 0.831, blue: 0.965)
      case (.liberal, false): Color(red: 0.882, green: 0.941, blue: 0.988)
      case (.liberal, true): Color(red: 0.808, green: 0.898, blue: 0.973)
      case (.moderate, false): Color(red: 0.992, green: 0.969, blue: 0.835)
      case (.moderate, true): Color(red: 0.969, green: 0.922, blue: 0.718)
      case (.conservative, false): Color(red: 0.984, green: 0.910, blue: 0.898)
      case (.conservative, true): Color(red: 0.957, green: 0.847, blue: 0.835)
      case (.reactionary, false): Color(red: 0.965, green: 0.878, blue: 0.918)
      case (.reactionary, true): Color(red: 0.933, green: 0.816, blue: 0.875)
      }
    }
  }

  public struct Typography: Equatable, Sendable {
    public let stageTitle: Font
    public let questionHeadline: Font
    public let questionDetail: Font
    public let hudPill: Font
    public let sliceTitle: Font
    public let sliceMeta: Font
    public let actionButton: Font
    public let jewelBadge: Font
    public let caption: Font
    public let sectionHeader: Font
    public let body: Font

    public static let editorial = Typography(
      stageTitle: .system(.title2, design: .serif, weight: .bold),
      questionHeadline: .system(.title3, design: .serif, weight: .bold),
      questionDetail: .system(.footnote, design: .default, weight: .regular),
      hudPill: .system(.caption, design: .default, weight: .bold),
      sliceTitle: .system(.caption, design: .default, weight: .heavy),
      sliceMeta: .system(.caption, design: .default, weight: .semibold),
      actionButton: .system(.subheadline, design: .default, weight: .bold),
      jewelBadge: .system(.caption2, design: .default, weight: .bold),
      caption: .system(.footnote, design: .default, weight: .medium),
      sectionHeader: .system(.subheadline, design: .default, weight: .bold),
      body: .system(.subheadline, design: .default, weight: .regular)
    )
  }

  public struct Metrics: Equatable, Sendable {
    public let sheetCornerRadius: CGFloat
    public let cardCornerRadius: CGFloat
    public let pillCornerRadius: CGFloat
    public let regularMaxWidth: CGFloat
    public let hairlineWidth: CGFloat
    public let minTapTarget: CGFloat
    /// Near-square corner of Front-Page Gazette badges, chips and placards.
    public let gazetteCornerRadius: CGFloat

    public static let standard = Metrics(
      sheetCornerRadius: 28,
      cardCornerRadius: 16,
      pillCornerRadius: 999,
      regularMaxWidth: 660,
      hairlineWidth: 1,
      minTapTarget: 44,
      gazetteCornerRadius: 2
    )
  }

  public let palette: Palette
  public let pinwheel: PinwheelStyle
  public let typography: Typography
  public let metrics: Metrics
  public let isDarkChrome: Bool
  public let debateArena: DebateArenaMetrics

  public init(
    palette: Palette,
    pinwheel: PinwheelStyle = .classicVellum,
    typography: Typography = .editorial,
    metrics: Metrics = .standard,
    isDarkChrome: Bool = false,
    debateArena: DebateArenaMetrics = .hangingLinenSign
  ) {
    self.palette = palette
    self.pinwheel = pinwheel
    self.typography = typography
    self.metrics = metrics
    self.isDarkChrome = isDarkChrome
    self.debateArena = debateArena
  }

  public static let lightSurreal = SurrealpolitikTheme(
    palette: .lightSurrealTheater,
    pinwheel: .classicVellum,
    typography: .editorial,
    metrics: .standard,
    isDarkChrome: false,
    debateArena: .hangingLinenSign
  )

  /// Returns a theme copy applying an alternate debate arena preset (used for staging presets).
  public func withDebateArena(_ arena: DebateArenaMetrics) -> SurrealpolitikTheme {
    SurrealpolitikTheme(
      palette: palette,
      pinwheel: pinwheel,
      typography: typography,
      metrics: metrics,
      isDarkChrome: isDarkChrome,
      debateArena: arena
    )
  }

  /// Resolves the complete injectable theme (UI Chrome palette, independent Pinwheel finish, and
  /// customizable Debate Proscenium Curtain palette) from any player's 5-slot `StageLook`.
  public static func resolve(for stageLook: StageLook) -> SurrealpolitikTheme {
    let chrome = stageLook.resolvedChromeForRendering
    let palette: Palette =
      switch chrome.id {
      case StageCatalog.parchmentGildedChromeId: .parchmentGildedTheater
      case StageCatalog.velvetPlaybillChromeId: .velvetPlaybillTheater
      default: .lightSurrealTheater
      }

    let pinwheel: PinwheelStyle =
      switch stageLook.resolvedPinwheelForRendering.id {
      case StageCatalog.brassFiligreePinwheelId: .brassFiligree
      case StageCatalog.gildedOperaPinwheelId: .gildedOpera
      default: .classicVellum
      }

    let curtainPalette: DebateCurtainPalette =
      if let customRGB = stageLook.resolvedCurtainRGB {
        DebateCurtainPalette.fromRGB(customRGB)
      } else {
        switch chrome.id {
        case StageCatalog.parchmentGildedChromeId: .gildedParchment
        case StageCatalog.velvetPlaybillChromeId: .operaCrimson
        default: .archivalLinen
        }
      }

    let topPresentation: DebateArenaMetrics.TopCurtainPresentation =
      switch stageLook.resolvedSignStyleForRendering.id {
      case StageCatalog.expandingCurtainSignId: .expandingCurtain
      case StageCatalog.marqueeBannerSignId: .marqueeBanner
      default: .hangingSign
      }

    let arena = DebateArenaMetrics.hangingLinenSign.withCurtainPalette(
      curtainPalette,
      topPresentation: topPresentation
    )

    return SurrealpolitikTheme(
      palette: palette,
      pinwheel: pinwheel,
      typography: .editorial,
      metrics: .standard,
      isDarkChrome: chrome.isDarkChrome,
      debateArena: arena
    )
  }

  /// Route-specific stage framing so every screen stays cohesive inside the same theater.
  public func curtainWidth(for route: SurrealpolitikRoute, containerWidth: CGFloat) -> CGFloat {
    let base = min(38, max(16, containerWidth * 0.068))
    switch route {
    case .debate, .reveal, .quiz, .home, .customizer, .result:
      return base
    case .roadmap, .league, .passHub:
      return base * 0.85
    }
  }
}

private struct SurrealpolitikThemeKey: EnvironmentKey {
  static let defaultValue = SurrealpolitikTheme.lightSurreal
}

extension EnvironmentValues {
  public var surrealpolitikTheme: SurrealpolitikTheme {
    get { self[SurrealpolitikThemeKey.self] }
    set { self[SurrealpolitikThemeKey.self] = newValue }
  }
}
