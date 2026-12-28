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

      ZStack(alignment: .bottom) {
        // 1. Unified Light Surreal 1920s Theater backdrop (floor band lives cleanly inside stage viewport!)
        TheaterStageBackdrop(
          route: model.activeRoute,
          showBoardFloor: false,
          dimmed: model.isShowingRoadmap,
          spotlightSide: spotlightSide
        )

        // 2. Non-scrolling arena VStack: Top HUD + Grounded Stage Viewport + Opaque Bottom Sheet
        VStack(spacing: 0) {
          topHUDRow(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 4 : 8)

          // Stage viewport fills exact remaining room above the tray/footer; floor & shoes always align!
          GeometryReader { stageProxy in
            let stageW = min(stageProxy.size.width, contentMaxW)
            let stageH = stageProxy.size.height
            let floorH: CGFloat =
              model.isRevealingTurn ? max(110, stageH * 0.24) : (isRegular ? 58 : 38)
            let avatarH = min(
              max(150, stageH - (model.isRevealingTurn ? 104 : 26)),
              isRegular ? (model.isRevealingTurn ? 560 : 480) : (model.isRevealingTurn ? 380 : 340)
            )
            let isYouWinner = model.lastResolution?.winner == .you
            let isOppWinner = model.lastResolution?.winner == .opponent

            ZStack(alignment: .bottom) {
              StageFloorBand(
                height: floorH,
                horizontalInset: theme.curtainWidth(for: model.activeRoute, containerWidth: w)
              )

              ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: isCompactSE ? -18 : -10) {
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
                .padding(
                  .bottom, model.isRevealingTurn ? (isRegular ? 24 : 18) : (isRegular ? 10 : 4)
                )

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
              .frame(width: stageW, height: stageH, alignment: .bottom)

              if model.isRevealingTurn, let resolution = model.lastResolution {
                VStack(spacing: 0) {
                  revealMatchupPill(resolution: resolution)
                    .padding(.top, isCompactSE ? 54 : 68)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                  Spacer(minLength: 0)
                }
                .frame(width: stageW, height: stageH)
              }
            }
            .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
            .clipped()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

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
        .frame(width: w, height: h)
        .disabled(model.isShowingRoadmap)
        .accessibilityHidden(model.isShowingRoadmap)

        // 3. Floating non-shifting error banner overlay (motion-presence compliant!)
        if let errorMessage = model.errorMessage, !model.isShowingRoadmap {
          VStack {
            SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
              .frame(maxWidth: contentMaxW)
              .padding(.horizontal, 16)
              .padding(.top, isCompactSE ? 58 : 70)
            Spacer(minLength: 0)
          }
          .zIndex(15)
        }

        // 4. Modal matte-cream Topic Roadmap overlay sheet with tap-to-dismiss scrim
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
        .frame(minHeight: theme.metrics.minTapTarget)
        .background(theme.palette.hudEspresso, in: Capsule())
        .overlay(Capsule().stroke(theme.palette.hudBorder, lineWidth: 1))
      }
      .buttonStyle(.plain)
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

  // MARK: - Debate Lower Opaque-Vellum Sheet (Question + Brass Pinwheel)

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
      // Question headline & detail (strictly capped on SE so AX1 scales cleanly without overflow!)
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

    return HStack(spacing: 12) {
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
