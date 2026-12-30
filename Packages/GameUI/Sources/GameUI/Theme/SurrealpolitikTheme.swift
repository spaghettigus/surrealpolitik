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

/// Abstracted theme tokens for Surrealpolitik V2 (Modular Stage & UI/UX Chrome + Pinwheel Finishes).
/// Driven cleanly via SwiftUI `EnvironmentValues` from the active player's `StageLook`.
public struct SurrealpolitikTheme: Equatable, Sendable {
  public struct Palette: Equatable, Sendable {
    // Global semantic color law (consistent on every screen, calibrated for WCAG AA/AAA per chrome)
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

    public static let lightSurrealTheater = Palette(
      youGold: Color(red: 0.541, green: 0.200, blue: 0.031),
      youGoldDeep: Color(red: 0.451, green: 0.161, blue: 0.024),
      youGoldSurface: Color(red: 0.996, green: 0.953, blue: 0.918),
      oppCobalt: Color(red: 0.082, green: 0.247, blue: 0.722),
      oppCobaltDeep: Color(red: 0.063, green: 0.180, blue: 0.541),
      oppCobaltSurface: Color(red: 0.933, green: 0.957, blue: 1.0),
      winEmerald: Color(red: 0.035, green: 0.335, blue: 0.145),
      loseCrimson: Color(red: 0.612, green: 0.086, blue: 0.086),
      urgentCrimson: Color(red: 0.565, green: 0.082, blue: 0.082),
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
      chartTrack: Color(red: 0.922, green: 0.918, blue: 0.902)
    )

    /// Warm antiqued parchment broadsheet with burnished brass double-rules (Pass Lv 6).
    /// Calibrated strictly to WCAG AAA (>= 7.0:1) across every foreground/background surface.
    public static let parchmentGildedTheater = Palette(
      youGold: Color(red: 0.502, green: 0.196, blue: 0.024),
      youGoldDeep: Color(red: 0.420, green: 0.161, blue: 0.020),
      youGoldSurface: Color(red: 0.984, green: 0.929, blue: 0.824),
      oppCobalt: Color(red: 0.078, green: 0.224, blue: 0.631),
      oppCobaltDeep: Color(red: 0.055, green: 0.165, blue: 0.490),
      oppCobaltSurface: Color(red: 0.918, green: 0.941, blue: 0.984),
      winEmerald: Color(red: 0.031, green: 0.310, blue: 0.135),
      loseCrimson: Color(red: 0.580, green: 0.086, blue: 0.086),
      urgentCrimson: Color(red: 0.541, green: 0.078, blue: 0.078),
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
      brassAccent: Color(red: 0.486, green: 0.345, blue: 0.094),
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
      chartTrack: Color(red: 0.898, green: 0.859, blue: 0.780)
    )

