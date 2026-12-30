import GameCore
import SwiftUI

extension Ideology {
  /// Compact 3-letter abbreviation for dense newspaper ledgers and rival wheel summaries.
  public nonisolated var shortAbbreviation: String {
    switch self {
    case .radical: "Rad"
    case .liberal: "Lib"
    case .moderate: "Mod"
    case .conservative: "Con"
    case .reactionary: "Rea"
    }
  }
}

/// Selectable 1920s newspaper/letterpress modal & form chrome styles.
/// Option A (`broadsheet`) is the Release default; `gazette` and `playbill` are switchable in `#if DEBUG`.
public nonisolated enum BroadsheetFormStyle: String, CaseIterable, Hashable, Sendable {
  /// Option A: Broadsheet Press (crisp 4pt corners, double-rule ink border, letterpress tickets).
  case broadsheet
  /// Option B: Front-Page Gazette (2pt newsprint corners, masthead bar, brass corner diamonds, dotted leaders).
  case gazette
  /// Option C: Vaudeville Playbill (8pt bevel-notched Art Deco octagonal corners, burnished brass rules).
  case playbill
}

private struct BroadsheetFormStyleEnvironmentKey: EnvironmentKey {
  static let defaultValue: BroadsheetFormStyle = .broadsheet
}

extension EnvironmentValues {
  public var broadsheetFormStyle: BroadsheetFormStyle {
    get { self[BroadsheetFormStyleEnvironmentKey.self] }
    set { self[BroadsheetFormStyleEnvironmentKey.self] = newValue }
  }
}

/// Art Deco octagonal bevel-notched shape matching the suspended 1920s debate signs.
public nonisolated struct ArtDecoBevelShape: InsettableShape {
  public let cut: CGFloat
  public var insetAmount: CGFloat = 0

  public init(cut: CGFloat = 8) {
    self.cut = cut
  }

  public func inset(by amount: CGFloat) -> ArtDecoBevelShape {
    var copy = self
    copy.insetAmount += amount
    return copy
  }

  public func path(in rect: CGRect) -> Path {
    let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
    let c = min(cut, min(r.width, r.height) * 0.25)
    var path = Path()
    path.move(to: CGPoint(x: r.minX + c, y: r.minY))
    path.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
    path.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
    path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
    path.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
    path.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
    path.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
    path.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
    path.closeSubpath()
    return path
  }
}

/// 1920s newspaper/letterpress modal card background honoring all 3 chromes (Fine Cotton,
/// Gilded Parchment, Velvet Playbill) and all 3 `BroadsheetFormStyle` variants.
public struct BroadsheetCardBackground: View {
  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init() {}

  public var body: some View {
    switch formStyle {
    case .broadsheet:
      let outerShape = RoundedRectangle(cornerRadius: 4)
      let innerShape = RoundedRectangle(cornerRadius: 2)
      ZStack {
        outerShape
          .fill(theme.palette.vellumElevated)
          .shadow(color: .black.opacity(theme.isDarkChrome ? 0.34 : 0.16), radius: 14, y: 6)

        paperGrainOverlay(clipShape: outerShape)

        outerShape
          .stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.72),
            lineWidth: 1.75
          )

        innerShape
          .stroke(theme.palette.doubleRule.opacity(0.90), lineWidth: 0.75)
          .padding(3.5)
      }

    case .gazette:
      let outerShape = RoundedRectangle(cornerRadius: 2)
      ZStack {
        outerShape
          .fill(theme.palette.vellumElevated)
          .shadow(color: .black.opacity(theme.isDarkChrome ? 0.36 : 0.16), radius: 12, y: 5)

        paperGrainOverlay(clipShape: outerShape)

        outerShape
          .stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
            lineWidth: 1.5
          )

