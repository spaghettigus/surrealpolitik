import GameCore
import SwiftUI

/// High-level route identity for route-aware chrome across the Light Surreal 1920s Theater.
public nonisolated enum SurrealpolitikRoute: Equatable, Hashable, Sendable {
  case home
  case quiz
  case customizer
  case debate
  case reveal
  case roadmap
  case result
}

/// Abstracted theme tokens for Surrealpolitik V2 (Light Surreal 1920s Theater + Quiet iOS Chrome).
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

    // Light Surreal 1920s Theater surfaces
    public let curtainRed: Color
    public let curtainShadow: Color
    public let stageSunlitTop: Color
    public let stageSunlitMid: Color
    public let stageSunlitBottom: Color
    public let stageBoards: Color
    public let stageBoardsLine: Color
    public let spotlightWarm: Color

    // Quiet, clean matte-vellum iOS chrome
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

    public static let lightSurrealTheater = Palette(
      youGold: Color(red: 0.85, green: 0.65, blue: 0.21),
      youGoldDeep: Color(red: 0.56, green: 0.39, blue: 0.06),
      youGoldSurface: Color(red: 0.96, green: 0.85, blue: 0.52),
      oppCobalt: Color(red: 0.16, green: 0.36, blue: 0.76),
      oppCobaltDeep: Color(red: 0.11, green: 0.24, blue: 0.54),
      oppCobaltSurface: Color(red: 0.85, green: 0.90, blue: 0.98),
      winEmerald: Color(red: 0.11, green: 0.49, blue: 0.32),
      loseCrimson: Color(red: 0.72, green: 0.17, blue: 0.15),
      curtainRed: Color(red: 0.58, green: 0.12, blue: 0.12),
      curtainShadow: Color(red: 0.38, green: 0.07, blue: 0.07),
      stageSunlitTop: Color(red: 0.996, green: 0.984, blue: 0.941),
      stageSunlitMid: Color(red: 0.984, green: 0.953, blue: 0.863),
      stageSunlitBottom: Color(red: 0.953, green: 0.894, blue: 0.745),
      stageBoards: Color(red: 0.898, green: 0.808, blue: 0.635),
      stageBoardsLine: Color(red: 0.722, green: 0.608, blue: 0.435),
      spotlightWarm: Color(red: 1.0, green: 0.976, blue: 0.875),
      vellumSheet: Color(red: 0.980, green: 0.961, blue: 0.914),
      vellumElevated: Color(red: 1.0, green: 0.992, blue: 0.969),
      lockedStone: Color(red: 0.878, green: 0.847, blue: 0.788),
      hudEspresso: Color(red: 0.165, green: 0.118, blue: 0.090),
      hudBorder: Color(red: 0.48, green: 0.36, blue: 0.22),
      brassAccent: Color(red: 0.79, green: 0.59, blue: 0.22),
      brassSoft: Color(red: 0.93, green: 0.87, blue: 0.73),
      inkPrimary: Color(red: 0.125, green: 0.094, blue: 0.075),
      inkSecondary: Color(red: 0.365, green: 0.314, blue: 0.263),
      inkMuted: Color(red: 0.525, green: 0.471, blue: 0.412),
      inkOnDark: Color(red: 0.992, green: 0.976, blue: 0.937),
      hairline: Color(red: 0.824, green: 0.776, blue: 0.690)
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

  public static let lightSurreal = SurrealpolitikTheme(
    palette: .lightSurrealTheater,
    typography: .editorial,
    metrics: .standard
  )

  /// Route-specific stage framing so every screen stays cohesive inside the same theater.
  public func curtainWidth(for route: SurrealpolitikRoute, containerWidth: CGFloat) -> CGFloat {
    let base = min(38, max(16, containerWidth * 0.068))
    switch route {
    case .debate, .reveal, .quiz, .home, .customizer, .result:
      return base
    case .roadmap:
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
