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

/// Reusable archival cotton-paper grain overlay honoring `theme.palette.paperGrainOpacity`.
/// Zero-cost no-op on Velvet Playbill dark chrome (`paperGrainOpacity == 0`).
public struct PaperGrainOverlay: View {
  public let opacityScale: Double
  public let clipCornerRadius: CGFloat?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(opacityScale: Double = 0.65, clipCornerRadius: CGFloat? = nil) {
    self.opacityScale = opacityScale
    self.clipCornerRadius = clipCornerRadius
  }

  public var body: some View {
    if theme.palette.paperGrainOpacity > 0,
      let grain = StageArtAsset.image(for: .cottonPaperGrain)
    {
      let tiled = Image(uiImage: grain)
        .resizable(resizingMode: .tile)
        .opacity(theme.palette.paperGrainOpacity * opacityScale)
        .allowsHitTesting(false)
        .accessibilityHidden(true)

      if let clipCornerRadius {
        tiled.clipShape(RoundedRectangle(cornerRadius: clipCornerRadius))
      } else {
        tiled
      }
    }
  }
}

/// Four-corner brass diamond studs reserved for Tier-1 Gazette hero cards and modals.
public struct GazetteCornerDiamonds: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
    let diamond = Image(systemName: "diamond.fill")
      .font(.system(size: 6, weight: .bold))
      .foregroundStyle(theme.palette.brassGoldMid)
    VStack {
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
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Integrated cotton-paper Playbill Marquee header bar with double-rule bottom border.
/// Sits edge-to-edge under the top safe area so the proscenium arch, hanging crescent moon,
/// and tall candidate hats breathe cleanly below it without floating pills over the artwork.
public struct PlaybillMarqueeHeader<Leading: View, Center: View, Trailing: View>: View {
  public let maxContentWidth: CGFloat
  private let leading: Leading
  private let center: Center
  private let trailing: Trailing

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    maxContentWidth: CGFloat,
    @ViewBuilder leading: () -> Leading,
    @ViewBuilder center: () -> Center,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.maxContentWidth = maxContentWidth
    self.leading = leading()
    self.center = center()
    self.trailing = trailing()
  }

  public var body: some View {
    ZStack {
      center

      HStack(spacing: 8) {
        leading
        Spacer(minLength: 8)
        trailing
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 6)
    .frame(maxWidth: maxContentWidth, minHeight: 54)
    .frame(maxWidth: .infinity)
    .background {
      ZStack {
        theme.palette.vellumSheet
        PaperGrainOverlay(opacityScale: 0.72)
      }
      .ignoresSafeArea(edges: .top)
    }
    .overlay(alignment: .bottom) {
      VStack(spacing: 2) {
        Rectangle()
          .fill(theme.palette.doubleRule.opacity(0.75))
          .frame(height: 0.75)
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }
}

/// Canonical centered marquee title text used across all pushed full-screen routes.
public struct PlaybillMarqueeTitle: View {
  public let title: String
  public let isCompactSE: Bool
  public let identifier: String?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(_ title: String, isCompactSE: Bool = false, identifier: String? = nil) {
    self.title = title
    self.isCompactSE = isCompactSE
    self.identifier = identifier
  }

  public var body: some View {
    let text = Text(title.uppercased())
      .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
      .tracking(isCompactSE ? 1.0 : 1.3)
      .foregroundStyle(theme.palette.inkPrimary)
      .lineLimit(1)
      .minimumScaleFactor(0.78)
      .accessibilityAddTraits(.isHeader)

    if let identifier {
      text.accessibilityIdentifier(identifier)
    } else {
      text
    }
  }
}

extension PlaybillMarqueeHeader where Center == PlaybillMarqueeTitle {
  /// Standard full-screen route header with ONE unified centered serif title recipe.
  public init(
    maxContentWidth: CGFloat,
    title: String,
    isCompactSE: Bool = false,
    titleIdentifier: String? = nil,
    @ViewBuilder leading: () -> Leading,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.init(
      maxContentWidth: maxContentWidth,
      leading: leading,
      center: {
        PlaybillMarqueeTitle(title, isCompactSE: isCompactSE, identifier: titleIdentifier)
      },
      trailing: trailing
    )
  }
}

/// Canonical `< HOME` / `< BACK` header control shared across every full-screen route.
public struct MarqueeBackButton: View {
  public let label: String
  public let isEnabled: Bool
  public let identifier: String?
  public let accessibilityLabelText: String?
  public let action: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    _ label: String = "HOME",
    isEnabled: Bool = true,
    identifier: String? = nil,
    accessibilityLabel: String? = nil,
    action: @escaping () -> Void
  ) {
    self.label = label
    self.isEnabled = isEnabled
    self.identifier = identifier
    self.accessibilityLabelText = accessibilityLabel
    self.action = action
  }

  public var body: some View {
    let btn = Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: "chevron.left")
          .font(.caption.weight(.bold))
        Text(label.uppercased())
          .font(.system(.caption, design: .serif, weight: .bold))
          .tracking(0.8)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
      }
      .foregroundStyle(isEnabled ? theme.palette.inkPrimary : theme.palette.inkMuted)
      .padding(.horizontal, 12)
      .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
      .background { GazetteHeaderControlBackground() }
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .disabled(!isEnabled)

    let identified = Group {
      if let identifier {
        btn.accessibilityIdentifier(identifier)
      } else {
        btn
      }
    }

    if let accessibilityLabelText {
      identified.accessibilityLabel(accessibilityLabelText)
    } else {
      identified
    }
  }
}

/// Canonical 1-control (full width) or 2-control (50/50 split) modal bottom action row.
public struct EditorialActionRow<Content: View>: View {
  public let showTopRule: Bool
  @ViewBuilder public let content: () -> Content

  public init(
    showTopRule: Bool = false,
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.showTopRule = showTopRule
    self.content = content
  }

