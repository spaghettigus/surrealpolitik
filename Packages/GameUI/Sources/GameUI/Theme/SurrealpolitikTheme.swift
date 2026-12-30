import GameCore
import SwiftUI

/// High-level route identity for route-aware chrome across the Fine Cotton Broadsheet theater.
public nonisolated enum SurrealpolitikRoute: Equatable, Hashable, Sendable {
  case home
  case quiz
  case customizer
  case debate
  case reveal
  case roadmap
  case result
  case league
}

/// Customizable 1920s theater curtain & trim color system shared across top and bottom debate curtains.
/// Mirrors the theater stage customization model so Broadsheet Linen, Midnight Grand Opera Crimson,
/// and custom jewel-toned fabrics automatically resolve high-contrast ink, brass trim, and CTA colors.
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

  /// Warm archival cotton-linen drapery (matches the Standard Broadsheet theater stage).
  public static let archivalLinen = DebateCurtainPalette(
    id: "linen",
    isDarkFabric: false,
    fabricBase: Color(red: 0.973, green: 0.957, blue: 0.922),
    fabricPleat: Color(red: 0.902, green: 0.871, blue: 0.812),
    fabricDeep: Color(red: 0.953, green: 0.933, blue: 0.894),
    fabricHighlight: Color(red: 1.0, green: 0.996, blue: 0.984),
    trimBright: Color(red: 0.878, green: 0.741, blue: 0.412),
    trimMid: Color(red: 0.714, green: 0.545, blue: 0.204),
    trimDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
    inkPrimary: Color(red: 0.078, green: 0.082, blue: 0.094),
    inkMuted: Color(red: 0.353, green: 0.369, blue: 0.400),
    inkSecondary: Color(red: 0.267, green: 0.282, blue: 0.314),
    inkOrnament: Color(red: 0.451, green: 0.322, blue: 0.094),
    inkAccent: Color(red: 0.486, green: 0.176, blue: 0.031),
    inkError: Color(red: 0.725, green: 0.110, blue: 0.110),
    inkWin: Color(red: 0.071, green: 0.447, blue: 0.212),
    ctaStart: Color(red: 0.118, green: 0.122, blue: 0.137),
    ctaEnd: Color(red: 0.078, green: 0.082, blue: 0.094),
    ctaInk: Color(red: 1.0, green: 1.0, blue: 1.0)
  )

  /// Deep burgundy-crimson velvet drapery (matches the Midnight Grand Opera theater stage).
  public static let operaCrimson = DebateCurtainPalette.tinted(
    id: "crimson",
    red: 0.345,
    green: 0.098,
    blue: 0.141,
    isDarkFabric: true
  )

  /// Rich 1920s parlour billiard-emerald velvet drapery.
  public static let parlorEmerald = DebateCurtainPalette.tinted(
    id: "emerald",
    red: 0.090,
    green: 0.251,
    blue: 0.204,
    isDarkFabric: true
  )

  /// Deep midnight-cobalt royal opera velvet drapery.
  public static let midnightCobalt = DebateCurtainPalette.tinted(
    id: "cobalt",
    red: 0.106,
    green: 0.173,
    blue: 0.314,
    isDarkFabric: true
  )

  /// Derives a complete, AA-contrast theater curtain palette from any customizable fabric RGB tint.
  /// Bridges directly to custom stage ink colors without requiring hand-authored token tables per tint.
  public static func tinted(
    id: String = "custom",
    red: Double,
    green: Double,
    blue: Double,
    isDarkFabric: Bool = true
  ) -> DebateCurtainPalette {
    let r = min(1, max(0, red))
    let g = min(1, max(0, green))
    let b = min(1, max(0, blue))

    if isDarkFabric {
      return DebateCurtainPalette(
        id: id,
        isDarkFabric: true,
        fabricBase: Color(red: r, green: g, blue: b),
        fabricPleat: Color(red: r * 0.68, green: g * 0.68, blue: b * 0.68),
        fabricDeep: Color(red: r * 0.42, green: g * 0.42, blue: b * 0.42),
        fabricHighlight: Color(
          red: min(1, r + 0.16), green: min(1, g + 0.14), blue: min(1, b + 0.14)),
        trimBright: Color(red: 0.910, green: 0.776, blue: 0.447),
        trimMid: Color(red: 0.745, green: 0.576, blue: 0.227),
        trimDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
        inkPrimary: Color(red: 0.980, green: 0.957, blue: 0.906),
        inkMuted: Color(red: 0.855, green: 0.812, blue: 0.737),
        inkSecondary: Color(red: 0.890, green: 0.851, blue: 0.784),
        inkOrnament: Color(red: 0.945, green: 0.808, blue: 0.459),
        inkAccent: Color(red: 0.945, green: 0.808, blue: 0.459),
        inkError: Color(red: 0.980, green: 0.600, blue: 0.569),
        inkWin: Color(red: 0.478, green: 0.875, blue: 0.635),
        ctaStart: Color(red: 0.910, green: 0.776, blue: 0.447),
        ctaEnd: Color(red: 0.745, green: 0.576, blue: 0.227),
        ctaInk: Color(red: 0.078, green: 0.082, blue: 0.094)
      )
    }

    return DebateCurtainPalette(
      id: id,
      isDarkFabric: false,
      fabricBase: Color(red: r, green: g, blue: b),
      fabricPleat: Color(red: r * 0.91, green: g * 0.89, blue: b * 0.86),
      fabricDeep: Color(red: r * 0.96, green: g * 0.95, blue: b * 0.93),
      fabricHighlight: Color(
        red: min(1, r + 0.05), green: min(1, g + 0.05), blue: min(1, b + 0.05)),
      trimBright: Color(red: 0.878, green: 0.741, blue: 0.412),
      trimMid: Color(red: 0.714, green: 0.545, blue: 0.204),
      trimDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
      inkPrimary: Color(red: 0.078, green: 0.082, blue: 0.094),
      inkMuted: Color(red: 0.353, green: 0.369, blue: 0.400),
      inkSecondary: Color(red: 0.267, green: 0.282, blue: 0.314),
      inkOrnament: Color(red: 0.451, green: 0.322, blue: 0.094),
      inkAccent: Color(red: 0.486, green: 0.176, blue: 0.031),
      inkError: Color(red: 0.725, green: 0.110, blue: 0.110),
      inkWin: Color(red: 0.071, green: 0.447, blue: 0.212),
      ctaStart: Color(red: 0.118, green: 0.122, blue: 0.137),
      ctaEnd: Color(red: 0.078, green: 0.082, blue: 0.094),
      ctaInk: Color(red: 1.0, green: 1.0, blue: 1.0)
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
    topPresentation: TopCurtainPresentation = .expandingCurtain,
    curtainPalette: DebateCurtainPalette = .archivalLinen,
    trayBackgroundOpacity: Double = 0.80,
    trayMaterialOpacity: Double = 0.26,
    trayUsesMaterialBlur: Bool = true,
    floorHeightFraction: CGFloat = 0.50,
    avatarHeightFractionSE: CGFloat = 0.42,
    avatarHeightFractionPhone: CGFloat = 0.45,
    avatarHeightFractionRegular: CGFloat = 0.46,
    avatarStandBottomFractionSE: CGFloat = 0.34,
    avatarStandBottomFractionPhone: CGFloat = 0.33,
    avatarStandBottomFractionRegular: CGFloat = 0.26,
    avatarOverlapFraction: CGFloat = 0.30,
    wheelMaxDiameterPhone: CGFloat = 260,
    wheelMaxDiameterRegular: CGFloat = 306,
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

  /// Returns a copy tinted with any customizable theater curtain palette.
  public func withCurtainPalette(_ palette: DebateCurtainPalette) -> DebateArenaMetrics {
    DebateArenaMetrics(
      curtainStyle: palette.isDarkFabric ? .velvetCurtain : curtainStyle,
      topPresentation: topPresentation,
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

  /// Concept A: Top pleated curtain holds the HUD at base level and unfurls downward to reveal the prompt.
  public static let expandingCurtain = DebateArenaMetrics(
    curtainStyle: .dualCurtain,
    topPresentation: .expandingCurtain,
    curtainPalette: .archivalLinen,
    trayBackgroundOpacity: 0.82,
    trayMaterialOpacity: 0.26
  )

  /// Concept B: Top proscenium curtain holds HUD and lowers a brass-roped 1920s vaudeville stage placard.
  public static let hangingSign = DebateArenaMetrics(
    curtainStyle: .velvetCurtain,
    topPresentation: .hangingSign,
    curtainPalette: .operaCrimson,
    trayBackgroundOpacity: 0.80,
    trayMaterialOpacity: 0.22
  )

  /// Concept C: Top proscenium valance holds HUD and unfurls a swallowtail broadsheet marquee ribbon.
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

  public static let frostedEditorial = broadsheetCurtain
  public static let sheerStage = dualCurtain
  public static let belowDialFooter = velvetCurtain
}

/// Abstracted theme tokens for Surrealpolitik V2 (Fine Cotton Broadsheet Theater + Editorial Chrome).
/// Mirrors Flutter-style injectable theme extensions via SwiftUI `EnvironmentValues`.
public struct SurrealpolitikTheme: Equatable, Sendable {
  public struct Palette: Equatable, Sendable {
    // Global semantic color law (consistent on every screen)
    public let youGold: Color
    public let youGoldDeep: Color
    public let youGoldSurface: Color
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

    // Archival cotton-paper editorial iOS chrome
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

    // Unified AA rank seals (Standings, Hall of Fame, Season Badges)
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

    // Art Deco brass bezel & grand opera velvet curtain tokens
    public let brassGoldBright: Color
    public let brassGoldMid: Color
    public let brassGoldDeep: Color
    public let curtainLinenBase: Color
    public let curtainLinenPleat: Color
    public let velvetCurtainBase: Color
    public let velvetCurtainPleat: Color
    public let velvetCurtainDeep: Color
    public let creamOnVelvet: Color
    public let creamMutedOnVelvet: Color
    public let warmGoldOnVelvet: Color
    public let coralOnVelvet: Color
    public let emeraldOnVelvet: Color

    public static let lightSurrealTheater = Palette(
      youGold: Color(red: 0.651, green: 0.251, blue: 0.047),
      youGoldDeep: Color(red: 0.486, green: 0.176, blue: 0.031),
      youGoldSurface: Color(red: 0.996, green: 0.953, blue: 0.918),
      oppCobalt: Color(red: 0.094, green: 0.267, blue: 0.761),
      oppCobaltDeep: Color(red: 0.063, green: 0.180, blue: 0.541),
      oppCobaltSurface: Color(red: 0.933, green: 0.957, blue: 1.0),
      winEmerald: Color(red: 0.071, green: 0.447, blue: 0.212),
      loseCrimson: Color(red: 0.725, green: 0.110, blue: 0.110),
      urgentCrimson: Color(red: 0.600, green: 0.106, blue: 0.106),
      curtainRed: Color(red: 0.918, green: 0.910, blue: 0.882),
      curtainShadow: Color(red: 0.839, green: 0.827, blue: 0.788),
      stageSunlitTop: Color(red: 1.0, green: 1.0, blue: 1.0),
      stageSunlitMid: Color(red: 0.988, green: 0.984, blue: 0.973),
      stageSunlitBottom: Color(red: 0.965, green: 0.961, blue: 0.941),
      stageBoards: Color(red: 0.957, green: 0.949, blue: 0.925),
      stageBoardsLine: Color(red: 0.784, green: 0.769, blue: 0.729),
      spotlightWarm: Color(red: 1.0, green: 0.976, blue: 0.922),
      vellumSheet: Color(red: 0.988, green: 0.984, blue: 0.973),
      vellumElevated: Color(red: 1.0, green: 1.0, blue: 1.0),
      lockedStone: Color(red: 0.945, green: 0.941, blue: 0.925),
      hudEspresso: Color(red: 0.078, green: 0.082, blue: 0.094),
      hudBorder: Color(red: 0.839, green: 0.831, blue: 0.808),
      brassAccent: Color(red: 0.188, green: 0.196, blue: 0.220),
      brassSoft: Color(red: 0.910, green: 0.902, blue: 0.875),
      inkPrimary: Color(red: 0.078, green: 0.082, blue: 0.094),
      inkSecondary: Color(red: 0.267, green: 0.282, blue: 0.314),
      inkMuted: Color(red: 0.376, green: 0.392, blue: 0.424),
      inkOnDark: Color(red: 1.0, green: 1.0, blue: 1.0),
      hairline: Color(red: 0.839, green: 0.831, blue: 0.808),
      doubleRule: Color(red: 0.729, green: 0.714, blue: 0.682),
      paperGrainOpacity: 0.22,
      medalGold: Color(red: 0.545, green: 0.376, blue: 0.039),
      medalGoldSurface: Color(red: 0.992, green: 0.961, blue: 0.875),
      medalSilver: Color(red: 0.278, green: 0.314, blue: 0.365),
      medalSilverSurface: Color(red: 0.937, green: 0.945, blue: 0.957),
      medalBronze: Color(red: 0.463, green: 0.353, blue: 0.204),
      medalBronzeSurface: Color(red: 0.941, green: 0.910, blue: 0.855),
      medalBronzeBorder: Color(red: 0.796, green: 0.718, blue: 0.596),
      medalSlate: Color(red: 0.290, green: 0.318, blue: 0.357),
      medalSlateSurface: Color(red: 0.925, green: 0.933, blue: 0.945),
      medalSlateBorder: Color(red: 0.788, green: 0.808, blue: 0.839),
      chartInkStrong: Color(red: 0.165, green: 0.176, blue: 0.200),
      chartInkMid: Color(red: 0.341, green: 0.361, blue: 0.396),
      chartInkLight: Color(red: 0.553, green: 0.569, blue: 0.596),
      chartTrack: Color(red: 0.922, green: 0.918, blue: 0.902),
      brassGoldBright: Color(red: 0.878, green: 0.741, blue: 0.412),
      brassGoldMid: Color(red: 0.714, green: 0.545, blue: 0.204),
      brassGoldDeep: Color(red: 0.451, green: 0.322, blue: 0.094),
      curtainLinenBase: Color(red: 0.973, green: 0.957, blue: 0.922),
      curtainLinenPleat: Color(red: 0.910, green: 0.882, blue: 0.824),
      velvetCurtainBase: Color(red: 0.196, green: 0.094, blue: 0.118),
      velvetCurtainPleat: Color(red: 0.133, green: 0.055, blue: 0.075),
      velvetCurtainDeep: Color(red: 0.086, green: 0.035, blue: 0.047),
      creamOnVelvet: Color(red: 0.976, green: 0.953, blue: 0.898),
      creamMutedOnVelvet: Color(red: 0.831, green: 0.784, blue: 0.706),
      warmGoldOnVelvet: Color(red: 0.933, green: 0.788, blue: 0.427),
      coralOnVelvet: Color(red: 0.969, green: 0.553, blue: 0.525),
      emeraldOnVelvet: Color(red: 0.459, green: 0.859, blue: 0.616)
    )

    public func accessoryColor(for name: String) -> Color {
      switch AccessoryPalette(rawValue: name) {
      case .vermilion: Color(red: 0.85, green: 0.22, blue: 0.16)
      case .gold: Color(red: 0.79, green: 0.60, blue: 0.18)
      case .cobalt: Color(red: 0.13, green: 0.35, blue: 0.72)
      case .emerald: Color(red: 0.12, green: 0.48, blue: 0.32)
      case .plum: Color(red: 0.49, green: 0.20, blue: 0.48)
      case .ivory: Color(red: 0.91, green: 0.86, blue: 0.76)
      case nil: brassAccent
      }
    }

    public func accessoryARGB(for name: String) -> UInt32 {
      switch AccessoryPalette(rawValue: name) {
      case .vermilion: 0xFFD9_3829
      case .gold: 0xFFC9_982E
      case .cobalt: 0xFF20_58B8
      case .emerald: 0xFF1F_7A52
      case .plum: 0xFF7C_327A
      case .ivory: 0xFFF2_E7D2
      case nil: 0xFFD9_3829
      }
    }

    /// Newspaper lithograph wash for each ideology slice across active, focused, locked, and inactive states.
    /// Spectrum runs deeper light-blue (Radical) -> light blue (Liberal) -> light purple (Moderate)
    /// -> light red (Conservative) -> deeper light-red (Reactionary), keeping >= 7:1 ink contrast.
    public nonisolated enum PinwheelSliceTintState: Equatable, Sendable {
      case active
      case focused
      case locked
      case inactive
    }

    public func ideologySliceFill(
      for ideology: Ideology,
      state: PinwheelSliceTintState
    ) -> Color {
      switch (ideology, state) {
      // Radical: deeper slate-indigo newsprint blue wash
      case (.radical, .active):
        Color(red: 0.725, green: 0.824, blue: 0.937)
      case (.radical, .focused):
        Color(red: 0.620, green: 0.745, blue: 0.902)
      case (.radical, .locked):
        Color(red: 0.835, green: 0.875, blue: 0.918)
      case (.radical, .inactive):
        Color(red: 0.859, green: 0.894, blue: 0.929)

      // Liberal: airy powder sky-blue newsprint wash
      case (.liberal, .active):
        Color(red: 0.875, green: 0.933, blue: 0.984)
      case (.liberal, .focused):
        Color(red: 0.784, green: 0.878, blue: 0.969)
      case (.liberal, .locked):
        Color(red: 0.894, green: 0.922, blue: 0.945)
      case (.liberal, .inactive):
        Color(red: 0.910, green: 0.933, blue: 0.953)

      // Moderate: crisp soft lavender-purple newsprint wash
      case (.moderate, .active):
        Color(red: 0.894, green: 0.847, blue: 0.965)
      case (.moderate, .focused):
        Color(red: 0.816, green: 0.749, blue: 0.937)
      case (.moderate, .locked):
        Color(red: 0.902, green: 0.882, blue: 0.933)
      case (.moderate, .inactive):
        Color(red: 0.918, green: 0.902, blue: 0.941)

      // Conservative: warm light terracotta-coral red newsprint wash
      case (.conservative, .active):
        Color(red: 0.976, green: 0.871, blue: 0.863)
      case (.conservative, .focused):
        Color(red: 0.953, green: 0.788, blue: 0.776)
      case (.conservative, .locked):
        Color(red: 0.937, green: 0.894, blue: 0.890)
      case (.conservative, .inactive):
        Color(red: 0.949, green: 0.914, blue: 0.910)

      // Reactionary: deeper antique rose-crimson newsprint wash
      case (.reactionary, .active):
        Color(red: 0.918, green: 0.745, blue: 0.757)
      case (.reactionary, .focused):
        Color(red: 0.867, green: 0.643, blue: 0.659)
      case (.reactionary, .locked):
        Color(red: 0.902, green: 0.835, blue: 0.839)
      case (.reactionary, .inactive):
        Color(red: 0.918, green: 0.863, blue: 0.867)
      }
    }

    public func ideologySliceAccent(for ideology: Ideology) -> Color {
      switch ideology {
      case .radical: Color(red: 0.145, green: 0.310, blue: 0.518)
      case .liberal: Color(red: 0.184, green: 0.388, blue: 0.620)
      case .moderate: Color(red: 0.365, green: 0.251, blue: 0.545)
      case .conservative: Color(red: 0.643, green: 0.220, blue: 0.227)
      case .reactionary: Color(red: 0.537, green: 0.133, blue: 0.161)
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

    public static let standard = Metrics(
      sheetCornerRadius: 28,
      cardCornerRadius: 16,
      pillCornerRadius: 999,
      regularMaxWidth: 660,
      hairlineWidth: 1,
      minTapTarget: 44
    )
  }

  public let palette: Palette
  public let typography: Typography
  public let metrics: Metrics
  public let debateArena: DebateArenaMetrics

  public static let lightSurreal = SurrealpolitikTheme(
    palette: .lightSurrealTheater,
    typography: .editorial,
    metrics: .standard,
    debateArena: .frostedEditorial
  )

  /// Returns a theme copy applying an alternate debate arena preset (used for staging presets).
  public func withDebateArena(_ arena: DebateArenaMetrics) -> SurrealpolitikTheme {
    SurrealpolitikTheme(
      palette: palette,
      typography: typography,
      metrics: metrics,
      debateArena: arena
    )
  }

  /// Route-specific stage framing so every screen stays cohesive inside the same theater.
  public func curtainWidth(for route: SurrealpolitikRoute, containerWidth: CGFloat) -> CGFloat {
    let base = min(38, max(16, containerWidth * 0.068))
    switch route {
    case .debate, .reveal, .quiz, .home, .customizer, .result:
      return base
    case .roadmap, .league:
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
