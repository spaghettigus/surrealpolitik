import GameCore
import SwiftUI

/// Unified Light Surreal matte-cream Debate Roadmap sheet.
/// Shows all match topic categories, their prompts (completed struck through, current bold),
/// both `★ YOU 2×` & `★ OPP 2×` bases per category, and exact wheel-step distance from your
/// current anchor so you can plan transitions 2–3 turns ahead.
public struct TopicRoadmapSheet: View {
  public let state: PlayerVisibleMatchState
  public let currentAnchor: Ideology
  public let rules: RuleSet
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    state: PlayerVisibleMatchState,
    currentAnchor: Ideology,
    rules: RuleSet = .v5Offline,
    onDismiss: @escaping () -> Void
  ) {
    self.state = state
    self.currentAnchor = currentAnchor
    self.rules = rules
    self.onDismiss = onDismiss
  }

  private var activeTurnIndex: Int {
    switch state.phase {
    case .awaitingMoves(let turnIndex, _): turnIndex
    case .finished: state.schedule.standardTurnCount
    }
  }

  public var body: some View {
    VStack(spacing: 0) {
      // Single clean dialog header: leading Dismiss control only (dialog-row compliant, no duplicate X!)
      ZStack {
        VStack(spacing: 2) {
          Text("Debate Roadmap")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

          if let target = rules.targetHalfPoints {
            Text(
              "FIRST TO \(HalfPointFormatter.formatScore(target, rules: rules)) · \(rules.standardTurns) TURNS"
            )
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityIdentifier("roadmap.targetSubtitle")
          }
        }
        .padding(.horizontal, 92)

        HStack {
          Button {
            onDismiss()
          } label: {
            BroadsheetButtonLabel("Dismiss", role: .compact)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("roadmap.doneButton")

          Spacer(minLength: 0)
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 10)

      BroadsheetDoubleRule()
        .padding(.horizontal, 18)
        .padding(.bottom, 8)

      ScrollView {
        VStack(spacing: 14) {
          ForEach(Array(state.schedule.blocks.enumerated()), id: \.element.id) { index, block in
            topicCard(blockIndex: index, block: block)
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 24)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(maxHeight: 580)
    .gazettePaperSheet(shadowOpacity: 0.16, shadowRadius: 22)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) {
      onDismiss()
    }
  }

  private func topicCard(blockIndex: Int, block: TopicBlock) -> some View {
    let startTurn = state.schedule.blocks.prefix(blockIndex).reduce(0) { $0 + $1.prompts.count }
    let endTurn = startTurn + block.prompts.count - 1
    let isCurrentBlock = activeTurnIndex >= startTurn && activeTurnIndex <= endTurn
    let isCompletedBlock = activeTurnIndex > endTurn

    let yourBase = state.myBases.base(for: block.category)
    let oppBase = state.opponentBases.base(for: block.category)
    let yourPartyBase = state.myPartyBases?.base(for: block.category)
    let oppPartyBase = state.opponentPartyBases?.base(for: block.category)
    let steps = currentAnchor.circularDistance(to: yourBase)
    let stepWord = steps == 1 ? "1 STEP" : "\(steps) STEPS"

    let statusPillText: String =
      if isCurrentBlock {
        "ACTIVE"
      } else if isCompletedBlock {
        "DONE"
      } else if blockIndex == state.schedule.blocks.count - 1 {
        "FINAL"
      } else {
        "UP NEXT"
      }

    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Text("\(blockIndex + 1). \(block.category.displayName.uppercased())")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)

        Spacer(minLength: 4)

        Text(statusPillText)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.partyBrass)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(
            theme.palette.brassSoft,
            in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          )
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              .stroke(theme.palette.doubleRule, lineWidth: 0.8)
          )
          .accessibilityLabel("\(statusPillText.lowercased()), \(stepWord.lowercased()) from wheel")
      }

      if rules.useDualPartyScoring {
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 6) {
            if yourBase == yourPartyBase {
              HStack(spacing: 0) {
                baseChipText("YOU ★⚑ \(yourBase.shortAbbreviation.uppercased())")
                  .background(theme.palette.youOxblood)
                baseChipText(stackedWinText)
                  .background(theme.palette.partyBrass)
              }
              .clipShape(RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
              .accessibilityElement(children: .combine)
            } else {
              baseChipText(
                "YOU ★ \(yourBase.shortAbbreviation.uppercased()) \(personalWinText)"
              )
              .background(
                theme.palette.youOxblood,
                in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              )

              if let yourPartyBase {
                baseChipText(
                  "PARTY ⚑ \(yourPartyBase.shortAbbreviation.uppercased()) \(partyWinText)"
                )
                .background(
                  theme.palette.partyBrass,
                  in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                )
              }
            }

            Text(dualBaseLabel(prefix: "OPP", personal: oppBase, party: oppPartyBase))
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkOnDark)
              .lineLimit(1)
              .minimumScaleFactor(0.75)
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(
                theme.palette.oppCobalt,
                in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
          }
        }
      } else {
        HStack(spacing: 8) {
          Text("★ YOU 2× \(yourBase.displayName.uppercased())")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
              theme.palette.youOxblood,
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))

          Text("★ OPP 2× \(oppBase.displayName.uppercased())")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
              theme.palette.oppCobalt,
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
        }
      }

      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(block.prompts.enumerated()), id: \.element.id) { qOffset, prompt in
          let turnNumber = startTurn + qOffset
          let isDone = turnNumber < activeTurnIndex
          let isActive = turnNumber == activeTurnIndex

          Text("\(turnNumber + 1). \(prompt.headline)")
            .font(
              isActive
                ? .system(.subheadline, design: .default, weight: .bold)
                : theme.typography.body
            )
            .strikethrough(isDone, color: theme.palette.inkMuted)
            .foregroundStyle(
              isActive
                ? theme.palette.inkPrimary
                : (isDone ? theme.palette.inkMuted : theme.palette.inkSecondary)
            )
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay {
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(
          isCurrentBlock ? theme.palette.youOxblood : theme.palette.hairline,
          lineWidth: isCurrentBlock ? 1.8 : 1
        )
    }
    .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
  }

  private var personalWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
    )
  }

  private var partyWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.partyMatchBonusHalfPoints
    )
  }

  private var stackedWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
        + rules.partyMatchBonusHalfPoints
    )
  }

  private func baseChipText(_ label: String) -> some View {
    Text(label)
      .font(theme.typography.jewelBadge)
      .foregroundStyle(theme.palette.inkOnDark)
      .lineLimit(1)
      .minimumScaleFactor(0.75)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
  }

  private func dualBaseLabel(
    prefix: String,
    personal: Ideology,
    party: Ideology?
  ) -> String {
    guard let party else {
      return "\(prefix) ★ \(personal.shortAbbreviation.uppercased())"
    }
    if personal == party {
      return "\(prefix) ★⚑ \(personal.shortAbbreviation.uppercased()) \(stackedWinText)"
    }
    return
      "\(prefix) ★ \(personal.shortAbbreviation.uppercased()) · ⚑ \(party.shortAbbreviation.uppercased())"
  }
}