  public var body: some View {
    VStack(spacing: 10) {
      if showTopRule {
        BroadsheetDoubleRule()
      }
      HStack(spacing: 10) {
        content()
      }
    }
  }
}

/// Crisp `2pt` Gazette header control / utility surface (`vellumElevated` + ink border).
public struct GazetteHeaderControlBackground: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    ZStack {
      shape.fill(theme.palette.vellumElevated)
      shape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.55),
        lineWidth: 1.2
      )
    }
  }
}

/// Crisp `2pt` lifted-selected tab surface honoring WCAG AAA across all 3 chromes.
public struct GazetteLiftedTabBackground: View {
  public let isSelected: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(isSelected: Bool) {
    self.isSelected = isSelected
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    ZStack {
      shape.fill(
        isSelected ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill
      )
      shape.stroke(
        isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
        lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
      )
    }
    .shadow(color: .black.opacity(isSelected ? 0.14 : 0.0), radius: 3, y: 1.5)
  }
}

/// Crisp `2pt` lifted-selected tile surface honoring WCAG AAA across all 3 chromes.
public struct GazetteLiftedTileBackground: View {
  public let isSelected: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(isSelected: Bool) {
    self.isSelected = isSelected
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    ZStack {
      shape.fill(
        isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill
      )
      shape.stroke(
        isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
        lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
      )
    }
    .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
  }
}

/// Compact gold-paper Gazette badge stamp (e.g. `PASS`, `LV 5`).
public struct GazetteStampBadge: View {
  public let text: String

  @Environment(\.surrealpolitikTheme) private var theme

  public init(_ text: String) {
    self.text = text
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    Text(text)
      .font(theme.typography.jewelBadge)
      .tracking(0.5)
      .foregroundStyle(theme.palette.youGoldDeep)
      .padding(.horizontal, 5)
      .padding(.vertical, 1.5)
      .background(theme.palette.youGoldSurface, in: shape)
      .overlay(shape.stroke(theme.palette.youGold.opacity(0.75), lineWidth: 0.9))
  }
}

/// Semantic Gazette ledger status seal (e.g. `2× PASS`, `ACTIVE`, `COMPLETED`).
public struct GazetteStatusStamp: View {
  public let text: String
  public let foreground: Color

  @Environment(\.surrealpolitikTheme) private var theme

  public init(_ text: String, foreground: Color) {
    self.text = text
    self.foreground = foreground
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    Text(text)
      .font(theme.typography.jewelBadge)
      .tracking(0.6)
      .foregroundStyle(foreground)
      .lineLimit(1)
      .minimumScaleFactor(0.75)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(theme.palette.vellumSheet, in: shape)
      .overlay(shape.stroke(foreground.opacity(0.65), lineWidth: 1.0))
  }
}

/// Front-Page Gazette modal card background honoring all 3 chromes (Fine Cotton,
/// Gilded Parchment, Velvet Playbill): `2pt` newsprint frame, `1.5pt` outer ink rule,
/// `0.75pt` inset hairline, subtle cotton paper grain, and four brass corner diamonds.
public struct BroadsheetCardBackground: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
    let outerShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    let innerShape = RoundedRectangle(cornerRadius: 1)
    ZStack {
      outerShape
        .fill(theme.palette.vellumElevated)
        .shadow(color: .black.opacity(theme.isDarkChrome ? 0.36 : 0.16), radius: 12, y: 5)

      PaperGrainOverlay(opacityScale: 0.65, clipCornerRadius: theme.metrics.gazetteCornerRadius)

      outerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
          lineWidth: 1.5
        )

      innerShape
        .stroke(theme.palette.doubleRule.opacity(0.85), lineWidth: 0.75)
        .padding(3.5)

      GazetteCornerDiamonds()
    }
  }
}

/// Front-Page Gazette masthead bar rendered at the top of `EditorialModalCard`.
public struct GazetteMastheadStrip: View {
  public let kicker: String?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(kicker: String? = nil) {
    self.kicker = kicker
  }

  private var mastheadTitle: String {
    if let kicker, !kicker.isEmpty {
      return "THE SPECTACLE · \(kicker.uppercased())"
    }
    return "THE SPECTACLE · EDITION 1926"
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

/// Visual role for Front-Page Gazette letterpress ticket controls.
public nonisolated enum BroadsheetButtonRole: Equatable, Hashable, Sendable {
  case primary
  case escalation
  case secondary
  case destructive
  case compact
}

/// Reusable Front-Page Gazette letterpress ticket button label honoring WCAG AAA contrast
/// across all 3 chromes. Guarantees `>= 44pt` minimum tap height.
public struct BroadsheetButtonLabel: View {
  public let title: String
  public let role: BroadsheetButtonRole
  public let isEnabled: Bool
  public let isWorking: Bool
  public let leadingIcon: String?
  public let trailingIcon: String?
  public let trailingBadge: String?
  public let expandsHorizontally: Bool
  public let showCornerMark: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    _ title: String,
    role: BroadsheetButtonRole = .primary,
    isEnabled: Bool = true,
    isWorking: Bool = false,
    leadingIcon: String? = nil,
    trailingIcon: String? = nil,
    trailingBadge: String? = nil,
    expandsHorizontally: Bool? = nil,
    showCornerMark: Bool = false
  ) {
    self.title = title
    self.role = role
    self.isEnabled = isEnabled
    self.isWorking = isWorking
    self.leadingIcon = leadingIcon
    self.trailingIcon = trailingIcon
    self.trailingBadge = trailingBadge
    self.expandsHorizontally = expandsHorizontally ?? (role != .compact)
    self.showCornerMark = showCornerMark
  }

  private var foregroundColor: Color {
    if !isEnabled {
      return theme.palette.inkMuted
    }
    switch role {
    case .primary:
      return theme.palette.primaryActionInk
    case .escalation:
      return theme.palette.escalationActionInk
    case .destructive:
      return theme.palette.destructiveActionInk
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
      return theme.palette.primaryActionFill
    case .escalation:
      return theme.palette.escalationActionFill
    case .destructive:
      return theme.palette.destructiveActionFill
    case .secondary, .compact:
      return theme.palette.vellumElevated
    }
  }

  private var outerBorderColor: Color {
    if !isEnabled {
      return theme.palette.hairline
    }
    switch role {
    case .primary:
      return theme.palette.primaryActionBorder
    case .escalation:
      return theme.palette.escalationActionBorder
    case .destructive:
      return theme.palette.destructiveActionFill
    case .secondary, .compact:
      return theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.68)
    }
  }

