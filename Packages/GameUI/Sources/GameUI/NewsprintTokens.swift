import SwiftUI

/// Shared 1920s engraved newsprint design tokens for GameUI.
public enum NewsprintTokens {
  public enum Colors {
    public static let paper = Color(red: 0.95, green: 0.92, blue: 0.85)
    public static let paperElevated = Color(red: 0.98, green: 0.96, blue: 0.90)
    public static let ink = Color(red: 0.12, green: 0.11, blue: 0.10)
    public static let inkSecondary = Color(red: 0.34, green: 0.31, blue: 0.27)
    public static let rule = Color(red: 0.25, green: 0.22, blue: 0.19)
    public static let accent = Color(red: 0.62, green: 0.18, blue: 0.14)
  }

  public enum Spacing {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 14
    public static let lg: CGFloat = 20
    public static let xl: CGFloat = 28
  }

  public enum Border {
    public static let hairline: CGFloat = 1
    public static let rule: CGFloat = 2
    public static let frame: CGFloat = 3
  }

  public enum Radius {
    public static let none: CGFloat = 0
    public static let subtle: CGFloat = 4
  }
}