        // Four subtle brass corner diamonds on the outer frame
        gazetteCornerDiamonds
          .allowsHitTesting(false)
      }

    case .playbill:
      let outerShape = ArtDecoBevelShape(cut: 8)
      ZStack {
        outerShape
          .fill(theme.palette.vellumElevated)
          .shadow(color: .black.opacity(theme.isDarkChrome ? 0.42 : 0.18), radius: 16, y: 7)

        paperGrainOverlay(clipShape: outerShape)

        outerShape
          .stroke(theme.palette.brassGoldMid, lineWidth: 1.75)

        outerShape
          .inset(by: 3.5)
          .stroke(theme.palette.doubleRule.opacity(0.92), lineWidth: 0.85)
      }
    }
  }

  @ViewBuilder
  private func paperGrainOverlay<S: Shape>(clipShape: S) -> some View {
    if theme.palette.paperGrainOpacity > 0,
      let grain = StageArtAsset.image(for: .cottonPaperGrain)
    {
      Image(uiImage: grain)
        .resizable(resizingMode: .tile)
        .opacity(theme.palette.paperGrainOpacity * 0.65)
        .clipShape(clipShape)
        .allowsHitTesting(false)
    }
  }

  private var gazetteCornerDiamonds: some View {
    let diamond = Image(systemName: "diamond.fill")
      .font(.system(size: 6, weight: .bold))
      .foregroundStyle(theme.palette.brassGoldMid)
    return VStack {
      HStack {
        diamond
        Spacer()
        diamond
      }
      Spacer()
      HStack {
        diamond
        Spacer()
        diamond
      }
    }
    .padding(5)
  }
}

/// Optional front-page gazette masthead bar rendered at the top of `EditorialModalCard` under `.gazette`.
public struct GazetteMastheadStrip: View {
  public let kicker: String?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(kicker: String? = nil) {
    self.kicker = kicker
  }

  private var mastheadTitle: String {
    if let kicker, !kicker.isEmpty {
      return "THE SURREALPOLITIK GAZETTE · \(kicker.uppercased())"
    }
    return "THE SURREALPOLITIK GAZETTE · EDITION 1926"
  }

  public var body: some View {
    VStack(spacing: 3) {
      Rectangle()
        .fill(theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.72 : 0.88))
        .frame(height: 2.5)
      Rectangle()
        .fill(theme.palette.doubleRule)
        .frame(height: 0.75)

      Text(mastheadTitle)
        .font(.system(.caption2, design: .serif, weight: .bold))
        .tracking(0.9)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.vertical, 2)

      Rectangle()
        .fill(theme.palette.hairline)
        .frame(height: 0.75)
    }
    .accessibilityHidden(true)
  }
}

/// Crisp double-rule newspaper divider used beneath headers and between ledger sections.
public struct BroadsheetDoubleRule: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
    VStack(spacing: 2) {
      Rectangle()
        .fill(theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.42))
        .frame(height: 1)
      Rectangle()
        .fill(theme.palette.doubleRule.opacity(0.85))
        .frame(height: 0.6)
    }
    .accessibilityHidden(true)
  }
}

/// Optional small-caps tracked kicker eyebrow + crisp thin double rule divider beneath modal headers.
public struct BroadsheetKickerHeader: View {
  public let kicker: String?
  public let title: String
  public let subtitle: String?
  public let titleIdentifier: String?
  public let alignment: HorizontalAlignment

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    kicker: String? = nil,
    title: String,
    subtitle: String? = nil,
    titleIdentifier: String? = nil,
    alignment: HorizontalAlignment = .leading
  ) {
    self.kicker = kicker
    self.title = title
    self.subtitle = subtitle
    self.titleIdentifier = titleIdentifier
    self.alignment = alignment
  }

  public var body: some View {
    VStack(alignment: alignment, spacing: 4) {
      if let kicker, !kicker.isEmpty {
        Text(kicker.uppercased())
          .font(theme.typography.jewelBadge)
          .tracking(1.0)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
      }

      if let titleIdentifier {
        Text(title)
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .multilineTextAlignment(alignment == .center ? .center : .leading)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier(titleIdentifier)
      } else {
        Text(title)
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .multilineTextAlignment(alignment == .center ? .center : .leading)
          .accessibilityAddTraits(.isHeader)
      }

      if let subtitle, !subtitle.isEmpty {
        Text(subtitle)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(alignment == .center ? .center : .leading)
          .fixedSize(horizontal: false, vertical: true)
      }

      BroadsheetDoubleRule()
        .padding(.top, 4)
    }
  }
}

