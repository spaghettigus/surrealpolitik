import GameCore
import SwiftUI

/// Look A ("Broadsheet Extra") post-match results edition.
/// Header, candidate summary, and bottom action row stay fixed while only the turn ledger scrolls.
public struct MatchResultView: View {
  public let model: MatchFlowModel

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(model: MatchFlowModel) {
    self.model = model
  }

  public var body: some View {
    ZStack {
      NewsprintTokens.Colors.paper
        .ignoresSafeArea()

      VStack(spacing: NewsprintTokens.Spacing.md) {
        if horizontalSizeClass == .regular {
          Spacer(minLength: 0)
        }
        editionBanner
        candidateSummaryCard
        turnLedgerTable
        if horizontalSizeClass == .regular {
          Spacer(minLength: 0)
            .frame(height: NewsprintTokens.Spacing.lg)
        } else {
          Spacer(minLength: 0)
        }
        actionRow
        if horizontalSizeClass == .regular {
          Spacer(minLength: 0)
        }
      }
      .padding(.horizontal, NewsprintTokens.Spacing.md)
      .padding(.vertical, NewsprintTokens.Spacing.sm)
      .frame(
        maxWidth: horizontalSizeClass == .regular
          ? NewsprintTokens.Layout.regularMaxWidth
          : .infinity,
        maxHeight: .infinity
      )
    }
  }

  // MARK: - 1. Single Broadsheet Results Banner

