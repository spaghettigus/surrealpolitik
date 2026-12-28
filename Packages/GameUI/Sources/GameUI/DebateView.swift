import GameCore
import SwiftUI

/// Production Option 1 non-scrolling Debate & Reveal arena.
/// Clean frosted-vellum iOS chrome frames bold, full-body surreal Rive debaters on a sunlit
/// 1920s theater stage.
public struct DebateView: View {
  public let model: MatchFlowModel

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

      let stageFloorH: CGFloat =
        if model.isRevealingTurn {
          max(210, h * 0.28)
        } else {
          isCompactSE ? h * 0.56 : (isRegular ? h * 0.49 : h * 0.53)
        }

      ZStack(alignment: .bottom) {
        // 1. Unified Light Surreal 1920s Theater backdrop (floor aligns directly beneath debaters!)
        TheaterStageBackdrop(
          route: model.activeRoute,
          showBoardFloor: true,
          floorHeight: stageFloorH,
          dimmed: model.isShowingRoadmap,
          spotlightSide: spotlightSide
        )

        // 2. Full-body Rive debaters standing tall on the wooden theater floor
        stageAvatarsLayer(
          containerWidth: w,
          containerHeight: h,
          isCompactSE: isCompactSE,
          isRegular: isRegular
        )
        .frame(width: min(w, contentMaxW), height: h, alignment: .bottom)
        .frame(width: w, height: h, alignment: .bottom)
        .clipped()
        .accessibilityHidden(model.isShowingRoadmap)

        // 3. Top dark-espresso HUD row inside the crimson pelmet
        VStack(spacing: 0) {
          topHUDRow(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 6 : 8)

          if model.isRevealingTurn, let resolution = model.lastResolution {
            revealMatchupPill(resolution: resolution)
              .padding(.top, isCompactSE ? 60 : 72)
              .transition(.opacity.combined(with: .scale(scale: 0.94)))
          }

          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(model.isShowingRoadmap)
        .accessibilityHidden(model.isShowingRoadmap)

        // 4. Lower opaque-vellum sheet: Pinwheel tray during Debate, compact footer during Reveal
        Group {
          if model.isRevealingTurn {
            revealFooterSheet(isCompactSE: isCompactSE)
              .frame(maxWidth: contentMaxW)
              .transition(.move(edge: .bottom).combined(with: .opacity))
          } else {
            pinwheelTraySheet(
              containerWidth: min(w, contentMaxW),
              containerHeight: h,
              isCompactSE: isCompactSE,
              isRegular: isRegular
            )
            .frame(maxWidth: contentMaxW)
            .transition(.move(edge: .bottom).combined(with: .opacity))
          }
        }
        .disabled(model.isShowingRoadmap)
        .accessibilityHidden(model.isShowingRoadmap)

        // 5. Modal matte-cream Topic Roadmap overlay sheet with tap-to-dismiss scrim
        if model.isShowingRoadmap, let state = model.visibleState {
          Color.black.opacity(0.001)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { model.closeRoadmap() }
            .zIndex(19)

          TopicRoadmapSheet(
            state: state,
            currentAnchor: model.currentAnchor,
            onDismiss: { model.closeRoadmap() }
          )
          .frame(maxWidth: contentMaxW)
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .zIndex(20)
        }
      }
      .animation(
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86),
        value: model.isRevealingTurn
      )
      .animation(
        reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86),
        value: model.isShowingRoadmap
      )
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
    .sensoryFeedback(.impact(weight: .medium), trigger: model.ballotCastHapticCount) { _, _ in
      !reduceMotion
    }
  }

  private var spotlightSide: TheaterStageBackdrop.SpotlightSide {
    guard let res = model.lastResolution else { return .balanced }
    switch res.winner {
    case .you: return .leftWinner
    case .opponent: return .rightWinner
    case .none: return .balanced
    }
  }

  // MARK: - Top HUD Row

  private func topHUDRow(isCompactSE: Bool) -> some View {
    HStack(spacing: 8) {
      Button {
        model.openRoadmap()
      } label: {
        HStack(spacing: 5) {
          Text(model.compactCategoryProgressLabel)
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkOnDark)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

          Image(systemName: "chevron.down")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(theme.palette.youGold)
        }
        .padding(.horizontal, isCompactSE ? 10 : 13)
        .padding(.vertical, 7)
        .background(theme.palette.hudEspresso, in: Capsule())
        .overlay(Capsule().stroke(theme.palette.hudBorder, lineWidth: 1))
      }
      .buttonStyle(.plain)
      .frame(minHeight: 36)
      .accessibilityIdentifier("debate.roadmapButton")
      .accessibilityLabel("Topic roadmap, \(model.compactCategoryProgressLabel)")

      Spacer(minLength: 4)

      HStack(spacing: isCompactSE ? 8 : 11) {
        HStack(spacing: 5) {
          Circle()
            .fill(theme.palette.youGold)
            .frame(width: 8, height: 8)
          Text("YOU \(model.playerScoreText)")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkOnDark)
            .lineLimit(1)
        }

        HStack(spacing: 5) {
          Circle()
            .fill(theme.palette.oppCobalt)
            .frame(width: 8, height: 8)
          Text("OPP \(model.opponentScoreText)")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkOnDark)
            .lineLimit(1)
        }
      }
      .padding(.horizontal, isCompactSE ? 10 : 13)
      .padding(.vertical, 7)
      .background(theme.palette.hudEspresso, in: Capsule())
      .overlay(Capsule().stroke(theme.palette.hudBorder, lineWidth: 1))
      .accessibilityIdentifier("debate.scoreLabel")
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        "Score, you \(model.playerScoreText), opponent \(model.opponentScoreText)")
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  // MARK: - Full-Body Rive Stage Layer

  private func stageAvatarsLayer(
    containerWidth: CGFloat,
    containerHeight: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool
  ) -> some View {
    let stageBottomClearance: CGFloat =
      if model.isRevealingTurn {
        isCompactSE ? 86 : (isRegular ? 132 : 88)
      } else {
        // Reserve full tray height so both candidates' feet & shadows stand cleanly on the stage boards!
        isCompactSE
          ? containerHeight * 0.545
          : (isRegular ? containerHeight * 0.455 : containerHeight * 0.505)
      }
    let stageTopPad: CGFloat = isCompactSE ? 64 : 84
    let availableH = max(160, containerHeight - stageTopPad - stageBottomClearance)
    let avatarH = min(
      availableH * (model.isRevealingTurn ? 0.80 : 0.96),
      isRegular ? (model.isRevealingTurn ? 540 : 480) : 365
    )
    let isYouWinner = model.lastResolution?.winner == .you
    let isOppWinner = model.lastResolution?.winner == .opponent

    return ZStack(alignment: .bottom) {
      HStack(alignment: .bottom, spacing: isCompactSE ? -18 : -10) {
        // YOU (Left stage, mirrored = true so character faces RIGHT toward rival!)
        AvatarView(
          look: model.playerLook,
          pose: model.playerPose,
          mirrored: true,
          shoutTriggerCount: model.playerShoutCount,
          winTriggerCount: model.playerWinCount,
          loseTriggerCount: model.playerLoseCount,
          isActive: !model.isShowingRoadmap
        )
        .frame(height: avatarH)
        .scaleEffect(isYouWinner ? 1.06 : (isOppWinner ? 0.90 : 1.0), anchor: .bottom)
        .offset(y: isOppWinner ? 10 : 0)
        .zIndex(isYouWinner ? 2 : 1)

        // OPP (Right stage, mirrored = false so character faces LEFT toward you!)
        AvatarView(
          look: model.opponentLook,
          pose: model.opponentPose,
          mirrored: false,
          shoutTriggerCount: model.opponentShoutCount,
          winTriggerCount: model.opponentWinCount,
          loseTriggerCount: model.opponentLoseCount,
          isActive: !model.isShowingRoadmap
        )
        .frame(height: avatarH)
        .scaleEffect(isOppWinner ? 1.06 : (isYouWinner ? 0.90 : 1.0), anchor: .bottom)
        .offset(y: isYouWinner ? 10 : 0)
        .zIndex(isOppWinner ? 2 : 1)
      }
      .padding(.horizontal, isCompactSE ? 10 : 18)

      if model.isRevealingTurn, let resolution = model.lastResolution {
        let deltaVal =
          resolution.winner == .you
          ? HalfPointFormatter.formatDelta(resolution.yourDeltaHalfPoints)
          : HalfPointFormatter.formatDelta(resolution.opponentDeltaHalfPoints)
        RevealSurrealOverlay(
          winner: resolution.winner,
          deltaText: deltaVal,
          avatarHeight: avatarH
        )
        .id(resolution.turnIndex)
      }
    }
    .padding(.top, stageTopPad)
    .padding(.bottom, stageBottomClearance)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
  }

  // MARK: - Debate Lower Frosted-Vellum Sheet (Question + Brass Pinwheel)

  private func pinwheelTraySheet(
    containerWidth: CGFloat,
    containerHeight: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool
  ) -> some View {
    let maxWheelByWidth = containerWidth - (isCompactSE ? 76 : 88)
    let maxWheelByHeight = containerHeight * (isCompactSE ? 0.300 : (isRegular ? 0.30 : 0.315))
    let maxCap: CGFloat = isRegular ? 308 : 268
    let wheelDiameter = min(max(194, min(maxWheelByWidth, maxWheelByHeight)), maxCap)

    return VStack(spacing: isCompactSE ? 4 : 7) {
      // Question headline & detail (strictly capped on SE so AX1 never balloons over the stage!)
      VStack(spacing: isCompactSE ? 2 : 4) {
        Text(model.currentPrompt.headline)
          .font(
            isCompactSE
              ? .system(.headline, design: .serif, weight: .bold)
              : theme.typography.questionHeadline
          )
          .foregroundStyle(theme.palette.inkPrimary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.80)
          .accessibilityIdentifier("debate.promptHeadline")

        Text(model.currentPrompt.detail)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.82)
      }
      .dynamicTypeSize(...(isCompactSE ? DynamicTypeSize.xLarge : DynamicTypeSize.xxLarge))
      .padding(.horizontal, isCompactSE ? 14 : 20)
      .padding(.top, isCompactSE ? 10 : 15)

      if let errorMessage = model.errorMessage {
        SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
          .padding(.horizontal, 14)
      }

      // Clean 5-Wedge Brass Pinwheel
      BrassPinwheelView(
        anchor: model.currentAnchor,
        playerBase: model.currentPlayerBase,
        opponentBase: model.currentOpponentBase,
        focused: model.focusedIdeology,
        rules: model.rules,
        diameter: wheelDiameter,
        isEnabled: !model.isRevealingTurn && !model.isShowingRoadmap,
        onTapSlice: { model.tapPinwheelSlice($0) },
        onTapCast: { model.castFocusedIdeology() }
      )

      // Single clean rotation caption
      HStack(spacing: 5) {
        if let dir = model.focusedTransition?.direction, dir != .hold {
          Image(systemName: dir == .left ? "arrow.clockwise" : "arrow.counterclockwise")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.youGoldDeep)
        }
        Text(model.pinwheelCaption)
          .foregroundStyle(
            model.focusedIdeology == nil
              ? theme.palette.inkSecondary
              : theme.palette.youGoldDeep
          )
      }
      .accessibilityIdentifier("debate.pinwheelCaption")
      .font(theme.typography.caption)
      .dynamicTypeSize(...(isCompactSE ? DynamicTypeSize.large : DynamicTypeSize.xLarge))
      .lineLimit(1)
      .minimumScaleFactor(0.72)
      .padding(.horizontal, 14)
      .padding(.bottom, isCompactSE ? 10 : 14)
    }
    .frame(maxWidth: .infinity)
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: theme.metrics.sheetCornerRadius,
        bottomLeadingRadius: 0,
        bottomTrailingRadius: 0,
        topTrailingRadius: theme.metrics.sheetCornerRadius
      )
      .fill(theme.palette.vellumSheet)
      .shadow(color: .black.opacity(0.09), radius: 14, y: -4)
      .ignoresSafeArea(edges: .bottom)
    }
  }

  // MARK: - Reveal Matchup Pill & Compact Footer Sheet

  private func revealMatchupPill(resolution: VisibleTurnResolution) -> some View {
    let youText = resolution.yourMove?.displayName.uppercased() ?? "MISSED"
    let oppText = resolution.opponentMove?.displayName.uppercased() ?? "MISSED"
    let isTie = resolution.winner == .none
    let youWon = resolution.winner == .you
    let oppWon = resolution.winner == .opponent

    return HStack(spacing: 10) {
      HStack(spacing: 4) {
        if youWon {
          Image(systemName: "checkmark.circle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.winEmerald)
        } else if oppWon {
          Image(systemName: "xmark.circle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.loseCrimson)
        }
        Text(youText)
          .strikethrough(oppWon, color: theme.palette.loseCrimson)
      }
      .font(theme.typography.jewelBadge)
      .foregroundStyle(oppWon ? theme.palette.inkSecondary : theme.palette.inkPrimary)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(
        oppWon ? theme.palette.lockedStone.opacity(0.7) : theme.palette.youGold,
        in: Capsule()
      )
      .overlay {
        if youWon {
          Capsule().stroke(theme.palette.winEmerald, lineWidth: 1.5)
        }
      }

      Text(isTie ? "=" : "vs")
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkSecondary)

      HStack(spacing: 4) {
        if oppWon {
          Image(systemName: "checkmark.circle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.inkOnDark)
        } else if youWon {
          Image(systemName: "xmark.circle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.loseCrimson)
        }
        Text(oppText)
          .strikethrough(youWon, color: theme.palette.loseCrimson)
      }
      .font(theme.typography.jewelBadge)
      .foregroundStyle(youWon ? theme.palette.inkSecondary : theme.palette.inkOnDark)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(
        youWon ? theme.palette.oppCobaltSurface : theme.palette.oppCobalt,
        in: Capsule()
      )
      .overlay {
        if oppWon {
          Capsule().stroke(theme.palette.winEmerald, lineWidth: 1.5)
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(theme.palette.vellumElevated, in: Capsule())
    .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    .dynamicTypeSize(...DynamicTypeSize.large)
    .accessibilityIdentifier("debate.revealMatchup")
  }

  private func revealFooterSheet(isCompactSE: Bool) -> some View {
    let winner: RelativeWinner = model.lastResolution?.winner ?? .none
    let headlineColor: Color =
      switch winner {
      case .you: theme.palette.winEmerald
      case .opponent: theme.palette.loseCrimson
      case .none: theme.palette.inkPrimary
      }

    return VStack(spacing: 10) {
      if let errorMessage = model.errorMessage {
        SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
      }

      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Text(model.revealTitle)
            .font(.system(isCompactSE ? .headline : .title3, design: .serif, weight: .bold))
            .foregroundStyle(headlineColor)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .accessibilityIdentifier("debate.revealHeadline")

          Text(model.revealSubtitle)
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }

        Spacer(minLength: 8)

        Button {
          model.advanceAfterReveal()
        } label: {
          HStack(spacing: 6) {
            Text(model.advanceButtonTitle)
            Image(systemName: "arrow.right")
              .font(.footnote.weight(.bold))
          }
          .font(theme.typography.actionButton)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 20)
          .padding(.vertical, 13)
          .background(theme.palette.hudEspresso, in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(minHeight: theme.metrics.minTapTarget)
        .accessibilityIdentifier("debate.primaryAction")
      }
    }
    .padding(.horizontal, isCompactSE ? 16 : 20)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 14)
    .frame(maxWidth: .infinity)
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: theme.metrics.sheetCornerRadius,
        bottomLeadingRadius: 0,
        bottomTrailingRadius: 0,
        topTrailingRadius: theme.metrics.sheetCornerRadius
      )
      .fill(theme.palette.vellumSheet)
      .shadow(color: .black.opacity(0.10), radius: 14, y: -4)
      .ignoresSafeArea(edges: .bottom)
    }
  }
}