  private var innerRuleColor: Color {
    if !isEnabled {
      return theme.palette.hairline.opacity(0.45)
    }
    switch role {
    case .primary:
      return theme.palette.primaryActionInnerRule.opacity(0.82)
    case .escalation:
      return theme.palette.escalationActionBorder.opacity(0.76)
    case .destructive:
      return theme.palette.destructiveActionInk.opacity(0.32)
    case .secondary, .compact:
      return theme.palette.doubleRule.opacity(0.75)
    }
  }

  private var marqueeCornerPipColor: Color? {
    guard isEnabled else { return nil }
    switch role {
    case .primary:
      return theme.palette.primaryActionInnerRule
    case .escalation:
      return theme.palette.escalationActionBorder
    case .secondary, .compact, .destructive:
      return nil
    }
  }

  public var body: some View {
    HStack(spacing: 6) {
      if isWorking {
        ProgressView()
          .tint(foregroundColor)
      } else if let leadingIcon {
        Image(systemName: leadingIcon)
          .font((role == .compact ? Font.caption : Font.footnote).weight(.bold))
      }
      Text(title.uppercased())
        .font(
          role == .compact
            ? .system(.caption, design: .serif, weight: .bold)
            : .system(.subheadline, design: .serif, weight: .bold)
        )
        .tracking(role == .compact ? 0.5 : 0.7)
        .lineLimit(1)
        .minimumScaleFactor(0.76)

      if let trailingBadge, !trailingBadge.isEmpty {
        Text(trailingBadge)
          .font(.system(.caption, design: .serif, weight: .bold))
          .monospacedDigit()
          .lineLimit(1)
          .padding(.horizontal, 5)
          .padding(.vertical, 1.5)
          .background(
            foregroundColor.opacity(0.16),
            in: RoundedRectangle(cornerRadius: 1.5)
          )
      }

      if let trailingIcon {
        Image(systemName: trailingIcon)
          .font(.footnote.weight(.bold))
      }
    }
    .foregroundStyle(foregroundColor)
    .padding(.horizontal, role == .compact ? 12 : 16)
    .frame(
      minWidth: theme.metrics.minTapTarget,
      maxWidth: expandsHorizontally ? .infinity : nil,
      minHeight: theme.metrics.minTapTarget
    )
    .background {
      let isHeavyRole = role == .primary || role == .escalation || role == .destructive
      let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      ZStack {
        shape
          .fill(fillColor)
          .shadow(
            color: .black.opacity(isEnabled ? (theme.isDarkChrome ? 0.22 : 0.06) : 0),
            radius: 2,
            y: 1
          )
        shape.stroke(outerBorderColor, lineWidth: isHeavyRole ? 1.65 : 1.3)
        if isEnabled {
          shape.inset(by: 2.5).stroke(innerRuleColor, lineWidth: isHeavyRole ? 0.85 : 0.65)
        }
        if let pipColor = marqueeCornerPipColor {
          let pip = Image(systemName: "diamond.fill")
            .font(.system(size: 4.5, weight: .bold))
            .foregroundStyle(pipColor)
          VStack {
            HStack {
              pip
              Spacer()
              pip
            }
            Spacer()
            HStack {
              pip
              Spacer()
              pip
            }
          }
          .padding(5)
          .allowsHitTesting(false)
        }
      }
    }
    .overlay(alignment: .topTrailing) {
      if showCornerMark {
        Circle()
          .fill(theme.palette.youGold)
          .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
          .frame(width: 9, height: 9)
          .offset(x: 3, y: -3)
          .accessibilityHidden(true)
      }
    }
  }
}

/// Selection indicator style for `BroadsheetBallotRow` (multi-select checkbox vs single-select radio).
public nonisolated enum BroadsheetSelectionStyle: Equatable, Hashable, Sendable {
  case checkbox
  case radio
}

/// Front-Page Gazette inked ballot selection row honoring `BroadsheetSelectionStyle`
/// (`.checkbox` vs `.radio`) and lifted `vellumElevated` / `controlSelectedFill` surfaces.
public struct BroadsheetBallotRow: View {
  public let text: String
  public let subtitle: String?
  public let isSelected: Bool
  public let isCompact: Bool
  public let selectionStyle: BroadsheetSelectionStyle
  public let verticalPadding: CGFloat?

  @Environment(\.surrealpolitikTheme) private var theme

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
    switch selectionStyle {
    case .radio:
      Image(systemName: isSelected ? "inset.filled.circle" : "circle")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(iconColor)

    case .checkbox:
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
      let fill = isSelected ? theme.palette.controlSelectedFill : theme.palette.vellumElevated
      let stroke = isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline
      let lineWidth: CGFloat = isSelected ? 1.6 : 1.0
      let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      shape
        .fill(fill)
        .overlay(shape.stroke(stroke, lineWidth: lineWidth))
    }
  }
}