  private var editionBanner: some View {
    VStack(spacing: 0) {
      doubleRule(heavyFirst: true)

      Text("ELECTION EXTRA")
        .font(NewsprintTokens.Typography.mastheadStrip)
        .tracking(NewsprintTokens.Tracking.editorial)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity)
        .padding(.vertical, NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      VStack(spacing: NewsprintTokens.Spacing.xs) {
        Text(model.outcomeTitle)
          .font(NewsprintTokens.Typography.headline)
          .tracking(NewsprintTokens.Tracking.editorial)
          .foregroundStyle(outcomeAccentColor)
          .lineLimit(1)
          .minimumScaleFactor(0.85)
          .accessibilityIdentifier("result.outcomeTitle")

        Text(model.outcomeSubtitle)
          .font(NewsprintTokens.Typography.deck)
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.85)
      }
      .padding(.vertical, NewsprintTokens.Spacing.sm)
      .padding(.horizontal, NewsprintTokens.Spacing.sm)
      .frame(maxWidth: .infinity)
      .background(NewsprintTokens.Colors.paperElevated)

      doubleRule(heavyFirst: false)
    }
    .accessibilityElement(children: .contain)
  }

  private var outcomeAccentColor: Color {
    switch model.outcomeTitle {
    case "VICTORY":
      NewsprintTokens.Colors.accent
    default:
      NewsprintTokens.Colors.ink
    }
  }

  private func doubleRule(heavyFirst: Bool) -> some View {
    VStack(spacing: NewsprintTokens.Layout.doubleRuleGap) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.heavyRule : NewsprintTokens.Border.hairline
        )
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.hairline : NewsprintTokens.Border.heavyRule
        )
    }
  }

  // MARK: - 2. Side-by-Side Candidate Result Card

  private var candidateSummaryCard: some View {
    HStack(alignment: .center, spacing: 0) {
      candidateScoreColumn(
        role: "YOU",
        base: model.chosenBase,
        scoreText: model.playerScoreText,
        look: model.playerLook
      )

      centerDivider

      candidateScoreColumn(
        role: "OPP",
        base: model.opponentBase,
        scoreText: model.opponentScoreText,
        look: model.opponentLook
      )
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, NewsprintTokens.Spacing.sm)
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .background(NewsprintTokens.Colors.paperElevated)
    .overlay {
      Rectangle()
        .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
    }
  }

  private func candidateScoreColumn(
    role: String,
    base: Ideology,
    scoreText: String,
    look: CandidateLook
  ) -> some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      AvatarView(look: look)
        .frame(maxWidth: 78, maxHeight: 92)

      Text("\(role) \u{00B7} \(base.displayName.uppercased())")
        .font(NewsprintTokens.Typography.candidateBase)
        .tracking(NewsprintTokens.Tracking.tight)
        .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)

      Text(scoreText)
        .font(NewsprintTokens.Typography.headline)
        .monospacedDigit()
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(role), \(base.displayName) base, final score \(scoreText)")
  }

  private var centerDivider: some View {
    ZStack {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(width: NewsprintTokens.Border.hairline)
        .padding(.vertical, NewsprintTokens.Spacing.xs)

      Text("VS")
        .font(NewsprintTokens.Typography.medallion)
        .tracking(NewsprintTokens.Tracking.tight)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .frame(
          width: NewsprintTokens.Layout.vsMedallionSize,
          height: NewsprintTokens.Layout.vsMedallionSize
        )
        .background(NewsprintTokens.Colors.paperElevated, in: Circle())
        .overlay {
          Circle()
            .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
        }
        .accessibilityHidden(true)
    }
    .frame(width: NewsprintTokens.Layout.vsMedallionSize)
  }

  // MARK: - 3. Turn Ledger

  private var turnLedgerTable: some View {
    let history = model.visibleState?.history ?? []

    return VStack(spacing: 0) {
      HStack(spacing: NewsprintTokens.Spacing.xs) {
        Text("TURN")
          .lineLimit(1)
          .frame(width: 52, alignment: .leading)
        Text("YOU")
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text("OPP")
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .font(NewsprintTokens.Typography.smallCapsLabel)
      .tracking(NewsprintTokens.Tracking.tight)
      .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
      .padding(.horizontal, NewsprintTokens.Spacing.sm)
      .padding(.vertical, NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs)
      .background(NewsprintTokens.Colors.paperInset)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      ViewThatFits(in: .vertical) {
        turnLedgerRows(history: history)
        ScrollView {
          turnLedgerRows(history: history)
        }
      }
      .background(NewsprintTokens.Colors.paperElevated)
    }
    .overlay {
      Rectangle()
        .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
    }
  }

  private func turnLedgerRows(history: [VisibleTurnResolution]) -> some View {
    VStack(spacing: 0) {
      ForEach(Array(history.enumerated()), id: \.offset) { index, resolution in
        turnLedgerRow(for: resolution)
        if index < history.count - 1 {
          Rectangle()
            .fill(NewsprintTokens.Colors.rule)
            .frame(height: NewsprintTokens.Border.hairline)
        }
      }
    }
  }

  private func turnLedgerRow(for resolution: VisibleTurnResolution) -> some View {
    let tag = turnTag(for: resolution)
    let playerPick = resolution.yourMove?.displayName ?? "Missed"
    let opponentPick = resolution.opponentMove?.displayName ?? "Missed"
    let playerDelta = HalfPointFormatter.formatDelta(resolution.yourDeltaHalfPoints)
    let opponentDelta = HalfPointFormatter.formatDelta(resolution.opponentDeltaHalfPoints)

    return HStack(spacing: NewsprintTokens.Spacing.xs) {
      Text(tag)
        .font(NewsprintTokens.Typography.editionStamp)
        .monospacedDigit()
        .foregroundStyle(
          resolution.isSuddenDeath
            ? NewsprintTokens.Colors.accent
            : NewsprintTokens.Colors.inkSecondary
        )
        .lineLimit(1)
        .frame(width: 52, alignment: .leading)

      Text("\(playerPick) (\(playerDelta))")
        .font(NewsprintTokens.Typography.scoreInline)
        .monospacedDigit()
        .foregroundStyle(
          resolution.yourDeltaHalfPoints > 0
            ? NewsprintTokens.Colors.accent
            : NewsprintTokens.Colors.ink
        )
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)

      Text("\(opponentPick) (\(opponentDelta))")
        .font(NewsprintTokens.Typography.scoreInline)
        .monospacedDigit()
        .foregroundStyle(
          resolution.opponentDeltaHalfPoints > 0
            ? NewsprintTokens.Colors.ink
            : NewsprintTokens.Colors.inkSecondary
        )
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, NewsprintTokens.Spacing.sm)
    .padding(.vertical, NewsprintTokens.Spacing.sm)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "\(tag). You played \(playerPick) for \(playerDelta). "
        + "Opponent played \(opponentPick) for \(opponentDelta)."
    )
  }

  private func turnTag(for resolution: VisibleTurnResolution) -> String {
    if resolution.isSuddenDeath {
      let suddenDeathIndex = resolution.turnIndex - model.totalStandardTurns + 1
      return "SD\(suddenDeathIndex)"
    }
    return "T\(resolution.turnIndex + 1)"
  }

  // MARK: - 4. Two-Slot Bottom Action Row

  private var actionRow: some View {
    VStack(spacing: NewsprintTokens.Spacing.sm) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      HStack(spacing: NewsprintTokens.Spacing.sm) {
        changeBaseButton
        Spacer(minLength: NewsprintTokens.Spacing.xs)
        playAgainButton
      }
    }
  }

  private var changeBaseButton: some View {
    Button {
      model.returnToBaseSelection()
    } label: {
      Text("CHANGE BASE")
        .font(NewsprintTokens.Typography.stampAction)
        .tracking(NewsprintTokens.Tracking.tight)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .padding(.horizontal, NewsprintTokens.Spacing.md)
        .padding(.vertical, NewsprintTokens.Spacing.md)
        .background(NewsprintTokens.Colors.paperElevated)
        .overlay {
          Rectangle()
            .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.rule)
        }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("result.changeBase")
    .accessibilityLabel("Change base and start a new setup")
  }

  private var playAgainButton: some View {
    Button {
      model.playAgain()
    } label: {
      Text("PLAY AGAIN")
        .font(NewsprintTokens.Typography.stampAction)
        .tracking(NewsprintTokens.Tracking.stamp)
        .foregroundStyle(NewsprintTokens.Colors.inkOnDark)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .padding(.horizontal, NewsprintTokens.Spacing.lg)
        .padding(.vertical, NewsprintTokens.Spacing.md)
        .background(NewsprintTokens.Colors.ink)
        .overlay {
          Rectangle()
            .inset(by: NewsprintTokens.Spacing.xxs)
            .stroke(
              NewsprintTokens.Colors.stampInnerRule,
              lineWidth: NewsprintTokens.Border.hairline
            )
        }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("result.playAgain")
    .accessibilityLabel("Play again with \(model.chosenBase.displayName) base")
  }
}
