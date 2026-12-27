import GameCore
import SwiftUI

/// Look A ("Broadsheet Extra"): 1920s front-page broadsheet debate stage.
public struct DebateStagePreviewView: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var model: DebateStagePreviewModel

  public init() {
    _model = State(initialValue: DebateStagePreviewModel())
  }

  public var body: some View {
    ZStack {
      NewsprintTokens.Colors.paper
        .ignoresSafeArea()

      VStack(spacing: NewsprintTokens.Spacing.md) {
        mastheadAndPromptBand
        portraitVignetteArena
        ballotDeckAndAction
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
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .sensoryFeedback(.selection, trigger: model.selectionFeedbackCount) { _, _ in
      !reduceMotion
    }
    .sensoryFeedback(.impact(weight: .medium), trigger: model.castFeedbackCount) { _, _ in
      !reduceMotion
    }
  }

  // MARK: - 1. Single Broadsheet Masthead & Prompt Band

  private var mastheadAndPromptBand: some View {
    VStack(spacing: 0) {
      doubleRule(heavyFirst: true)

      HStack(spacing: NewsprintTokens.Spacing.xs) {
        Text("TURN \(model.currentTurn) OF \(model.totalTurns)")
          .font(NewsprintTokens.Typography.editionStamp)
          .tracking(NewsprintTokens.Tracking.tight)
          .foregroundStyle(NewsprintTokens.Colors.accent)
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        Spacer(minLength: NewsprintTokens.Spacing.xs)

        Text("SURREALPOLITIK EXTRA")
          .font(NewsprintTokens.Typography.mastheadStrip)
          .tracking(NewsprintTokens.Tracking.editorial)
          .foregroundStyle(NewsprintTokens.Colors.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.72)

        Spacer(minLength: NewsprintTokens.Spacing.xs)

        Text("YOU \(model.playerScoreText)  \u{00B7}  OPP \(model.opponentScoreText)")
          .font(NewsprintTokens.Typography.scoreInline)
          .monospacedDigit()
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .padding(.vertical, NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs)
      .padding(.horizontal, NewsprintTokens.Spacing.xs)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      VStack(spacing: NewsprintTokens.Spacing.xs) {
        Text(model.prompt.headline)
          .font(NewsprintTokens.Typography.headline)
          .foregroundStyle(NewsprintTokens.Colors.ink)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.85)

        Text(model.prompt.detail)
          .font(NewsprintTokens.Typography.deck)
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.88)
      }
      .padding(.vertical, NewsprintTokens.Spacing.md)
      .padding(.horizontal, NewsprintTokens.Spacing.sm)
      .frame(maxWidth: .infinity)
      .background(NewsprintTokens.Colors.paperElevated)

      doubleRule(heavyFirst: false)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Surrealpolitik Extra. Turn \(model.currentTurn) of \(model.totalTurns). "
        + "Score: You \(model.playerScoreText), Opponent \(model.opponentScoreText). "
        + "\(model.prompt.headline). \(model.prompt.detail)"
    )
  }

  private func doubleRule(heavyFirst: Bool) -> some View {
    VStack(spacing: NewsprintTokens.Layout.doubleRuleGap) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.heavyRule : NewsprintTokens.Border.hairline)
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.hairline : NewsprintTokens.Border.heavyRule)
    }
  }

  // MARK: - 2. Engraved Portrait Vignette Arena

  private var portraitVignetteArena: some View {
    VStack(spacing: NewsprintTokens.Spacing.sm) {
      HStack(alignment: .center, spacing: 0) {
        candidateColumn(
          role: "YOU",
          baseName: model.playerBase.displayName,
          scoreText: "\(model.playerScoreText) pts",
          look: model.playerLook,
          shoutCount: model.playerShoutCount
        )

        centerColumnDivider

        candidateColumn(
          role: "OPP",
          baseName: model.opponentBase.displayName,
          scoreText: "\(model.opponentScoreText) pts",
          look: model.opponentLook,
          shoutCount: 0
        )
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      turnProgressRail
    }
    .padding(.vertical, NewsprintTokens.Spacing.sm)
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func candidateColumn(
    role: String,
    baseName: String,
    scoreText: String,
    look: AvatarLook,
    shoutCount: Int
  ) -> some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      AvatarView(look: look, shoutTriggerCount: shoutCount)
        .frame(maxWidth: 138, maxHeight: 168)

      VStack(spacing: NewsprintTokens.Spacing.xxs) {
        HStack(spacing: NewsprintTokens.Spacing.xs) {
          Text(role)
            .font(NewsprintTokens.Typography.candidateRole)
            .tracking(NewsprintTokens.Tracking.editorial)
            .foregroundStyle(NewsprintTokens.Colors.ink)

          Text(scoreText)
            .font(NewsprintTokens.Typography.scoreBadge)
            .monospacedDigit()
            .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        }
        .lineLimit(1)

        Text(baseName.uppercased())
          .font(NewsprintTokens.Typography.candidateBase)
          .tracking(NewsprintTokens.Tracking.tight)
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, NewsprintTokens.Spacing.xs)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(role), base \(baseName), \(scoreText)")
  }

  private var centerColumnDivider: some View {
    ZStack {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(width: NewsprintTokens.Border.hairline)
        .padding(.vertical, NewsprintTokens.Spacing.sm)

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
        .accessibilityLabel("Versus")
    }
    .frame(width: NewsprintTokens.Layout.vsMedallionSize)
  }

  private var turnProgressRail: some View {
    HStack(spacing: NewsprintTokens.Spacing.sm) {
      ForEach(1...model.totalTurns, id: \.self) { step in
        let isCompletedOrCurrent = step <= model.currentTurn
        let isCurrent = step == model.currentTurn
        Circle()
          .fill(
            isCurrent
              ? NewsprintTokens.Colors.accent
              : (isCompletedOrCurrent
                ? NewsprintTokens.Colors.ink
                : NewsprintTokens.Colors.paperElevated)
          )
          .overlay {
            Circle()
              .stroke(
                isCurrent ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.rule,
                lineWidth: NewsprintTokens.Border.hairline
              )
          }
          .frame(
            width: NewsprintTokens.Layout.turnDotSize,
            height: NewsprintTokens.Layout.turnDotSize
          )
      }
    }
    .padding(.top, NewsprintTokens.Spacing.xxs)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Debate progress, \(model.currentTurn) of \(model.totalTurns) turns")
  }

  // MARK: - 3. Staggered 3+2 Engraved Ballot Deck & Confirm Action

  private var ballotDeckAndAction: some View {
    VStack(spacing: NewsprintTokens.Spacing.sm) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      VStack(spacing: NewsprintTokens.Spacing.sm) {
        HStack(spacing: NewsprintTokens.Spacing.sm) {
          ForEach(model.topRowIdeologies, id: \.self) { ideology in
            ballotCard(for: ideology)
          }
        }

        HStack(spacing: NewsprintTokens.Spacing.sm) {
          ForEach(model.bottomRowIdeologies, id: \.self) { ideology in
            ballotCard(for: ideology)
          }
        }
        .padding(.horizontal, NewsprintTokens.Layout.ballotSecondRowInset)
      }
      .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.selectedIdeology)

      HStack {
        Spacer(minLength: 0)
        castBallotButton
      }
      .padding(.top, NewsprintTokens.Spacing.xs)
    }
  }

  private func ballotCard(for ideology: Ideology) -> some View {
    let isSelected = model.selectedIdeology == ideology
    let badge = model.payoffBadge(for: ideology)

    return Button {
      model.select(ideology)
    } label: {
      VStack(spacing: NewsprintTokens.Spacing.xs) {
        Text(ideology.displayName)
          .font(NewsprintTokens.Typography.ballotTitle)
          .foregroundStyle(isSelected ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.85)

        Text(badge)
          .font(NewsprintTokens.Typography.payoffBadge)
          .monospacedDigit()
          .foregroundStyle(
            isSelected ? NewsprintTokens.Colors.inkOnDark : NewsprintTokens.Colors.inkSecondary
          )
          .padding(.horizontal, NewsprintTokens.Spacing.sm)
          .padding(.vertical, NewsprintTokens.Spacing.xxs)
          .background(
            isSelected ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.paperInset,
            in: RoundedRectangle(cornerRadius: NewsprintTokens.Radius.stamp)
          )
      }
      .frame(maxWidth: .infinity, minHeight: NewsprintTokens.Layout.ballotCardMinHeight)
      .padding(.horizontal, NewsprintTokens.Spacing.xs)
      .padding(.vertical, NewsprintTokens.Spacing.sm)
      .background(
        isSelected ? NewsprintTokens.Colors.accentSurface : NewsprintTokens.Colors.paperElevated
      )
      .overlay {
        Rectangle()
          .stroke(
            isSelected ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.rule,
            lineWidth: isSelected ? NewsprintTokens.Border.rule : NewsprintTokens.Border.hairline
          )
      }
      .overlay(alignment: .topTrailing) {
        if isSelected {
          Circle()
            .fill(NewsprintTokens.Colors.accent)
            .frame(
              width: NewsprintTokens.Layout.cornerMarkSize,
              height: NewsprintTokens.Layout.cornerMarkSize
            )
            .padding(NewsprintTokens.Spacing.xs)
        }
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(ideology.displayName) ballot, \(badge) win payoff")
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
  }

  private var castBallotButton: some View {
    Button {
      model.castBallot()
    } label: {
      Text("CAST BALLOT")
        .font(NewsprintTokens.Typography.stampAction)
        .tracking(NewsprintTokens.Tracking.stamp)
        .foregroundStyle(NewsprintTokens.Colors.inkOnDark)
        .lineLimit(1)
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
    .accessibilityLabel("Cast \(model.selectedIdeology.displayName) ballot")
  }
}
