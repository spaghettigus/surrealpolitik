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
    rules: RuleSet = .v4Offline,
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
              "FIRST TO \(HalfPointFormatter.formatScore(target)) · \(rules.standardTurns) TURNS"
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
            Text("Dismiss")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.lockedStone.opacity(0.65), in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("roadmap.doneButton")

          Spacer(minLength: 0)
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 12)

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
    .editorialPaperSheet(shadowOpacity: 0.16, shadowRadius: 22)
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
          .foregroundStyle(theme.palette.youGoldDeep)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(theme.palette.brassSoft, in: Capsule())
          .accessibilityLabel("\(statusPillText.lowercased()), \(stepWord.lowercased()) from wheel")
      }

      HStack(spacing: 8) {
        Text("★ YOU 2× \(yourBase.displayName.uppercased())")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(theme.palette.youGold, in: Capsule())

        Text("★ OPP 2× \(oppBase.displayName.uppercased())")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(theme.palette.oppCobalt, in: Capsule())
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
      in: RoundedRectangle(cornerRadius: theme.metrics.cardCornerRadius)
    )
    .overlay {
      RoundedRectangle(cornerRadius: theme.metrics.cardCornerRadius)
        .stroke(
          isCurrentBlock ? theme.palette.youGold : theme.palette.hairline,
          lineWidth: isCurrentBlock ? 2 : 1
        )
    }
    .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
  }
}
