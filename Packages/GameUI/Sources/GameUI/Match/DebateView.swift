import GameClient
import GameCore
import SwiftUI

/// Production Option 1 non-scrolling Debate & Reveal arena.
/// Clean frosted-vellum iOS chrome frames bold, full-body surreal Rive debaters on a sunlit
/// 1920s theater stage.
public struct DebateView: View {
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

      let hasDebateModal =
        model.isShowingRoadmap || model.isShowingForfeitConfirm
        || model.connectionStoppedNotice != nil
      let matchStage = model.activeMatchStage
      let hostStageLook = matchStage.hostStageLook
      let stageActive = isActive && !hasDebateModal

      ZStack(alignment: .bottom) {
        VStack(spacing: 0) {
          PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
            HStack(spacing: isCompactSE ? 5 : 7) {
              if model.isOnlineMatch {
                Button {
                  model.openForfeitConfirmation()
                } label: {
                  Text("Quit")
                    .font(theme.typography.hudPill)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .padding(.horizontal, isCompactSE ? 9 : 11)
                    .frame(
                      minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget
                    )
                    .background(theme.palette.vellumElevated, in: Capsule())
                    .overlay(
                      Capsule().stroke(
                        theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("debate.quitButton")
                .accessibilityLabel("Quit and forfeit debate")
              }

              Button {
                model.openRoadmap()
              } label: {
                HStack(spacing: 4) {
                  Text(model.compactCategoryProgressLabel)
                    .font(theme.typography.hudPill)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                  Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(theme.palette.youGold)
                }
                .padding(.horizontal, isCompactSE ? 9 : 12)
                .frame(minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.vellumElevated, in: Capsule())
                .overlay(
                  Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
                )
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("debate.roadmapButton")
              .accessibilityLabel("Topic roadmap, \(model.compactCategoryProgressLabel)")
            }
          } center: {
            EmptyView()
          } trailing: {
            HStack(spacing: isCompactSE ? 6 : 11) {
              HStack(spacing: 4) {
                Circle()
                  .fill(theme.palette.youGold)
                  .frame(width: 8, height: 8)
                Text("YOU \(model.playerScoreText)")
                  .font(theme.typography.hudPill)
                  .monospacedDigit()
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)
              }

              HStack(spacing: 4) {
                Circle()
                  .fill(theme.palette.oppCobalt)
                  .frame(width: 8, height: 8)
                Text("OPP \(model.opponentScoreText)")
                  .font(theme.typography.hudPill)
                  .monospacedDigit()
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)
              }
            }
            .padding(.horizontal, isCompactSE ? 9 : 12)
            .frame(minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(
              Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
            .accessibilityIdentifier("debate.scoreLabel")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
              "Score, you \(model.playerScoreText), opponent \(model.opponentScoreText)")
          }
          .zIndex(2)
          .disabled(hasDebateModal)
          .accessibilityHidden(hasDebateModal)

          ZStack(alignment: .bottom) {
            // 1. Unified Modular 1920s Theater backdrop starting cleanly beneath PlaybillMarqueeHeader
            TheaterStageBackdrop(
              route: model.activeRoute,
              showBoardFloor: false,
              dimmed: model.isShowingRoadmap,
              spotlightSide: spotlightSide,
              ignoresTopSafeArea: false,
              stageLook: hostStageLook,
              isActive: stageActive
            )

            // 2. Non-scrolling arena VStack: Grounded Stage Viewport + Opaque Bottom Sheet
            VStack(spacing: 0) {
              // Stage viewport fills exact remaining room above the tray/footer; floor, podiums & shoes align!
              GeometryReader { stageProxy in
                let stageW = min(stageProxy.size.width, contentMaxW)
                let stageH = stageProxy.size.height
                let floorH: CGFloat =
                  model.isRevealingTurn ? max(110, stageH * 0.24) : (isRegular ? 58 : 38)
                let avatarH = min(
                  max(146, stageH - (model.isRevealingTurn ? 96 : 20)),
                  isRegular
                    ? (model.isRevealingTurn ? 540 : 460) : (model.isRevealingTurn ? 360 : 326)
                )
                let podiumH = max(56, avatarH * 0.30)
                let isYouWinner = model.lastResolution?.winner == .you
                let isOppWinner = model.lastResolution?.winner == .opponent

                ZStack(alignment: .bottom) {
                  StageFloorBand(
                    height: floorH,
                    horizontalInset: theme.curtainWidth(for: model.activeRoute, containerWidth: w),
                    stageThemeId: hostStageLook.resolvedThemeForRendering.id,
                    isFootlightsEnabled: hostStageLook.resolvedLightingForRendering.id
                      == StageCatalog.gildedFootlightsId
                  )

                  ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: isCompactSE ? -22 : -14) {
                      ZStack(alignment: .bottomLeading) {
                        AvatarView(
                          look: model.playerLook,
                          pose: model.playerPose,
                          mirrored: true,
                          gaze: isYouWinner
                            ? .skyward
                            : (model.focusedIdeology != nil ? .pinwheel : .opponent),
                          shoutTriggerCount: model.playerShoutCount,
                          winTriggerCount: model.playerWinCount,
                          loseTriggerCount: model.playerLoseCount,
                          isActive: stageActive
                        )
                        .frame(height: avatarH, alignment: .bottom)

                        StagePodiumView(
                          podiumId: matchStage.yourPodiumId,
                          height: podiumH
                        )
                        .offset(x: isCompactSE ? -10 : -14, y: 2)
                      }
                      .scaleEffect(isYouWinner ? 1.06 : (isOppWinner ? 0.90 : 1.0), anchor: .bottom)
                      .offset(y: isOppWinner ? 10 : 0)
                      .zIndex(isYouWinner ? 2 : 1)

                      ZStack(alignment: .bottomTrailing) {
                        AvatarView(
                          look: model.opponentLook,
                          pose: model.opponentPose,
                          mirrored: false,
                          gaze: isOppWinner ? .skyward : .opponent,
                          shoutTriggerCount: model.opponentShoutCount,
                          winTriggerCount: model.opponentWinCount,
                          loseTriggerCount: model.opponentLoseCount,
                          isActive: stageActive
                        )
                        .frame(height: avatarH, alignment: .bottom)

                        StagePodiumView(
                          podiumId: matchStage.opponentPodiumId,
                          height: podiumH
                        )
                        .offset(x: isCompactSE ? 10 : 14, y: 2)
                      }
                      .scaleEffect(isOppWinner ? 1.06 : (isYouWinner ? 0.90 : 1.0), anchor: .bottom)
                      .offset(y: isYouWinner ? 10 : 0)
                      .zIndex(isOppWinner ? 2 : 1)
                    }
                    .padding(.horizontal, isCompactSE ? 14 : 24)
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
                        avatarHeight: avatarH,
                        isDarkBackdrop: hostStageLook.resolvedThemeForRendering.isDarkBackdrop
                      )
                      .id(resolution.turnIndex)
                    }
                  }
                  .frame(width: stageW, height: stageH, alignment: .bottom)

                  // Quiet Home/Away Host stage badge when server provided a known host and not reconnecting
                  if !model.isRevealingTurn,
                    !model.isReconnectingOnline,
                    let host = matchStage.host,
                    model.isOnlineMatch
                      || hostStageLook.themeId != StageCatalog.standardBroadsheetId
                  {
                    VStack {
                      HStack {
                        Spacer(minLength: 0)
                        stageHostBadge(stage: matchStage, host: host)
                      }
                      .padding(.horizontal, 14)
                      .padding(.top, 6)
                      Spacer(minLength: 0)
                    }
                    .frame(width: stageW, height: stageH)
                  }

                  // Reserved top-center stage overlay for online countdown / reconnect & opponent Locked badge
                  if model.isOnlineMatch {
                    onlineStageOverlay(
                      stageW: stageW, stageH: stageH, maxWidth: contentMaxW,
                      isCompactSE: isCompactSE, isRegular: isRegular)
                  }

                  if model.isRevealingTurn, let resolution = model.lastResolution {
                    VStack(spacing: 0) {
                      revealMatchupPill(resolution: resolution)
                        .padding(.top, isCompactSE ? 18 : 28)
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .disabled(hasDebateModal)
            .accessibilityHidden(hasDebateModal)

            // 3. Floating non-shifting error banner overlay (motion-presence compliant!)
            if let errorMessage = model.errorMessage, !hasDebateModal {
              VStack {
                SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
                  .frame(maxWidth: contentMaxW)
                  .padding(.horizontal, 16)
                  .padding(.top, 8)
                Spacer(minLength: 0)
              }
              .zIndex(15)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: w, height: h)

        // 4. Full-screen modal overlays covering PlaybillMarqueeHeader and theater stage alike
        if model.isShowingRoadmap, let state = model.visibleState {
          Color.black.opacity(0.24)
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

        // 5. Online Forfeit Confirmation Dialog
        if model.isShowingForfeitConfirm {
          ForfeitConfirmDialog(
            onStay: { model.dismissForfeitConfirmation() },
            onForfeit: { model.confirmForfeitMatch() }
          )
          .zIndex(25)
        }

        // 6. Online Connection Stopped Dialog (explicit Home & Retry)
        if let stopped = model.connectionStoppedNotice {
          ConnectionStoppedDialog(
            message: stopped.message,
            canRetry: stopped.canRetry,
            onHome: { model.exitStoppedOnlineMatchToHome() },
            onRetry: { model.retryStoppedOnlineMatch() }
          )
          .zIndex(26)
        }
      }
      .frame(width: w, height: h)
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

  private func stageHostBadge(stage: ClientMatchStage, host: RelativeStageHost) -> some View {
    let knownTheme = StageCatalog.theme(id: stage.activeThemeId)
    let themeLabel = knownTheme?.shortLabel ?? "Update to see"
    let themeSpoken = knownTheme?.displayName ?? "Update to see new stage"
    let hostPrefix = host == .you ? "HOME" : "AWAY"
    let hostSpoken = host == .you ? "Home" : "Away"

    return HStack(spacing: 4) {
      Image(systemName: host == .you ? "house.fill" : "theatermasks.fill")
        .font(.caption2.weight(.bold))
        .foregroundStyle(host == .you ? theme.palette.youGold : theme.palette.oppCobalt)
      Text("\(hostPrefix) · \(themeLabel)")
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
    }
    .padding(.horizontal, 9)
    .padding(.vertical, 4)
    .background(theme.palette.vellumElevated.opacity(0.94), in: Capsule())
    .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(hostSpoken) stage, \(themeSpoken)")
    .accessibilityIdentifier("debate.stageHostBadge")
  }

  // MARK: - Online Stage Overlays (Countdown, Reconnect, Opponent Locked, Nameplates)

  private func onlineStageOverlay(
    stageW: CGFloat, stageH: CGFloat, maxWidth: CGFloat, isCompactSE: Bool, isRegular: Bool
  ) -> some View {
    VStack(spacing: 0) {
      // Reserved top-center slot (zero layout shift between countdown and reconnecting!)
      TimelineView(.periodic(from: .now, by: 0.25)) { _ in
        let seconds = model.remainingTurnSeconds() ?? 0
        let formattedTime = String(format: "0:%02d", min(99, max(0, seconds)))
        let isUrgent = seconds <= 5 && !model.isRevealingTurn

        HStack(spacing: 6) {
          if model.isReconnectingOnline {
            ProgressView()
              .controlSize(.mini)
              .tint(theme.palette.loseCrimson)
            Text("Reconnecting · Picks paused")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.loseCrimson)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
          }

          if model.board?.deadline != nil && !model.isRevealingTurn {
            Text(formattedTime)
              .font(theme.typography.hudPill)
              .monospacedDigit()
              .foregroundStyle(isUrgent ? theme.palette.urgentCrimson : theme.palette.inkPrimary)
              .accessibilityIdentifier("debate.countdownLabel")
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 30)
        .background {
          if model.isReconnectingOnline || (model.board?.deadline != nil && !model.isRevealingTurn)
          {
            Capsule()
              .fill(theme.palette.vellumElevated)
              .overlay(
                Capsule().stroke(
                  model.isReconnectingOnline || isUrgent
                    ? theme.palette.urgentCrimson.opacity(0.65)
                    : theme.palette.hairline,
                  lineWidth: 1
                )
              )
              .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("debate.onlineStatusPill")
      }
      .padding(.top, isRegular ? 22 : (isCompactSE ? 6 : 10))

      // Opponent Locked badge positioned above rival without shifting layout
      HStack {
        Spacer()
        if model.isOpponentLockedCurrentTurn && !model.isRevealingTurn {
          HStack(spacing: 4) {
            Image(systemName: "lock.fill")
              .font(.caption2.weight(.bold))
            Text("Locked")
              .font(theme.typography.jewelBadge)
          }
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(theme.palette.oppCobalt, in: Capsule())
          .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
          .accessibilityIdentifier("debate.opponentLockedBadge")
        }
      }
      .frame(height: 26)
      .padding(.horizontal, isCompactSE ? 14 : 22)
      .padding(.top, 4)

      Spacer(minLength: 0)

      // Stage nameplates inset cleanly inside the floor corridor between the two outer podiums
      HStack(spacing: 8) {
        Spacer(minLength: isCompactSE ? 44 : 58)

        stageNameplate(
          name: model.board?.yourUsername ?? "You",
          accent: theme.palette.youGold,
          isConnected: !model.isReconnectingOnline,
          showPresenceDot: false
        )
        .accessibilityIdentifier("debate.yourNameplate")

        Spacer(minLength: 8)

        stageNameplate(
          name: model.board?.opponentUsername ?? model.board?.opponentName ?? "Rival",
          accent: theme.palette.oppCobalt,
          isConnected: model.isOpponentConnected,
          showPresenceDot: true
        )
        .accessibilityIdentifier("debate.opponentNameplate")

        Spacer(minLength: isCompactSE ? 44 : 58)
      }
      .padding(.bottom, 6)
    }
    .frame(maxWidth: min(stageW, maxWidth))
    .frame(height: stageH)
    .frame(width: stageW)
    .allowsHitTesting(false)
  }

  private func stageNameplate(
    name: String,
    accent: Color,
    isConnected: Bool,
    showPresenceDot: Bool
  ) -> some View {
    Text(name)
      .font(theme.typography.jewelBadge)
      .foregroundStyle(theme.palette.inkPrimary)
      .lineLimit(1)
      .minimumScaleFactor(0.72)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(theme.palette.vellumElevated.opacity(0.95), in: Capsule())
      .overlay(Capsule().stroke(accent.opacity(0.65), lineWidth: 1))
      .overlay(alignment: .topTrailing) {
        if showPresenceDot {
          Circle()
            .fill(isConnected ? theme.palette.winEmerald : theme.palette.loseCrimson)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
            .offset(x: 2, y: -2)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        showPresenceDot
          ? "\(name), \(isConnected ? "connected" : "disconnected")"
          : name
      )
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

      // Clean 5-Wedge Brass Pinwheel (dimmed & disabled while reconnecting, expired, or locked)
      TimelineView(
        .periodic(
          from: .now,
          by: model.isOnlineMatch && model.board?.deadline != nil ? 0.25 : 60
        )
      ) { _ in
        let isExpired = model.isTurnDeadlineExpired()
        let wheelActive =
          !model.isRevealingTurn && !model.isShowingRoadmap && !model.isReconnectingOnline
          && !model.isMyPickLockedCurrentTurn && !isExpired
        VStack(spacing: isCompactSE ? 4 : 7) {
          BrassPinwheelView(
            anchor: model.currentAnchor,
            playerBase: model.currentPlayerBase,
            opponentBase: model.currentOpponentBase,
            focused: model.focusedIdeology,
            rules: model.rules,
            diameter: wheelDiameter,
            isEnabled: wheelActive,
            onTapSlice: { model.tapPinwheelSlice($0) },
            onTapCast: { model.castFocusedIdeology() }
          )
          .opacity(
            model.isReconnectingOnline
              ? 0.45
              : (model.isMyPickLockedCurrentTurn || isExpired ? 0.65 : 1.0)
          )

          // Single clean rotation or hold status caption
          HStack(spacing: 5) {
            if !isExpired && !model.isMyPickLockedCurrentTurn,
              let dir = model.focusedTransition?.direction, dir != .hold
            {
              Image(systemName: dir == .left ? "arrow.clockwise" : "arrow.counterclockwise")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.youGoldDeep)
            }
            Text(model.pinwheelCaption)
              .foregroundStyle(
                isExpired
                  ? theme.palette.loseCrimson
                  : (model.focusedIdeology == nil || model.isMyPickLockedCurrentTurn
                    ? theme.palette.inkSecondary
                    : theme.palette.youGoldDeep)
              )
          }
          .accessibilityIdentifier("debate.pinwheelCaption")
          .font(theme.typography.caption)
          .dynamicTypeSize(...(isCompactSE ? DynamicTypeSize.large : DynamicTypeSize.xLarge))
          .lineLimit(1)
          .minimumScaleFactor(0.72)
          .opacity(model.isReconnectingOnline ? 0 : 1)
          .padding(.horizontal, 14)
          .padding(.bottom, isCompactSE ? 10 : 14)
        }
      }
    }
    .frame(maxWidth: .infinity)
    .editorialPaperSheet(shadowOpacity: 0.09)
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
            .foregroundStyle(theme.palette.inkOnDark)
        } else if oppWon {
          Image(systemName: "xmark.circle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.loseCrimson)
        }
        Text(youText)
          .strikethrough(oppWon, color: theme.palette.loseCrimson)
      }
      .font(theme.typography.jewelBadge)
      .foregroundStyle(oppWon ? theme.palette.inkSecondary : theme.palette.inkOnDark)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(
        oppWon ? theme.palette.lockedStone : theme.palette.youGold,
        in: Capsule()
      )
      .overlay {
        if youWon {
          Capsule().stroke(theme.palette.inkPrimary.opacity(0.45), lineWidth: 1.5)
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
    .editorialFloatingPill()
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
    .editorialPaperSheet(shadowOpacity: 0.10)
  }
}
