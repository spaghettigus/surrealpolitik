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
                case .you: isRegular ? 76 : 56
                case .opponent: isRegular ? -76 : -56
                case .none: 0
                }
              RevealSurrealOverlay(
                winner: resolution.winner,
                deltaText: deltaVal,
                avatarHeight: avatarH * (resolution.winner == .none ? 0.88 : 0.62)
              )
              .offset(x: burstShiftX, y: 0)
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
              isRegular: isRegular
            )
          }

          // Upper-stage reveal matchup pill (Row 2 countdown hides during reveal so 82/90 clears starburst)
          if model.isRevealingTurn, let resolution = model.lastResolution {
            VStack(spacing: 0) {
              revealMatchupPill(resolution: resolution)
                .padding(
                  .top, model.isOnlineMatch ? (isCompactSE ? 82 : 90) : (isCompactSE ? 56 : 68)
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

        // Top HUD pinned cleanly at the top edge
        VStack(spacing: 0) {
          topHUDRow(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 4 : 8)
          Spacer(minLength: 0)
        }
        .frame(width: w, height: h)
        .disabled(hasDebateModal)
        .accessibilityHidden(hasDebateModal)

        // Layer 3: Floating Frosted Translucent Overlay Tray / Reveal Footer + Lower-Stage Comic Bubble
        VStack(spacing: 0) {
          Spacer(minLength: 0)
          if model.isRevealingTurn {
            VStack(spacing: isCompactSE ? 10 : 14) {
              if arena.revealBubbleStyle == .winnerOnStage,
                let punchline = model.revealPunchline
              {
                revealSpeechBubble(
                  punchline: punchline,
                  isCompactSE: isCompactSE
                )
                .padding(.horizontal, isCompactSE ? 14 : 22)
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
              }

              revealFooterSheet(
                isCompactSE: isCompactSE,
                arena: arena,
                bottomSafeInset: bottomSafeInset
              )
            }
            .frame(maxWidth: contentMaxW)
            .transition(.move(edge: .bottom).combined(with: .opacity))
          } else {
            pinwheelTraySheet(
              containerWidth: min(w, contentMaxW),
              containerHeight: h,
              isCompactSE: isCompactSE,
              isRegular: isRegular,
              arena: arena,
              bottomSafeInset: bottomSafeInset
            )
            .frame(maxWidth: contentMaxW)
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
    isRegular: Bool
  ) -> some View {
    VStack(spacing: 4) {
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
      .padding(.top, isRegular ? 64 : (isCompactSE ? 54 : 58))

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

  // MARK: - Debate Floating Frosted Translucent Overlay Tray

  private func pinwheelTraySheet(
    containerWidth: CGFloat,
    containerHeight: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let maxWheelByWidth = containerWidth - (isCompactSE ? 72 : 84)
    let maxWheelByHeight =
      containerHeight * (isCompactSE ? 0.305 : (isRegular ? 0.295 : 0.295))
    let maxCap: CGFloat =
      isRegular ? arena.wheelMaxDiameterRegular : arena.wheelMaxDiameterPhone
    let minDiameter: CGFloat = isCompactSE ? 204 : 238
    let wheelDiameter = min(max(minDiameter, min(maxWheelByWidth, maxWheelByHeight)), maxCap)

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

      VStack(spacing: isCompactSE ? 4 : 6) {
        // 1. Fixed-slot Unhinged Moderator Question (2-line cap)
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
          .frame(minHeight: isCompactSE ? 38 : 44, alignment: .center)
          .dynamicTypeSize(...(isCompactSE ? DynamicTypeSize.large : DynamicTypeSize.xLarge))
          .padding(.horizontal, isCompactSE ? 14 : 20)
          .padding(.top, isCompactSE ? 10 : 12)
          .accessibilityIdentifier("debate.promptHeadline")

        // 2. Fixed-height Response + Rotation/Crowd Hint Card (zero layout shift!)
        candidateRebuttalBox(isCompactSE: isCompactSE, isExpired: isExpired)
          .padding(.horizontal, isCompactSE ? 12 : 18)

        // 3. Newspaper-tinted 5-Wedge Brass Pinwheel anchored as the lowest widget under the thumb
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
        .opacity(model.isReconnectingOnline ? 0.55 : 1.0)
        .padding(.bottom, isCompactSE ? 4 : 6)
      }
    }
    .frame(maxWidth: .infinity)
    .background {
      frostedTrayBackground(
        arena: arena,
        shadowOpacity: 0.10,
        bottomSafeInset: bottomSafeInset
      )
    }
  }

  /// Fixed-height reserved response + hints card (`steady` visual rule: zero layout shift on first tap,
  /// keeping the pinwheel anchored cleanly as the lowest widget).
  private func candidateRebuttalBox(isCompactSE: Bool, isExpired: Bool) -> some View {
    let rebuttal = model.focusedRebuttal
    let reservedHeight: CGFloat = isCompactSE ? 80 : 88

    return VStack(spacing: isCompactSE ? 3 : 4) {
      // Top micro-bar: Loyalty badge + live Debate Hall crowd reaction
      HStack(spacing: 6) {
        if let rebuttal {
          let badgeTint = loyaltyTint(for: rebuttal.loyaltyTier)
          Text(rebuttal.loyaltyTier.badgeLabel)
            .font(theme.typography.jewelBadge)
            .tracking(0.4)
            .foregroundStyle(badgeTint)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .accessibilityIdentifier("debate.loyaltyBadge")

          Spacer(minLength: 4)

          Text(rebuttal.loyaltyTier.crowdCue)
            .font(.caption2.weight(.semibold))
            .italic()
            .foregroundStyle(badgeTint.opacity(0.92))
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .accessibilityIdentifier("debate.crowdCue")
        } else if model.isReconnectingOnline {
          Text("SIGNAL LOST")
            .font(theme.typography.jewelBadge)
            .tracking(0.5)
            .foregroundStyle(theme.palette.loseCrimson)
          Spacer(minLength: 4)
          Text("Picks paused")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(theme.palette.loseCrimson)
        } else {
          Text("AT THE PODIUM")
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(theme.palette.inkMuted)
          Spacer(minLength: 4)
          Text("Gallery awaits")
            .font(.caption2.weight(.medium))
            .italic()
            .foregroundStyle(theme.palette.inkMuted)
        }
      }
      .frame(height: 15)

      // Center quote slot: strictly reserved 2-line speech area
      Group {
        if let rebuttal {
          Text("\"\(rebuttal.line)\"")
            .font(.system(isCompactSE ? .caption : .footnote, design: .serif, weight: .semibold))
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.80)
            .accessibilityIdentifier("debate.rebuttalLine")
        } else {
          Text(
            model.isReconnectingOnline
              ? "Reconnecting... picks paused"
              : "Tap a top stance on the dial to test your rebuttal..."
          )
          .font(.system(isCompactSE ? .caption : .footnote, design: .serif).italic())
          .foregroundStyle(
            model.isReconnectingOnline ? theme.palette.loseCrimson : theme.palette.inkMuted
          )
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.82)
          .accessibilityIdentifier("debate.rebuttalPlaceholder")
        }
      }
      .frame(maxWidth: .infinity, minHeight: isCompactSE ? 32 : 36, alignment: .center)

      Rectangle()
        .fill(theme.palette.hairline.opacity(0.65))
        .frame(height: 0.5)

      // Integrated bottom rotation / turn-state hint strip inside the fixed box
      HStack(spacing: 4) {
        if !isExpired && !model.isMyPickLockedCurrentTurn && !model.isReconnectingOnline,
          let dir = model.focusedTransition?.direction, dir != .hold
        {
          Image(systemName: dir == .left ? "arrow.clockwise" : "arrow.counterclockwise")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.youGoldDeep)
        }
        Text(model.isReconnectingOnline ? "Reconnecting · Picks paused" : model.pinwheelCaption)
          .foregroundStyle(
            isExpired || model.isReconnectingOnline
              ? theme.palette.loseCrimson
              : (model.focusedIdeology == nil || model.isMyPickLockedCurrentTurn
                ? theme.palette.inkSecondary
                : theme.palette.youGoldDeep)
          )
      }
      .accessibilityIdentifier("debate.pinwheelCaption")
      .font(.caption2.weight(.semibold))
      .lineLimit(1)
      .minimumScaleFactor(0.74)
      .frame(height: 14)
    }
    .padding(.horizontal, isCompactSE ? 10 : 13)
    .padding(.vertical, isCompactSE ? 6 : 7)
    .frame(maxWidth: .infinity)
    .frame(height: reservedHeight, alignment: .center)
    .background(
      theme.palette.vellumElevated.opacity(0.92),
      in: RoundedRectangle(cornerRadius: 12)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(
          rebuttal.map { loyaltyTint(for: $0.loyaltyTier).opacity(0.55) }
            ?? theme.palette.hairline.opacity(0.90),
          lineWidth: 1
        )
    )
    .dynamicTypeSize(...(isCompactSE ? DynamicTypeSize.large : DynamicTypeSize.xLarge))
  }

  private func loyaltyTint(for tier: LoyaltyTier) -> Color {
    switch tier {
    case .trueBeliever: theme.palette.youGold
    case .pivot: theme.palette.inkSecondary
    case .betrayal: theme.palette.loseCrimson
    }
  }

  /// Frosted translucent vellum sheet so lower legs, shoes, and oak boards show through softly.
  private func frostedTrayBackground(
    arena: DebateArenaMetrics,
    shadowOpacity: Double,
    bottomSafeInset: CGFloat
  ) -> some View {
    let sheetShape = UnevenRoundedRectangle(
      topLeadingRadius: theme.metrics.sheetCornerRadius,
      bottomLeadingRadius: 0,
      bottomTrailingRadius: 0,
      topTrailingRadius: theme.metrics.sheetCornerRadius
    )
    let innerShape = UnevenRoundedRectangle(
      topLeadingRadius: max(0, theme.metrics.sheetCornerRadius - 3),
      bottomLeadingRadius: 0,
      bottomTrailingRadius: 0,
      topTrailingRadius: max(0, theme.metrics.sheetCornerRadius - 3)
    )

    return ZStack {
      if arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 {
        sheetShape
          .fill(.ultraThinMaterial)
          .opacity(arena.trayMaterialOpacity)
          .shadow(color: .black.opacity(shadowOpacity), radius: 14, y: -4)
      }

      sheetShape
        .fill(theme.palette.vellumSheet.opacity(arena.trayBackgroundOpacity))
        .shadow(
          color: .black.opacity(
            arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 ? 0 : shadowOpacity
          ),
          radius: 14,
          y: -4
        )

      if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(theme.palette.paperGrainOpacity * 0.55)
          .clipShape(sheetShape)
          .allowsHitTesting(false)
      }

      sheetShape
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)

      innerShape
        .stroke(theme.palette.doubleRule.opacity(0.72), lineWidth: 0.75)
        .padding(.top, 3)
        .padding(.horizontal, 3)
    }
    .padding(.bottom, -(bottomSafeInset + 4))
    .ignoresSafeArea(edges: .bottom)
  }

  // MARK: - Reveal Matchup Pill, Editorial Speech Bubble & Compact Footer Sheet

  private func revealSpeechBubble(
    punchline: RevealPunchline,
    isCompactSE: Bool
  ) -> some View {
    let borderColor: Color =
      switch punchline.speaker {
      case .you: theme.palette.youGold
      case .opponent: theme.palette.oppCobalt
      case .none: theme.palette.inkSecondary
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
            .fill(theme.palette.vellumElevated.opacity(0.96))
            .overlay(
              SpeechBubbleTailShape(pointsLeft: punchline.speaker == .you)
                .stroke(borderColor, lineWidth: 1.5)
            )
            .frame(width: 16, height: 9)
            .padding(
              punchline.speaker == .you ? .leading : .trailing,
              28
            )
            .offset(y: 1)
            .zIndex(1)
        }

        VStack(alignment: .leading, spacing: 2) {
          if let tier = punchline.loyaltyTier, tier == .betrayal {
            Text(tier.badgeLabel)
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.loseCrimson)
              .lineLimit(1)
              .minimumScaleFactor(0.80)
          }

          Text("\"\(punchline.line)\"")
            .font(.system(isCompactSE ? .caption : .footnote, design: .serif, weight: .semibold))
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(punchline.speaker == .none ? .center : .leading)
            .lineLimit(2)
            .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, isCompactSE ? 11 : 14)
        .padding(.vertical, isCompactSE ? 7 : 9)
        .background(
          theme.palette.vellumElevated.opacity(0.96),
          in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 14)
            .stroke(borderColor, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
      }
      .frame(maxWidth: isCompactSE ? 260 : 310)

      if punchline.speaker == .you {
        Spacer(minLength: 24)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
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
    isCompactSE: Bool,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let winner: RelativeWinner = model.lastResolution?.winner ?? .none
    let headlineColor: Color =
      switch winner {
      case .you: theme.palette.winEmerald
      case .opponent: theme.palette.loseCrimson
      case .none: theme.palette.inkPrimary
      }
    let subtitleText: String =
      if arena.revealBubbleStyle == .inFooter, let punchline = model.revealPunchline {
        "\"\(punchline.line)\""
      } else {
        model.revealSubtitle
      }

    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(model.revealTitle)
          .font(.system(isCompactSE ? .headline : .title3, design: .serif, weight: .bold))
          .foregroundStyle(headlineColor)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
          .accessibilityIdentifier("debate.revealHeadline")

        Text(subtitleText)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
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
      frostedTrayBackground(
        arena: arena,
        shadowOpacity: 0.10,
        bottomSafeInset: bottomSafeInset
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
