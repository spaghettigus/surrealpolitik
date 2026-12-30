import GameCore
import SwiftUI

/// Light Surreal Theater Alignment Quiz — answers 15 surreal 1920s dilemmas (3 per topic)
/// across all 5 ideologies to calibrate the player's per-category 2× bases through `GameCore`.
public struct AlignmentQuizView: View {
  public let model: MatchFlowModel
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(model: MatchFlowModel, isActive: Bool = true) {
    self.model = model
    self.isActive = isActive
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w
      let activeStageLook = model.playerStageLook

      ZStack(alignment: .top) {
        TheaterStageBackdrop(
          route: .quiz,
          showBoardFloor: false,
          dimmed: false,
          spotlightSide: .centerSolo,
          stageLook: activeStageLook,
          isActive: isActive
        )

        VStack(spacing: 0) {
          topQuizHeader(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, isCompactSE ? 4 : 8)

          // Stage viewport above the quiz sheet: full-body candidate stands cleanly on the floor!
          GeometryReader { stageProxy in
            let stageH = stageProxy.size.height
            let avatarH = min(max(118, stageH - 16), isRegular ? 420 : 190)

            ZStack(alignment: .bottom) {
              StageFloorBand(
                height: isRegular ? 52 : 30,
                horizontalInset: theme.curtainWidth(for: .quiz, containerWidth: w),
                stageThemeId: activeStageLook.resolvedThemeForRendering.id,
                isFootlightsEnabled: activeStageLook.resolvedLightingForRendering.id
                  == StageCatalog.gildedFootlightsId
              )

              AvatarView(
                look: model.playerLook,
                pose: model.playerPose,
                mirrored: true,
                gaze: .pinwheel,
                shoutTriggerCount: model.playerShoutCount,
                isActive: isActive
              )
              .frame(height: avatarH)
              .padding(.bottom, isRegular ? 10 : 2)
            }
            .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
          }
          .frame(maxWidth: .infinity, minHeight: isCompactSE ? 120 : 155, maxHeight: .infinity)

          quizSheet(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
        }
        .frame(width: w, height: h)

        if let errorMessage = model.errorMessage {
          SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, isCompactSE ? 58 : 70)
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
  }

  private func topQuizHeader(isCompactSE: Bool) -> some View {
    let total = max(1, model.quizQuestions.count)
    let current = min(model.quizIndex + 1, total)
    let categories = TopicCategory.allCases
    let activeCategoryIdx =
      model.currentQuizQuestion.flatMap { categories.firstIndex(of: $0.category) } ?? 0
    let backTitle =
      model.quizIndex > 0 ? "BACK · \(current)/\(total)" : "HOME · \(current)/\(total)"

    return HStack(spacing: 10) {
      Button {
        model.previousQuizQuestion()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "chevron.left")
            .font(.caption.weight(.bold))
          Text(backTitle)
            .font(theme.typography.hudPill)
            .monospacedDigit()
        }
        .foregroundStyle(theme.palette.inkPrimary)
        .padding(.horizontal, 12)
        .frame(minHeight: theme.metrics.minTapTarget)
        .editorialFloatingPill()
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("quiz.backButton")
      .accessibilityLabel(
        model.quizIndex > 0
          ? "Previous question, currently \(current) of \(total)"
          : "Return home, question \(current) of \(total)"
      )

      Spacer(minLength: 4)

      // 5-category progress bar (one clean segment per topic category)
      HStack(spacing: 5) {
        ForEach(0..<categories.count, id: \.self) { idx in
          Capsule()
            .fill(
              idx < activeCategoryIdx
                ? theme.palette.youGold
                : (idx == activeCategoryIdx
                  ? theme.palette.inkPrimary
                  : theme.palette.inkMuted.opacity(0.45))
            )
            .frame(width: isCompactSE ? 16 : 22, height: 5)
        }
      }
      .padding(.horizontal, 12)
      .frame(minHeight: theme.metrics.minTapTarget)
      .editorialFloatingPill()
      .accessibilityHidden(true)
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func quizSheet(isCompactSE: Bool) -> some View {
    let question = model.currentQuizQuestion
    let selectedIdeology = question.flatMap { model.quizAnswers[$0.id] }
    let displayedChoices = question?.choices ?? []

    return VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
      if let question {
        VStack(alignment: .leading, spacing: 4) {
          Text(question.category.displayName.uppercased())
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(theme.palette.youGoldDeep)

          Text(question.prompt)
            .font(
              isCompactSE
                ? .system(.headline, design: .serif, weight: .bold)
                : .system(.title3, design: .serif, weight: .bold)
            )
            .foregroundStyle(theme.palette.inkPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("quiz.prompt")
        }

        ScrollView {
          VStack(spacing: 7) {
            ForEach(displayedChoices) { choice in
              let isSelected = selectedIdeology == choice.ideology
              Button {
                model.selectQuizAnswer(choice.ideology)
              } label: {
                HStack(spacing: 8) {
                  Text("\"\(choice.text)\"")
                    .font(theme.typography.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(theme.palette.inkPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                  Spacer(minLength: 6)

                  if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                      .font(.subheadline)
                      .foregroundStyle(theme.palette.hudEspresso)
                  }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, isCompactSE ? 6 : 9)
                .frame(
                  maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading
                )
                .background(
                  isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                  in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay {
                  RoundedRectangle(cornerRadius: 12)
                    .stroke(
                      isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                      lineWidth: isSelected ? 1.8 : 1
                    )
                }
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("quiz.choice.\(choice.ideology.displayName.lowercased())")
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
          }
          .padding(.top, 3)
          .padding(.bottom, 16)
          .padding(.horizontal, 2)
        }
        .id(question.id)
        .scrollIndicators(.visible)
        .frame(minHeight: isCompactSE ? 230 : 285, maxHeight: isCompactSE ? 275 : 350)
        .overlay(alignment: .bottom) {
          LinearGradient(
            colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
            startPoint: .top,
            endPoint: .bottom
          )
          .frame(height: 20)
          .allowsHitTesting(false)
        }
      }

      // Bottom leaning status + trailing primary Next/Start button
      HStack(spacing: 10) {
        if let leaning = model.currentQuizLeaning {
          HStack(spacing: 6) {
            Text("Leaning")
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)

            Text("★ YOU 2× \(leaning.displayName.uppercased())")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkOnDark)
              .lineLimit(1)
              .minimumScaleFactor(0.8)
              .padding(.horizontal, 10)
              .padding(.vertical, 5)
              .background(theme.palette.youGold, in: Capsule())
          }
        } else {
          Text("Pick a stance to continue")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkMuted)
        }

        Spacer(minLength: 4)

        Button {
          model.advanceQuiz()
        } label: {
          HStack(spacing: 6) {
            Text(model.isLastQuizQuestion ? "Debate" : "Next")
            Image(systemName: "arrow.right")
              .font(.footnote.weight(.bold))
          }
          .font(theme.typography.actionButton)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 20)
          .padding(.vertical, 12)
          .background(
            model.canAdvanceQuiz ? theme.palette.hudEspresso : theme.palette.inkMuted,
            in: Capsule()
          )
        }
        .buttonStyle(.plain)
        .disabled(!model.canAdvanceQuiz)
        .frame(minHeight: theme.metrics.minTapTarget)
        .accessibilityIdentifier("quiz.nextButton")
      }
      .padding(.top, 2)
    }
    .padding(.horizontal, 18)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 16)
    .frame(maxWidth: .infinity)
    .editorialPaperSheet()
  }
}