/// Visual role for 1920s letterpress ticket controls.
public nonisolated enum BroadsheetButtonRole: Equatable, Hashable, Sendable {
  case primary
  case secondary
  case destructive
  case compact
}

/// Reusable 1920s letterpress ticket button label honoring `BroadsheetFormStyle` and WCAG AAA contrast
/// across all 3 chromes. Guarantees `>= 44pt` minimum tap height.
public struct BroadsheetButtonLabel: View {
  public let title: String
  public let role: BroadsheetButtonRole
  public let isEnabled: Bool
  public let isWorking: Bool
  public let trailingIcon: String?
  public let expandsHorizontally: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init(
    _ title: String,
    role: BroadsheetButtonRole = .primary,
    isEnabled: Bool = true,
    isWorking: Bool = false,
    trailingIcon: String? = nil,
    expandsHorizontally: Bool? = nil
  ) {
    self.title = title
    self.role = role
    self.isEnabled = isEnabled
    self.isWorking = isWorking
    self.trailingIcon = trailingIcon
    self.expandsHorizontally = expandsHorizontally ?? (role != .compact)
  }

  private var foregroundColor: Color {
    if !isEnabled {
      return theme.palette.inkMuted
    }
    switch role {
    case .primary, .destructive:
      return theme.palette.inkOnDark
    case .secondary, .compact:
      return theme.palette.inkPrimary
    }
  }

  private var fillColor: Color {
    if !isEnabled {
      return theme.palette.lockedStone
    }
    switch role {
    case .primary:
      return theme.palette.hudEspresso
    case .secondary:
      return theme.palette.vellumSheet
    case .destructive:
      return theme.palette.loseCrimson
    case .compact:
      return theme.palette.vellumElevated
    }
  }

  private var outerBorderColor: Color {
    if !isEnabled {
      return theme.palette.hairline
    }
    switch role {
    case .primary:
      return theme.isDarkChrome ? theme.palette.brassGoldBright : theme.palette.inkPrimary
    case .destructive:
      return theme.palette.loseCrimson
    case .secondary, .compact:
      return formStyle == .playbill
        ? theme.palette.brassGoldMid
        : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.55)
    }
  }

  private var innerRuleColor: Color {
    if !isEnabled {
      return theme.palette.hairline.opacity(0.45)
    }
    switch role {
    case .primary, .destructive:
      return theme.palette.inkOnDark.opacity(0.32)
    case .secondary, .compact:
      return formStyle == .playbill
        ? theme.palette.brassGoldMid.opacity(0.60)
        : theme.palette.doubleRule.opacity(0.75)
    }
  }

  private var displayTitle: String {
    formStyle == .gazette ? title.uppercased() : title
  }

  public var body: some View {
    HStack(spacing: 6) {
      if isWorking {
        ProgressView()
          .tint(foregroundColor)
      }
      Text(displayTitle)
        .font(
          role == .compact
            ? theme.typography.sliceMeta
            : (formStyle == .gazette
              ? .system(.subheadline, design: .serif, weight: .bold)
              : theme.typography.actionButton)
        )
        .tracking(formStyle == .gazette ? 0.7 : 0.2)
        .lineLimit(1)
        .minimumScaleFactor(0.76)

      if let trailingIcon {
        Image(systemName: trailingIcon)
          .font(.footnote.weight(.bold))
      }
    }
    .foregroundStyle(foregroundColor)
    .padding(.horizontal, role == .compact ? 14 : 16)
    .frame(
      minWidth: theme.metrics.minTapTarget,
      maxWidth: expandsHorizontally ? .infinity : nil,
      minHeight: theme.metrics.minTapTarget
    )
    .background {
      buttonBackground
    }
  }

  @ViewBuilder
  private var buttonBackground: some View {
    let showsInnerRule = role == .primary || role == .destructive
    switch formStyle {
    case .broadsheet:
      let shape = RoundedRectangle(cornerRadius: 4)
      ZStack {
        shape.fill(fillColor)
        shape.stroke(outerBorderColor, lineWidth: 1.2)
        if showsInnerRule {
          shape.inset(by: 2.5).stroke(innerRuleColor, lineWidth: 0.75)
        }
      }

    case .gazette:
      let shape = RoundedRectangle(cornerRadius: 2)
      ZStack {
        shape.fill(fillColor)
        shape.stroke(outerBorderColor, lineWidth: showsInnerRule ? 1.5 : 1.2)
        if showsInnerRule {
          shape.inset(by: 2.5).stroke(innerRuleColor, lineWidth: 0.75)
        }
      }

    case .playbill:
      let shape = ArtDecoBevelShape(cut: 6)
      ZStack {
        shape.fill(fillColor)
        shape.stroke(outerBorderColor, lineWidth: showsInnerRule ? 1.35 : 1.2)
        if showsInnerRule {
          shape.inset(by: 2.5).stroke(innerRuleColor, lineWidth: 0.8)
        }
      }
    }
  }
}

