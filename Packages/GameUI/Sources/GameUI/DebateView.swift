import GameCore
import SwiftUI

/// Look A ("Broadsheet Extra") live debate stage with interactive 5-node ideology compass.
public struct DebateView: View {
  public let model: MatchFlowModel

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(model: MatchFlowModel) {
    self.model = model
  }

  public var body: some View {
    GeometryReader { proxy in
      let isCompactHeight = proxy.size.height < 720
      let isRegularWidth = horizontalSizeClass == .regular
      let horizontalPadding: CGFloat = isCompactHeight ? 10 : NewsprintTokens.Spacing.md
      let verticalPadding: CGFloat =
        isCompactHeight ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.sm
      let sectionSpacing: CGFloat =
        if isCompactHeight {
          NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs
        } else if isRegularWidth {
          NewsprintTokens.Spacing.lg
        } else {
          NewsprintTokens.Spacing.sm
        }

      ZStack {
        NewsprintTokens.Colors.paper
          .ignoresSafeArea()

        VStack(spacing: sectionSpacing) {
          mastheadAndPromptBand(compact: isCompactHeight)
          portraitArena(compact: isCompactHeight, regularWidth: isRegularWidth)
          compassSection(compact: isCompactHeight, regularWidth: isRegularWidth)
          actionRow(compact: isCompactHeight)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .frame(
          maxWidth: isRegularWidth ? NewsprintTokens.Layout.regularMaxWidth : .infinity,
          maxHeight: isRegularWidth ? 900 : .infinity
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .sensoryFeedback(.impact(weight: .medium), trigger: model.ballotCastHapticCount) { _, _ in
      !reduceMotion
    }
  }

  // MARK: - 1. Single Broadsheet Masthead & Prompt Band

  private func mastheadAndPromptBand(compact: Bool) -> some View {
    let stripPadding = compact ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.xs + 2
    let promptPadding = compact ? NewsprintTokens.Spacing.xs + 2 : NewsprintTokens.Spacing.sm

    return VStack(spacing: 0) {
      doubleRule(heavyFirst: true)

      Text("SURREALPOLITIK EXTRA")
        .font(NewsprintTokens.Typography.mastheadStrip)
        .tracking(NewsprintTokens.Tracking.editorial)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity)
        .padding(.vertical, stripPadding)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      HStack(spacing: NewsprintTokens.Spacing.xs) {
        Text(model.turnLabel)
          .font(NewsprintTokens.Typography.editionStamp)
          .tracking(NewsprintTokens.Tracking.tight)
          .foregroundStyle(NewsprintTokens.Colors.accent)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
          .accessibilityIdentifier("debate.turnLabel")

        Spacer(minLength: NewsprintTokens.Spacing.xs)

        Text("YOU \(model.playerScoreText)  \u{00B7}  OPP \(model.opponentScoreText)")
          .font(NewsprintTokens.Typography.scoreInline)
          .monospacedDigit()
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
          .accessibilityIdentifier("debate.scoreLabel")
      }
      .padding(.vertical, stripPadding)
      .padding(.horizontal, NewsprintTokens.Spacing.xs)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      VStack(spacing: compact ? NewsprintTokens.Spacing.xxs : NewsprintTokens.Spacing.xs) {
        Text(model.currentPrompt.headline)
          .font(NewsprintTokens.Typography.headline)
          .foregroundStyle(NewsprintTokens.Colors.ink)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .accessibilityIdentifier("debate.promptHeadline")

        Text(model.currentPrompt.detail)
          .font(NewsprintTokens.Typography.deck)
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.84)
      }
      .padding(.vertical, promptPadding)
      .padding(.horizontal, NewsprintTokens.Spacing.sm)
      .frame(maxWidth: .infinity)
      .background(NewsprintTokens.Colors.paperElevated)

      doubleRule(heavyFirst: false)
    }
    .accessibilityElement(children: .contain)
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

  // MARK: - 2. Portrait Arena & Progress Rail

  private func portraitArena(compact: Bool, regularWidth: Bool) -> some View {
    let portraitSize: CGSize =
      if compact {
        CGSize(width: 94, height: 104)
      } else if regularWidth {
        CGSize(width: 168, height: 184)
      } else {
        CGSize(width: 122, height: 134)
      }

    return VStack(spacing: compact ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.sm) {
      HStack(alignment: .center, spacing: 0) {
        candidateColumn(
          role: "YOU",
          base: model.chosenBase,
          look: model.playerLook,
          shoutCount: model.playerShoutCount,
          revealedMove: model.lastResolution?.yourMove,
          revealedDelta: model.lastResolution?.yourDeltaHalfPoints,
          portraitSize: portraitSize
        )

        centerColumnDivider

        candidateColumn(
          role: "OPP",
          base: model.opponentBase,
          look: model.opponentLook,
          shoutCount: model.opponentShoutCount,
          revealedMove: model.lastResolution?.opponentMove,
          revealedDelta: model.lastResolution?.opponentDeltaHalfPoints,
          portraitSize: portraitSize
        )
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity)

      turnProgressRail
    }
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func candidateColumn(
    role: String,
    base: Ideology,
    look: CandidateLook,
    shoutCount: Int,
    revealedMove: Ideology?,
    revealedDelta: Int?,
    portraitSize: CGSize
  ) -> some View {
    return VStack(spacing: NewsprintTokens.Spacing.xxs) {
      AvatarView(look: look, shoutTriggerCount: shoutCount)
        .frame(maxWidth: portraitSize.width, maxHeight: portraitSize.height)

      Text(role)
        .font(NewsprintTokens.Typography.candidateRole)
        .tracking(NewsprintTokens.Tracking.editorial)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)

      Text(base.displayName.uppercased())
        .font(NewsprintTokens.Typography.candidateBase)
        .tracking(NewsprintTokens.Tracking.tight)
        .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        .lineLimit(1)

      revealBadgeSlot(
        move: revealedMove,
        deltaHalfPoints: revealedDelta
      )
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      candidateAccessibilityLabel(
        role: role,
        base: base,
        move: revealedMove,
        deltaHalfPoints: revealedDelta
      )
    )
  }

  private func revealBadgeSlot(
    move: Ideology?,
    deltaHalfPoints: Int?
  ) -> some View {
    let isVisible = model.isRevealingTurn && deltaHalfPoints != nil
    let moveName = move?.displayName.uppercased() ?? "MISSED"
    let deltaText = HalfPointFormatter.formatDelta(deltaHalfPoints ?? 0)
    let scored = (deltaHalfPoints ?? 0) > 0
    let inkColor =
      move.map { NewsprintTokens.Colors.ideologyInk(for: $0) }
      ?? NewsprintTokens.Colors.ink

    return ZStack {
      Text("\(moveName) \(deltaText)")
        .font(NewsprintTokens.Typography.payoffBadge)
        .monospacedDigit()
        .foregroundStyle(scored ? NewsprintTokens.Colors.inkOnDark : NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs)
        .padding(.vertical, NewsprintTokens.Spacing.xxs)
        .background(
          scored ? inkColor : NewsprintTokens.Colors.paperInset,
          in: RoundedRectangle(cornerRadius: NewsprintTokens.Radius.stamp)
        )
        .overlay {
          RoundedRectangle(cornerRadius: NewsprintTokens.Radius.stamp)
            .stroke(inkColor, lineWidth: NewsprintTokens.Border.hairline)
        }
        .opacity(isVisible ? 1 : 0)
        .accessibilityHidden(!isVisible)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 28)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.isRevealingTurn)
  }

  private func candidateAccessibilityLabel(
    role: String,
    base: Ideology,
    move: Ideology?,
    deltaHalfPoints: Int?
  ) -> String {
    guard model.isRevealingTurn, let deltaHalfPoints else {
      return "\(role), base \(base.displayName)"
    }
    let moveName = move?.displayName ?? "Missed"
    let deltaText = HalfPointFormatter.formatDelta(deltaHalfPoints)
    return "\(role), base \(base.displayName), played \(moveName) for \(deltaText)"
  }

  private var centerColumnDivider: some View {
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
        .overlay {
          Circle()
            .inset(by: NewsprintTokens.Spacing.xxs)
            .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
        }
        .accessibilityHidden(true)
    }
    .frame(width: NewsprintTokens.Layout.vsMedallionSize)
  }

  private var turnProgressRail: some View {
    let total = max(1, model.totalStandardTurns)
    let activeZeroBasedIndex: Int =
      if let resolution = model.lastResolution {
        resolution.turnIndex
      } else {
        model.completedTurnCount
      }

    return HStack(spacing: NewsprintTokens.Spacing.sm) {
      ForEach(0..<total, id: \.self) { index in
        let isCompleted = index < activeZeroBasedIndex
        let isActive = index == activeZeroBasedIndex
        Circle()
          .fill(
            isActive
              ? NewsprintTokens.Colors.accent
              : (isCompleted
                ? NewsprintTokens.Colors.ink
                : NewsprintTokens.Colors.paperElevated)
          )
          .overlay {
            Circle()
              .stroke(
                isActive ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.rule,
                lineWidth: NewsprintTokens.Border.hairline
              )
          }
          .frame(
            width: NewsprintTokens.Layout.turnDotSize,
            height: NewsprintTokens.Layout.turnDotSize
          )
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Debate progress, \(model.turnLabel)")
  }

  // MARK: - 3. Interactive 5-Node Horseshoe Compass & Inline Reveal Readout

  private func compassSection(compact: Bool, regularWidth: Bool) -> some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      IdeologyCompassView(
        selected: model.selectedIdeology,
        playerBase: model.chosenBase,
        rules: model.rules,
        isEnabled: !model.isRevealingTurn,
        compact: compact,
        regular: regularWidth,
        onSelect: { model.selectIdeology($0) }
      )
      .overlay(alignment: .bottom) {
        if let errorMessage = model.errorMessage {
          Text(errorMessage)
            .font(NewsprintTokens.Typography.compassReadout)
            .foregroundStyle(NewsprintTokens.Colors.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, NewsprintTokens.Spacing.xs)
            .background(NewsprintTokens.Colors.paper)
            .accessibilityIdentifier("debate.errorMessage")
        } else if model.isRevealingTurn, let revealHeadline = model.revealHeadline {
          Text(revealHeadline)
            .font(NewsprintTokens.Typography.compassReadout)
            .tracking(NewsprintTokens.Tracking.editorial)
            .foregroundStyle(NewsprintTokens.Colors.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, NewsprintTokens.Spacing.xs)
            .background(NewsprintTokens.Colors.paper)
            .accessibilityIdentifier("debate.revealHeadline")
        }
      }
    }
  }

  // MARK: - 4. Trailing Primary Action Row

  private func actionRow(compact: Bool) -> some View {
    let verticalPad = compact ? NewsprintTokens.Spacing.sm + 2 : NewsprintTokens.Spacing.md

    return VStack(spacing: compact ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.sm) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      HStack {
        Spacer(minLength: 0)
        primaryActionButton(verticalPadding: verticalPad)
      }
    }
  }

  private func primaryActionButton(verticalPadding: CGFloat) -> some View {
    let title = model.isRevealingTurn ? model.advanceButtonTitle : "CAST BALLOT"
    let accessibilityLabel =
      model.isRevealingTurn
      ? model.advanceButtonTitle
      : "Cast \(model.selectedIdeology.displayName) ballot"

    return Button {
      if model.isRevealingTurn {
        model.advanceAfterReveal()
      } else {
        model.castBallot()
      }
    } label: {
      Text(title)
        .font(NewsprintTokens.Typography.stampAction)
        .tracking(NewsprintTokens.Tracking.stamp)
        .foregroundStyle(NewsprintTokens.Colors.inkOnDark)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, NewsprintTokens.Spacing.lg)
        .padding(.vertical, verticalPadding)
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
    .accessibilityIdentifier("debate.primaryAction")
    .accessibilityLabel(accessibilityLabel)
  }
}
