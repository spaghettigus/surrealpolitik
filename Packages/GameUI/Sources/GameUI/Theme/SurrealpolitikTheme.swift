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

/// Tunable layout and translucency tokens for the Debate arena stage and frosted overlay tray.
public nonisolated struct DebateArenaMetrics: Equatable, Sendable {
  public nonisolated enum QuotePlacement: String, Equatable, Sendable {
    case aboveDial
    case belowDial
  }

  public nonisolated enum RevealBubbleStyle: String, Equatable, Sendable {
    case winnerOnStage
    case inFooter
  }

  public let trayBackgroundOpacity: Double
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
    trayBackgroundOpacity: Double = 0.82,
    trayUsesMaterialBlur: Bool = true,
    floorHeightFraction: CGFloat = 0.52,
    avatarHeightFractionSE: CGFloat = 0.45,
    avatarHeightFractionPhone: CGFloat = 0.46,
    avatarHeightFractionRegular: CGFloat = 0.47,
    avatarStandBottomFractionSE: CGFloat = 0.44,
    avatarStandBottomFractionPhone: CGFloat = 0.40,
    avatarStandBottomFractionRegular: CGFloat = 0.27,
    avatarOverlapFraction: CGFloat = 0.30,
    wheelMaxDiameterPhone: CGFloat = 252,
    wheelMaxDiameterRegular: CGFloat = 298,
    quotePlacement: QuotePlacement = .aboveDial,
    revealBubbleStyle: RevealBubbleStyle = .winnerOnStage
  ) {
    self.trayBackgroundOpacity = trayBackgroundOpacity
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

  public static let frostedEditorial = DebateArenaMetrics(
    trayBackgroundOpacity: 0.76,
    trayUsesMaterialBlur: true,
    quotePlacement: .aboveDial,
    revealBubbleStyle: .winnerOnStage
  )

  public static let sheerStage = DebateArenaMetrics(
    trayBackgroundOpacity: 0.76,
    trayUsesMaterialBlur: false,
    quotePlacement: .aboveDial,
    revealBubbleStyle: .winnerOnStage
  )

  public static let belowDialFooter = DebateArenaMetrics(
    trayBackgroundOpacity: 0.76,
    trayUsesMaterialBlur: true,
    quotePlacement: .belowDial,
    revealBubbleStyle: .inFooter
  )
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
      chartTrack: Color(red: 0.922, green: 0.918, blue: 0.902)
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
