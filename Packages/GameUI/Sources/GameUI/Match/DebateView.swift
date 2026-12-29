import GameCore
import SwiftUI

/// Non-scrolling Debate & Reveal arena.
/// A full-height theater stage keeps both candidates 100% stationary between Turn and Reveal
/// while a frosted translucent editorial tray floats over the lower stage during picks.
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
      let bottomSafeInset = proxy.safeAreaInsets.bottom
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w
      let arena = model.debugArenaPresetOverride ?? theme.debateArena
      let effectiveTheme =
        arena == theme.debateArena ? theme : theme.withDebateArena(arena)
      let typeScale = UnifiedDebateTypeScale.resolve(
        isCompactSE: isCompactSE,
        isRegular: isRegular
      )
      let isDualCurtain = arena.curtainStyle == .dualCurtain
      let isVelvetCurtain = arena.curtainStyle == .velvetCurtain

      let hasDebateModal =
        model.isShowingRoadmap || model.isShowingForfeitConfirm
        || model.connectionStoppedNotice != nil

      // Perspective stage floor sweeps across the lower ~43% so candidates stand tall in the upper
      // stage while their knees, shoes, and oak boards softly ghost through the frosted overlay tray.
      // Neither height nor vertical position changes between Turn and Reveal (zero jump!).
      let floorFraction: CGFloat = isRegular ? 0.38 : arena.floorHeightFraction
      let floorH = max(210, h * floorFraction)
      let avatarFraction: CGFloat =
        if isRegular {
          arena.avatarHeightFractionRegular
        } else if isCompactSE {
          arena.avatarHeightFractionSE
        } else {
          arena.avatarHeightFractionPhone
        }
      let standFraction: CGFloat =
        if isRegular {
          arena.avatarStandBottomFractionRegular
        } else if isCompactSE {
          arena.avatarStandBottomFractionSE
        } else {
          arena.avatarStandBottomFractionPhone
        }
      let avatarH = min(
        max(255, h * avatarFraction),
        isRegular ? 560 : 410
      )
      // Explicitly size AvatarView to its 680:880 artboard aspect ratio so two side-by-side
      // candidates grow dramatically larger instead of getting width-clamped by HStack.
      let avatarW = avatarH * (680.0 / 880.0)
      let avatarOverlap = -avatarW * arena.avatarOverlapFraction
      let avatarBottomPadding = h * standFraction
      let isYouWinner = model.lastResolution?.winner == .you
      let isOppWinner = model.lastResolution?.winner == .opponent

      ZStack(alignment: .bottom) {
        // Layer 1: Unified Light Surreal 1920s Theater backdrop
        TheaterStageBackdrop(
          route: model.activeRoute,
          showBoardFloor: false,
          dimmed: model.isShowingRoadmap,
          spotlightSide: spotlightSide
        )

        // Layer 2: Fixed Full-Height Stage Layer (100% stationary across Turn <-> Reveal)
        ZStack(alignment: .bottom) {
          StageFloorBand(
            height: floorH,
            horizontalInset: effectiveTheme.curtainWidth(
              for: model.activeRoute, containerWidth: w)
          )

          ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: avatarOverlap) {
              AvatarView(
                look: model.playerLook,
                pose: model.playerPose,
                mirrored: true,
                shoutTriggerCount: model.playerShoutCount,
                winTriggerCount: model.playerWinCount,
                loseTriggerCount: model.playerLoseCount,
                isActive: !hasDebateModal
              )
              .frame(width: avatarW, height: avatarH, alignment: .bottom)
              .scaleEffect(isYouWinner ? 1.05 : (isOppWinner ? 0.91 : 1.0), anchor: .bottom)
              .offset(y: isOppWinner ? 10 : 0)
              .zIndex(isYouWinner ? 2 : 1)

              AvatarView(
                look: model.opponentLook,
                pose: model.opponentPose,
                mirrored: false,
                shoutTriggerCount: model.opponentShoutCount,
                winTriggerCount: model.opponentWinCount,
                loseTriggerCount: model.opponentLoseCount,
                isActive: !hasDebateModal
              )
              .frame(width: avatarW, height: avatarH, alignment: .bottom)
              .scaleEffect(isOppWinner ? 1.05 : (isYouWinner ? 0.91 : 1.0), anchor: .bottom)
              .offset(y: isYouWinner ? 10 : 0)
              .zIndex(isOppWinner ? 2 : 1)
            }
            .padding(.bottom, avatarBottomPadding)

            if model.isRevealingTurn, let resolution = model.lastResolution {
              let deltaVal =
                resolution.winner == .you
                ? HalfPointFormatter.formatDelta(resolution.yourDeltaHalfPoints)
                : HalfPointFormatter.formatDelta(resolution.opponentDeltaHalfPoints)
              let burstShiftX: CGFloat =
                switch resolution.winner {
                case .you: isRegular ? 64 : 44
                case .opponent: isRegular ? -64 : -44
                case .none: 0
                }
              RevealSurrealOverlay(
                winner: resolution.winner,
                deltaText: deltaVal,
                avatarHeight: avatarH * (resolution.winner == .none ? 0.88 : 0.62)
              )
              .offset(x: burstShiftX, y: -12)
              .padding(.bottom, avatarBottomPadding)
              .id(resolution.turnIndex)
            }
          }
          .frame(width: min(w, contentMaxW), height: h, alignment: .bottom)

          // Online stage overlays (flanking nameplates + separate countdown/reconnecting row)
          if model.isOnlineMatch {
            onlineStageOverlay(
              stageW: min(w, contentMaxW),
              stageH: h,
              isCompactSE: isCompactSE,
              isRegular: isRegular,
              topValanceActive: isDualCurtain && !model.isRevealingTurn
            )
          }

          // Upper-stage reveal matchup pill (Row 2 countdown hides during reveal so 80/90 clears starburst)
          if model.isRevealingTurn, let resolution = model.lastResolution {
            VStack(spacing: 0) {
              revealMatchupPill(resolution: resolution)
                .padding(
                  .top, model.isOnlineMatch ? (isCompactSE ? 80 : 90) : (isCompactSE ? 52 : 66)
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
              Spacer(minLength: 0)
            }
            .frame(width: min(w, contentMaxW), height: h)
            .allowsHitTesting(false)
          }
        }
        .frame(width: w, height: h, alignment: .bottom)
        .clipped()
        .disabled(hasDebateModal)
        .accessibilityHidden(hasDebateModal)

        // Top HUD pinned cleanly at the top edge (+ hanging Question Valance in Concept 2 Dual Curtain)
        VStack(spacing: isCompactSE ? 8 : 10) {
          topHUDRow(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 4 : 8)

          if isDualCurtain && !model.isRevealingTurn {
            TopQuestionValanceBanner(
              promptHeadline: model.currentPrompt.headline,
              typeScale: typeScale,
              isCompactSE: isCompactSE,
              isRegular: isRegular
            )
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, isCompactSE ? 8 : 12)
            .transition(.move(edge: .top).combined(with: .opacity))
          }

          Spacer(minLength: 0)
        }
        .frame(width: w, height: h)
        .disabled(hasDebateModal)
        .accessibilityHidden(hasDebateModal)

        // Layer 3: Rising/Falling 1920s Theater Debate Curtain / Reveal Curtain + Stage Comic Bubble
        VStack(spacing: 0) {
          Spacer(minLength: 0)
          if model.isRevealingTurn {
            VStack(spacing: isCompactSE ? 18 : 26) {
              if arena.revealBubbleStyle == .winnerOnStage,
                let punchline = model.revealPunchline
              {
                revealSpeechBubble(
                  punchline: punchline,
                  typeScale: typeScale,
                  isCompactSE: isCompactSE
                )
                .frame(maxWidth: contentMaxW)
                .padding(.horizontal, isCompactSE ? 14 : 22)
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
              }

              revealFooterSheet(
                contentMaxW: contentMaxW,
                isCompactSE: isCompactSE,
                isVelvetCurtain: isVelvetCurtain,
                typeScale: typeScale,
                arena: arena,
                bottomSafeInset: bottomSafeInset
              )
            }
            .frame(maxWidth: .infinity)
            .transition(.move(edge: .bottom).combined(with: .opacity))
          } else {
            pinwheelCurtainSheet(
              containerWidth: min(w, contentMaxW),
              containerHeight: h,
              contentMaxW: contentMaxW,
              isCompactSE: isCompactSE,
              isRegular: isRegular,
              isDualCurtain: isDualCurtain,
              isVelvetCurtain: isVelvetCurtain,
              typeScale: typeScale,
              arena: arena,
              bottomSafeInset: bottomSafeInset
            )
            .frame(maxWidth: .infinity)
            .transition(.move(edge: .bottom).combined(with: .opacity))
          }
        }
        .frame(width: w, height: h)
        .disabled(hasDebateModal)
        .accessibilityHidden(hasDebateModal)

        // 4. Floating non-shifting error banner overlay (motion-presence compliant!)
        if let errorMessage = model.errorMessage, !hasDebateModal {
          VStack {
            SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
              .frame(maxWidth: contentMaxW)
              .padding(.horizontal, 16)
              .padding(.top, isCompactSE ? 58 : 70)
            Spacer(minLength: 0)
          }
          .zIndex(15)
        }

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
          .padding(.top, isCompactSE ? 58 : 66)
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .zIndex(20)
        }

        // 6. Online Forfeit Confirmation Dialog
        if model.isShowingForfeitConfirm {
          ForfeitConfirmDialog(
            onStay: { model.dismissForfeitConfirmation() },
            onForfeit: { model.confirmForfeitMatch() }
          )
          .zIndex(25)
        }

        // 7. Online Connection Stopped Dialog (explicit Home & Retry)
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
    HStack(spacing: isCompactSE ? 6 : 8) {
      if model.isOnlineMatch {
        Button {
          model.openForfeitConfirmation()
        } label: {
          Text("Quit")
            .font(theme.typography.hudPill)
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, isCompactSE ? 10 : 12)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .editorialFloatingPill()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("debate.quitButton")
        .accessibilityLabel("Quit and forfeit debate")
      }

      Button {
        model.openRoadmap()
      } label: {
        HStack(spacing: 5) {
          Text(model.compactCategoryProgressLabel)
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

          Image(systemName: "chevron.down")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(theme.palette.youGold)
        }
        .padding(.horizontal, isCompactSE ? 9 : 13)
        .frame(minHeight: theme.metrics.minTapTarget)
        .editorialFloatingPill()
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("debate.roadmapButton")
      .accessibilityLabel("Topic roadmap, \(model.compactCategoryProgressLabel)")

      Spacer(minLength: 4)

      VStack(spacing: 3) {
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

        // Razor-thin bipartisan crowd-swing hairline showing who currently commands the floor
        crowdSwingBar
      }
      .padding(.horizontal, isCompactSE ? 9 : 13)
      .frame(minHeight: theme.metrics.minTapTarget)
      .editorialFloatingPill()
      .accessibilityIdentifier("debate.scoreLabel")
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        "Score, you \(model.playerScoreText), opponent \(model.opponentScoreText)")
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private var crowdSwingBar: some View {
    let youPts = max(
      0, model.matchEnding?.yourTotalHalfPoints ?? model.visibleState?.myHalfPoints ?? 0)
    let oppPts = max(
      0, model.matchEnding?.opponentTotalHalfPoints ?? model.visibleState?.opponentHalfPoints ?? 0)
    let total = youPts + oppPts
    let youShare: CGFloat = total == 0 ? 0.5 : CGFloat(youPts) / CGFloat(total)

    return GeometryReader { barProxy in
      let barW = barProxy.size.width
      HStack(spacing: 1) {
        Capsule()
          .fill(theme.palette.youGold)
          .frame(width: max(4, barW * youShare - 0.5))
        Capsule()
          .fill(theme.palette.oppCobalt)
          .frame(maxWidth: .infinity)
      }
    }
    .frame(height: 3)
    .frame(maxWidth: 118)
    .accessibilityHidden(true)
  }

  // MARK: - Online Stage Overlays (Nameplates under HUD, Countdown, Reconnect, Opponent Locked)

  private func onlineStageOverlay(
    stageW: CGFloat,
    stageH: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool,
    topValanceActive: Bool
  ) -> some View {
    let baseTop: CGFloat = isRegular ? 64 : (isCompactSE ? 54 : 58)
    let valanceOffset: CGFloat = topValanceActive ? (isCompactSE ? 80 : 88) : 0

    return VStack(spacing: 4) {
      // Row 1: Flanking stage nameplates (never collided by wide Reconnecting pill!)
      HStack(spacing: 8) {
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
      }
      .padding(.horizontal, isCompactSE ? 12 : 16)
      .padding(.top, baseTop + valanceOffset)

      // Row 2: Dedicated centered countdown/reconnecting status pill + trailing Opponent Locked pill
      ZStack {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
          let seconds = model.remainingTurnSeconds() ?? 0
          let formattedTime = String(format: "0:%02d", min(99, max(0, seconds)))
          let isUrgent = seconds <= 5 && !model.isRevealingTurn

          HStack(spacing: 6) {
            if model.isReconnectingOnline {
              ProgressView()
                .controlSize(.mini)
                .tint(theme.palette.loseCrimson)
              Text("Reconnecting")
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
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .frame(minHeight: 28)
          .background {
            if model.isReconnectingOnline
              || (model.board?.deadline != nil && !model.isRevealingTurn)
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

        if model.isOpponentLockedCurrentTurn && !model.isRevealingTurn
          && !model.isReconnectingOnline
        {
          HStack {
            Spacer()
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
      }
      .frame(minHeight: 28)
      .padding(.horizontal, isCompactSE ? 12 : 16)

      Spacer(minLength: 0)
    }
    .frame(width: stageW, height: stageH)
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
      .padding(.horizontal, 9)
      .padding(.vertical, 4.5)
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

  // MARK: - Rising/Falling 1920s Theater Debate Curtain

  private func pinwheelCurtainSheet(
    containerWidth: CGFloat,
    containerHeight: CGFloat,
    contentMaxW: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool,
    isDualCurtain: Bool,
    isVelvetCurtain: Bool,
    typeScale: UnifiedDebateTypeScale,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let maxWheelByWidth = containerWidth - (isCompactSE ? 76 : 82)
    let maxWheelByHeight =
      containerHeight * (isCompactSE ? 0.30 : (isRegular ? 0.30 : 0.315))
    let maxCap: CGFloat =
      isRegular ? arena.wheelMaxDiameterRegular : arena.wheelMaxDiameterPhone
    let minDiameter: CGFloat = isCompactSE ? 196 : 238
    let wheelDiameter = min(max(minDiameter, min(maxWheelByWidth, maxWheelByHeight)), maxCap)

    let primaryTextColor = isVelvetCurtain ? theme.palette.creamOnVelvet : theme.palette.inkPrimary
    let mutedTextColor =
      isVelvetCurtain ? theme.palette.creamMutedOnVelvet : theme.palette.inkMuted
    let secondaryTextColor =
      isVelvetCurtain ? theme.palette.creamMutedOnVelvet : theme.palette.inkSecondary
    let ornamentTextColor =
      isVelvetCurtain ? theme.palette.warmGoldOnVelvet : theme.palette.brassGoldDeep
    let ornamentRuleColor =
      isVelvetCurtain ? theme.palette.warmGoldOnVelvet : theme.palette.brassGoldMid
    let activeHintColor =
      isVelvetCurtain ? theme.palette.warmGoldOnVelvet : theme.palette.youGoldDeep
    let errorTextColor = isVelvetCurtain ? theme.palette.coralOnVelvet : theme.palette.loseCrimson

    return TimelineView(
      .periodic(
        from: .now,
        by: model.isOnlineMatch && model.board?.deadline != nil ? 0.25 : 60
      )
    ) { _ in
      let isExpired = model.isTurnDeadlineExpired()
      let wheelActive =
        !model.isRevealingTurn && !model.isShowingRoadmap && !model.isReconnectingOnline
        && !model.isMyPickLockedCurrentTurn && !isExpired
      let rebuttal = model.focusedRebuttal

      VStack(spacing: isCompactSE ? 4 : 5) {
        // 1. Moderator Question (2–3 lines fixed height) — lives here in Concepts 1 & 3;
        //    in Concept 2 (Dual Curtain) it hangs overhead from the top proscenium valance.
        if !isDualCurtain {
          Text(model.currentPrompt.headline)
            .font(typeScale.promptFont)
            .foregroundStyle(primaryTextColor)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.76)
            .frame(
              maxWidth: .infinity,
              minHeight: typeScale.promptSlotHeight,
              maxHeight: typeScale.promptSlotHeight,
              alignment: .center
            )
            .padding(.horizontal, isCompactSE ? 16 : 22)
            .accessibilityIdentifier("debate.promptHeadline")
        }

        // 2. Art Deco Playbill Ornament Seal + Live Crowd Cue (zero wireframe header boxes!)
        Group {
          if let rebuttal {
            let tint = loyaltyTint(for: rebuttal.loyaltyTier, isVelvetCurtain: isVelvetCurtain)
            EditorialOrnamentHeader(
              stamp: rebuttal.loyaltyTier.badgeLabel,
              stampIdentifier: "debate.loyaltyBadge",
              crowdCue: rebuttal.loyaltyTier.crowdCue,
              crowdCueIdentifier: "debate.crowdCue",
              accentColor: tint,
              ruleColor: tint.opacity(0.75),
              typeScale: typeScale
            )
          } else if model.isReconnectingOnline {
            EditorialOrnamentHeader(
              stamp: "CHAMBER TELEGRAPH",
              stampIdentifier: "debate.reconnectingStamp",
              crowdCue: nil,
              crowdCueIdentifier: nil,
              accentColor: errorTextColor,
              ruleColor: errorTextColor.opacity(0.75),
              typeScale: typeScale
            )
          } else {
            EditorialOrnamentHeader(
              stamp: "OPENING FLOOR",
              stampIdentifier: "debate.floorStamp",
              crowdCue: nil,
              crowdCueIdentifier: nil,
              accentColor: ornamentTextColor,
              ruleColor: ornamentRuleColor.opacity(0.78),
              typeScale: typeScale
            )
          }
        }
        .padding(.top, isDualCurtain ? 6 : 0)
        .padding(.horizontal, isCompactSE ? 18 : 24)

        // 3. Fixed-height Editorial Rebuttal Quote (2–3 lines max, unified serif scale, zero box chrome!)
        Group {
          if let rebuttal {
            Text("\u{201C}\(rebuttal.line)\u{201D}")
              .font(typeScale.rebuttalFont)
              .foregroundStyle(primaryTextColor)
              .multilineTextAlignment(.center)
              .lineLimit(3)
              .minimumScaleFactor(0.78)
              .accessibilityIdentifier("debate.rebuttalLine")
          } else {
            Text(
              model.isReconnectingOnline
                ? "Holding your seat while the telegraph wire restores…"
                : "The gallery hushes as the moderator calls the question…"
            )
            .font(typeScale.rebuttalFont)
            .italic()
            .foregroundStyle(model.isReconnectingOnline ? errorTextColor : mutedTextColor)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.80)
            .accessibilityIdentifier("debate.rebuttalPlaceholder")
          }
        }
        .frame(
          maxWidth: .infinity,
          minHeight: typeScale.rebuttalSlotHeight,
          maxHeight: typeScale.rebuttalSlotHeight,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 16 : 24)

        // 4. Integrated Turn / Wheel Rotation Cue right above the brass bezel
        HStack(spacing: 4) {
          if !isExpired && !model.isMyPickLockedCurrentTurn && !model.isReconnectingOnline,
            let dir = model.focusedTransition?.direction, dir != .hold
          {
            Image(systemName: dir == .left ? "arrow.clockwise" : "arrow.counterclockwise")
              .font(typeScale.hintFont.weight(.bold))
              .foregroundStyle(activeHintColor)
          }
          Text(
            model.isReconnectingOnline
              ? "Picks resume automatically once connected"
              : model.pinwheelCaption
          )
          .foregroundStyle(
            isExpired || model.isReconnectingOnline
              ? errorTextColor
              : (model.focusedIdeology == nil || model.isMyPickLockedCurrentTurn
                ? secondaryTextColor
                : activeHintColor)
          )
        }
        .font(typeScale.hintFont)
        .lineLimit(1)
        .minimumScaleFactor(0.74)
        .frame(height: 15)
        .padding(.horizontal, 16)
        .accessibilityIdentifier("debate.pinwheelCaption")

        // 5. Heirloom Brass Pinwheel lowered tightly against the bottom safe area
        BrassPinwheelView(
          anchor: model.currentAnchor,
          playerBase: model.currentPlayerBase,
          opponentBase: model.currentOpponentBase,
          focused: model.focusedIdeology,
          lockedInPick: model.isMyPickLockedCurrentTurn ? model.visibleState?.myPendingMove : nil,
          rules: model.rules,
          diameter: wheelDiameter,
          isEnabled: wheelActive,
          onTapSlice: { model.tapPinwheelSlice($0) },
          onTapCast: { model.castFocusedIdeology() }
        )
        .opacity(model.isReconnectingOnline ? (isVelvetCurtain ? 0.86 : 0.78) : 1.0)
        .padding(.bottom, isCompactSE ? 6 : 2)
      }
      .frame(maxWidth: contentMaxW)
      .padding(.top, isCompactSE ? 18 : 22)
      .dynamicTypeSize(...typeScale.dynamicTypeCap)
    }
    .frame(maxWidth: .infinity)
    .background {
      TheaterCurtainSurface(
        arena: arena,
        bottomSafeInset: bottomSafeInset,
        shadowOpacity: isVelvetCurtain ? 0.24 : 0.12
      )
    }
  }

  private func loyaltyTint(for tier: LoyaltyTier, isVelvetCurtain: Bool) -> Color {
    if isVelvetCurtain {
      switch tier {
      case .trueBeliever: theme.palette.warmGoldOnVelvet
      case .pivot: theme.palette.creamMutedOnVelvet
      case .betrayal: theme.palette.coralOnVelvet
      }
    } else {
      switch tier {
      case .trueBeliever: theme.palette.youGold
      case .pivot: theme.palette.inkSecondary
      case .betrayal: theme.palette.loseCrimson
      }
    }
  }

  // MARK: - Reveal Matchup Pill, Editorial Speech Bubble & Lowered Reveal Curtain

  private func revealSpeechBubble(
    punchline: RevealPunchline,
    typeScale: UnifiedDebateTypeScale,
    isCompactSE: Bool
  ) -> some View {
    let borderColor: Color =
      switch punchline.speaker {
      case .you: theme.palette.youGold
      case .opponent: theme.palette.oppCobalt
      case .none: theme.palette.brassGoldMid
      }
    let pointerAlignment: HorizontalAlignment =
      switch punchline.speaker {
      case .you: .leading
      case .opponent: .trailing
      case .none: .center
      }

    return HStack(spacing: 0) {
      if punchline.speaker == .opponent {
        Spacer(minLength: 24)
      }

      VStack(alignment: pointerAlignment, spacing: 0) {
        // Crisp upward comic speech-bubble tail pointing directly up toward the winning candidate
        if punchline.speaker != .none {
          SpeechBubbleTailShape(pointsLeft: punchline.speaker == .you)
            .fill(theme.palette.curtainLinenBase.opacity(0.98))
            .overlay(
              SpeechBubbleTailShape(pointsLeft: punchline.speaker == .you)
                .stroke(borderColor, lineWidth: 1.8)
            )
            .frame(width: 16, height: 9)
            .padding(
              punchline.speaker == .you ? .leading : .trailing,
              64
            )
            .offset(y: 1.5)
            .zIndex(1)
        }

        VStack(alignment: .leading, spacing: 3) {
          if let tier = punchline.loyaltyTier, tier == .betrayal {
            Text(tier.badgeLabel)
              .font(typeScale.stampFont)
              .tracking(0.5)
              .foregroundStyle(theme.palette.loseCrimson)
              .lineLimit(1)
              .minimumScaleFactor(0.80)
          }

          Text("\u{201C}\(punchline.line)\u{201D}")
            .font(typeScale.rebuttalFont)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(punchline.speaker == .none ? .center : .leading)
            .lineLimit(3)
            .minimumScaleFactor(0.80)
        }
        .padding(.horizontal, isCompactSE ? 12 : 16)
        .padding(.vertical, isCompactSE ? 8 : 10)
        .background(
          LinearGradient(
            colors: [
              theme.palette.vellumElevated.opacity(0.98),
              theme.palette.curtainLinenBase.opacity(0.96),
            ],
            startPoint: .top,
            endPoint: .bottom
          ),
          in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 16)
            .stroke(borderColor, lineWidth: 1.8)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 13)
            .stroke(theme.palette.brassGoldMid.opacity(0.42), lineWidth: 0.8)
            .padding(3)
        )
        .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
      }
      .frame(maxWidth: isCompactSE ? 268 : 316)

      if punchline.speaker == .you {
        Spacer(minLength: 24)
      }
    }
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
    .accessibilityIdentifier("debate.revealSpeechBubble")
  }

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

  private func revealFooterSheet(
    contentMaxW: CGFloat,
    isCompactSE: Bool,
    isVelvetCurtain: Bool,
    typeScale: UnifiedDebateTypeScale,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let winner: RelativeWinner = model.lastResolution?.winner ?? .none
    let headlineColor: Color =
      if isVelvetCurtain {
        switch winner {
        case .you: theme.palette.emeraldOnVelvet
        case .opponent: theme.palette.coralOnVelvet
        case .none: theme.palette.creamOnVelvet
        }
      } else {
        switch winner {
        case .you: theme.palette.winEmerald
        case .opponent: theme.palette.loseCrimson
        case .none: theme.palette.inkPrimary
        }
      }
    let subtitleColor =
      isVelvetCurtain ? theme.palette.creamMutedOnVelvet : theme.palette.inkSecondary
    let subtitleText: String =
      if arena.revealBubbleStyle == .inFooter, let punchline = model.revealPunchline {
        "\u{201C}\(punchline.line)\u{201D}"
      } else {
        model.revealSubtitle
      }

    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(model.revealTitle)
          .font(typeScale.promptFont)
          .foregroundStyle(headlineColor)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
          .accessibilityIdentifier("debate.revealHeadline")

        Text(subtitleText)
          .font(typeScale.hintFont)
          .foregroundStyle(subtitleColor)
          .lineLimit(arena.revealBubbleStyle == .inFooter ? 2 : 1)
          .minimumScaleFactor(0.80)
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
        .foregroundStyle(isVelvetCurtain ? theme.palette.hudEspresso : theme.palette.inkOnDark)
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background {
          if isVelvetCurtain {
            Capsule().fill(
              LinearGradient(
                colors: [theme.palette.brassGoldBright, theme.palette.brassGoldMid],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
          } else {
            Capsule().fill(theme.palette.hudEspresso)
          }
        }
      }
      .buttonStyle(.plain)
      .frame(minHeight: theme.metrics.minTapTarget)
      .accessibilityIdentifier("debate.primaryAction")
    }
    .padding(.horizontal, isCompactSE ? 16 : 20)
    .padding(.top, isCompactSE ? 20 : 24)
    .padding(.bottom, isCompactSE ? 10 : 12)
    .frame(maxWidth: contentMaxW)
    .frame(maxWidth: .infinity)
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
    .background {
      TheaterCurtainSurface(
        arena: arena,
        bottomSafeInset: bottomSafeInset,
        shadowOpacity: isVelvetCurtain ? 0.24 : 0.12
      )
    }
  }
}

/// Upward-pointing editorial comic speech-bubble tail anchored above the reveal footer.
private nonisolated struct SpeechBubbleTailShape: Shape {
  let pointsLeft: Bool

  func path(in rect: CGRect) -> Path {
    var path = Path()
    if pointsLeft {
      path.move(to: CGPoint(x: rect.minX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
      path.addLine(to: CGPoint(x: rect.minX + 2, y: rect.maxY))
    } else {
      path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX - 2, y: rect.maxY))
      path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
    }
    path.closeSubpath()
    return path
  }
}