/// Borderless tracked-serif trailing text action for `BroadsheetLedgerRow` (e.g. `EDIT ›`,
/// `MANAGE ›`, `SIGN OUT ›`), honoring WCAG AAA contrast and `>= 44pt` hit target height
/// without ragged trailing button boxes down a ledger column.
public struct BroadsheetLedgerActionLabel: View {
  public let title: String
  public let isEnabled: Bool
  public let showsChevron: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    _ title: String,
    isEnabled: Bool = true,
    showsChevron: Bool = true
  ) {
    self.title = title
    self.isEnabled = isEnabled
    self.showsChevron = showsChevron
  }

  public var body: some View {
    HStack(spacing: 4) {
      Text(title.uppercased())
        .font(.system(.caption, design: .serif, weight: .bold))
        .tracking(0.65)
        .lineLimit(1)
        .minimumScaleFactor(0.80)
      if showsChevron {
        Image(systemName: "chevron.right")
          .font(.caption2.weight(.bold))
          .accessibilityHidden(true)
      }
    }
    .foregroundStyle(isEnabled ? theme.palette.youGoldDeep : theme.palette.inkMuted)
    .padding(.leading, 10)
    .padding(.trailing, 2)
    .frame(
      minWidth: theme.metrics.minTapTarget,
      minHeight: theme.metrics.minTapTarget,
      alignment: .trailing
    )
    .contentShape(Rectangle())
  }
}

/// Newspaper ledger row separated by crisp hairline rules with dotted box-score leaders
/// for Account, Consent, Standings, Your Stats, and Player Profile views.
public struct BroadsheetLedgerRow<Trailing: View>: View {
  public let title: String
  public let subtitle: String?
  public let showBottomRule: Bool
  @ViewBuilder public let trailing: () -> Trailing

  @Environment(\.surrealpolitikTheme) private var theme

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
            .lineLimit(subtitle == nil ? 1 : nil)
            .minimumScaleFactor(0.80)
          if let subtitle, !subtitle.isEmpty {
            Text(subtitle)
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.inkSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .layoutPriority(subtitle == nil ? 1 : 0)

        if subtitle == nil {
          GazetteDottedLeader()
        } else {
          Spacer(minLength: 8)
        }

        trailing()
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .frame(minHeight: theme.metrics.minTapTarget)

      if showBottomRule {
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
      }
    }
  }
}

/// Subtle horizontal dotted box-score leader used in Gazette ledgers and topic rows.
public struct GazetteDottedLeader: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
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

/// Ruled 1920s Gazette text input border.
public struct BroadsheetInputFrame: ViewModifier {
  public let borderColor: Color

  @Environment(\.surrealpolitikTheme) private var theme

  public init(borderColor: Color) {
    self.borderColor = borderColor
  }

  public func body(content: Content) -> some View {
    content
      .background {
        RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          .fill(theme.palette.vellumSheet)
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
              borderColor, lineWidth: 1.35))
      }
  }
}

/// Crisp top-edge `2pt` square-ledger Gazette sheet with bold `2pt` + `0.75pt` top double rule,
/// subtle `cotton_paper_grain` overlay on light chromes, and clean vellum/velvet surface.
public struct GazettePaperSheetModifier: ViewModifier {
  public let shadowOpacity: Double
  public let shadowRadius: CGFloat

  @Environment(\.surrealpolitikTheme) private var theme

  public init(shadowOpacity: Double = 0.14, shadowRadius: CGFloat = 18) {
    self.shadowOpacity = shadowOpacity
    self.shadowRadius = shadowRadius
  }

  public func body(content: Content) -> some View {
    let sheetShape = UnevenRoundedRectangle(
      topLeadingRadius: 2,
      bottomLeadingRadius: 0,
      bottomTrailingRadius: 0,
      topTrailingRadius: 2
    )

    content
      .background {
        ZStack {
          sheetShape
            .fill(theme.palette.vellumSheet)
            .shadow(
              color: .black.opacity(theme.isDarkChrome ? shadowOpacity * 1.6 : shadowOpacity),
              radius: shadowRadius,
              y: -3
            )

          PaperGrainOverlay(opacityScale: 0.65)
            .clipShape(sheetShape)
        }
        .ignoresSafeArea(edges: .bottom)
      }
      .overlay(alignment: .top) {
        VStack(spacing: 2) {
          Rectangle()
            .fill(theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.65 : 0.85))
            .frame(height: 2.0)
          Rectangle()
            .fill(theme.palette.doubleRule.opacity(0.90))
            .frame(height: 0.75)
        }
        .allowsHitTesting(false)
      }
  }
}

/// Crisp `2pt` Gazette press plaque with `1.2pt` ink/brass outer border and subtle inner hairline
/// (replacing rounded iOS `Capsule()` / `Circle()` floating pills).
public struct GazetteFloatingBadgeModifier: ViewModifier {
  public let isSquare: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(isSquare: Bool = false) {
    self.isSquare = isSquare
  }

  public func body(content: Content) -> some View {
    let outer = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    let inner = RoundedRectangle(cornerRadius: 1)
    content
      .frame(
        minWidth: isSquare ? theme.metrics.minTapTarget : nil,
        minHeight: theme.metrics.minTapTarget
      )
      .background {
        ZStack {
          outer
            .fill(theme.palette.vellumElevated)
            .shadow(color: .black.opacity(theme.isDarkChrome ? 0.24 : 0.08), radius: 5, y: 2)
          outer
            .stroke(
              theme.isDarkChrome
                ? theme.palette.brassGoldMid.opacity(0.85)
                : theme.palette.inkPrimary.opacity(0.68),
              lineWidth: 1.2
            )
          inner
            .stroke(theme.palette.doubleRule.opacity(0.62), lineWidth: 0.6)
            .padding(2.5)
        }
      }
  }
}

extension View {
  public func broadsheetInputFrame(borderColor: Color) -> some View {
    modifier(BroadsheetInputFrame(borderColor: borderColor))
  }

  /// Applies the canonical Front-Page Gazette top-double-rule square-ledger paper sheet surface.
  public func gazettePaperSheet(
    shadowOpacity: Double = 0.14,
    shadowRadius: CGFloat = 18
  ) -> some View {
    modifier(GazettePaperSheetModifier(shadowOpacity: shadowOpacity, shadowRadius: shadowRadius))
  }

  /// Applies the canonical Front-Page Gazette `2pt` press plaque floating badge chrome.
  public func gazetteFloatingBadge(isSquare: Bool = false) -> some View {
    modifier(GazetteFloatingBadgeModifier(isSquare: isSquare))
  }
}

