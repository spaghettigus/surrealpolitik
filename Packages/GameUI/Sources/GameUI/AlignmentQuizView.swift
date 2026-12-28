import GameCore
import SwiftUI

/// Light Surreal Theater Alignment Quiz — answers 15 surreal 1920s dilemmas (3 per topic)
/// across all 5 ideologies to calibrate the player's per-category 2× bases through `GameCore`.
public struct AlignmentQuizView: View {
  public let model: MatchFlowModel

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(model: MatchFlowModel) {
    self.model = model
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w

      let sheetFraction: CGFloat = isCompactSE ? 0.57 : (isRegular ? 0.48 : 0.54)

      ZStack(alignment: .bottom) {
        TheaterStageBackdrop(
          route: .quiz,
          showBoardFloor: true,
          floorHeight: h * sheetFraction + 32,
          dimmed: false,
          spotlightSide: .centerSolo
        )

        // Live full-body Rive candidate standing cleanly on the wooden stage above the quiz sheet
        VStack(spacing: 0) {
          topQuizHeader(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, 8)

          Spacer(minLength: 4)

          AvatarView(
            look: model.playerLook,
            pose: model.playerPose,
            mirrored: true,
            shoutTriggerCount: model.playerShoutCount
          )
          .frame(height: min(h * (isCompactSE ? 0.28 : 0.32), isRegular ? 420 : 270))
          .padding(.bottom, h * sheetFraction + 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        // Opaque matte-vellum lower sheet with question, all 5 choices, and live Gold Leaning pill
        quizSheet(isCompactSE: isCompactSE)
          .frame(maxWidth: contentMaxW)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in true }
  }

  private func topQuizHeader(isCompactSE: Bool) -> some View {
    let total = max(1, model.quizQuestions.count)
    let current = min(model.quizIndex + 1, total)
    let categories = TopicCategory.allCases
    let activeCategoryIdx =
      model.currentQuizQuestion.flatMap { categories.firstIndex(of: $0.category) } ?? 0

    return HStack(spacing: 10) {
      Button {
        model.exitQuizToHome()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "chevron.left")
            .font(.caption.weight(.bold))
          Text("QUIZ · \(current)/\(total)")
            .font(theme.typography.hudPill)
            .monospacedDigit()
        }
        .foregroundStyle(theme.palette.inkOnDark)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(theme.palette.hudEspresso, in: Capsule())
        .overlay(Capsule().stroke(theme.palette.hudBorder, lineWidth: 1))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("quiz.backButton")
      .accessibilityLabel("Back to home, quiz question \(current) of \(total)")

      Spacer(minLength: 4)

      // 5-category progress bar (one clean segment per topic category)
      HStack(spacing: 5) {
        ForEach(0..<categories.count, id: \.self) { idx in
          Capsule()
            .fill(
              idx < activeCategoryIdx
                ? theme.palette.youGold
                : (idx == activeCategoryIdx
                  ? theme.palette.inkOnDark
                  : theme.palette.inkOnDark.opacity(0.32))
            )
            .frame(width: isCompactSE ? 16 : 22, height: 5)
        }
      }
      .accessibilityHidden(true)
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func quizSheet(isCompactSE: Bool) -> some View {
    let question = model.currentQuizQuestion
    let selectedIdeology = question.flatMap { model.quizAnswers[$0.id] }
    let displayedChoices = question?.choices ?? []

    return VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
      if let errorMessage = model.errorMessage {
        SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
      }

      if let question {
        VStack(alignment: .leading, spacing: 5) {
          Text(question.category.displayName.uppercased())
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(theme.palette.youGoldDeep)

          Text(question.prompt)
            .font(
              isCompactSE
                ? .system(.headline, design: .serif, weight: .bold) : theme.typography.stageTitle
            )
            .foregroundStyle(theme.palette.inkPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("quiz.prompt")
        }

        ScrollView {
          VStack(spacing: 9) {
            ForEach(displayedChoices) { choice in
              let isSelected = selectedIdeology == choice.ideology
              Button {
                model.selectQuizAnswer(choice.ideology)
              } label: {
                HStack(spacing: 10) {
                  Text("\"\(choice.text)\"")
                    .font(theme.typography.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(theme.palette.inkPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                  Spacer(minLength: 6)

                  if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                      .font(.body)
                      .foregroundStyle(theme.palette.hudEspresso)
                  }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, isCompactSE ? 10 : 12)
                .frame(
                  maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading
                )
                .background(
                  isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                  in: RoundedRectangle(cornerRadius: 14)
                )
                .overlay {
                  RoundedRectangle(cornerRadius: 14)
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
          .padding(.top, 4)
          .padding(.bottom, 18)
          .padding(.horizontal, 2)
        }
        .id(question.id)
        .frame(maxHeight: isCompactSE ? 215 : 270)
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
              .foregroundStyle(theme.palette.inkPrimary)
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
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: theme.metrics.sheetCornerRadius,
        bottomLeadingRadius: 0,
        bottomTrailingRadius: 0,
        topTrailingRadius: theme.metrics.sheetCornerRadius
      )
      .fill(theme.palette.vellumSheet)
      .shadow(color: .black.opacity(0.08), radius: 14, y: -4)
      .ignoresSafeArea(edges: .bottom)
    }
  }
}
