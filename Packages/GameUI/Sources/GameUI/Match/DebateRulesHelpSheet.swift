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
      // Single clean dialog header: leading Dismiss control + non-overlapping title stack (dialog-row compliant)
      HStack(alignment: .center, spacing: 12) {
        Button {
          onDismiss()
        } label: {
          BroadsheetButtonLabel("Dismiss", role: .compact)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("debateHelp.doneButton")

        VStack(alignment: .leading, spacing: 2) {
          Text("Debate Floor Rules")
            .font(
              isRegular
                ? .system(.title, design: .serif, weight: .bold) : theme.typography.stageTitle
            )
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Text("HORSESHOE · 50/50 POLL")
            .font(
              isRegular
                ? .system(.caption, design: .serif, weight: .bold) : theme.typography.jewelBadge
            )
            .tracking(0.4)
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.74)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .dynamicTypeSize(...DynamicTypeSize.xLarge)
      .padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 10)

      BroadsheetDoubleRule()
        .padding(.horizontal, 18)
        .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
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
        .padding(.bottom, 24)
      }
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