/// Tactile 1920s letterpress compression button style for Gazette controls.
/// Compresses cleanly down onto the paper (`0.975` scale + `1.5pt` drop) when motion is enabled,
/// and falls back to an instant ink opacity cue with zero spatial shift under Reduce Motion.
public struct BroadsheetPressButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(!reduceMotion && configuration.isPressed ? 0.975 : 1.0)
      .offset(y: !reduceMotion && configuration.isPressed ? 1.5 : 0.0)
      .opacity(reduceMotion && configuration.isPressed ? 0.84 : 1.0)
      .brightness(!reduceMotion && configuration.isPressed ? -0.04 : 0.0)
      .animation(
        reduceMotion ? nil : .easeOut(duration: 0.08),
        value: configuration.isPressed
      )
  }
}

/// Archival 1920s newspaper-clipping speech card pinned over the debate stage during Beat 1 and
/// Beat 2 of Turn Reveal. Uses high-contrast archival daylight paper so quotes and rule verdicts
/// stay strictly WCAG AAA (`>= 12:1`) over both Fine Cotton and Midnight Grand Opera stages.
public struct GazetteClippingCard: View {
  public let card: RevealSpeechCard
  public let accentColor: Color
  public let typeScale: UnifiedDebateTypeScale
  public let isCompactSE: Bool
  public let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    card: RevealSpeechCard,
    accentColor: Color,
    typeScale: UnifiedDebateTypeScale,
    isCompactSE: Bool,
    isRegular: Bool
  ) {
    self.card = card
    self.accentColor = accentColor
    self.typeScale = typeScale
    self.isCompactSE = isCompactSE
    self.isRegular = isRegular
  }

  /// Compact single-line breakdown joining the verdict rule badge with all stacked modifiers
  /// (never silently drops penalties or auto-pick notices).
  private var combinedMetaLine: String? {
    var parts: [String] = []
    if let rule = card.verdictRuleBadge {
      parts.append(rule)
    }
    parts.append(contentsOf: card.modifierBadges)
    guard !parts.isEmpty else { return nil }
    return parts.joined(separator: " · ")
  }

  private var tiltDegrees: Double {
    guard !reduceMotion else { return 0 }
    switch card.speaker {
    case .you: return card.isCounterRebuttal ? -0.75 : -0.45
    case .opponent: return card.isCounterRebuttal ? 0.75 : 0.45
    case .none: return 0
    }
  }

  public var body: some View {
    let paperTop = DebateCurtainPalette.archivalLinen.fabricHighlight
    let paperBottom = DebateCurtainPalette.archivalLinen.fabricBase
    let paperInk = DebateCurtainPalette.archivalLinen.inkPrimary
    let paperSecondary = DebateCurtainPalette.archivalLinen.inkSecondary
    let betrayalInk = DebateCurtainPalette.archivalLinen.inkError
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)

    HStack(spacing: 0) {
      if card.speaker == .opponent {
        Spacer(minLength: isCompactSE ? 14 : 24)
      }

      VStack(alignment: .leading, spacing: isCompactSE ? 3 : 4) {
        HStack(spacing: 6) {
          Image(systemName: card.isCounterRebuttal ? "bolt.fill" : "quote.opening")
            .font(.system(size: isRegular ? 10 : 8.5, weight: .bold))
            .foregroundStyle(card.isBetrayal ? betrayalInk : accentColor)
            .accessibilityHidden(true)

          Text(card.speakerLabel)
            .font(typeScale.stampFont)
            .tracking(0.6)
            .foregroundStyle(card.isBetrayal ? betrayalInk : paperSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Spacer(minLength: 4)

          if let ideology = card.ideologyName {
            Text(ideology)
              .font(.system(isRegular ? .caption : .caption2, design: .serif, weight: .bold))
              .tracking(0.5)
              .foregroundStyle(paperInk)
              .padding(.horizontal, 6)
              .padding(.vertical, 1.5)
              .background(
                DebateCurtainPalette.archivalLinen.trimMid.opacity(0.24),
                in: RoundedRectangle(cornerRadius: 1.5)
              )
              .lineLimit(1)
              .minimumScaleFactor(0.78)
          }

          if let delta = card.deltaBadge, card.speaker != .none {
            Text(delta)
              .font(.system(isRegular ? .caption : .caption2, design: .serif, weight: .black))
              .monospacedDigit()
              .foregroundStyle(paperTop)
              .padding(.horizontal, 6)
              .padding(.vertical, 1.5)
              .background(accentColor, in: RoundedRectangle(cornerRadius: 1.5))
              .lineLimit(1)
          }
        }

        if let metaLine = combinedMetaLine {
          Text(metaLine)
            .font(.system(isRegular ? .caption2 : .caption2, design: .serif, weight: .bold))
            .tracking(0.45)
            .foregroundStyle(card.isBetrayal ? betrayalInk : paperSecondary)
            .multilineTextAlignment(.leading)
            .lineLimit(2)
            .minimumScaleFactor(0.80)
            .fixedSize(horizontal: false, vertical: true)
        }

        Rectangle()
          .fill(DebateCurtainPalette.archivalLinen.trimMid.opacity(0.55))
          .frame(height: 0.75)
          .accessibilityHidden(true)

        Text("\u{201C}\(card.line)\u{201D}")
          .font(typeScale.rebuttalFont)
          .foregroundStyle(paperInk)
          .multilineTextAlignment(card.speaker == .none ? .center : .leading)
          .lineLimit(3)
          .minimumScaleFactor(0.80)
          .frame(maxWidth: .infinity, alignment: card.speaker == .none ? .center : .leading)
      }
      .padding(.leading, isCompactSE ? 13 : 16)
      .padding(.trailing, isCompactSE ? 11 : 14)
      .padding(.vertical, isCompactSE ? 7 : 9)
      .frame(maxWidth: isRegular ? 500 : (isCompactSE ? 280 : 334))
      .background {
        ZStack {
          shape
            .fill(
              LinearGradient(
                colors: [paperTop, paperBottom],
                startPoint: .top,
                endPoint: .bottom
              )
            )

          if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
            Image(uiImage: grain)
              .resizable(resizingMode: .tile)
              .opacity(0.18)
              .clipShape(shape)
              .allowsHitTesting(false)
          }
        }
      }
      .overlay(alignment: .leading) {
        Rectangle()
          .fill(accentColor)
          .frame(width: 4)
          .padding(.vertical, 2)
          .padding(.leading, 1)
          .allowsHitTesting(false)
      }
      .overlay {
        shape
          .stroke(paperInk.opacity(0.78), lineWidth: 1.5)
      }
      .overlay {
        RoundedRectangle(cornerRadius: 1)
          .stroke(theme.palette.brassGoldMid.opacity(0.52), lineWidth: 0.75)
          .padding(3)
      }
      .overlay(alignment: card.speaker == .opponent ? .topLeading : .topTrailing) {
        Circle()
          .fill(theme.palette.brassGoldBright)
          .overlay(Circle().stroke(paperInk.opacity(0.72), lineWidth: 0.8))
          .frame(width: 6, height: 6)
          .padding(5)
          .allowsHitTesting(false)
      }
      .shadow(color: .black.opacity(0.24), radius: 7, y: 3)
      .rotationEffect(.degrees(tiltDegrees))

      if card.speaker == .you {
        Spacer(minLength: isCompactSE ? 14 : 24)
      }
    }
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(accessibilitySummary)
  }

  private var accessibilitySummary: String {
    var pieces: [String] = [card.speakerLabel]
    if let ideology = card.ideologyName { pieces.append(ideology) }
    if let rule = card.accessibilityRuleSummary ?? card.verdictRuleBadge { pieces.append(rule) }
    if !card.modifierBadges.isEmpty { pieces.append(card.modifierBadges.joined(separator: ", ")) }
    if let delta = card.deltaBadge { pieces.append(delta) }
    pieces.append(card.line)
    return pieces.joined(separator: ". ")
  }
}

