import GameCore
import SwiftUI

/// Shared 1920s broadsheet newsprint design tokens for GameUI.
public enum NewsprintTokens {
  public enum Colors {
    /// Warm aged broadsheet newsprint (#F2EAD7).
    public static let paper = Color(red: 242.0 / 255.0, green: 234.0 / 255.0, blue: 215.0 / 255.0)
    /// Crisp cream column stock (#FAF4E6).
    public static let paperElevated = Color(
      red: 250.0 / 255.0, green: 244.0 / 255.0, blue: 230.0 / 255.0
    )
    /// Recessed newsprint stock for engraving plates (#EAE0C8).
    public static let paperInset = Color(
      red: 234.0 / 255.0, green: 224.0 / 255.0, blue: 200.0 / 255.0
    )
    /// Deep sepia-black letterpress ink (#1A1613).
    public static let ink = Color(red: 26.0 / 255.0, green: 22.0 / 255.0, blue: 19.0 / 255.0)
    /// Secondary slate-sepia ink (#574E44).
    public static let inkSecondary = Color(
      red: 87.0 / 255.0, green: 78.0 / 255.0, blue: 68.0 / 255.0
    )
    /// Newspaper column rule ink (#2C251F).
    public static let rule = Color(red: 44.0 / 255.0, green: 37.0 / 255.0, blue: 31.0 / 255.0)
    /// Fine woodcut engraving hatch ink.
    public static let hatch = Color(
      red: 44.0 / 255.0, green: 37.0 / 255.0, blue: 31.0 / 255.0, opacity: 0.16
    )
    /// Vermilion press-stamp red (#A3261E) for turn stamp and active selection.
    public static let accent = Color(red: 163.0 / 255.0, green: 38.0 / 255.0, blue: 30.0 / 255.0)
    /// Soft vermilion wash for active ballot selection surface.
    public static let accentSurface = Color(
      red: 163.0 / 255.0, green: 38.0 / 255.0, blue: 30.0 / 255.0, opacity: 0.09
    )
    /// Cream paper ink for reversed letterpress stamp labels.
    public static let inkOnDark = paperElevated
    /// Subtle inner framing rule inside dark letterpress stamp buttons.
    public static let stampInnerRule = paperElevated.opacity(0.45)

    // MARK: - Vintage 1920s Print Ink Spectrum (Ideologies 0...4)

    /// Deep Prussian blue (#1B3B5C) for Radical.
    public static let ideologyRadical = Color(
      red: 27.0 / 255.0, green: 59.0 / 255.0, blue: 92.0 / 255.0
    )
    /// Muted slate-blue (#3E6985) for Liberal.
    public static let ideologyLiberal = Color(
      red: 62.0 / 255.0, green: 105.0 / 255.0, blue: 133.0 / 255.0
    )
    /// Neutral dark newsprint ink (#423B33) for Moderate.
    public static let ideologyModerate = Color(
      red: 66.0 / 255.0, green: 59.0 / 255.0, blue: 51.0 / 255.0
    )
    /// Muted brick red (#9B4737) for Conservative.
    public static let ideologyConservative = Color(
      red: 155.0 / 255.0, green: 71.0 / 255.0, blue: 55.0 / 255.0
    )
    /// Deep crimson/vermilion (#9E2119) for Reactionary.
    public static let ideologyReactionary = Color(
      red: 158.0 / 255.0, green: 33.0 / 255.0, blue: 25.0 / 255.0
    )

    /// Returns the vintage 1920s print ink color for the given ideology.
    public static func ideologyInk(for ideology: Ideology) -> Color {
      switch ideology {
      case .radical: ideologyRadical
      case .liberal: ideologyLiberal
      case .moderate: ideologyModerate
      case .conservative: ideologyConservative
      case .reactionary: ideologyReactionary
      }
    }

    /// Returns a soft newsprint-blended wash for subtle tinting on unselected or target nodes.
    public static func ideologyTint(for ideology: Ideology) -> Color {
      ideologyInk(for: ideology).opacity(0.14)
    }
  }

  public enum Typography {
    public static let mastheadStrip = Font.system(.caption2, design: .serif, weight: .bold)
    public static let editionStamp = Font.system(.caption2, design: .monospaced, weight: .bold)
    public static let scoreInline = Font.system(.caption2, design: .monospaced, weight: .semibold)
    public static let headline = Font.system(.title2, design: .serif, weight: .bold)
    public static let deck = Font.system(.footnote, design: .serif, weight: .regular)
    public static let smallCapsLabel = Font.system(.caption2, design: .serif, weight: .bold)
    public static let candidateRole = Font.system(.caption, design: .serif, weight: .bold)
    public static let candidateBase = Font.system(.caption2, design: .serif, weight: .medium)
    public static let scoreBadge = Font.system(.caption, design: .monospaced, weight: .bold)
    public static let medallion = Font.system(.caption2, design: .serif, weight: .black)
    public static let ballotTitle = Font.system(.subheadline, design: .serif, weight: .bold)
    public static let payoffBadge = Font.system(.caption2, design: .monospaced, weight: .bold)
    public static let stampAction = Font.system(.subheadline, design: .serif, weight: .black)
    public static let compassLabel = Font.system(.caption2, design: .serif, weight: .bold)
    public static let compassMultiplier = Font.system(.footnote, design: .monospaced, weight: .bold)
    public static let compassReadout = Font.system(.caption2, design: .monospaced, weight: .bold)
  }

  public enum Tracking {
    public static let tight: CGFloat = 0.6
    public static let editorial: CGFloat = 1.2
    public static let stamp: CGFloat = 1.6
  }

  public enum Spacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 18
    public static let xl: CGFloat = 26
  }

  public enum Border {
    public static let hairline: CGFloat = 1
    public static let rule: CGFloat = 2
    public static let heavyRule: CGFloat = 2.5
    public static let frame: CGFloat = 3
  }

  public enum Radius {
    public static let none: CGFloat = 0
    public static let subtle: CGFloat = 3
    public static let stamp: CGFloat = 2
  }

  public enum Layout {
    public static let regularMaxWidth: CGFloat = 680
    public static let doubleRuleGap: CGFloat = 2
    public static let turnDotSize: CGFloat = 8
    public static let vsMedallionSize: CGFloat = 28
    public static let ballotCardMinHeight: CGFloat = 58
    public static let ballotSecondRowInset: CGFloat = 28
    public static let cornerMarkSize: CGFloat = 7
  }
}