    /// Lacquered midnight-velvet playbill chrome with champagne-gold brass CTAs (Pass Lv 11 Capstone).
    /// Every foreground/background pair is calibrated strictly to WCAG AAA (>= 7.0:1).
    public static let velvetPlaybillTheater = Palette(
      youGold: Color(red: 0.961, green: 0.765, blue: 0.373),
      youGoldDeep: Color(red: 0.988, green: 0.863, blue: 0.580),
      youGoldSurface: Color(red: 0.180, green: 0.149, blue: 0.102),
      oppCobalt: Color(red: 0.565, green: 0.753, blue: 1.000),
      oppCobaltDeep: Color(red: 0.690, green: 0.831, blue: 1.000),
      oppCobaltSurface: Color(red: 0.098, green: 0.149, blue: 0.275),
      winEmerald: Color(red: 0.392, green: 0.902, blue: 0.612),
      loseCrimson: Color(red: 1.000, green: 0.588, blue: 0.588),
      urgentCrimson: Color(red: 1.000, green: 0.576, blue: 0.576),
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
      inkSecondary: Color(red: 0.855, green: 0.808, blue: 0.718),
      inkMuted: Color(red: 0.769, green: 0.729, blue: 0.659),
      inkOnDark: Color(red: 0.067, green: 0.075, blue: 0.125),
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
      chartTrack: Color(red: 0.149, green: 0.169, blue: 0.271)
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
    public let activeWedgeFill: Color
    public let baseWedgeFill: Color
    public let focusedWedgeFill: Color
    public let lockedWedgeFill: Color
    public let spokeStroke: Color
    public let focusedStroke: Color
    public let outerRimStroke: Color
    public let innerFiligreeStroke: Color
    public let activeArcStroke: Color
    public let activeTitleInk: Color
    public let lockedTitleInk: Color
    public let metaInk: Color
    public let baseMetaInk: Color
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
    public let jewelOppFill: Color
    public let jewelInk: Color
    public let jewelBorder: Color

    public static let classicVellum = PinwheelStyle(
      id: StageCatalog.classicVellumPinwheelId,
      activeWedgeFill: Color(red: 1.0, green: 1.0, blue: 1.0),
      baseWedgeFill: Color(red: 0.996, green: 0.965, blue: 0.933),
      focusedWedgeFill: Color(red: 0.996, green: 0.953, blue: 0.918),
      lockedWedgeFill: Color(red: 0.945, green: 0.941, blue: 0.925),
      spokeStroke: Color(red: 0.267, green: 0.282, blue: 0.314).opacity(0.5),
      focusedStroke: Color(red: 0.451, green: 0.161, blue: 0.024),
      outerRimStroke: Color(red: 0.267, green: 0.282, blue: 0.314).opacity(0.55),
      innerFiligreeStroke: Color(red: 0.729, green: 0.714, blue: 0.682).opacity(0.75),
      activeArcStroke: Color(red: 0.188, green: 0.196, blue: 0.220),
      activeTitleInk: Color(red: 0.078, green: 0.082, blue: 0.094),
      lockedTitleInk: Color(red: 0.290, green: 0.306, blue: 0.333),
      metaInk: Color(red: 0.235, green: 0.247, blue: 0.275),
      baseMetaInk: Color(red: 0.451, green: 0.161, blue: 0.024),
      winInk: Color(red: 0.047, green: 0.365, blue: 0.169),
      loseInk: Color(red: 0.612, green: 0.086, blue: 0.086),
      castPillBackground: Color(red: 0.078, green: 0.082, blue: 0.094),
      castPillInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      hubOuterFill: Color(red: 1.0, green: 1.0, blue: 1.0),
      hubOuterStroke: Color(red: 0.078, green: 0.082, blue: 0.094).opacity(0.72),
      hubInnerFill: Color(red: 0.910, green: 0.902, blue: 0.875).opacity(0.65),
      hubInnerStroke: Color(red: 0.188, green: 0.196, blue: 0.220),
      hubIconInk: Color(red: 0.078, green: 0.082, blue: 0.094),
      hubHoldInk: Color(red: 0.451, green: 0.161, blue: 0.024),
      hubSparkleInk: Color(red: 0.188, green: 0.196, blue: 0.220),
      jewelYouFill: Color(red: 0.541, green: 0.200, blue: 0.031),
      jewelOppFill: Color(red: 0.082, green: 0.247, blue: 0.722),
      jewelInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      jewelBorder: Color(red: 1.0, green: 1.0, blue: 1.0)
    )

    public static let brassFiligree = PinwheelStyle(
      id: StageCatalog.brassFiligreePinwheelId,
      activeWedgeFill: Color(red: 0.992, green: 0.969, blue: 0.910),
      baseWedgeFill: Color(red: 0.980, green: 0.922, blue: 0.788),
      focusedWedgeFill: Color(red: 0.969, green: 0.890, blue: 0.714),
      lockedWedgeFill: Color(red: 0.910, green: 0.867, blue: 0.776),
      spokeStroke: Color(red: 0.569, green: 0.424, blue: 0.165).opacity(0.70),
      focusedStroke: Color(red: 0.392, green: 0.153, blue: 0.016),
      outerRimStroke: Color(red: 0.569, green: 0.424, blue: 0.165),
      innerFiligreeStroke: Color(red: 0.745, green: 0.576, blue: 0.243),
      activeArcStroke: Color(red: 0.545, green: 0.376, blue: 0.075),
      activeTitleInk: Color(red: 0.118, green: 0.086, blue: 0.059),
      lockedTitleInk: Color(red: 0.294, green: 0.239, blue: 0.165),
      metaInk: Color(red: 0.239, green: 0.188, blue: 0.122),
      baseMetaInk: Color(red: 0.392, green: 0.153, blue: 0.016),
      winInk: Color(red: 0.039, green: 0.333, blue: 0.149),
      loseInk: Color(red: 0.549, green: 0.078, blue: 0.078),
      castPillBackground: Color(red: 0.180, green: 0.125, blue: 0.067),
      castPillInk: Color(red: 0.996, green: 0.969, blue: 0.894),
      hubOuterFill: Color(red: 0.980, green: 0.941, blue: 0.843),
      hubOuterStroke: Color(red: 0.545, green: 0.376, blue: 0.075),
      hubInnerFill: Color(red: 0.910, green: 0.816, blue: 0.596),
      hubInnerStroke: Color(red: 0.451, green: 0.306, blue: 0.055),
      hubIconInk: Color(red: 0.157, green: 0.110, blue: 0.059),
      hubHoldInk: Color(red: 0.420, green: 0.165, blue: 0.020),
      hubSparkleInk: Color(red: 0.451, green: 0.306, blue: 0.055),
      jewelYouFill: Color(red: 0.529, green: 0.200, blue: 0.031),
      jewelOppFill: Color(red: 0.082, green: 0.235, blue: 0.659),
      jewelInk: Color(red: 1.0, green: 1.0, blue: 1.0),
      jewelBorder: Color(red: 0.992, green: 0.969, blue: 0.910)
    )

    public static let gildedOpera = PinwheelStyle(
      id: StageCatalog.gildedOperaPinwheelId,
      activeWedgeFill: Color(red: 0.118, green: 0.141, blue: 0.247),
      baseWedgeFill: Color(red: 0.173, green: 0.149, blue: 0.122),
      focusedWedgeFill: Color(red: 0.212, green: 0.165, blue: 0.098),
      lockedWedgeFill: Color(red: 0.078, green: 0.090, blue: 0.165),
      spokeStroke: Color(red: 0.784, green: 0.624, blue: 0.298).opacity(0.65),
      focusedStroke: Color(red: 0.969, green: 0.808, blue: 0.427),
      outerRimStroke: Color(red: 0.847, green: 0.678, blue: 0.322),
      innerFiligreeStroke: Color(red: 0.941, green: 0.788, blue: 0.443).opacity(0.75),
      activeArcStroke: Color(red: 0.957, green: 0.788, blue: 0.400),
      activeTitleInk: Color(red: 0.969, green: 0.945, blue: 0.890),
      lockedTitleInk: Color(red: 0.690, green: 0.682, blue: 0.725),
      metaInk: Color(red: 0.863, green: 0.816, blue: 0.725),
      baseMetaInk: Color(red: 0.988, green: 0.863, blue: 0.569),
      winInk: Color(red: 0.412, green: 0.910, blue: 0.635),
      loseInk: Color(red: 1.000, green: 0.620, blue: 0.620),
      castPillBackground: Color(red: 0.914, green: 0.745, blue: 0.365),
      castPillInk: Color(red: 0.067, green: 0.075, blue: 0.125),
      hubOuterFill: Color(red: 0.094, green: 0.110, blue: 0.196),
      hubOuterStroke: Color(red: 0.886, green: 0.725, blue: 0.353),
      hubInnerFill: Color(red: 0.180, green: 0.153, blue: 0.122),
      hubInnerStroke: Color(red: 0.941, green: 0.784, blue: 0.412),
      hubIconInk: Color(red: 0.969, green: 0.945, blue: 0.890),
      hubHoldInk: Color(red: 0.969, green: 0.808, blue: 0.471),
      hubSparkleInk: Color(red: 0.941, green: 0.784, blue: 0.412),
      jewelYouFill: Color(red: 0.902, green: 0.686, blue: 0.278),
      jewelOppFill: Color(red: 0.486, green: 0.698, blue: 1.000),
      jewelInk: Color(red: 0.055, green: 0.063, blue: 0.106),
      jewelBorder: Color(red: 0.118, green: 0.141, blue: 0.247)
    )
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
  public let pinwheel: PinwheelStyle
  public let typography: Typography
  public let metrics: Metrics
  public let isDarkChrome: Bool

  public init(
    palette: Palette,
    pinwheel: PinwheelStyle = .classicVellum,
    typography: Typography = .editorial,
    metrics: Metrics = .standard,
    isDarkChrome: Bool = false
  ) {
    self.palette = palette
    self.pinwheel = pinwheel
    self.typography = typography
    self.metrics = metrics
    self.isDarkChrome = isDarkChrome
  }

  public static let lightSurreal = SurrealpolitikTheme(
    palette: .lightSurrealTheater,
    pinwheel: .classicVellum,
    typography: .editorial,
    metrics: .standard,
    isDarkChrome: false
  )

  /// Resolves the complete injectable theme (UI Chrome palette + independent Pinwheel finish)
  /// from any player's 5-slot `StageLook`.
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

    return SurrealpolitikTheme(
      palette: palette,
      pinwheel: pinwheel,
      typography: .editorial,
      metrics: .standard,
      isDarkChrome: chrome.isDarkChrome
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