/// Selection indicator style for `BroadsheetBallotRow` (multi-select checkbox vs single-select radio).
public nonisolated enum BroadsheetSelectionStyle: Equatable, Hashable, Sendable {
  case checkbox
  case radio
}

/// Inked ballot selection row honoring `BroadsheetSelectionStyle` (`.checkbox` vs `.radio`),
/// `BroadsheetFormStyle`, and lifted `vellumElevated` / `controlSelectedFill` surfaces.
public struct BroadsheetBallotRow: View {
  public let text: String
  public let subtitle: String?
  public let isSelected: Bool
  public let isCompact: Bool
  public let selectionStyle: BroadsheetSelectionStyle
  public let verticalPadding: CGFloat?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init(
    text: String,
    subtitle: String? = nil,
    isSelected: Bool,
    isCompact: Bool = false,
    selectionStyle: BroadsheetSelectionStyle = .checkbox,
    verticalPadding: CGFloat? = nil
  ) {
    self.text = text
    self.subtitle = subtitle
    self.isSelected = isSelected
    self.isCompact = isCompact
    self.selectionStyle = selectionStyle
    self.verticalPadding = verticalPadding
  }

  @ViewBuilder
  private var selectionIndicator: some View {
    let iconColor = isSelected ? theme.palette.youGoldDeep : theme.palette.inkSecondary
    switch (formStyle, selectionStyle) {
    case (.playbill, .radio):
      ZStack {
        Image(systemName: "diamond")
          .font(.subheadline.weight(.bold))
        if isSelected {
          Image(systemName: "diamond.fill")
            .font(.system(size: 7, weight: .bold))
        }
      }
      .foregroundStyle(iconColor)

    case (.playbill, .checkbox):
      Image(systemName: isSelected ? "diamond.fill" : "diamond")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(iconColor)

    case (.broadsheet, .radio), (.gazette, .radio):
      Image(systemName: isSelected ? "inset.filled.circle" : "circle")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(iconColor)

    case (.broadsheet, .checkbox), (.gazette, .checkbox):
      Image(systemName: isSelected ? "checkmark.square.fill" : "square")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(iconColor)
    }
  }

  public var body: some View {
    HStack(spacing: 10) {
      selectionIndicator
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(text)
          .font(
            isCompact
              ? theme.typography.caption.weight(isSelected ? .semibold : .regular)
              : theme.typography.sectionHeader.weight(isSelected ? .bold : .semibold)
          )
          .foregroundStyle(theme.palette.inkPrimary)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)

        if let subtitle, !subtitle.isEmpty {
          Text(subtitle)
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      Spacer(minLength: 4)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, verticalPadding ?? (isCompact ? 7 : 10))
    .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
    .background {
      rowBackground
    }
  }

