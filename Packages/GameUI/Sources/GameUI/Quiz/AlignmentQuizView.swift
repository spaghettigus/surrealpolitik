import GameCore
import SwiftUI

/// Light Surreal Theater Blind Alignment Quiz: answers 21 satirical 1920s dilemmas (3 per topic
/// across all 7 arenas) with non-cyclic shuffled choices and zero live ideology spoilers.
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

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
          quizBackButton
        } center: {
          EmptyView()
        } trailing: {
          quizProgressBar(isCompactSE: isCompactSE)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .zIndex(2)

        ZStack(alignment: .top) {
          TheaterStageBackdrop(
            route: .quiz,
            showBoardFloor: false,
            dimmed: false,
            spotlightSide: .centerSolo,
            ignoresTopSafeArea: false,
            stageLook: activeStageLook,
            isActive: isActive
          )

          VStack(spacing: 0) {
            // Stage viewport above the quiz sheet: tightly capped on compact phones so all 5 answers fit!
            GeometryReader { stageProxy in
              let stageH = stageProxy.size.height
              let avatarH: CGFloat =
                if isRegular {
                  min(max(118, stageH - 16), 420)
                } else {
                  min(max(62, stageH - 6), isCompactSE ? 76 : 104)
                }

              ZStack(alignment: .bottom) {
                StageFloorBand(
                  height: isRegular ? 52 : (isCompactSE ? 18 : 24),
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
            .frame(
              maxWidth: .infinity,
              minHeight: isRegular ? 155 : (isCompactSE ? 68 : 92),
              maxHeight: isRegular ? .infinity : (isCompactSE ? 82 : 112)
            )

            quizSheet(isCompactSE: isCompactSE, isRegular: isRegular)
              .frame(maxWidth: contentMaxW)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

          if let errorMessage = model.errorMessage {
            SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
              .frame(maxWidth: contentMaxW)
              .padding(.horizontal, 16)
              .padding(.top, 8)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
  }

  private var quizBackButton: some View {
    let total = max(1, model.quizQuestions.count)
    let current = min(model.quizIndex + 1, total)
    let backTitle =
      model.quizIndex > 0 ? "BACK · \(current)/\(total)" : "HOME · \(current)/\(total)"

    return Button {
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
      .background(theme.palette.vellumElevated, in: Capsule())
      .overlay(
        Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("quiz.backButton")
    .accessibilityLabel(
      model.quizIndex > 0
        ? "Previous question, currently \(current) of \(total)"
        : "Return home, question \(current) of \(total)"
    )
  }

  private func quizProgressBar(isCompactSE: Bool) -> some View {
    let categories = TopicCategory.allCases
    let activeCategoryIdx =
      model.currentQuizQuestion.flatMap { categories.firstIndex(of: $0.category) } ?? 0

    // 7-category progress bar (one clean segment per political arena; fits cleanly on 375pt SE)
    return HStack(spacing: 4) {
      ForEach(0..<categories.count, id: \.self) { idx in
        Capsule()
          .fill(
            idx < activeCategoryIdx
              ? theme.palette.youGold
              : (idx == activeCategoryIdx
                ? theme.palette.inkPrimary
                : theme.palette.inkMuted.opacity(0.45))
          )
          .frame(width: isCompactSE ? 11 : 15, height: 5)
      }
    }
    .padding(.horizontal, isCompactSE ? 10 : 12)
    .frame(minHeight: theme.metrics.minTapTarget)
    .background(theme.palette.vellumElevated, in: Capsule())
    .overlay(
      Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityHidden(true)
  }

  private func quizSheet(isCompactSE: Bool, isRegular: Bool) -> some View {
    let question = model.currentQuizQuestion
    let selectedIdeology = question.flatMap { model.quizAnswers[$0.id] }
    let displayedChoices = question.map { AlignmentQuiz.shuffledChoices(for: $0) } ?? []

    return VStack(alignment: .leading, spacing: isCompactSE ? 6 : 8) {
      if let question {
        VStack(alignment: .leading, spacing: 3) {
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

          BroadsheetDoubleRule()
            .padding(.top, 2)
        }

        ScrollView {
          VStack(spacing: 5) {
            ForEach(displayedChoices) { choice in
              let isSelected = selectedIdeology == choice.ideology
              Button {
                model.selectQuizAnswer(choice.ideology)
              } label: {
                BroadsheetBallotRow(
                  text: "\u{201C}\(choice.text)\u{201D}",
                  isSelected: isSelected,
                  isCompact: isCompactSE,
                  selectionStyle: .radio,
                  verticalPadding: isCompactSE ? 5 : 7
                )
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("quiz.choice.\(choice.ideology.displayName.lowercased())")
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
          }
          .padding(.top, 2)
          .padding(.bottom, 10)
          .padding(.horizontal, 2)
        }
        .id(question.id)
        .scrollIndicators(.visible)
        .scrollBounceBehavior(.basedOnSize)
        .frame(
          minHeight: isCompactSE ? 240 : 300,
          maxHeight: isRegular ? 440 : (isCompactSE ? 360 : 460)
        )
        .overlay(alignment: .bottom) {
          LinearGradient(
            colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
            startPoint: .top,
            endPoint: .bottom
          )
          .frame(height: 16)
          .allowsHitTesting(false)
        }
      }

      // Blind progress status (zero ideology spoilers) + trailing primary Next / Tally Results button
      HStack(spacing: 10) {
        if selectedIdeology != nil {
          Text("Tally sealed until complete")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityIdentifier("quiz.sealedStatus")
        } else {
          Text("Pick an answer to continue")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityIdentifier("quiz.unselectedStatus")
        }

        Spacer(minLength: 4)

        Button {
          model.advanceQuiz()
        } label: {
          BroadsheetButtonLabel(
            model.isLastQuizQuestion ? "Tally Results" : "Next",
            role: .primary,
            isEnabled: model.canAdvanceQuiz,
            trailingIcon: "arrow.right",
            expandsHorizontally: false
          )
        }
        .buttonStyle(.plain)
        .disabled(!model.canAdvanceQuiz)
        .accessibilityIdentifier("quiz.nextButton")
      }
      .padding(.top, 2)
    }
    .padding(.horizontal, isCompactSE ? 14 : 18)
    .padding(.top, isCompactSE ? 10 : 14)
    .padding(.bottom, isCompactSE ? 8 : 14)
    .frame(maxWidth: .infinity)
    .editorialPaperSheet()
  }
}
