import GameClient
import GameCore
import SwiftUI

/// Post-match finale screen on the Light Surreal Theater stage with both full-body Rive
/// candidates in final victory/defeat/deadlock poses, final tally plaque, and turn ledger.
public struct MatchResultView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?
  public let isActive: Bool
  public let onReportRival: (() -> Void)?
  public let onBlockRival: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isConfirmingBlockRival = false
  @State private var arrivalBeat: Int = 0
  @State private var arrivalTask: Task<Void, Never>?
  @State private var stampHapticCount: Int = 0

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
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w
      let activeStageLook = model.playerStageLook
      let matchStage = model.activeMatchStage
      let canEncore = resultSpotlight == .leftWinner
      let isDarkStage = activeStageLook.resolvedThemeForRendering.isDarkBackdrop
      let stageFloorH: CGFloat = isRegular ? 80 : (isCompactSE ? 40 : 52)

      VStack(spacing: 0) {
        // Unified 5-Plane Stage Box (Backdrop -> Curtains clipped dead-flush at floor -> Floor -> Candidates -> Foreground Podiums)
        VStack(spacing: 0) {
          StageValanceBannerBar(
            maxContentWidth: contentMaxW,
            isDarkStageBackdrop: isDarkStage
          ) {
            if model.board?.opponentUserId != nil && !model.isOpponentComputer,
              onReportRival != nil || onBlockRival != nil
            {
              Menu {
                if let onReportRival {
                  Button {
                    onReportRival()
                  } label: {
                    Label("Report Rival", systemImage: "flag")
                  }
                }
                if onBlockRival != nil {
                  Button(role: .destructive) {
                    isConfirmingBlockRival = true
                  } label: {
                    Label("Block Rival", systemImage: "hand.raised.slash")
                  }
                }
              } label: {
                Image(systemName: "flag")
                  .font(.footnote.weight(.bold))
                  .foregroundStyle(theme.palette.inkPrimary)
                  .gazetteFloatingBadge(isSquare: true)
              }
              .accessibilityIdentifier("result.reportRivalButton")
              .accessibilityLabel("Report or block rival")
            } else {
              Color.clear.frame(width: theme.metrics.minTapTarget, height: 1)
            }
          } center: {
            Text("FINAL TALLY")
              .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
              .tracking(1.6)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .padding(.horizontal, 12)
              .gazetteFloatingBadge()
              .accessibilityAddTraits(.isHeader)
          } trailing: {
            if canEncore {
              Button {
                model.toggleVictoryEncore()
              } label: {
                HStack(spacing: 4) {
                  Image(systemName: model.isPerformingVictoryEncore ? "sparkles" : "music.note")
                    .font(.caption2.weight(.bold))
                  Text("ENCORE")
                    .font(.system(.caption, design: .serif, weight: .bold))
                    .tracking(0.5)
                }
                .foregroundStyle(
                  model.isPerformingVictoryEncore
                    ? theme.palette.inkOnDark : theme.palette.inkPrimary
                )
                .padding(.horizontal, 11)
                .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
                .background(
                  model.isPerformingVictoryEncore
                    ? theme.palette.hudEspresso : theme.palette.vellumElevated,
                  in: RoundedRectangle(cornerRadius: 2)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 2)
                    .stroke(
                      theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.55 : 0.68),
                      lineWidth: 1.2
                    )
                )
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .accessibilityIdentifier("result.encoreButton")
              .accessibilityLabel(
                model.isPerformingVictoryEncore
                  ? "Victory dance encore playing, tap to switch to victory flourish"
                  : "Play equipped victory dance encore"
              )
            } else {
              Color.clear.frame(width: theme.metrics.minTapTarget, height: 1)
            }
          }
          .zIndex(2)

          ZStack(alignment: .top) {
            GeometryReader { stageProxy in
              let stageW = stageProxy.size.width
              let stageH = stageProxy.size.height
              let innerW = min(stageW, isRegular ? 700 : stageW)
              let avatarH = min(max(130, stageH - 22), isRegular ? 520 : 315)
              let avatarW = avatarH * (680.0 / 880.0)
              let podiumH = max(56, avatarH * 0.30)
              let sideOffsetX = innerW * 0.21
              let podiumInward = min(innerW * 0.085, avatarW * 0.26)
              let podiumForwardY: CGFloat = isRegular ? 10 : 6

              ZStack(alignment: .bottom) {
                // Plane 4 (Candidates) + Plane 5 (Foreground Podiums inside proscenium, clear of curtains)
                ZStack(alignment: .bottom) {
                  ZStack(alignment: .bottom) {
                    AvatarView(
                      look: model.playerLook,
                      pose: model.playerPose,
                      mirrored: true,
                      gaze: resultSpotlight == .leftWinner
                        ? .skyward : (resultSpotlight == .rightWinner ? .pinwheel : .opponent),
                      isActive: isActive
                    )
                    .frame(width: avatarW, height: avatarH, alignment: .bottom)

                    StagePodiumView(
                      podiumId: matchStage.yourPodiumId,
                      height: podiumH
                    )
                    .offset(x: podiumInward, y: podiumForwardY)
                  }
                  .offset(x: -sideOffsetX)

                  ZStack(alignment: .bottom) {
                    AvatarView(
                      look: model.opponentLook,
                      pose: model.opponentPose,
                      mirrored: false,
                      gaze: resultSpotlight == .rightWinner
                        ? .skyward : (resultSpotlight == .leftWinner ? .pinwheel : .opponent),
                      isActive: isActive
                    )
                    .frame(width: avatarW, height: avatarH, alignment: .bottom)

                    StagePodiumView(
                      podiumId: matchStage.opponentPodiumId,
                      height: podiumH
                    )
                    .offset(x: -podiumInward, y: podiumForwardY)
                  }
                  .offset(x: sideOffsetX)
                }
                .padding(.bottom, stageFloorH * 0.34)
              }
              .frame(width: stageW, height: stageH, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 6) {
              if let errorMessage = model.errorMessage {
                SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
                  .frame(maxWidth: contentMaxW)
                  .padding(.horizontal, 16)
              }
              if let notice = accountModel?.bannerNotice {
                SurrealErrorBanner(
                  message: notice,
                  onDismiss: { accountModel?.dismissBannerNotice() }
                )
                .frame(maxWidth: contentMaxW)
                .padding(.horizontal, 16)
                .accessibilityIdentifier("result.accountNoticeBanner")
              }
            }
            .padding(.top, 8)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
          TheaterStageBackdrop(
            route: .result,
            showBoardFloor: true,
            floorHeight: stageFloorH,
            dimmed: false,
            spotlightSide: resultSpotlight,
            ignoresTopSafeArea: true,
            stageLook: activeStageLook,
            isActive: isActive
          )
        }

        // Bottom Final Tally Sheet (solid backing prevents curtains bleeding down on iPad)
        ZStack {
          theme.palette.vellumSheet
            .ignoresSafeArea(edges: .bottom)
          resultSheet(isCompactSE: isCompactSE, isRegular: isRegular)
            .frame(maxWidth: contentMaxW)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      .frame(width: w, height: h)
    }
    .confirmationDialog(
      "Block \(model.board?.opponentUsername ?? model.board?.opponentName ?? "this rival")?",
      isPresented: $isConfirmingBlockRival,
      titleVisibility: .visible
    ) {
      Button("Block Candidate", role: .destructive) {
        onBlockRival?()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Blocked candidates will not be paired with you in future online debates.")
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .onAppear {
      startTallyArrivalSequence()
    }
    .onDisappear {
      arrivalTask?.cancel()
      arrivalTask = nil
    }
    .sensoryFeedback(.impact(weight: .medium), trigger: stampHapticCount) { _, _ in
      !reduceMotion
    }
  }

  private func startTallyArrivalSequence() {
    arrivalTask?.cancel()
    if reduceMotion {
      arrivalBeat = 4
      return
    }
    arrivalBeat = 0
    arrivalTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(60))
      guard !Task.isCancelled else { return }
      arrivalBeat = 1
      stampHapticCount += 1

      try? await Task.sleep(for: .milliseconds(300))
      guard !Task.isCancelled else { return }
      arrivalBeat = 2

      try? await Task.sleep(for: .milliseconds(280))
      guard !Task.isCancelled else { return }
      arrivalBeat = 3

      try? await Task.sleep(for: .milliseconds(260))
      guard !Task.isCancelled else { return }
      arrivalBeat = 4
    }
  }

  private var resultSpotlight: TheaterStageBackdrop.SpotlightSide {
    let outcome =
      model.matchEnding?.outcome
      ?? {
        if case .finished(let visible) = model.visibleState?.phase {
          return visible
        }
        return nil
      }()
    switch outcome {
    case .youWon: return .leftWinner
    case .opponentWon: return .rightWinner
    default: return .balanced
    }
  }

  private func resultSheet(isCompactSE: Bool, isRegular: Bool) -> some View {
    let history = model.visibleState?.history ?? []
    let hasRating = model.matchEnding?.yourRating != nil
    let hasElectionResult = model.matchEnding?.electionResult != nil
    let hasPassReward = model.latestPassReward != nil
    let hasExtraPlaques = hasRating || hasElectionResult || hasPassReward
    let yourTotal = model.matchEnding?.yourTotalHalfPoints ?? model.visibleState?.myHalfPoints ?? 0
    let oppTotal =
      model.matchEnding?.opponentTotalHalfPoints ?? model.visibleState?.opponentHalfPoints ?? 0
    let startingPts = model.rules.usePollTugOfWar ? model.rules.startingPollHalfPoints : 0
    let showConcludedBeforeBallot =
      history.isEmpty && yourTotal == startingPts && oppTotal == startingPts
    let stampColor: Color =
      switch resultSpotlight {
      case .leftWinner: theme.palette.winEmerald
      case .rightWinner: theme.palette.loseCrimson
      default: theme.palette.youGoldDeep
      }
    let densePlaques = isCompactSE && (hasPassReward || (hasRating && hasElectionResult))

    return VStack(
      spacing: densePlaques ? 6 : (isCompactSE ? (hasRating ? 8 : 10) : (hasPassReward ? 10 : 14))
    ) {
      if let extraStinger = model.resultExtraStingerTitle {
        BroadsheetExtraStingerBanner(title: extraStinger, isCompactSE: isCompactSE)
          .accessibilityIdentifier("result.extraStinger")
      }

      VStack(spacing: isCompactSE ? 2 : 4) {
        HStack(alignment: .center, spacing: isCompactSE ? 6 : 10) {
          Text(model.outcomeTitle)
            .font(
              isRegular
                ? .system(.largeTitle, design: .serif, weight: .bold)
                : (isCompactSE && hasExtraPlaques
                  ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle)
            )
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityIdentifier("result.outcomeTitle")

          BroadsheetInkStampBadge(
            title: model.resultStampText,
            tint: stampColor,
            angleDegrees: -5.0,
            isCompact: true,
            isStamped: arrivalBeat >= 1
          )
          .fixedSize()
          .allowsHitTesting(false)
          .accessibilityHidden(true)
          .accessibilityIdentifier("result.inkStamp")
        }
        .frame(maxWidth: .infinity)

        Text(model.outcomeSubtitle)
          .font(isRegular ? .system(.title3, design: .default) : theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.85)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)

      // Party-colored proportional poll band (or legacy split plaques) with automatic Rival Variant
      let seatColors = PartyColorPalette.resolveMatchup(
        yourPartyId: model.matchYourParty.id,
        opponentPartyId: model.opponentParty?.id,
        isDarkChrome: theme.isDarkChrome,
        isDarkDial: theme.pinwheel.isDarkDial
      )
      if model.rules.usePollTugOfWar {
        pollScoreBand(
          yourHalfPoints: yourTotal,
          opponentHalfPoints: oppTotal,
          yourColor: seatColors.you.fill,
          opponentColor: seatColors.opponent.fill,
          compact: isCompactSE && hasRating,
          isRegular: isRegular
        )
        .accessibilityIdentifier("result.scoreSummary")
      } else {
        HStack(spacing: 12) {
          scorePlaque(
            label: "YOU",
            party: model.matchYourParty,
            score: model.playerScoreText,
            color: seatColors.you.fill,
            onDark: true,
            compact: isCompactSE && hasRating,
            isRegular: isRegular
          )
          scorePlaque(
            label: "OPP",
            party: model.opponentParty,
            score: model.opponentScoreText,
            color: seatColors.opponent.fill,
            onDark: true,
            compact: isCompactSE && hasRating,
            isRegular: isRegular
          )
        }
        .accessibilityIdentifier("result.scoreSummary")
      }

      if let series = model.rematchSeries ?? model.matchEnding?.series {
        seriesTallyStrip(series: series, compact: isCompactSE)
      }

      if let rating = model.matchEnding?.yourRating {
        ratingDeltaPlaque(
          rating: rating,
          isDoubleForfeit: model.matchEnding?.endReason == .doubleForfeit,
          previousBest: model.matchEnding?.previousLifetimeBestElo,
          knownCareerBest: accountModel?.account?.lifetimeBestElo,
          compact: isCompactSE || hasElectionResult || hasPassReward,
          isAnimatedIn: arrivalBeat >= 2
        )
      }

      if let electionResult = model.matchEnding?.electionResult {
        PartyVotesResultPlaque(
          result: electionResult,
          party: model.matchYourParty,
          compact: isCompactSE || hasRating || hasPassReward,
          isAnimatedIn: arrivalBeat >= 3
        )
      }

      if let passReward = model.latestPassReward {
        passRewardCoupon(
          reward: passReward,
          compact: isCompactSE || (hasRating && hasElectionResult),
          isAnimatedIn: arrivalBeat >= 3
        )
      }

      // Compact scrollable turn ledger (hidden when a forfeit ends the debate before turn 1 scores)
      if showConcludedBeforeBallot {
        Text("Concluded before the first ballot was scored.")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 10)
          .padding(.horizontal, 12)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
      } else if !history.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          Text("TURN LOG · \(history.count) \(history.count == 1 ? "TURN" : "TURNS")")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)

          ScrollView {
            VStack(spacing: 4) {
              ForEach(history, id: \.turnIndex) { turn in
                HStack(spacing: 8) {
                  Text("T\(turn.turnIndex + 1)")
                    .font(theme.typography.jewelBadge)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.inkMuted)
                    .frame(width: 26, alignment: .leading)

                  Text(turn.yourMove?.displayName ?? "Missed")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .lineLimit(1)

                  Text("vs")
                    .font(.caption2)
                    .foregroundStyle(theme.palette.inkMuted)

                  Text(turn.opponentMove?.displayName ?? "Missed")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.palette.inkSecondary)
                    .lineLimit(1)

                  Spacer(minLength: 4)

                  Text(turnDeltaBadge(turn))
                    .font(theme.typography.jewelBadge)
                    .monospacedDigit()
                    .foregroundStyle(turnDeltaColor(turn))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
                .overlay(
                  RoundedRectangle(cornerRadius: 2)
                    .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
                )
              }
            }
            .padding(.bottom, 12)
          }
          .scrollIndicators(.visible)
          .frame(
            maxHeight: isCompactSE
              ? (hasRating && hasElectionResult ? 62 : (hasExtraPlaques ? 78 : 104))
              : (hasRating && hasElectionResult ? 102 : 138)
          )
          .overlay(alignment: .bottom) {
            LinearGradient(
              colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 18)
            .allowsHitTesting(false)
          }
        }
      }

      // Live Rematch Ladder Banner + Strict Two-Control Action Row
      TimelineView(
        .periodic(
          from: .now,
          by: (model.isOnlineSession || model.isOnlineMatch) && model.rematchWindowDeadline != nil
            ? 0.5 : 60
        )
      ) { _ in
        let rematchOpen = model.canOfferRematch
        let waitingForRival = model.didSendRematchOffer && model.incomingRematchOffer == nil
        let showBanner =
          rematchOpen || waitingForRival || model.rematchStatusNotice != nil

        VStack(spacing: isCompactSE ? 8 : 10) {
          if showBanner {
            rematchCountdownBanner(
              rematchOpen: rematchOpen,
              waitingForRival: waitingForRival,
              compact: isCompactSE
            )
          }

          HStack(spacing: 10) {
            Button {
              model.returnToHome()
            } label: {
              BroadsheetButtonLabel("Home", role: .secondary)
            }
            .buttonStyle(BroadsheetPressButtonStyle())
            .accessibilityIdentifier("result.homeButton")

            if rematchOpen {
              Button {
                model.requestRematch()
              } label: {
                BroadsheetButtonLabel(
                  model.rematchButtonTitle,
                  role: .escalation,
                  isEnabled: !waitingForRival
                )
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .disabled(waitingForRival)
              .overlay {
                if !reduceMotion && arrivalBeat == 4 && !waitingForRival {
                  RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                    .stroke(theme.palette.brassGoldBright, lineWidth: 2)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
              }
              .accessibilityIdentifier("result.rematchButton")
            } else {
              Button {
                model.playAgain()
              } label: {
                BroadsheetButtonLabel(
                  model.isOnlineSession || model.isOnlineMatch ? "Play Again" : "Debate Again",
                  role: .primary
                )
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .accessibilityIdentifier("result.playAgainButton")
            }
          }
        }
      }
    }
    .padding(.horizontal, 18)
    .padding(.top, isCompactSE ? (hasRating ? 10 : 14) : 18)
    .padding(.bottom, isCompactSE ? 8 : 16)
    .frame(maxWidth: .infinity)
    .gazettePaperSheet()
  }

  private func passRewardCoupon(
    reward: PassMatchRewardSummary,
    compact: Bool,
    isAnimatedIn: Bool
  ) -> some View {
    let kicker =
      reward.didLevelUp
      ? "SPECIAL EDITION · PASS LEVEL \(reward.newLevel)"
      : "ELECTION PASS · +\(reward.pointsGained) PTS"
    let headline: String = {
      if let firstUnlock = reward.unlockedTitles.first {
        return reward.unlockedTitles.count > 1
          ? "\(firstUnlock) + \(reward.unlockedTitles.count - 1) more unlocked!"
          : "\(firstUnlock) unlocked!"
      } else if let next = reward.nextLevelThresholdPoints {
        let remaining = max(0, next - reward.newPoints)
        return "\(remaining) pts to Pass Level \(reward.newLevel + 1)"
      } else {
        return "Season 1 Election Pass complete!"
      }
    }()
    let detail: String? =
      reward.didLevelUp
      ? (reward.ownsPass
        ? "Ready to equip in your Candidate Wardrobe."
        : "Banked forever! Unlock the Election Pass anytime to equip.")
      : nil

    return BroadsheetPerforatedCouponCard(
      kicker: kicker,
      headline: headline,
      detail: detail,
      previousFraction: reward.previousProgressFraction,
      newFraction: reward.newProgressFraction,
      isAnimatedIn: isAnimatedIn,
      didLevelUp: reward.didLevelUp,
      trailingActionTitle: reward.didLevelUp && reward.ownsPass ? "Wardrobe" : "Pass",
      onTrailingAction: {
        if reward.didLevelUp && reward.ownsPass {
          model.openCustomizer()
        } else {
          model.openPassHub()
        }
      },
      compact: compact
    )
  }

  private func ratingDeltaPlaque(
    rating: ClientRatingChange,
    isDoubleForfeit: Bool,
    previousBest: Int?,
    knownCareerBest: Int?,
    compact: Bool,
    isAnimatedIn: Bool
  ) -> some View {
    let delta = rating.delta
    let deltaText = delta > 0 ? "+\(delta)" : "\(delta)"
    let deltaColor: Color =
      if delta > 0 {
        theme.palette.winEmerald
      } else if delta < 0 {
        theme.palette.loseCrimson
      } else {
        theme.palette.inkMuted
      }
    let isNewCareerBest = !isDoubleForfeit && previousBest.map { rating.after > $0 } == true
    let stampVisible = reduceMotion || isAnimatedIn

    let subCaption: String? = {
      if isDoubleForfeit {
        return "NO RATING CHANGE"
      }
      if isNewCareerBest {
        return "NEW CAREER BEST"
      }
      if let previousBest {
        return "CAREER BEST \(LeagueViewModel.formatElo(previousBest))"
      }
      if let knownCareerBest {
        return "CAREER BEST \(LeagueViewModel.formatElo(knownCareerBest))"
      }
      return nil
    }()

    return VStack(spacing: compact ? 3 : 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text("SEASON RATING")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        Spacer(minLength: 4)

        if isNewCareerBest {
          BroadsheetInkStampBadge(
            title: "★ CAREER BEST",
            tint: theme.palette.youGoldDeep,
            angleDegrees: -2.0,
            isCompact: true,
            isStamped: isAnimatedIn
          )
          .accessibilityIdentifier("result.careerBestStamp")
        } else if let subCaption {
          Text(subCaption)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }

      HStack(alignment: .center, spacing: 8) {
        HStack(spacing: 4) {
          Text("\(LeagueViewModel.formatElo(rating.before)) →")
            .foregroundStyle(theme.palette.inkSecondary)
          BroadsheetOdometerText(
            from: rating.before,
            to: rating.after,
            isActive: isAnimatedIn,
            duration: 0.52
          ) { value in
            LeagueViewModel.formatElo(value)
          }
          .foregroundStyle(theme.palette.inkPrimary)
        }
        .font(.system(.headline, design: .serif, weight: .bold))
        .monospacedDigit()

        Spacer(minLength: 4)

        Text(deltaText)
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(delta == 0 ? theme.palette.inkSecondary : theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(
            delta == 0 ? theme.palette.lockedStone : deltaColor,
            in: RoundedRectangle(cornerRadius: 2)
          )
          .scaleEffect(stampVisible ? 1.0 : 1.18)
          .opacity(stampVisible ? 1.0 : 0.0)
          .animation(
            reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.68),
            value: isAnimatedIn
          )
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, compact ? 7 : 10)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(
          isNewCareerBest ? theme.palette.youGoldDeep.opacity(0.85) : theme.palette.doubleRule,
          lineWidth: isNewCareerBest ? 1.4 : 1.2
        )
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("result.ratingDelta")
  }

  private func seriesTallyStrip(series: VisibleRematchSeries, compact: Bool) -> some View {
    let stageLabel: String =
      switch series.stage {
      case .opening: "GAME 1"
      case .doubleDown: "DOUBLE DOWN 2×"
      case .realpolitik: "REALPOLITIK 3×"
      }
    let tallyText =
      series.draws > 0
      ? "\(series.yourWins)–\(series.opponentWins)–\(series.draws)"
      : "\(series.yourWins)–\(series.opponentWins)"

    return HStack(spacing: 8) {
      Text(stageLabel)
        .font(theme.typography.jewelBadge)
        .tracking(0.6)
        .foregroundStyle(theme.palette.youGoldDeep)
      Spacer(minLength: 4)
      Text("SERIES \(tallyText)")
        .font(theme.typography.jewelBadge)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, compact ? 5 : 7)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityIdentifier("result.seriesTally")
  }

  private func rematchCountdownBanner(
    rematchOpen: Bool,
    waitingForRival: Bool,
    compact: Bool
  ) -> some View {
    let nextStage =
      model.incomingRematchOffer?.nextStage.coreStage ?? model.rematchSeries?.nextAvailableStage
    let defaultHeadline: String =
      if let notice = model.rematchStatusNotice {
        notice
      } else if nextStage == .realpolitik {
        "Tied 1–1! REALPOLITIK 3× Winner-Take-All awaits."
      } else {
        "Fresh topics! Raise the stakes with Double Down 2×."
      }
    let seconds = model.remainingRematchSeconds()

    return HStack(spacing: 8) {
      Image(systemName: waitingForRival ? "hourglass" : "flame.fill")
        .font(.caption.weight(.bold))
        .foregroundStyle(rematchOpen ? theme.palette.youGold : theme.palette.inkMuted)

      Text(defaultHeadline)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(2)
        .minimumScaleFactor(0.8)

      Spacer(minLength: 4)

      if let seconds, rematchOpen {
        Text("\(seconds)s")
          .font(theme.typography.hudPill)
          .monospacedDigit()
          .foregroundStyle(
            seconds <= 5 ? theme.palette.urgentCrimson : theme.palette.youGoldDeep
          )
          .accessibilityIdentifier("result.rematchCountdown")
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, compact ? 6 : 8)
    .frame(maxWidth: .infinity)
    .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.partyBrass.opacity(0.65), lineWidth: 1.1)
    )
    .accessibilityIdentifier("result.rematchBanner")
  }

  /// Proportional party-colored final election poll band matching Debate's live poll bar,
  /// so a `68% | 32%` finish visually fills 68% vs. 32% around the 50% brass center needle.
  private func pollScoreBand(
    yourHalfPoints: Int,
    opponentHalfPoints: Int,
    yourColor: Color,
    opponentColor: Color,
    compact: Bool,
    isRegular: Bool
  ) -> some View {
    let total = max(1, yourHalfPoints + opponentHalfPoints)
    let targetShare = min(1, max(0, CGFloat(yourHalfPoints) / CGFloat(total)))
    let youShare: CGFloat = (reduceMotion || arrivalBeat >= 1) ? targetShare : 0.5
    let barHeight: CGFloat = isRegular ? 14 : (compact ? 9 : 11)
    let dotSize: CGFloat = isRegular ? 11 : 8
    let scoreFont: Font = .system(
      isRegular ? .title2 : (compact ? .headline : .title3),
      design: .serif,
      weight: .bold
    )

    return VStack(spacing: compact ? 5 : (isRegular ? 8 : 7)) {
      HStack(alignment: .center, spacing: 6) {
        HStack(spacing: isRegular ? 7 : 5) {
          Circle()
            .fill(yourColor)
            .frame(width: dotSize, height: dotSize)
          VStack(alignment: .leading, spacing: 1) {
            Text("YOU")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
            HStack(spacing: 3) {
              Image(systemName: model.matchYourParty.crestSymbol)
                .font(.caption2.weight(.bold))
                .foregroundStyle(yourColor)
              Text(model.matchYourParty.shortName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            }
          }
        }

        Spacer(minLength: 4)

        HStack(spacing: isRegular ? 8 : 6) {
          Text(model.playerScoreText)
            .font(scoreFont)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
          Text("|")
            .font((isRegular ? Font.subheadline : Font.caption).weight(.bold))
            .foregroundStyle(theme.palette.inkMuted)
          Text(model.opponentScoreText)
            .font(scoreFont)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
        }

        Spacer(minLength: 4)

        HStack(spacing: isRegular ? 7 : 5) {
          VStack(alignment: .trailing, spacing: 1) {
            Text("OPP")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
            if let oppParty = model.opponentParty {
              HStack(spacing: 3) {
                Text(oppParty.shortName)
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.76)
                Image(systemName: oppParty.crestSymbol)
                  .font(.caption2.weight(.bold))
                  .foregroundStyle(opponentColor)
              }
            }
          }
          Circle()
            .fill(opponentColor)
            .frame(width: dotSize, height: dotSize)
        }
      }

      GeometryReader { barProxy in
        let barW = barProxy.size.width
        let yourWidth: CGFloat =
          if yourHalfPoints <= 0 {
            0
          } else if opponentHalfPoints <= 0 {
            barW
          } else {
            min(barW - 2, max(2, barW * youShare))
          }

        ZStack(alignment: .leading) {
          HStack(spacing: 0) {
            if yourWidth > 0 {
              Rectangle()
                .fill(yourColor)
                .frame(width: yourWidth)
            }
            if opponentHalfPoints > 0 {
              Rectangle()
                .fill(opponentColor)
                .frame(maxWidth: .infinity)
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: 1.5))
          .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: youShare)
          .overlay(
            RoundedRectangle(cornerRadius: 1.5)
              .stroke(theme.palette.inkPrimary.opacity(0.32), lineWidth: 0.9)
          )

          // Crisp 50% brass center poll needle mark matching Debate's top HUD bar
          Rectangle()
            .fill(theme.palette.brassGoldBright)
            .frame(width: 2, height: barHeight + 4)
            .position(x: barW * 0.5, y: barHeight * 0.5)
        }
      }
      .frame(height: barHeight)
      .accessibilityHidden(true)
    }
    .padding(.horizontal, isRegular ? 16 : 12)
    .padding(.vertical, compact ? 7 : (isRegular ? 12 : 9))
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.doubleRule, lineWidth: 1.2)
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "Final election poll, you \(model.playerScoreText) (\(model.matchYourParty.shortName)), opponent \(model.opponentScoreText)\(model.opponentParty.map { " (\($0.shortName))" } ?? "")"
    )
  }

  private func scorePlaque(
    label: String,
    party: PoliticalParty?,
    score: String,
    color: Color,
    onDark: Bool,
    compact: Bool = false,
    isRegular: Bool = false
  ) -> some View {
    HStack(spacing: 6) {
      VStack(alignment: .leading, spacing: 1) {
        Text(label)
          .font(
            isRegular
              ? .system(.footnote, design: .serif, weight: .bold) : theme.typography.jewelBadge
          )
          .foregroundStyle(
            onDark
              ? theme.palette.inkOnDark.opacity(0.85) : theme.palette.inkPrimary.opacity(0.78))
        if let party {
          HStack(spacing: 3) {
            Image(systemName: party.crestSymbol)
              .font((isRegular ? Font.caption : Font.caption2).weight(.bold))
            Text(party.shortName)
              .font((isRegular ? Font.caption : Font.caption2).weight(.semibold))
              .lineLimit(1)
              .minimumScaleFactor(0.75)
          }
          .foregroundStyle(
            onDark
              ? theme.palette.inkOnDark.opacity(0.92) : theme.palette.inkPrimary.opacity(0.85))
        }
      }
      Spacer(minLength: 4)
      Text(score)
        .font(.system(isRegular ? .title : .title3, design: .serif, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(onDark ? theme.palette.inkOnDark : theme.palette.inkPrimary)
    }
    .padding(.horizontal, isRegular ? 16 : 14)
    .padding(.vertical, compact ? 6 : (isRegular ? 11 : 9))
    .frame(maxWidth: .infinity)
    .background(color, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.inkOnDark.opacity(0.28), lineWidth: 0.75)
        .padding(2)
    )
  }

  private func turnDeltaBadge(_ turn: VisibleTurnResolution) -> String {
    let suffix: String =
      if model.rules.useHorseshoeRules {
        switch turn.resolutionKind {
        case .convictionClash: " · CLASH"
        case .authenticMirror: " · VOICE"
        case .standardWin, .deadlock, .timeout:
          (turn.yourMoveWasFlipFlop || turn.opponentMoveWasFlipFlop) ? " · FLIP" : ""
        }
      } else {
        ""
      }
    switch turn.winner {
    case .you:
      return
        "YOU \(HalfPointFormatter.formatDelta(turn.yourDeltaHalfPoints, rules: model.rules))\(suffix)"
    case .opponent:
      return
        "OPP \(HalfPointFormatter.formatDelta(turn.opponentDeltaHalfPoints, rules: model.rules))\(suffix)"
    case .none:
      if model.rules.usePollTugOfWar {
        return "TIE 0%"
      }
      return model.rules.useDualPartyScoring ? "TIE 0" : "TIE 0.0"
    }
  }

  private func turnDeltaColor(_ turn: VisibleTurnResolution) -> Color {
    switch turn.winner {
    case .you: theme.palette.winEmerald
    case .opponent: theme.palette.loseCrimson
    case .none: theme.palette.inkMuted
    }
  }
}