/// Breaking-news "EXTRA!" edition banner reserved strictly for dramatic debate milestones
/// (100% Poll Sweep, Mathematical Knockout, Conviction Clash, Double Down 2×, REALPOLITIK 3×).
public struct BroadsheetExtraStingerBanner: View {
  public let title: String
  public let isCompactSE: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(title: String, isCompactSE: Bool = false) {
    self.title = title
    self.isCompactSE = isCompactSE
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    HStack(spacing: 6) {
      Image(systemName: "diamond.fill")
        .font(.system(size: 6, weight: .bold))
        .foregroundStyle(theme.palette.brassGoldBright)
      Text(title.uppercased())
        .font(.system(isCompactSE ? .caption2 : .caption, design: .serif, weight: .black))
        .tracking(0.9)
        .foregroundStyle(theme.palette.inkOnDark)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
      Image(systemName: "diamond.fill")
        .font(.system(size: 6, weight: .bold))
        .foregroundStyle(theme.palette.brassGoldBright)
    }
    .padding(.horizontal, isCompactSE ? 10 : 14)
    .padding(.vertical, isCompactSE ? 4 : 5)
    .background {
      ZStack {
        shape.fill(theme.palette.hudEspresso)
        shape.stroke(theme.palette.brassGoldBright, lineWidth: 1.3)
        shape.inset(by: 2.2).stroke(theme.palette.inkOnDark.opacity(0.28), lineWidth: 0.65)
      }
    }
    .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(title)
  }
}

/// Authentic 1920s double-framed rubber ink stamp (`ELECTED!`, `LANDSLIDE!`, `DEFEATED`,
/// `★ CAREER BEST`, `ADMITTED TO THE ROLLS`) with one-shot press-slam entrance (static under
/// Reduce Motion; strictly zero layout shift when used as an overlay or reserved badge).
public struct BroadsheetInkStampBadge: View {
  public let title: String
  public let tint: Color
  public let angleDegrees: Double
  public let isCompact: Bool
  public let isStamped: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    title: String,
    tint: Color,
    angleDegrees: Double = -5.5,
    isCompact: Bool = false,
    isStamped: Bool = true
  ) {
    self.title = title
    self.tint = tint
    self.angleDegrees = angleDegrees
    self.isCompact = isCompact
    self.isStamped = isStamped
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: 2)
    let visible = reduceMotion ? true : isStamped
    Text(title.uppercased())
      .font(
        .system(
          isCompact ? .caption2 : .caption,
          design: .serif,
          weight: .black
        )
      )
      .tracking(1.1)
      .foregroundStyle(tint)
      .lineLimit(1)
      .minimumScaleFactor(0.75)
      .padding(.horizontal, isCompact ? 7 : 10)
      .padding(.vertical, isCompact ? 2.5 : 3.5)
      .background(theme.palette.vellumElevated.opacity(0.94), in: shape)
      .overlay(shape.stroke(tint, lineWidth: isCompact ? 1.5 : 1.8))
      .overlay(
        RoundedRectangle(cornerRadius: 1)
          .stroke(
            tint.opacity(0.72),
            style: StrokeStyle(lineWidth: 0.75, dash: [3, 2])
          )
          .padding(2.5)
      )
      .rotationEffect(.degrees(angleDegrees))
      .scaleEffect(visible ? 1.0 : 1.32)
      .opacity(visible ? 1.0 : 0.0)
      .animation(
        reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.62),
        value: isStamped
      )
  }
}

/// Mechanical linotype counter that ticks an integer smoothly from `from` -> `to` once on arrival
/// (`progress-earned` compliant: static under Reduce Motion or when `from == to`, and halts its
/// TimelineView immediately upon settling).
public struct BroadsheetOdometerText: View {
  public let from: Int
  public let to: Int
  public let isActive: Bool
  public let duration: TimeInterval
  public let formatter: (Int) -> String

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var startedAt: Date?
  @State private var hasSettled: Bool = false
  @State private var settleTask: Task<Void, Never>?

