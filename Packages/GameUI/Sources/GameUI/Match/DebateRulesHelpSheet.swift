import GameCore
import SwiftUI

/// Front-Page Gazette Debate Rules & Controls Help Sheet opened from the bottom-right `?` icon.
/// Consolidates dial tap controls alongside the complete RuleSet v6 Horseshoe combat, Clash,
/// Authentic Mirror, Flip-Flop, and 50/50 Live Poll rules in one calm scannable reference card.
public struct DebateRulesHelpSheet: View {
  public let rules: RuleSet
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(
    rules: RuleSet = .v6Offline,
    onDismiss: @escaping () -> Void
  ) {
    self.rules = rules
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let isRegular = horizontalSizeClass == .regular

    VStack(spacing: 0) {
      // Clean Gazette sheet header; sole Close action sits pinned at the bottom (`dialog-row`).
      VStack(spacing: 2) {
        Text("HORSESHOE · 50/50 POLL")
          .font(
            isRegular
              ? .system(.caption, design: .serif, weight: .bold) : theme.typography.jewelBadge
          )
          .tracking(0.8)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.74)

        Text("Debate Floor Rules")
          .font(
            isRegular
              ? .system(.title, design: .serif, weight: .bold) : theme.typography.stageTitle
          )
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .accessibilityAddTraits(.isHeader)
      }
      .frame(maxWidth: .infinity)
      .dynamicTypeSize(...DynamicTypeSize.xLarge)
      .padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 10)

      BroadsheetDoubleRule()
        .padding(.horizontal, 18)
        .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          horseshoeTriangleCard(isRegular: isRegular)

          ruleSection(
            icon: "hand.tap.fill",
            title: "HOW TO CAST YOUR BALLOT",
            body:
              "Tap any slice on the dial to preview your speech and see how the shutter will rotate next turn. Tap that highlighted slice a second time to cast your ballot.",
            isRegular: isRegular
          )

          ruleSection(
            icon: "arrow.triangle.2.circlepath",
            title: "3-TIER HORSESHOE COMBAT",
            body:
              "Extremes (Radical & Reactionary) defeat Mainstream (Liberal & Conservative). Mainstream defeats Moderate. Moderate defeats Extremes.",
            isRegular: isRegular
          )

          ruleSection(
            icon: "bolt.fill",
            title: "CLASHES & AUTHENTIC MIRRORS",
            body:
              "Opposite Extremes or opposite Mainstream trigger a Conviction Clash: the candidate with the higher win bonus on their pick carries the floor (ties deadlock at 0%). Picking the exact same slice deadlocks at 0%, unless one side holds stronger alignment for an Authentic Voice (+1%) edge.",
            isRegular: isRegular
          )

          if rules.allowFlipFlop {
            ruleSection(
              icon: "arrow.left.arrow.right",
              title: "BONUSES & SHUTTERED FLIP-FLOPS (-1%)",
              body:
                "Base victories swing the poll by +5%. Matching your Personal Quiz stance (+1%) or Party Line (+1%) stacks up to +7%, while picking the opposite of your personal stance or Party Line trims -1% each. Shuttered slices outside your 3-slice window are still playable as a Flip-Flop (-1% tax) and teleport your wheel there next turn. The colored inlay on the brass rim shows your rival's open 3-slice window.",
              isRegular: isRegular
            )
          }

