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
  public let rivalWheelInk: Color?
  public let rivalChromeFill: Color?
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    state: PlayerVisibleMatchState,
    currentAnchor: Ideology,
    rules: RuleSet = .v6Offline,
    rivalWheelInk: Color? = nil,
    rivalChromeFill: Color? = nil,
    onDismiss: @escaping () -> Void
  ) {
    self.state = state
    self.currentAnchor = currentAnchor
    self.rules = rules
    self.rivalWheelInk = rivalWheelInk
    self.rivalChromeFill = rivalChromeFill
    self.onDismiss = onDismiss
  }

  private var resolvedRivalWheelInk: Color {
    rivalWheelInk ?? theme.pinwheel.jewelOppFill
  }

  private var resolvedRivalChromeFill: Color {
    rivalChromeFill ?? theme.palette.oppCobalt
  }

  private var activeTurnIndex: Int {
    switch state.phase {
    case .awaitingMoves(let turnIndex, _): turnIndex
    case .finished: state.schedule.standardTurnCount
    }
  }

  public var body: some View {
    VStack(spacing: 0) {
      // Clean Gazette sheet header; sole Close action sits pinned at the bottom (`dialog-row`).
      VStack(spacing: 2) {
        if rules.usePollTugOfWar {
          Text("50/50 POLL · \(rules.standardTurns) TURNS")
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityIdentifier("roadmap.targetSubtitle")
        } else if let target = rules.targetHalfPoints {
          Text(
            "FIRST TO \(HalfPointFormatter.formatScore(target, rules: rules)) · \(rules.standardTurns) TURNS"
          )
          .font(theme.typography.jewelBadge)
          .tracking(0.6)
          .monospacedDigit()
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .accessibilityIdentifier("roadmap.targetSubtitle")
        }

        Text("Debate Roadmap")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .accessibilityAddTraits(.isHeader)
      }
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 18)
      .padding(.top, 16)
      .padding(.bottom, 10)

      BroadsheetDoubleRule()
        .padding(.horizontal, 18)
        .padding(.bottom, 8)

      if rules.useHorseshoeRules {
        horseshoeKeyStrip
          .padding(.horizontal, 18)
          .padding(.bottom, 8)
      }

      ScrollView {
        VStack(spacing: 14) {
          ForEach(Array(state.schedule.blocks.enumerated()), id: \.element.id) { index, block in
            topicCard(blockIndex: index, block: block)
          }
        }
        .padding(.horizontal, 16)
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
        .accessibilityIdentifier("roadmap.doneButton")
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 14)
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

      if rules.useHorseshoeRules {
        horseshoeMetricsStrip(
          yourBase: yourBase,
          yourPartyBase: yourPartyBase,
          oppBase: oppBase,
          oppPartyBase: oppPartyBase
        )
      } else if rules.useDualPartyScoring {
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

  private var horseshoeKeyStrip: some View {
    HStack(spacing: 8) {
      HStack(spacing: 4) {
        RoundedRectangle(cornerRadius: 1.5)
          .fill(theme.palette.inkPrimary)
          .overlay(
            RoundedRectangle(cornerRadius: 1.5)
              .stroke(theme.palette.inkPrimary.opacity(0.45), lineWidth: 0.85)
          )
          .frame(width: 8, height: 8)
        Text("YOU")
          .foregroundStyle(theme.palette.inkPrimary)
      }
      Text("|")
        .foregroundStyle(theme.palette.inkMuted)
      HStack(spacing: 4) {
        RoundedRectangle(cornerRadius: 1.5)
          .fill(resolvedRivalChromeFill)
          .overlay(
            RoundedRectangle(cornerRadius: 1.5)
              .stroke(theme.palette.inkPrimary.opacity(0.45), lineWidth: 0.85)
          )
          .frame(width: 8, height: 8)
        Text("RIVAL")
          .foregroundStyle(theme.palette.inkPrimary)
      }
      Spacer(minLength: 4)
      Text("BASE +5 · PERSONAL ±1 · PARTY ±1 · FLIP -1")
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.68)
    }
    .font(theme.typography.jewelBadge)
    .padding(.horizontal, 10)
    .padding(.vertical, 5)
    .background(
      theme.palette.vellumSheet,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Legend: You versus Rival arena win swings per ideology. Base plus 5, Personal plus or minus 1, Party plus or minus 1, shuttered Flip-Flop minus 1."
    )
    .accessibilityIdentifier("roadmap.horseshoeLegend")
  }

  private func horseshoeMetricsStrip(
    yourBase: Ideology,
    yourPartyBase: Ideology?,
    oppBase: Ideology,
    oppPartyBase: Ideology?
  ) -> some View {
    let ordered: [Ideology] = [.radical, .liberal, .moderate, .conservative, .reactionary]
    return HStack(spacing: 4) {
      ForEach(ordered, id: \.self) { ideology in
        let yourPts = Scoring.halfPointsForWin(
          pick: ideology,
          base: yourBase,
          partyBase: yourPartyBase,
          isFlipFlop: false,
          rules: rules
        )
        let oppPts = Scoring.halfPointsForWin(
          pick: ideology,
          base: oppBase,
          partyBase: oppPartyBase,
          isFlipFlop: false,
          rules: rules
        )
        let yourCompact = HalfPointFormatter.formatCompactWin(yourPts)
        let oppCompact = HalfPointFormatter.formatCompactWin(oppPts)
        let fill = theme.pinwheel.wedgeFill(for: ideology, isSelected: false)

        VStack(spacing: 2) {
          Text(ideology.shortAbbreviation.uppercased())
            .font(.system(.caption2, design: .serif, weight: .bold))
            .foregroundStyle(theme.pinwheel.activeTitleInk)
            .lineLimit(1)
            .minimumScaleFactor(0.74)

          HStack(spacing: 3) {
            Text(yourCompact)
              .foregroundStyle(theme.pinwheel.activeTitleInk)
              .frame(minWidth: 16, alignment: .trailing)
            Text("|")
              .foregroundStyle(theme.pinwheel.activeTitleInk.opacity(0.45))
            Text(oppCompact)
              .foregroundStyle(resolvedRivalWheelInk)
              .frame(minWidth: 16, alignment: .leading)
          }
          .font(.system(.caption2, design: .default, weight: .heavy))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.68)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
        .background(
          fill,
          in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        )
        .overlay(
          RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            .stroke(theme.palette.inkPrimary.opacity(0.24), lineWidth: 0.9)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ideology.displayName): You \(yourCompact), Rival \(oppCompact)")
      }
    }
    .accessibilityIdentifier("roadmap.horseshoeMetrics")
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