  public init(
    from: Int,
    to: Int,
    isActive: Bool,
    duration: TimeInterval = 0.52,
    formatter: @escaping (Int) -> String
  ) {
    self.from = from
    self.to = to
    self.isActive = isActive
    self.duration = duration
    self.formatter = formatter
  }

  public var body: some View {
    Group {
      if reduceMotion || from == to || hasSettled {
        Text(formatter(to))
      } else if !isActive {
        Text(formatter(from))
      } else if let startedAt {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
          let elapsed = max(0, context.date.timeIntervalSince(startedAt))
          let rawT = duration > 0 ? min(1.0, elapsed / duration) : 1.0
          let eased = 1.0 - pow(1.0 - rawT, 3.0)
          let current = from + Int((Double(to - from) * eased).rounded())
          Text(formatter(current))
        }
      } else {
        Text(formatter(from))
      }
    }
    .monospacedDigit()
    .accessibilityLabel(formatter(to))
    .onAppear {
      if isActive {
        beginIfNeeded()
      }
    }
    .onChange(of: isActive) { _, active in
      if active {
        beginIfNeeded()
      }
    }
    .onDisappear {
      settleTask?.cancel()
      settleTask = nil
    }
  }

  private func beginIfNeeded() {
    guard !reduceMotion, from != to, !hasSettled, startedAt == nil else {
      if from == to || reduceMotion { hasSettled = true }
      return
    }
    startedAt = Date()
    let waitMs = max(100, Int((duration * 1000.0).rounded()) + 40)
    settleTask?.cancel()
    settleTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(waitMs))
      guard !Task.isCancelled else { return }
      hasSettled = true
    }
  }
}

/// Compact Front-Page Gazette Election Pass staged XP bar with 3 milestone level nodes.
/// Honors `progress-earned`: already-earned progress opens lit and still while only the newly
/// earned XP sweeps forward across crossed level nodes once on arrival.
public struct BroadsheetStagedPassXPBar: View {
  public let reward: PassMatchRewardSummary
  public let isAnimatedIn: Bool
  public let showDisclosure: Bool
  public let compact: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    reward: PassMatchRewardSummary,
    isAnimatedIn: Bool = true,
    showDisclosure: Bool = true,
    compact: Bool = false
  ) {
    self.reward = reward
    self.isAnimatedIn = isAnimatedIn
    self.showDisclosure = showDisclosure
    self.compact = compact
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: 2)
    let track = reward.stagedTrack
    let shownFraction = (reduceMotion || isAnimatedIn) ? track.newFraction : track.priorFraction
    let priorFill = min(track.priorFraction, shownFraction)
    let activeFillColor = reward.didLevelUp ? theme.palette.winEmerald : theme.palette.youGold
    let nodeSize: CGFloat = compact ? 13 : 15

    VStack(alignment: .leading, spacing: compact ? 5 : 7) {
      HStack(alignment: .center, spacing: 6) {
        Text("PASS STAGE \(reward.newLevel)")
          .font(theme.typography.jewelBadge)
          .tracking(0.7)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)

        if reward.didLevelUp {
          Text("STAGE UP!")
            .font(.system(.caption2, design: .serif, weight: .black))
            .tracking(0.6)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(theme.palette.winEmerald, in: RoundedRectangle(cornerRadius: 1.5))
            .lineLimit(1)
            .minimumScaleFactor(0.80)
        }

        Spacer(minLength: 4)

        HStack(spacing: 4) {
          Text("+\(reward.pointsGained) EXP")
            .font(.system(.caption2, design: .serif, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(
              reward.didLevelUp ? theme.palette.winEmerald : theme.palette.youGoldDeep
            )
            .lineLimit(1)

          if showDisclosure {
            Image(systemName: "chevron.right")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(theme.palette.inkSecondary)
              .accessibilityHidden(true)
          }
        }
      }

      // Staged 3-node milestone XP bar (`leftLevel` -> `midLevel` -> `rightLevel`)
      VStack(spacing: 3) {
        GeometryReader { barProxy in
          let barW = max(1, barProxy.size.width)
          let inset = nodeSize * 0.5
          let spanW = max(1, barW - nodeSize)
          let barH: CGFloat = compact ? 5.5 : 7

          ZStack(alignment: .leading) {
            // Unfilled track
            RoundedRectangle(cornerRadius: 1.5)
              .fill(theme.palette.chartTrack)
              .frame(width: spanW, height: barH)
              .offset(x: inset)

            // Newly earned sweep (grows across crossed stage node once on arrival)
            RoundedRectangle(cornerRadius: 1.5)
              .fill(activeFillColor)
              .frame(width: max(0, spanW * shownFraction), height: barH)
              .offset(x: inset)
              .animation(
                reduceMotion ? nil : .easeOut(duration: 0.58),
                value: shownFraction
              )

            // Already-earned progress opens lit and still
            if priorFill > 0 {
              RoundedRectangle(cornerRadius: 1.5)
                .fill(theme.palette.partyBrass)
                .frame(width: max(0, spanW * priorFill), height: barH)
                .offset(x: inset)
            }

            // Stage milestone nodes at 0%, 50%, 100%
            stageNode(
              level: track.leftLevel,
              isReached: reward.newLevel >= track.leftLevel,
              isJustCrossed: reward.didLevelUp && track.leftLevel > reward.previousLevel
                && track.leftLevel <= reward.newLevel && (reduceMotion || isAnimatedIn),
              size: nodeSize
            )
            .offset(x: 0)

            stageNode(
              level: track.midLevel,
              isReached: reward.newLevel >= track.midLevel
                && (reduceMotion || isAnimatedIn || track.midLevel <= reward.previousLevel),
              isJustCrossed: reward.didLevelUp && track.midLevel > reward.previousLevel
                && track.midLevel <= reward.newLevel && (reduceMotion || isAnimatedIn),
              size: nodeSize
            )
            .offset(x: spanW * 0.5)

            stageNode(
              level: track.rightLevel,
              isReached: reward.newLevel >= track.rightLevel
                && (reduceMotion || isAnimatedIn || track.rightLevel <= reward.previousLevel),
              isJustCrossed: reward.didLevelUp && track.rightLevel > reward.previousLevel
                && track.rightLevel <= reward.newLevel && (reduceMotion || isAnimatedIn),
              size: nodeSize
            )
            .offset(x: spanW)
          }
          .frame(width: barW, height: nodeSize, alignment: .leading)
        }
        .frame(height: nodeSize)

        HStack {
          stageCaption(level: track.leftLevel, isHighlighted: reward.newLevel == track.leftLevel)
          Spacer(minLength: 4)
          stageCaption(level: track.midLevel, isHighlighted: reward.newLevel == track.midLevel)
          Spacer(minLength: 4)
          stageCaption(level: track.rightLevel, isHighlighted: reward.newLevel == track.rightLevel)
        }
      }
      .accessibilityHidden(true)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, compact ? 7 : 9)
    .frame(
      maxWidth: .infinity,
      minHeight: showDisclosure ? theme.metrics.minTapTarget : nil,
      alignment: .leading
    )
    .background {
      ZStack {
        shape.fill(theme.palette.vellumElevated)
        PaperGrainOverlay(opacityScale: 0.45, clipCornerRadius: 2)
      }
    }
    .overlay(
      shape.stroke(
        reward.didLevelUp
          ? theme.palette.winEmerald.opacity(0.85) : theme.palette.doubleRule,
        lineWidth: reward.didLevelUp ? 1.35 : 1.15
      )
    )
    .contentShape(Rectangle())
  }

  private func stageNode(
    level: Int,
    isReached: Bool,
    isJustCrossed: Bool,
    size: CGFloat
  ) -> some View {
    let fill: Color =
      if isJustCrossed {
        theme.palette.winEmerald
      } else if isReached {
        theme.palette.partyBrass
      } else {
        theme.palette.vellumElevated
      }
    let stroke: Color =
      if isJustCrossed {
        theme.palette.brassGoldBright
      } else if isReached {
        theme.palette.inkPrimary.opacity(0.65)
      } else {
        theme.palette.hairline
      }
    return ZStack {
      Circle()
        .fill(fill)
        .overlay(Circle().stroke(stroke, lineWidth: isJustCrossed ? 1.8 : 1.2))
      if isJustCrossed {
        Image(systemName: "checkmark")
          .font(.system(size: max(6.5, size * 0.48), weight: .black))
          .foregroundStyle(theme.palette.inkOnDark)
      }
    }
    .frame(width: size, height: size)
    .scaleEffect(isJustCrossed ? 1.12 : 1.0)
    .animation(
      reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.62),
      value: isJustCrossed
    )
  }

  private func stageCaption(level: Int, isHighlighted: Bool) -> some View {
    Text(level == 0 ? "START" : "STG \(level)")
      .font(.system(.caption2, design: .serif, weight: isHighlighted ? .black : .semibold))
      .monospacedDigit()
      .foregroundStyle(
        isHighlighted
          ? (reward.didLevelUp ? theme.palette.winEmerald : theme.palette.inkPrimary)
          : theme.palette.inkMuted
      )
      .lineLimit(1)
  }
}