          ruleSection(
            icon: "chart.bar.fill",
            title: "50/50 LIVE POLL & VICTORY",
            body:
              "Every match opens deadlocked at 50% | 50% across 5 drawn arenas (15 turns). Win instantly by sweeping to 100%, clinching a Mathematical Knockout (lead exceeds all remaining possible swings), or leading when the final bell rings.",
            isRegular: isRegular
          )
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 22)
      }
      .overlay(alignment: .bottom) {
        LinearGradient(
          stops: [
            .init(color: theme.palette.vellumSheet.opacity(0), location: 0.0),
            .init(color: theme.palette.vellumSheet.opacity(0.86), location: 0.72),
            .init(color: theme.palette.vellumSheet, location: 1.0),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(height: 18)
        .allowsHitTesting(false)
      }

      EditorialActionRow(showTopRule: true) {
        Button {
          onDismiss()
        } label: {
          BroadsheetButtonLabel("Close", role: .secondary)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("debateHelp.doneButton")
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 14)
    }
    .frame(maxWidth: .infinity)
    .frame(maxHeight: isRegular ? 640 : 540)
    .gazettePaperSheet(shadowOpacity: 0.16, shadowRadius: 22)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityIdentifier("debateHelp.sheet")
    .accessibilityAction(.escape) {
      onDismiss()
    }
  }

  /// Compact 2-second visual reference for the RuleSet v6 3-tier Horseshoe combat cycle.
  private func horseshoeTriangleCard(isRegular: Bool) -> some View {
    VStack(spacing: isRegular ? 10 : 8) {
      Text("AT A GLANCE · WHO BEATS WHOM")
        .font(
          .system(isRegular ? .caption : .caption2, design: .serif, weight: .bold)
        )
        .tracking(0.8)
        .foregroundStyle(theme.palette.youGoldDeep)
        .lineLimit(1)
        .minimumScaleFactor(0.78)

      tierNode(
        title: "EXTREMES",
        subtitle: "Radical · Reactionary",
        accent: theme.palette.youOxblood,
        isRegular: isRegular
      )

      HStack(spacing: isRegular ? 36 : 20) {
        HStack(spacing: 4) {
          Image(systemName: "arrow.up.right")
            .font((isRegular ? Font.caption : Font.caption2).weight(.bold))
          Text("BEATS")
            .font(.system(isRegular ? .caption2 : .caption2, design: .serif, weight: .bold))
            .tracking(0.5)
        }
        .foregroundStyle(theme.palette.inkSecondary)

        HStack(spacing: 4) {
          Text("BEATS")
            .font(.system(isRegular ? .caption2 : .caption2, design: .serif, weight: .bold))
            .tracking(0.5)
          Image(systemName: "arrow.down.right")
            .font((isRegular ? Font.caption : Font.caption2).weight(.bold))
        }
        .foregroundStyle(theme.palette.inkSecondary)
      }

      HStack(spacing: isRegular ? 10 : 6) {
        tierNode(
          title: "MODERATE",
          subtitle: "Center Anchor",
          accent: theme.palette.partyBrass,
          isRegular: isRegular
        )

        VStack(spacing: 1) {
          Image(systemName: "arrow.left")
            .font((isRegular ? Font.caption : Font.caption2).weight(.bold))
          Text("BEATS")
            .font(.system(.caption2, design: .serif, weight: .bold))
            .tracking(0.4)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
        }
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize()

        tierNode(
          title: "MAINSTREAM",
          subtitle: "Liberal · Conservative",
          accent: theme.palette.oppCobalt,
          isRegular: isRegular
        )
      }
    }
    .padding(isRegular ? 16 : 12)
    .frame(maxWidth: .infinity)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.doubleRule, lineWidth: 1.2)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("debateHelp.horseshoeDiagram")
    .accessibilityLabel(
      "Horseshoe combat triangle: Extremes (Radical and Reactionary) beat Mainstream (Liberal and Conservative). Mainstream beats Moderate. Moderate beats Extremes."
    )
  }

  private func tierNode(
    title: String,
    subtitle: String,
    accent: Color,
    isRegular: Bool
  ) -> some View {
    VStack(spacing: 2) {
      Text(title)
        .font(.system(isRegular ? .subheadline : .caption, design: .serif, weight: .bold))
        .tracking(0.5)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
      Text(subtitle)
        .font(isRegular ? .caption : .caption2)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.74)
    }
    .padding(.horizontal, isRegular ? 14 : 9)
    .padding(.vertical, isRegular ? 8 : 6)
    .frame(maxWidth: .infinity)
    .background(
      theme.palette.vellumSheet,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(alignment: .leading) {
      RoundedRectangle(cornerRadius: 1)
        .fill(accent)
        .frame(width: 3.5)
        .padding(.vertical, 3)
        .padding(.leading, 3)
    }
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.hairline, lineWidth: 1)
    )
  }

  private func ruleSection(
    icon: String,
    title: String,
    body: String,
    isRegular: Bool
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font((isRegular ? Font.subheadline : Font.caption).weight(.bold))
          .foregroundStyle(theme.palette.partyBrass)
        Text(title)
          .font(
            .system(isRegular ? .headline : .subheadline, design: .serif, weight: .bold)
          )
          .tracking(0.5)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(2)
          .minimumScaleFactor(0.84)
      }

      Text(body)
        .font(isRegular ? .system(.body, design: .default) : theme.typography.body)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(isRegular ? 16 : 13)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }
}
