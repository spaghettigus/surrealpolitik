import GameClient
import GameCore
import SwiftUI
import UIKit

/// Non-scrolling Debate & Reveal arena.
/// A unified 5-plane modular theater stage (`TheaterStageBackdrop` with dead-flush curtains at the
/// wooden floor horizon, full-body candidates, and foreground podiums) sits directly above the
/// active bottom deck, expanding cleanly on Turn Reveal with a raised wooden apron beneath the
/// reveal quote bubble.
public struct DebateView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?
  public let isActive: Bool
  public let onReportRival: (() -> Void)?
  public let onBlockRival: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isConfirmingBlockRival = false
  @State private var isConfirmingLeavePractice = false
  @State private var platenJoltY: CGFloat = 0
  @State private var platenJoltTask: Task<Void, Never>?
  @State private var platenHeavyHapticCount: Int = 0

  public init(
    model: MatchFlowModel,
    accountModel: AccountSessionModel? = nil,
    isActive: Bool = true,
    onReportRival: (() -> Void)? = nil,
    onBlockRival: (() -> Void)? = nil
  ) {
    self.model = model
    self.accountModel = accountModel
    self.isActive = isActive
    self.onReportRival = onReportRival
    self.onBlockRival = onBlockRival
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
      let typeScale = UnifiedDebateTypeScale.resolve(
        isCompactSE: isCompactSE,
        isRegular: isRegular
      )
      let hasTopProscenium = arena.topPresentation != .lowerCurtainOnly
      let curtainPalette = arena.curtainPalette

      let hasDebateModal =
        model.isShowingRoadmap || model.isShowingHelpSheet || model.isShowingRivalReportCard
        || model.isShowingForfeitConfirm || model.connectionStoppedNotice != nil
      let matchStage = model.activeMatchStage
      let activeStageLook = matchStage.activeStageLook
      let isElectionSplashVisible =
        model.isShowingElectionSplash && model.board?.electionBanner != nil && !hasDebateModal
      let isStageObscured = hasDebateModal || isElectionSplashVisible
      let stageActive = isActive && !hasDebateModal
      let isDarkBackdrop = activeStageLook.resolvedThemeForRendering.isDarkBackdrop
      let isYouWinner = model.revealBeat == .verdict && model.lastResolution?.winner == .you
      let isOppWinner = model.revealBeat == .verdict && model.lastResolution?.winner == .opponent
      let hasTopBadgeRow =
        model.activeSeriesBadge != nil
        || (model.isOnlineMatch && model.board?.electionBanner != nil
          && !model.isShowingElectionSplash)
        || (model.visibleState?.opponentFastForwardActive == true && !model.isRevealingTurn)

      // Unified 5-Plane Stage Box strictly above the active bottom deck.
      // Shallow apron during active turns keeps full-body candidates framed cleanly above the wheel;
      // Reveal lifts the wooden apron slightly (~19% of stage) to center candidates and give the
      // speech bubble clean floorboard space below the podiums.
      let unifiedFloorH: CGFloat =
        if isRegular {
          model.isRevealingTurn ? 156 : 64
        } else if isCompactSE {
          model.isRevealingTurn ? 88 : 34
        } else {
          model.isRevealingTurn ? 110 : 42
        }

      ZStack {
        VStack(spacing: 0) {
          VStack(spacing: 0) {
            StageValanceBannerBar(
              maxContentWidth: contentMaxW,
              isDarkStageBackdrop: isDarkBackdrop
            ) {
              topHUDLeading(isCompactSE: isCompactSE, isRegular: isRegular)
            } center: {
              EmptyView()
            } trailing: {
              topHUDScore(isCompactSE: isCompactSE, isRegular: isRegular)
            }
            .disabled(isStageObscured)
            .accessibilityHidden(isStageObscured)
            .zIndex(5)

            GeometryReader { stageProxy in
              let stageW = stageProxy.size.width
              let stageH = stageProxy.size.height
              let onlineNameplateReserve: CGFloat =
                model.isOnlineMatch ? (isRegular ? 44 : 36) : 0
              let topBadgeReserve: CGFloat =
                hasTopBadgeRow ? (isRegular ? 32 : 26) : 0
              let topReserve: CGFloat =
                if model.isRevealingTurn {
                  (isRegular ? 58 : 42) + onlineNameplateReserve + topBadgeReserve
                } else {
                  (hasTopProscenium ? (isRegular ? 124 : (isCompactSE ? 68 : 80)) : 12)
                    + onlineNameplateReserve + topBadgeReserve
                }
              let avatarBottomPad =
                model.isRevealingTurn
                ? unifiedFloorH * (isRegular ? 0.48 : 0.54)
                : unifiedFloorH * 0.30
              let availableCastH = max(108, stageH - topReserve - avatarBottomPad)
              let avatarH = min(
                availableCastH * (model.isRevealingTurn ? 0.88 : 0.96),
                isRegular
                  ? (model.isRevealingTurn ? 500 : 420)
                  : (model.isRevealingTurn ? 305 : 225)
              )

              ZStack(alignment: .bottom) {
                debateStagePerformers(
                  stageW: stageW,
                  stageH: stageH,
                  avatarH: avatarH,
                  avatarBottomPadding: avatarBottomPad,
                  overlayTopClearance: onlineNameplateReserve + topBadgeReserve,
                  isRegular: isRegular,
                  isCompactSE: isCompactSE,
                  isDarkBackdrop: isDarkBackdrop,
                  isYouWinner: isYouWinner,
                  isOppWinner: isOppWinner,
                  matchStage: matchStage,
                  stageActive: stageActive
                )
                .offset(y: reduceMotion ? 0 : platenJoltY)
                .contentShape(Rectangle())
                .onTapGesture {
                  if model.isRevealingTurn {
                    if model.revealBeat == .openingSpeaker {
                      model.skipToVerdictBeat()
                    } else {
                      model.advanceAfterReveal()
                    }
                  }
                }
                .disabled(hasDebateModal)
                .accessibilityHidden(hasDebateModal)

                if model.isRevealingTurn,
                  arena.revealBubbleStyle == .winnerOnStage,
                  let card = model.activeRevealSpeechCard
                {
                  revealSpeechClipping(
                    card: card,
                    typeScale: typeScale,
                    isCompactSE: isCompactSE,
                    isRegular: isRegular
                  )
                  .frame(maxWidth: contentMaxW)
                  .padding(.horizontal, isCompactSE ? 14 : 22)
                  .padding(.bottom, isCompactSE ? 6 : (isRegular ? 16 : 10))
                  .onTapGesture {
                    if model.revealBeat == .openingSpeaker {
                      model.skipToVerdictBeat()
                    } else {
                      model.advanceAfterReveal()
                    }
                  }
                  .disabled(hasDebateModal)
                  .accessibilityHidden(hasDebateModal)
                  .transition(.opacity.combined(with: .scale(scale: 0.96)))
                  .id(
                    "\(model.lastResolution?.turnIndex ?? -1)-\(model.revealBeat == .openingSpeaker ? 1 : 2)"
                  )
                  .zIndex(9)
                }

                upperStageOverlayStack(
                  stageW: stageW,
                  stageH: stageH,
                  contentMaxW: contentMaxW,
                  isCompactSE: isCompactSE,
                  isRegular: isRegular,
                  hasTopProscenium: hasTopProscenium,
                  arena: arena,
                  typeScale: typeScale,
                  isStageObscured: isStageObscured
                )

                debateErrorOverlay(
                  contentMaxW: contentMaxW,
                  isStageObscured: isStageObscured
                )
              }
              .frame(width: stageW, height: stageH, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            TheaterStageBackdrop(
              route: model.activeRoute,
              showBoardFloor: true,
              floorHeight: unifiedFloorH,
              dimmed: model.isShowingRoadmap || model.isShowingHelpSheet,
              spotlightSide: spotlightSide,
              ignoresTopSafeArea: true,
              stageLook: activeStageLook,
              isActive: stageActive
            )
          }

          // Bottom Active Deck sits flush below the wooden stage apron
          Group {
            if model.isRevealingTurn {
              revealFooterSheet(
                contentMaxW: contentMaxW,
                isCompactSE: isCompactSE,
                isRegular: isRegular,
                palette: curtainPalette,
                typeScale: typeScale,
                arena: arena,
                bottomSafeInset: bottomSafeInset
              )
              .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
              pinwheelCurtainSheet(
                containerWidth: min(w, contentMaxW),
                containerHeight: max(540, h - 54),
                contentMaxW: contentMaxW,
                isCompactSE: isCompactSE,
                isRegular: isRegular,
                hasTopProscenium: hasTopProscenium,
                palette: curtainPalette,
                typeScale: typeScale,
                arena: arena,
                bottomSafeInset: bottomSafeInset
              )
              .transition(.move(edge: .bottom).combined(with: .opacity))
            }
          }
          .frame(maxWidth: .infinity)
          .disabled(hasDebateModal)
          .accessibilityHidden(hasDebateModal)
          .zIndex(8)
        }
        .frame(width: w, height: h)

        if !hasDebateModal && !isElectionSplashVisible,
          let kicker = model.rematchEscalationKicker,
          let title = model.rematchEscalationTitle,
          let subtitle = model.rematchEscalationSubtitle
        {
          VStack {
            BroadsheetRematchEscalationBanner(
              kicker: kicker,
              title: title,
              subtitle: subtitle,
              isRealpolitik: model.isRematchEscalationRealpolitik,
              isCompactSE: isCompactSE,
              onDismiss: { model.dismissRematchEscalationFlash() }
            )
            .padding(.horizontal, 16)
            .padding(.top, isCompactSE ? 78 : (isRegular ? 104 : 84))
            Spacer(minLength: 0)
          }
          .frame(width: w, height: h)
          .transition(.opacity.combined(with: .scale(scale: 0.94)))
          .zIndex(16)
        }

        if isElectionSplashVisible, let banner = model.board?.electionBanner {
          Color.black.opacity(0.62)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { model.dismissElectionSplash() }
            .accessibilityHidden(true)
            .zIndex(17)

          VStack {
            Spacer(minLength: 0)
            ElectionContextSplashCard(
              banner: banner,
              yourParty: model.matchYourParty,
              opponentParty: model.opponentParty,
              onDismiss: { model.dismissElectionSplash() }
            )
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isModal)
            Spacer(minLength: 0)
          }
          .frame(width: w, height: h)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
          .task(id: model.isShowingElectionSplash) {
            guard let autoDismiss = model.electionSplashAutoDismissDuration else { return }
            try? await Task.sleep(for: autoDismiss)
            guard !Task.isCancelled, model.isShowingElectionSplash else { return }
            model.dismissElectionSplash()
          }
          .zIndex(18)
        }

        // Full-height Rival Report Card modal overlay so SE/Phone never squeeze Report & Block
        if model.isShowingRivalReportCard, let card = model.board?.opponentReportCard {
          Color.black.opacity(0.62)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { model.dismissRivalReportCard() }
            .accessibilityHidden(true)
            .zIndex(18)

          VStack(spacing: 0) {
            Spacer(minLength: 0)
            RivalReportCardView(
              card: card,
              rivalName: model.board?.opponentUsername ?? model.board?.opponentName,
              compact: isCompactSE,
              maxHeight: nil,
              onReport: onReportRival.map { action in
                {
                  model.dismissRivalReportCard()
                  action()
                }
              },
              onBlock: onBlockRival != nil
                ? {
                  isConfirmingBlockRival = true
                }
                : nil,
              onDismiss: { model.dismissRivalReportCard() }
            )
            .frame(maxWidth: min(contentMaxW - 24, isRegular ? 440 : 368))
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isModal)
            Spacer(minLength: 0)
          }
          .frame(width: w, height: h)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
          .zIndex(19)
        }

        // Outer Modal Overlays dim the ENTIRE screen including PlaybillMarqueeHeader
        if model.isShowingRoadmap, let state = model.visibleState {
          Color.black.opacity(0.24)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { model.closeRoadmap() }
            .zIndex(19)

          VStack(spacing: 0) {
            Spacer(minLength: 0)
            TopicRoadmapSheet(
              state: state,
              currentAnchor: model.currentAnchor,
              rules: model.rules,
              rivalWheelInk: matchupPartyColors.opponent.wheelInk,
              rivalChromeFill: matchupPartyColors.opponent.fill,
              onDismiss: { model.closeRoadmap() }
            )
            .frame(maxWidth: contentMaxW)
            .padding(.top, 12)
          }
          .frame(width: w, height: h)
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .zIndex(20)
        }

        if model.isShowingHelpSheet {
          Color.black.opacity(0.24)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { model.closeHelpSheet() }
            .zIndex(21)

          VStack(spacing: 0) {
            Spacer(minLength: 0)
            DebateRulesHelpSheet(
              rules: model.rules,
              onDismiss: { model.closeHelpSheet() }
            )
            .frame(maxWidth: contentMaxW)
            .padding(.top, 12)
          }
          .frame(width: w, height: h)
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .zIndex(22)
        }

        if model.isShowingForfeitConfirm {
          ForfeitConfirmDialog(
            onStay: { model.dismissForfeitConfirmation() },
            onForfeit: { model.confirmForfeitMatch() }
          )
          .zIndex(25)
        }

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
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
        value: model.revealBeat
      )
      .animation(
        reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86),
        value: model.isShowingRoadmap
      )
      .animation(
        reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86),
        value: model.isShowingHelpSheet
      )
      .animation(
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86),
        value: model.isShowingRivalReportCard
      )
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.18),
        value: model.isShowingElectionSplash
      )
      .animation(
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
        value: model.rematchEscalationTitle != nil
      )
    }
    .confirmationDialog(
      "Block \(model.board?.opponentUsername ?? model.board?.opponentName ?? "this rival")?",
      isPresented: $isConfirmingBlockRival,
      titleVisibility: .visible
    ) {
      Button("Block Candidate", role: .destructive) {
        model.dismissRivalReportCard()
        onBlockRival?()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Blocked candidates will not be paired with you in future online debates.")
    }
    .confirmationDialog(
      "Leave Practice Debate?",
      isPresented: $isConfirmingLeavePractice,
      titleVisibility: .visible
    ) {
      Button("Leave Debate", role: .destructive) {
        model.leavePracticeMatch()
      }
      Button("Stay", role: .cancel) {}
    } message: {
      Text("Your current practice debate progress will be discarded.")
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .onAppear {
      model.setReduceMotion(reduceMotion)
      model.setAssistiveNavigation(
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
      )
    }
    .onChange(of: reduceMotion) { _, newValue in
      model.setReduceMotion(newValue)
    }
    .onReceive(
      NotificationCenter.default.publisher(
        for: UIAccessibility.voiceOverStatusDidChangeNotification)
    ) { _ in
      model.setAssistiveNavigation(
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
      )
    }
    .onReceive(
      NotificationCenter.default.publisher(
        for: UIAccessibility.switchControlStatusDidChangeNotification)
    ) { _ in
      model.setAssistiveNavigation(
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
      )
    }
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
    .sensoryFeedback(.impact(weight: .medium), trigger: model.ballotCastHapticCount) { _, _ in
      !reduceMotion
    }
    .sensoryFeedback(.impact(weight: .heavy), trigger: platenHeavyHapticCount) { _, _ in
      !reduceMotion
    }
    .onChange(of: model.stageGagTriggerCount) { oldCount, newCount in
      guard newCount > oldCount, !reduceMotion else { return }
      guard
        model.activeRevealStageGag == .convictionClash
          || model.activeRevealStageGag == .pollSweep
      else { return }
      triggerPlatenPressJolt()
    }
    .onDisappear {
      platenJoltTask?.cancel()
      platenJoltTask = nil
      platenJoltY = 0
    }
  }

  private func triggerPlatenPressJolt() {
    platenJoltTask?.cancel()
    platenHeavyHapticCount += 1
    withAnimation(.easeOut(duration: 0.05)) {
      platenJoltY = 2.0
    }
    platenJoltTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(55))
      guard !Task.isCancelled else { return }
      withAnimation(.easeOut(duration: 0.05)) {
        platenJoltY = -1.0
      }
      try? await Task.sleep(for: .milliseconds(55))
      guard !Task.isCancelled else { return }
      withAnimation(.easeOut(duration: 0.06)) {
        platenJoltY = 0
      }
    }
  }

  // MARK: - Unified 5-Plane Stage Performers (Plane 4 Candidates + Plane 5 Foreground Podiums)

  private func debateStagePerformers(
    stageW: CGFloat,
    stageH: CGFloat,
    avatarH: CGFloat,
    avatarBottomPadding: CGFloat,
    overlayTopClearance: CGFloat,
    isRegular: Bool,
    isCompactSE: Bool,
    isDarkBackdrop: Bool,
    isYouWinner: Bool,
    isOppWinner: Bool,
    matchStage: ClientMatchStage,
    stageActive: Bool
  ) -> some View {
    let innerW = min(stageW, isRegular ? 700 : stageW)
    let avatarW = avatarH * (680.0 / 880.0)
    let podiumH = max(50, avatarH * 0.31)
    let sideOffsetX = innerW * 0.21
    let podiumInward = min(innerW * 0.088, avatarW * 0.26)
    let podiumForwardY: CGFloat = isRegular ? 10 : 6

    let isOpeningBeat = model.isRevealingTurn && model.revealBeat == .openingSpeaker
    let leftScale: CGFloat =
      if isOpeningBeat {
        model.revealOpeningSpeaker == .you ? 1.03 : 0.97
      } else if isYouWinner {
        1.05
      } else if isOppWinner {
        0.91
      } else {
        1.0
      }
    let rightScale: CGFloat =
      if isOpeningBeat {
        model.revealOpeningSpeaker == .opponent ? 1.03 : 0.97
      } else if isOppWinner {
        1.05
      } else if isYouWinner {
        0.91
      } else {
        1.0
      }

    return ZStack(alignment: .bottom) {
      ZStack(alignment: .bottom) {
        // Left seat: Candidate (Plane 4) + Foreground Lectern slightly inward on wooden apron (Plane 5)
        ZStack(alignment: .bottom) {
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
            flipFlopTriggerCount: model.playerFlipFlopCount,
            clashTriggerCount: model.playerClashCount,
            authenticMirrorTriggerCount: model.playerAuthenticMirrorCount,
            pollSweepTriggerCount: model.playerPollSweepCount,
            isActive: stageActive
          )
          .frame(width: avatarW, height: avatarH, alignment: .bottom)

          StagePodiumView(
            podiumId: matchStage.yourPodiumId,
            height: podiumH,
            mirrored: false
          )
          .offset(x: podiumInward, y: podiumForwardY)
        }
        .scaleEffect(leftScale, anchor: .bottom)
        .offset(x: -sideOffsetX, y: isOppWinner ? 10 : 0)
        .zIndex(isYouWinner || (isOpeningBeat && model.revealOpeningSpeaker == .you) ? 2 : 1)

        // Right seat: Rival (Plane 4) + Foreground Lectern slightly inward on wooden apron (Plane 5)
        ZStack(alignment: .bottom) {
          AvatarView(
            look: model.opponentLook,
            pose: model.opponentPose,
            mirrored: false,
            gaze: isOppWinner ? .skyward : .opponent,
            shoutTriggerCount: model.opponentShoutCount,
            winTriggerCount: model.opponentWinCount,
            loseTriggerCount: model.opponentLoseCount,
            flipFlopTriggerCount: model.opponentFlipFlopCount,
            clashTriggerCount: model.opponentClashCount,
            authenticMirrorTriggerCount: model.opponentAuthenticMirrorCount,
            pollSweepTriggerCount: model.opponentPollSweepCount,
            isActive: stageActive
          )
          .frame(width: avatarW, height: avatarH, alignment: .bottom)

          StagePodiumView(
            podiumId: matchStage.opponentPodiumId,
            height: podiumH,
            mirrored: true
          )
          .offset(x: -podiumInward, y: podiumForwardY)
        }
        .scaleEffect(rightScale, anchor: .bottom)
        .offset(x: sideOffsetX, y: isYouWinner ? 10 : 0)
        .zIndex(isOppWinner || (isOpeningBeat && model.revealOpeningSpeaker == .opponent) ? 2 : 1)
      }
      .padding(.bottom, avatarBottomPadding)

      if model.isRevealingTurn, model.revealBeat == .verdict, let resolution = model.lastResolution
      {
        let deltaVal =
          resolution.winner == .you
          ? HalfPointFormatter.formatDelta(resolution.yourDeltaHalfPoints, rules: model.rules)
          : HalfPointFormatter.formatDelta(resolution.opponentDeltaHalfPoints, rules: model.rules)
        let hasHighlight = model.revealHighlight != .standard
        let burstShiftX: CGFloat =
          if hasHighlight {
            0
          } else {
            switch resolution.winner {
            case .you: isRegular ? 84 : (isCompactSE ? 68 : 74)
            case .opponent: isRegular ? -84 : (isCompactSE ? -68 : -74)
            case .none: 0
            }
          }
        let burstOffsetY: CGFloat = hasHighlight ? 0 : -26
        let overlayAvatarH =
          avatarH
          * (resolution.winner == .none
            ? 0.88 : (hasHighlight ? (isCompactSE ? 0.90 : 1.06) : 0.62))
        RevealSurrealOverlay(
          winner: resolution.winner,
          deltaText: deltaVal,
          avatarHeight: overlayAvatarH,
          isDarkBackdrop: isDarkBackdrop,
          highlight: model.revealHighlight
        )
        .padding(.top, hasHighlight ? overlayTopClearance : 0)
        .offset(x: burstShiftX, y: burstOffsetY)
        .padding(.bottom, avatarBottomPadding)
        .id(resolution.turnIndex)

        StageGagOverlayView(
          gag: model.activeRevealStageGag,
          triggerCount: model.stageGagTriggerCount,
          isDarkBackdrop: isDarkBackdrop,
          isActive: stageActive
        )
        .padding(.bottom, avatarBottomPadding)
      }
    }
    .frame(width: stageW, height: stageH, alignment: .bottom)
  }

  private func upperStageOverlayStack(
    stageW: CGFloat,
    stageH: CGFloat,
    contentMaxW: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool,
    hasTopProscenium: Bool,
    arena: DebateArenaMetrics,
    typeScale: UnifiedDebateTypeScale,
    isStageObscured: Bool
  ) -> some View {
    VStack(spacing: 5) {
      if hasTopProscenium {
        DebateSignSuspensionView(
          arena: arena,
          promptHeadline: model.currentPrompt.headline,
          isExpanded: !model.isRevealingTurn && model.rematchEscalationTitle == nil,
          contentMaxW: contentMaxW,
          isCompactSE: isCompactSE,
          isRegular: isRegular,
          typeScale: typeScale
        )
      }

      if model.isOnlineMatch {
        onlineNameplatesRow(isCompactSE: isCompactSE)
          .frame(maxWidth: min(stageW, contentMaxW))
          .padding(
            .top, (!hasTopProscenium || model.isRevealingTurn) ? (isCompactSE ? 6 : 8) : 0
          )
      }

      let hasStakesBadge = model.activeSeriesBadge != nil
      let hasElectionTag =
        model.isOnlineMatch && model.board?.electionBanner != nil
        && !model.isShowingElectionSplash
      let hasFastForwardCue =
        model.visibleState?.opponentFastForwardActive == true && !model.isRevealingTurn
      if hasStakesBadge || hasElectionTag || hasFastForwardCue {
        HStack(spacing: 6) {
          if let banner = model.board?.electionBanner, hasElectionTag {
            electionContextBadge(banner: banner)
          }

          if let stakesBadge = model.activeSeriesBadge {
            Text(stakesBadge)
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.inkOnDark)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
              .padding(.horizontal, 10)
              .padding(.vertical, 4)
              .background(theme.palette.youOxblood, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.brassGoldBright, lineWidth: 1)
              )
              .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
              .accessibilityIdentifier("debate.seriesBadge")
          }

          if hasFastForwardCue {
            HStack(spacing: 5) {
              Image(systemName: "forward.fill")
                .font(.caption2.weight(.bold))
              Text("FAST-FORWARDING RIVAL")
                .font(.system(.caption2, design: .serif, weight: .bold))
                .tracking(0.4)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(theme.palette.partyBrass.opacity(0.75), lineWidth: 1)
            )
            .accessibilityIdentifier("debate.fastForwardCue")
          }
        }
        .padding(.horizontal, 12)
      }

      if model.isRevealingTurn, let resolution = model.lastResolution {
        revealMatchupPill(resolution: resolution)
          .padding(.top, model.isOnlineMatch ? 2 : (isCompactSE ? 8 : 12))
          .transition(.opacity.combined(with: .scale(scale: 0.94)))
          .allowsHitTesting(false)

        if let stinger = model.revealExtraStingerTitle {
          BroadsheetExtraStingerBanner(title: stinger, isCompactSE: isCompactSE)
            .padding(.horizontal, 16)
            .transition(.opacity.combined(with: .scale(scale: 0.95)))
            .allowsHitTesting(false)
            .accessibilityIdentifier("debate.extraStinger")
        }
      }

      Spacer(minLength: 0)
    }
    .frame(width: stageW, height: stageH, alignment: .top)
    .disabled(isStageObscured)
    .accessibilityHidden(isStageObscured)
    .zIndex(12)
  }

  @ViewBuilder
  private func debateErrorOverlay(
    contentMaxW: CGFloat,
    isStageObscured: Bool
  ) -> some View {
    if !isStageObscured {
      VStack(spacing: 6) {
        if let errorMessage = model.errorMessage {
          SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
        }
        if model.isOnlineMatch, let notice = accountModel?.bannerNotice {
          SurrealErrorBanner(
            message: notice,
            onDismiss: { accountModel?.dismissBannerNotice() }
          )
          .frame(maxWidth: contentMaxW)
          .padding(.horizontal, 16)
          .accessibilityIdentifier("debate.accountNoticeBanner")
        }
        Spacer(minLength: 0)
      }
      .padding(.top, 8)
      .zIndex(15)
    }
  }

  private func electionContextBadge(banner: ClientMatchElectionBanner) -> some View {
    let label: String
    let isPrimary = banner.context == .partyPrimary
    let fill: Color
    let ink: Color
    switch banner.context {
    case .generalElection:
      label =
        banner.winPartyVotes > 0
        ? "GENERAL ELECTION · +\(banner.winPartyVotes)"
        : "GENERAL ELECTION"
      fill = theme.palette.youGoldSurface
      ink = theme.palette.youGoldDeep
    case .partyPrimary:
      label = "PARTY PRIMARY · 0 EV"
      fill = theme.palette.vellumElevated
      ink = theme.palette.inkPrimary
    case .friendMatch:
      label =
        banner.friendEfficiencyTier == .reduced
        ? "FRIEND · 0.33×"
        : "FRIEND · 1.0×"
      fill = theme.palette.vellumElevated
      ink = theme.palette.inkPrimary
    case .friendSalonExhibition:
      label = "SALON EXHIBITION · 0×"
      fill = theme.palette.lockedStone
      ink = theme.palette.inkSecondary
    case .computerFallback:
      label = "AUTOMATON · 0 EV"
      fill = theme.palette.lockedStone
      ink = theme.palette.inkSecondary
    case .unknown:
      label = "ELECTION"
      fill = theme.palette.vellumElevated
      ink = theme.palette.inkPrimary
    }

    return Text(label)
      .font(.system(.caption2, design: .serif, weight: .bold))
      .tracking(0.5)
      .monospacedDigit()
      .foregroundStyle(ink)
      .lineLimit(1)
      .minimumScaleFactor(0.76)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(fill, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(
            isPrimary ? theme.palette.doubleRule : theme.palette.partyBrass.opacity(0.75),
            lineWidth: 1
          )
      )
      .accessibilityIdentifier("debate.electionContextBadge")
  }

  private var spotlightSide: TheaterStageBackdrop.SpotlightSide {
    guard let res = model.lastResolution else { return .balanced }
    if model.revealBeat == .openingSpeaker {
      switch model.revealOpeningSpeaker {
      case .you: return .leftWinner
      case .opponent: return .rightWinner
      case .none: return .balanced
      }
    }
    switch res.winner {
    case .you: return .leftWinner
    case .opponent: return .rightWinner
    case .none: return .balanced
    }
  }

  // MARK: - Top HUD (anchored inside StageValanceBannerBar)

  private func topHUDLeading(isCompactSE: Bool, isRegular: Bool) -> some View {
    Button {
      if model.isOnlineMatch {
        model.openForfeitConfirmation()
      } else if !(model.visibleState?.history.isEmpty ?? true) || model.rematchSeries != nil {
        isConfirmingLeavePractice = true
      } else {
        model.leavePracticeMatch()
      }
    } label: {
      HStack(spacing: isRegular ? 6 : 4) {
        Image(systemName: model.isOnlineMatch ? "flag.fill" : "chevron.left")
          .font((isRegular ? Font.footnote : Font.caption2).weight(.bold))
          .foregroundStyle(
            model.isOnlineMatch ? theme.palette.loseCrimson : theme.palette.inkPrimary
          )
        Text(model.isOnlineMatch ? "FORFEIT" : "LEAVE")
          .font(.system(isRegular ? .headline : .caption, design: .serif, weight: .bold))
          .tracking(0.5)
          .foregroundStyle(
            model.isOnlineMatch ? theme.palette.loseCrimson : theme.palette.inkPrimary
          )
          .lineLimit(1)
          .minimumScaleFactor(0.76)
      }
      .padding(.horizontal, isCompactSE ? 9 : (isRegular ? 14 : 11))
      .gazetteFloatingBadge()
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .accessibilityIdentifier("debate.quitButton")
    .accessibilityLabel(model.isOnlineMatch ? "Forfeit debate" : "Leave practice debate")
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private var matchupPartyColors: MatchupPartyColors {
    PartyColorPalette.resolveMatchup(
      yourPartyId: model.matchYourParty.id,
      opponentPartyId: model.opponentParty?.id,
      isDarkChrome: theme.isDarkChrome,
      isDarkDial: theme.pinwheel.isDarkDial
    )
  }

  private func topHUDScore(isCompactSE: Bool, isRegular: Bool) -> some View {
    let seatColors = matchupPartyColors
    let dotSize: CGFloat = isRegular ? 10 : 7
    let scoreFont: Font = .system(
      isRegular ? .headline : .caption,
      design: .serif,
      weight: .bold
    )
    return VStack(spacing: isRegular ? 3.5 : 2.5) {
      HStack(spacing: isCompactSE ? 5 : (isRegular ? 10 : 8)) {
        HStack(spacing: isRegular ? 5 : 3) {
          Circle()
            .fill(seatColors.you.fill)
            .frame(width: dotSize, height: dotSize)
          Text("YOU \(model.playerScoreText)")
            .font(scoreFont)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.74)
        }

        if model.rules.usePollTugOfWar {
          Text("|")
            .font((isRegular ? Font.footnote : Font.caption2).weight(.bold))
            .foregroundStyle(theme.palette.inkMuted)
        }

        HStack(spacing: isRegular ? 5 : 3) {
          Text(
            model.rules.usePollTugOfWar
              ? "\(model.opponentScoreText) OPP" : "OPP \(model.opponentScoreText)"
          )
          .font(scoreFont)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.74)
          Circle()
            .fill(seatColors.opponent.fill)
            .frame(width: dotSize, height: dotSize)
        }
      }

      HStack(spacing: 4) {
        crowdSwingBar(isRegular: isRegular)
        if !model.rules.usePollTugOfWar, let targetLabel = model.targetScoreLabel {
          Text(targetLabel.uppercased())
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(theme.palette.partyBrass)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityIdentifier("debate.targetScoreLabel")
        }
      }
    }
    .padding(.horizontal, isCompactSE ? 8 : 11)
    .gazetteFloatingBadge()
    .accessibilityIdentifier("debate.scoreLabel")
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      model.rules.usePollTugOfWar
        ? "Live election poll, you \(model.playerScoreText), opponent \(model.opponentScoreText)"
        : "Score, you \(model.playerScoreText), opponent \(model.opponentScoreText)\(model.targetScoreLabel.map { ", first \($0.lowercased())" } ?? "")"
    )
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func crowdSwingBar(isRegular: Bool) -> some View {
    let youPts = model.displayYourHalfPoints
    let oppPts = model.displayOpponentHalfPoints
    let target = model.rules.targetHalfPoints

    let seatColors = matchupPartyColors
    let barHeight: CGFloat = isRegular ? 7 : 5
    return Group {
      if model.rules.usePollTugOfWar {
        let total = max(1, youPts + oppPts)
        let youShare = min(1, max(0, CGFloat(youPts) / CGFloat(total)))
        GeometryReader { barProxy in
          let barW = barProxy.size.width
          ZStack(alignment: .leading) {
            HStack(spacing: 0) {
              Rectangle()
                .fill(seatColors.you.fill)
                .frame(width: max(2, barW * youShare))
              Rectangle()
                .fill(seatColors.opponent.fill)
                .frame(maxWidth: .infinity)
            }
            .animation(
              reduceMotion ? nil : .easeOut(duration: 0.32),
              value: model.displayYourHalfPoints
            )

            // Crisp 50% center poll needle mark
            Rectangle()
              .fill(theme.palette.brassGoldBright)
              .frame(width: 1.5, height: barHeight + 2)
              .position(x: barW * 0.5, y: barHeight * 0.5)
          }
        }
        .frame(height: barHeight)
      } else if let target, target > 0 {
        let youFrac = min(1, CGFloat(youPts) / CGFloat(target))
        let oppFrac = min(1, CGFloat(oppPts) / CGFloat(target))
        GeometryReader { barProxy in
          let barW = barProxy.size.width
          VStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
              Rectangle().fill(theme.palette.chartTrack)
              if youPts > 0 {
                Rectangle()
                  .fill(seatColors.you.fill)
                  .frame(width: max(4, barW * youFrac))
              }
            }
            .frame(height: 2.5)

            ZStack(alignment: .leading) {
              Rectangle().fill(theme.palette.chartTrack)
              if oppPts > 0 {
                Rectangle()
                  .fill(seatColors.opponent.fill)
                  .frame(width: max(4, barW * oppFrac))
              }
            }
            .frame(height: 2.5)
          }
        }
        .frame(height: 6.5)
      } else {
        let total = youPts + oppPts
        let youShare: CGFloat = total == 0 ? 0.5 : CGFloat(youPts) / CGFloat(total)
        GeometryReader { barProxy in
          let barW = barProxy.size.width
          HStack(spacing: 1) {
            Rectangle()
              .fill(theme.palette.youOxblood)
              .frame(width: max(4, barW * youShare - 0.5))
            Rectangle()
              .fill(theme.palette.oppCobalt)
              .frame(maxWidth: .infinity)
          }
        }
        .frame(height: 3)
      }
    }
    .frame(maxWidth: 126)
    .accessibilityHidden(true)
  }

  // MARK: - Online Stage Overlays (Single-Row Nameplates, Countdown, Reconnect, Opponent Locked)

  private func onlineNameplatesRow(isCompactSE: Bool) -> some View {
    let canInspectRival =
      model.isOnlineMatch && !model.isOpponentComputer && model.board?.opponentReportCard != nil
    let oppDisplayName: String = {
      if model.isOpponentComputer {
        if let diff = model.board?.opponentComputerDifficulty {
          return "Automaton (\(diff.displayName))"
        }
        return "Automaton"
      }
      return model.board?.opponentUsername ?? model.board?.opponentName ?? "Rival"
    }()

    let seatColors = matchupPartyColors
    return HStack(spacing: 6) {
      stageNameplate(
        name: model.board?.yourUsername ?? "You",
        accent: seatColors.you.fill,
        isConnected: !model.isReconnectingOnline,
        showPresenceDot: false,
        isComputer: false,
        showInfoChevron: false
      )
      .accessibilityIdentifier("debate.yourNameplate")

      Spacer(minLength: 4)

      onlineTimerPill

      Spacer(minLength: 4)

      HStack(spacing: 4) {
        if model.isOpponentLockedCurrentTurn && !model.isRevealingTurn
          && !model.isReconnectingOnline
        {
          HStack(spacing: 3) {
            Image(systemName: "lock.fill")
              .font(.caption2.weight(.bold))
            Text("LOCKED")
              .font(.system(.caption2, design: .serif, weight: .bold))
              .tracking(0.4)
          }
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 7)
          .padding(.vertical, 4)
          .background(seatColors.opponent.fill, in: RoundedRectangle(cornerRadius: 2))
          .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
          .accessibilityIdentifier("debate.opponentLockedBadge")
        }

        if canInspectRival {
          Button {
            model.toggleRivalReportCard()
          } label: {
            stageNameplate(
              name: oppDisplayName,
              accent: seatColors.opponent.fill,
              isConnected: model.isOpponentConnected,
              showPresenceDot: true,
              isComputer: false,
              showInfoChevron: true
            )
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("debate.opponentNameplate")
          .accessibilityHint("Shows rival scouting report card")
        } else {
          stageNameplate(
            name: oppDisplayName,
            accent: seatColors.opponent.fill,
            isConnected: model.isOpponentConnected,
            showPresenceDot: !model.isOpponentComputer,
            isComputer: model.isOpponentComputer,
            showInfoChevron: false
          )
          .accessibilityIdentifier("debate.opponentNameplate")
        }
      }
    }
    .padding(.horizontal, isCompactSE ? 10 : 14)
  }

  private var onlineTimerPill: some View {
    TimelineView(.periodic(from: .now, by: 0.25)) { _ in
      let seconds = model.remainingTurnSeconds() ?? 0
      let formattedTime = String(format: "0:%02d", min(99, max(0, seconds)))
      let isUrgent = seconds <= 5 && !model.isRevealingTurn

      HStack(spacing: 5) {
        if model.isReconnectingOnline {
          ProgressView()
            .controlSize(.mini)
            .tint(theme.palette.loseCrimson)
          Text("Syncing")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.loseCrimson)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
        }

        if model.board?.deadline != nil && !model.isRevealingTurn {
          Text(formattedTime)
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(
              model.isReconnectingOnline || isUrgent
                ? theme.palette.urgentCrimson
                : theme.palette.inkPrimary
            )
            .accessibilityIdentifier("debate.countdownLabel")
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .frame(minHeight: 26)
      .background {
        if model.isReconnectingOnline
          || (model.board?.deadline != nil && !model.isRevealingTurn)
        {
          RoundedRectangle(cornerRadius: 2)
            .fill(theme.palette.vellumElevated)
            .overlay(
              RoundedRectangle(cornerRadius: 2).stroke(
                model.isReconnectingOnline || isUrgent
                  ? theme.palette.urgentCrimson.opacity(0.75)
                  : theme.palette.inkPrimary.opacity(0.55),
                lineWidth: 1.1
              )
            )
            .shadow(color: .black.opacity(0.08), radius: 4, y: 1.5)
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(
        model.isReconnectingOnline ? "Reconnecting, \(formattedTime) remaining" : formattedTime
      )
      .accessibilityIdentifier("debate.onlineStatusPill")
    }
  }

  private func stageNameplate(
    name: String,
    accent: Color,
    isConnected: Bool,
    showPresenceDot: Bool,
    isComputer: Bool = false,
    showInfoChevron: Bool = false
  ) -> some View {
    HStack(spacing: 4) {
      if isComputer {
        Image(systemName: "cpu")
          .font(.caption2.weight(.bold))
          .foregroundStyle(accent)
      }
      Text(name)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
      if showInfoChevron {
        Image(systemName: "chevron.down")
          .font(.caption2.weight(.bold))
          .foregroundStyle(accent)
      }
    }
    .padding(.horizontal, 9)
    .padding(.vertical, 4.5)
    .background(theme.palette.vellumElevated.opacity(0.95), in: RoundedRectangle(cornerRadius: 2))
    .overlay(RoundedRectangle(cornerRadius: 2).stroke(accent.opacity(0.75), lineWidth: 1.1))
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
    hasTopProscenium: Bool,
    palette: DebateCurtainPalette,
    typeScale: UnifiedDebateTypeScale,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let maxWheelByWidth = containerWidth - (isCompactSE ? 82 : 88)
    let maxWheelByHeight =
      containerHeight * (isCompactSE ? 0.285 : (isRegular ? 0.345 : 0.30))
    let maxCap: CGFloat =
      isRegular ? arena.wheelMaxDiameterRegular : arena.wheelMaxDiameterPhone
    let minDiameter: CGFloat = isCompactSE ? 188 : 226
    let wheelDiameter = min(max(minDiameter, min(maxWheelByWidth, maxWheelByHeight)), maxCap)

    return TimelineView(
      .periodic(
        from: .now,
        by: model.isOnlineMatch && model.board?.deadline != nil ? 0.25 : 60
      )
    ) { _ in
      let isExpired = model.isTurnDeadlineExpired()
      let wheelActive =
        !model.isRevealingTurn && !model.isShowingRoadmap && !model.isShowingHelpSheet
        && !model.isReconnectingOnline && !model.isMyPickLockedCurrentTurn && !isExpired
      let rebuttal = model.focusedRebuttal
      let activeCue = model.activeWheelCue

      VStack(spacing: isCompactSE ? 4 : (isRegular ? 7 : 5)) {
        // 1. Moderator Question lives here only when top proscenium is disabled.
        if !hasTopProscenium {
          Text(model.currentPrompt.headline)
            .font(typeScale.promptFont)
            .foregroundStyle(palette.inkPrimary)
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
            let tint = loyaltyTint(for: rebuttal.loyaltyTier, palette: palette)
            let stampLabel: String =
              if model.rules.useHorseshoeRules {
                horseshoeStampLabel(for: rebuttal)
              } else if model.rules.useDualPartyScoring {
                rebuttal.dualAlignment?.badgeLabel ?? rebuttal.loyaltyTier.badgeLabel
              } else {
                rebuttal.loyaltyTier.badgeLabel
              }
            let crowdLabel =
              model.rules.useDualPartyScoring
              ? (rebuttal.dualAlignment?.crowdCue ?? rebuttal.loyaltyTier.crowdCue)
              : rebuttal.loyaltyTier.crowdCue
            EditorialOrnamentHeader(
              stamp: stampLabel,
              stampIdentifier: "debate.loyaltyBadge",
              crowdCue: crowdLabel,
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
              accentColor: palette.inkError,
              ruleColor: palette.inkError.opacity(0.75),
              typeScale: typeScale
            )
          } else {
            EditorialOrnamentHeader(
              stamp: "OPENING FLOOR",
              stampIdentifier: "debate.floorStamp",
              crowdCue: nil,
              crowdCueIdentifier: nil,
              accentColor: palette.inkOrnament,
              ruleColor: palette.trimMid.opacity(0.80),
              typeScale: typeScale
            )
          }
        }
        .padding(.top, hasTopProscenium ? 6 : 0)
        .padding(.horizontal, isCompactSE ? 18 : 24)

        // 3. Fixed-height Editorial Rebuttal Quote + Dynamic Wheel Shift Cue (zero idle tutorial clutter, zero jump!)
        VStack(spacing: isRegular ? 5 : 3) {
          if let rebuttal {
            Text("\u{201C}\(rebuttal.line)\u{201D}")
              .font(typeScale.rebuttalFont)
              .foregroundStyle(palette.inkPrimary)
              .multilineTextAlignment(.center)
              .lineLimit(3)
              .minimumScaleFactor(0.80)
              .accessibilityIdentifier("debate.rebuttalLine")
          } else {
            let idleCopy =
              model.isReconnectingOnline
              ? "Holding your seat while the telegraph wire restores…"
              : (model.firstTurnCoachPlaceholder
                ?? "The gallery hushes as the moderator calls the question…")
            Text(idleCopy)
              .font(typeScale.rebuttalFont)
              .italic()
              .foregroundStyle(
                model.isReconnectingOnline
                  ? palette.inkError
                  : (model.firstTurnCoachPlaceholder != nil
                    ? palette.inkSecondary : palette.inkMuted)
              )
              .multilineTextAlignment(.center)
              .lineLimit(2)
              .minimumScaleFactor(0.80)
              .accessibilityIdentifier("debate.rebuttalPlaceholder")
          }

          if let activeCue {
            HStack(spacing: 4) {
              if !isExpired && !model.isMyPickLockedCurrentTurn && !model.isReconnectingOnline,
                let dir = model.focusedTransition?.direction, dir != .hold
              {
                Image(systemName: dir == .left ? "arrow.clockwise" : "arrow.counterclockwise")
                  .font(typeScale.hintFont.weight(.bold))
                  .foregroundStyle(palette.inkAccent)
              }
              Text(activeCue)
                .foregroundStyle(
                  isExpired || model.isReconnectingOnline
                    ? palette.inkError
                    : (model.isMyPickLockedCurrentTurn ? palette.inkSecondary : palette.inkAccent)
                )
            }
            .font(typeScale.hintFont)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityIdentifier("debate.pinwheelCaption")
          }
        }
        .frame(
          maxWidth: .infinity,
          minHeight: typeScale.rebuttalSlotHeight,
          maxHeight: typeScale.rebuttalSlotHeight,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 16 : 24)

        // 4. Fixed 5-Slice Horseshoe Compass Dial with Rotating Brass Shutter & Bezel Inlay
        let seatColors = matchupPartyColors
        BrassPinwheelView(
          anchor: model.currentAnchor,
          playerBase: model.currentPlayerBase,
          opponentBase: model.currentOpponentBase,
          opponentAnchor: model.visibleState?.opponentAnchor,
          opponentOptions: model.visibleState?.opponentAvailableOptions ?? [],
          playerPartyBase: model.currentPlayerPartyBase,
          opponentPartyBase: model.currentOpponentPartyBase,
          focused: model.focusedIdeology,
          lockedInPick: model.isMyPickLockedCurrentTurn ? model.visibleState?.myPendingMove : nil,
          rules: model.rules,
          diameter: wheelDiameter,
          isEnabled: wheelActive,
          rivalAccentFill: seatColors.opponent.dialInlay,
          rivalWheelInk: seatColors.opponent.wheelInk,
          castConfirmPulseCount: model.castConfirmPulseCount,
          onTapSlice: { model.tapPinwheelSlice($0) },
          onTapCast: { model.castFocusedIdeology() }
        )

        // 5. Bottom Schedule, Stationary Key & Rules Help (`?`) Bar directly beneath the wheel
        let swatchSize: CGFloat = isRegular ? 10 : 7
        HStack(spacing: isRegular ? 8 : 5) {
          Button {
            model.openRoadmap()
          } label: {
            HStack(spacing: isRegular ? 6 : 4) {
              Text(model.compactCategoryProgressLabel.uppercased())
                .font(.system(isRegular ? .headline : .caption, design: .serif, weight: .bold))
                .tracking(0.3)
                .monospacedDigit()
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.74)

              Image(systemName: "chevron.up")
                .font((isRegular ? Font.subheadline : Font.caption2).weight(.bold))
                .foregroundStyle(theme.palette.partyBrass)
            }
            .padding(.horizontal, isRegular ? 14 : 9)
            .gazetteFloatingBadge()
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("debate.roadmapButton")
          .accessibilityLabel("Debate schedule, \(model.compactCategoryProgressLabel)")

          Spacer(minLength: 2)

          HStack(spacing: isRegular ? 10 : 5) {
            HStack(spacing: isRegular ? 5 : 3) {
              RoundedRectangle(cornerRadius: 1)
                .fill(theme.pinwheel.baseMetaInk)
                .overlay(
                  RoundedRectangle(cornerRadius: 1)
                    .stroke(palette.inkPrimary.opacity(0.45), lineWidth: 0.85)
                )
                .frame(width: swatchSize, height: swatchSize)
              Text("YOU")
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(palette.inkPrimary)
            }
            Text("|")
              .foregroundStyle(palette.inkMuted)
            HStack(spacing: isRegular ? 5 : 3) {
              RoundedRectangle(cornerRadius: 1)
                .fill(seatColors.opponent.fill)
                .overlay(
                  RoundedRectangle(cornerRadius: 1)
                    .stroke(palette.inkPrimary.opacity(0.45), lineWidth: 0.85)
                )
                .frame(width: swatchSize, height: swatchSize)
              Text("RIVAL")
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(palette.inkPrimary)
            }
            if model.rules.allowFlipFlop {
              Text("·")
                .foregroundStyle(palette.inkMuted)
              HStack(spacing: 2) {
                Image(systemName: "arrow.left.arrow.right")
                  .font(.system(size: isRegular ? 12.5 : 8.5, weight: .bold))
                Text("-1%")
                  .fixedSize(horizontal: true, vertical: false)
              }
              .foregroundStyle(palette.inkSecondary)
            }
          }
          .font(.system(isRegular ? .subheadline : .caption2, design: .serif, weight: .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.74)
          .layoutPriority(1)
          .accessibilityElement(children: .combine)
          .accessibilityLabel(
            model.rules.allowFlipFlop
              ? "Key: left number is your win percent, right number is rival win percent, arrows indicate minus 1 percent flip-flop"
              : "Key: left number is your win percent, right number is rival win percent"
          )
          .accessibilityIdentifier("debate.wheelKey")

          Spacer(minLength: 2)

          Button {
            model.openHelpSheet()
          } label: {
            Image(systemName: "questionmark")
              .font(.system(isRegular ? .headline : .subheadline, design: .serif, weight: .bold))
              .foregroundStyle(theme.palette.inkPrimary)
              .gazetteFloatingBadge(isSquare: true)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("debate.helpButton")
          .accessibilityLabel("Debate rules and controls")
        }
        .padding(.horizontal, isRegular ? 16 : 10)
        .padding(.bottom, isCompactSE ? 6 : 8)
      }
      .frame(maxWidth: contentMaxW)
      .padding(.top, isCompactSE ? 10 : 12)
      .dynamicTypeSize(...typeScale.dynamicTypeCap)
    }
    .frame(maxWidth: .infinity)
    .background {
      TheaterCurtainSurface(
        arena: arena,
        bottomSafeInset: bottomSafeInset,
        shadowOpacity: palette.isDarkFabric ? 0.24 : 0.12
      )
    }
  }

  private func horseshoeStampLabel(for rebuttal: CandidateRebuttal) -> String {
    let winPts = model.winHalfPoints(for: rebuttal.ideology)
    let swingText = HalfPointFormatter.formatDelta(winPts, rules: model.rules)
    let isFlipFlop =
      model.rules.allowFlipFlop
      && !model.currentAnchor.availableDialOptions.contains(rebuttal.ideology)
    if isFlipFlop {
      return "FLIP-FLOP · \(swingText)"
    }
    switch rebuttal.dualAlignment {
    case .alignedBoth:
      return "BASE & PARTY · \(swingText)"
    case .personalOnly:
      return "YOUR STANCE · \(swingText)"
    case .partyOnly:
      return "PARTY LINE · \(swingText)"
    case .crossedBoth:
      return "CROSSED THE AISLE · \(swingText)"
    case .none:
      return "FLOOR STANCE · \(swingText)"
    }
  }

  private func loyaltyTint(for tier: LoyaltyTier, palette: DebateCurtainPalette) -> Color {
    switch tier {
    case .trueBeliever: palette.inkOrnament
    case .pivot: palette.inkSecondary
    case .betrayal: palette.inkError
    }
  }

  // MARK: - Reveal Matchup Pill, Archival Speech Clipping & Lowered Reveal Curtain

  private func revealSpeechClipping(
    card: RevealSpeechCard,
    typeScale: UnifiedDebateTypeScale,
    isCompactSE: Bool,
    isRegular: Bool
  ) -> some View {
    // GazetteClippingCard always prints on daylight archival newsprint paper, so resolve
    // high-contrast daylight party pigments regardless of whether Velvet Playbill chrome is active.
    let paperSeatColors = PartyColorPalette.resolveMatchup(
      yourPartyId: model.matchYourParty.id,
      opponentPartyId: model.opponentParty?.id,
      isDarkChrome: false,
      isDarkDial: false
    )
    let accentColor: Color =
      switch card.speaker {
      case .you: paperSeatColors.you.fill
      case .opponent: paperSeatColors.opponent.fill
      case .none: DebateCurtainPalette.archivalLinen.inkOrnament
      }

    return GazetteClippingCard(
      card: card,
      accentColor: accentColor,
      typeScale: typeScale,
      isCompactSE: isCompactSE,
      isRegular: isRegular
    )
    .accessibilityIdentifier("debate.revealSpeechBubble")
  }

  private func revealMatchupPill(resolution: VisibleTurnResolution) -> some View {
    let seatColors = matchupPartyColors
    let isOpeningBeat = model.revealBeat == .openingSpeaker
    let showYouMove = !isOpeningBeat || model.revealOpeningSpeaker == .you
    let showOppMove = !isOpeningBeat || model.revealOpeningSpeaker == .opponent
    let youText =
      showYouMove ? (resolution.yourMove?.displayName.uppercased() ?? "MISSED") : "REBUTTAL…"
    let oppText =
      showOppMove ? (resolution.opponentMove?.displayName.uppercased() ?? "MISSED") : "REBUTTAL…"
    let isTie = !isOpeningBeat && resolution.winner == .none
    let youWon = !isOpeningBeat && resolution.winner == .you
    let oppWon = !isOpeningBeat && resolution.winner == .opponent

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
        if showYouMove && resolution.yourMoveWasAutoPick {
          Text("AUTO")
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(
              theme.palette.vellumElevated.opacity(0.28),
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            )
            .accessibilityIdentifier("debate.revealYourAutoTag")
        }
      }
      .font(theme.typography.jewelBadge)
      .foregroundStyle(
        (!showYouMove || oppWon) ? theme.palette.inkSecondary : theme.palette.inkOnDark
      )
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(
        (!showYouMove || oppWon) ? theme.palette.lockedStone : seatColors.you.fill,
        in: RoundedRectangle(cornerRadius: 2)
      )
      .overlay {
        if youWon {
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.inkPrimary.opacity(0.45), lineWidth: 1.5)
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
        if showOppMove && resolution.opponentMoveWasAutoPick {
          Text("AUTO")
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(
              theme.palette.vellumElevated.opacity(0.28), in: RoundedRectangle(cornerRadius: 2)
            )
            .accessibilityIdentifier("debate.revealOppAutoTag")
        }
      }
      .font(theme.typography.jewelBadge)
      .foregroundStyle(
        (!showOppMove || youWon) ? theme.palette.inkSecondary : theme.palette.inkOnDark
      )
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(
        (!showOppMove || youWon) ? theme.palette.lockedStone : seatColors.opponent.fill,
        in: RoundedRectangle(cornerRadius: 2)
      )
      .overlay {
        if oppWon {
          RoundedRectangle(cornerRadius: 2).stroke(theme.palette.winEmerald, lineWidth: 1.5)
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .gazetteFloatingBadge()
    .dynamicTypeSize(...DynamicTypeSize.large)
    .accessibilityIdentifier("debate.revealMatchup")
  }

  private func revealFooterSheet(
    contentMaxW: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool,
    palette: DebateCurtainPalette,
    typeScale: UnifiedDebateTypeScale,
    arena: DebateArenaMetrics,
    bottomSafeInset: CGFloat
  ) -> some View {
    let isOpeningBeat = model.revealBeat == .openingSpeaker
    let winner: RelativeWinner = model.lastResolution?.winner ?? .none
    let headlineColor: Color =
      if isOpeningBeat {
        palette.inkPrimary
      } else {
        switch winner {
        case .you: palette.inkWin
        case .opponent: palette.inkError
        case .none: palette.inkPrimary
        }
      }
    let subtitleText: String =
      if arena.revealBubbleStyle == .inFooter, let card = model.activeRevealSpeechCard {
        "\u{201C}\(card.line)\u{201D}"
      } else {
        model.revealBeatFooterSubtitle
      }

    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(model.revealBeatFooterTitle)
          .font(typeScale.promptFont)
          .foregroundStyle(headlineColor)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
          .accessibilityIdentifier("debate.revealHeadline")

        Text(subtitleText)
          .font(typeScale.hintFont)
          .foregroundStyle(palette.inkSecondary)
          .lineLimit(2, reservesSpace: true)
          .minimumScaleFactor(0.80)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 8)

      Button {
        if isOpeningBeat {
          model.skipToVerdictBeat()
        } else {
          model.advanceAfterReveal()
        }
      } label: {
        HStack(spacing: 6) {
          Text(isOpeningBeat ? "REBUT" : model.advanceButtonTitle.uppercased())
          Image(systemName: "arrow.right")
            .font(.footnote.weight(.bold))
        }
        .font(.system(isRegular ? .headline : .subheadline, design: .serif, weight: .bold))
        .tracking(0.6)
        .foregroundStyle(palette.ctaInk)
        .padding(.horizontal, isRegular ? 22 : 18)
        .padding(.vertical, isRegular ? 14 : 12)
        .background {
          let shape = RoundedRectangle(cornerRadius: 2)
          ZStack(alignment: .bottomLeading) {
            shape.fill(
              LinearGradient(
                colors: [palette.ctaStart, palette.ctaEnd],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
            if !isOpeningBeat && model.isVerdictAutoAdvancing {
              if reduceMotion {
                Rectangle()
                  .fill(theme.palette.brassGoldBright.opacity(0.75))
                  .frame(height: 2.5)
              } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { _ in
                  let fraction = model.verdictAutoAdvanceRemainingFraction()
                  GeometryReader { barProxy in
                    Rectangle()
                      .fill(theme.palette.brassGoldBright)
                      .frame(width: max(0, barProxy.size.width * fraction), height: 2.5)
                  }
                  .frame(height: 2.5)
                }
              }
            }
            shape.stroke(palette.trimMid, lineWidth: 1.4)
            shape.inset(by: 2.5).stroke(palette.ctaInk.opacity(0.32), lineWidth: 0.75)
          }
          .clipShape(shape)
        }
      }
      .buttonStyle(BroadsheetPressButtonStyle())
      .frame(minHeight: theme.metrics.minTapTarget)
      .accessibilityIdentifier(isOpeningBeat ? "debate.skipBeatButton" : "debate.primaryAction")
      .accessibilityHint(
        isOpeningBeat
          ? "Skips directly to the counter rebuttal"
          : (model.isVerdictAutoAdvancing
            ? "Advances to the next turn immediately before the auto-advance timer finishes"
            : "Advances to the next turn")
      )
    }
    .padding(.horizontal, isCompactSE ? 16 : 20)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 12)
    .frame(maxWidth: contentMaxW)
    .frame(maxWidth: .infinity)
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
    .background {
      TheaterCurtainSurface(
        arena: arena,
        bottomSafeInset: bottomSafeInset,
        shadowOpacity: palette.isDarkFabric ? 0.24 : 0.12
      )
    }
  }
}