/// Non-blocking 1920s Front-Page Extra Masthead flashed briefly over the debate stage when a
/// rematch escalates to Double Down (2×) or REALPOLITIK (3× Winner-Take-All).
public struct BroadsheetRematchEscalationBanner: View {
  public let kicker: String
  public let title: String
  public let subtitle: String
  public let isRealpolitik: Bool
  public let isCompactSE: Bool
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    kicker: String,
    title: String,
    subtitle: String,
    isRealpolitik: Bool,
    isCompactSE: Bool = false,
    onDismiss: @escaping () -> Void
  ) {
    self.kicker = kicker
    self.title = title
    self.subtitle = subtitle
    self.isRealpolitik = isRealpolitik
    self.isCompactSE = isCompactSE
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    let bannerFill = isRealpolitik ? theme.palette.loseCrimson : theme.palette.hudEspresso

    Button(action: onDismiss) {
      VStack(spacing: isCompactSE ? 4 : 6) {
        HStack(spacing: 6) {
          Image(systemName: "diamond.fill")
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(theme.palette.brassGoldBright)
          Text(kicker.uppercased())
            .font(.system(.caption2, design: .serif, weight: .black))
            .tracking(1.1)
            .foregroundStyle(theme.palette.brassGoldBright)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
          Image(systemName: "diamond.fill")
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(theme.palette.brassGoldBright)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(bannerFill, in: RoundedRectangle(cornerRadius: 1.5))

        Text(title.uppercased())
          .font(
            .system(
              isCompactSE ? .headline : .title3,
              design: .serif,
              weight: .black
            )
          )
          .tracking(0.8)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.74)

        Text(subtitle)
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.80)
      }
      .padding(.horizontal, isCompactSE ? 14 : 18)
      .padding(.vertical, isCompactSE ? 10 : 12)
      .frame(maxWidth: isCompactSE ? 320 : 356)
      .background {
        ZStack {
          shape
            .fill(theme.palette.vellumElevated)
            .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
          PaperGrainOverlay(opacityScale: 0.65, clipCornerRadius: theme.metrics.gazetteCornerRadius)
          shape.stroke(bannerFill, lineWidth: 2.0)
          RoundedRectangle(cornerRadius: 1)
            .stroke(theme.palette.brassGoldMid.opacity(0.85), lineWidth: 0.85)
            .padding(3.5)
        }
      }
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(kicker). \(title). \(subtitle). Tap to dismiss.")
    .accessibilityIdentifier("debate.rematchEscalationFlash")
  }
}
