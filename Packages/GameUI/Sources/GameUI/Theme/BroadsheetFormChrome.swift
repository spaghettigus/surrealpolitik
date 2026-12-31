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

      if theme.palette.paperGrainOpacity > 0,
        let grain = StageArtAsset.image(for: .cottonPaperGrain)
      {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(theme.palette.paperGrainOpacity * 0.65)
          .clipShape(outerShape)
          .allowsHitTesting(false)
      }

      outerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
          lineWidth: 1.5
        )

      innerShape
        .stroke(theme.palette.doubleRule.opacity(0.85), lineWidth: 0.75)
        .padding(3.5)

      gazetteCornerDiamonds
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

/// Front-Page Gazette masthead bar rendered at the top of `EditorialModalCard`.
public struct GazetteMastheadStrip: View {
  public let kicker: String?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(kicker: String? = nil) {
    self.kicker = kicker
  }

  private var mastheadTitle: String {
    if let kicker, !kicker.isEmpty {
      return "THE GAZETTE · \(kicker.uppercased())"
    }
    return "THE GAZETTE · EDITION 1926"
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
    expandsHorizontally: Bool? = nil,
    showCornerMark: Bool = false
  ) {
    self.title = title
    self.role = role
    self.isEnabled = isEnabled
    self.isWorking = isWorking
    self.leadingIcon = leadingIcon
    self.trailingIcon = trailingIcon
    self.expandsHorizontally = expandsHorizontally ?? (role != .compact)
    self.showCornerMark = showCornerMark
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
    case .secondary, .compact:
      return theme.palette.vellumElevated
    case .destructive:
      return theme.palette.loseCrimson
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
      return theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.68)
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
      return theme.palette.doubleRule.opacity(0.75)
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
      let isHeavyRole = role == .primary || role == .destructive
      let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      ZStack {
        shape
          .fill(fillColor)
          .shadow(
            color: .black.opacity(isEnabled ? (theme.isDarkChrome ? 0.22 : 0.06) : 0),
            radius: 2,
            y: 1
          )
        shape.stroke(outerBorderColor, lineWidth: isHeavyRole ? 1.5 : 1.3)
        if isEnabled {
          shape.inset(by: 2.5).stroke(innerRuleColor, lineWidth: isHeavyRole ? 0.75 : 0.65)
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
          if let subtitle, !subtitle.isEmpty {
            Text(subtitle)
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.inkSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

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

          if theme.palette.paperGrainOpacity > 0,
            let grain = StageArtAsset.image(for: .cottonPaperGrain)
          {
            Image(uiImage: grain)
              .resizable(resizingMode: .tile)
              .opacity(theme.palette.paperGrainOpacity * 0.65)
              .clipShape(sheetShape)
              .allowsHitTesting(false)
          }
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