  @ViewBuilder
  private var rowBackground: some View {
    let fill = isSelected ? theme.palette.controlSelectedFill : theme.palette.vellumElevated
    let stroke = isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline
    let lineWidth: CGFloat = isSelected ? 1.6 : 1.0

    switch formStyle {
    case .broadsheet:
      let shape = RoundedRectangle(cornerRadius: 4)
      shape
        .fill(fill)
        .overlay(shape.stroke(stroke, lineWidth: lineWidth))
    case .gazette:
      let shape = RoundedRectangle(cornerRadius: 2)
      shape
        .fill(fill)
        .overlay(shape.stroke(stroke, lineWidth: lineWidth))
    case .playbill:
      let shape = ArtDecoBevelShape(cut: 5)
      shape
        .fill(fill)
        .overlay(shape.stroke(stroke, lineWidth: lineWidth))
    }
  }
}

/// Newspaper ledger row separated by crisp hairline rules with optional dotted box-score leaders
/// under `.gazette` for Account, Consent, Standings, Your Stats, and Player Profile views.
public struct BroadsheetLedgerRow<Trailing: View>: View {
  public let title: String
  public let subtitle: String?
  public let showBottomRule: Bool
  @ViewBuilder public let trailing: () -> Trailing

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init(
    title: String,
    subtitle: String? = nil,
    showBottomRule: Bool = true,
    @ViewBuilder trailing: @escaping () -> Trailing
  ) {
    self.title = title
    self.subtitle = subtitle
    self.showBottomRule = showBottomRule
    self.trailing = trailing
  }

  public var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(theme.typography.sectionHeader)
            .foregroundStyle(theme.palette.inkPrimary)
          if let subtitle, !subtitle.isEmpty {
            Text(subtitle)
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.inkSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

        if formStyle == .gazette && subtitle == nil {
          dottedLeader
        } else {
          Spacer(minLength: 8)
        }

        trailing()
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .frame(minHeight: theme.metrics.minTapTarget)

      if showBottomRule {
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
      }
    }
  }

  private var dottedLeader: some View {
    GeometryReader { proxy in
      Path { path in
        let y = proxy.size.height * 0.65
        path.move(to: CGPoint(x: 4, y: y))
        path.addLine(to: CGPoint(x: max(4, proxy.size.width - 4), y: y))
      }
      .stroke(
        theme.palette.hairline,
        style: StrokeStyle(lineWidth: 1, dash: [2, 3])
      )
    }
    .frame(minWidth: 16, maxHeight: 16)
    .accessibilityHidden(true)
  }
}

/// Ruled 1920s text input border matching `BroadsheetFormStyle`.
public struct BroadsheetInputFrame: ViewModifier {
  public let borderColor: Color

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init(borderColor: Color) {
    self.borderColor = borderColor
  }

  public func body(content: Content) -> some View {
    content
      .background {
        switch formStyle {
        case .broadsheet:
          RoundedRectangle(cornerRadius: 4)
            .fill(theme.palette.vellumSheet)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(borderColor, lineWidth: 1.2))
        case .gazette:
          RoundedRectangle(cornerRadius: 2)
            .fill(theme.palette.vellumSheet)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(borderColor, lineWidth: 1.35))
        case .playbill:
          ArtDecoBevelShape(cut: 5)
            .fill(theme.palette.vellumSheet)
            .overlay(ArtDecoBevelShape(cut: 5).stroke(borderColor, lineWidth: 1.25))
        }
      }
  }
}

extension View {
  public func broadsheetInputFrame(borderColor: Color) -> some View {
    modifier(BroadsheetInputFrame(borderColor: borderColor))
  }
}
