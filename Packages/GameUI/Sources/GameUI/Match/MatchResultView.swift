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
      let hasVisibleOverlay =
        model.activeResultOverlay == .rematchHint
        || (model.activeResultOverlay == .passInfo && model.latestPassReward != nil)
      let stageIsActive = isActive && !hasVisibleOverlay
      let stageFloorH: CGFloat = isRegular ? 80 : (isCompactSE ? 40 : 52)

      ZStack {
        VStack(spacing: 0) {
          // Unified 5-Plane Stage Box unobstructed by top pills (only quiet top-left flag menu for online rivals)
          ZStack(alignment: .top) {
            GeometryReader { stageProxy in
              let stageW = stageProxy.size.width
              let stageH = stageProxy.size.height
              let innerW = min(stageW, isRegular ? 700 : stageW)
              let avatarH = min(
                max(130, stageH - (isRegular ? 34 : 26)),
                isRegular ? 520 : (isCompactSE ? 245 : 300)
              )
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
                      isActive: stageIsActive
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
                      isActive: stageIsActive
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
              if model.board?.opponentUserId != nil && !model.isOpponentComputer,
                onReportRival != nil || onBlockRival != nil
              {
                HStack {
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

                  Spacer(minLength: 0)
                }
                .frame(maxWidth: contentMaxW)
                .padding(.horizontal, 14)
              }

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
            .padding(.top, isCompactSE ? 10 : 12)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            TheaterStageBackdrop(
              route: .result,
              showBoardFloor: true,
              floorHeight: stageFloorH,
              dimmed: hasVisibleOverlay,
              spotlightSide: resultSpotlight,
              ignoresTopSafeArea: true,
              stageLook: activeStageLook,
              isActive: stageIsActive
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
        .disabled(hasVisibleOverlay)
        .accessibilityHidden(hasVisibleOverlay)

        if let overlay = model.activeResultOverlay {
          switch overlay {
          case .passInfo:
            if let reward = model.latestPassReward {
              resultPassInfoModal(reward: reward, isCompactSE: isCompactSE)
                .transition(.opacity)
                .zIndex(20)
            }
          case .rematchHint:
            rematchLadderHintModal(isCompactSE: isCompactSE)
              .transition(.opacity)
              .zIndex(20)
          }
        }
      }
      .frame(width: w, height: h)
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.18),
        value: model.activeResultOverlay
      )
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
    .onChange(of: model.isRematchUnavailable) { _, unavailable in
      if unavailable && model.activeResultOverlay == .rematchHint {
        model.dismissResultOverlay()
      }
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
    let series = model.rematchSeries ?? model.matchEnding?.series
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
      spacing: densePlaques ? 6 : (isCompactSE ? (hasRating ? 8 : 10) : (hasPassReward ? 9 : 12))
    ) {
      // Compact Gazette sheet header: centered FINAL TALLY (+ inline series tally)
      resultSheetEyebrowHeader(series: series)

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
        passProgressBarRow(
          reward: passReward,
          compact: isCompactSE || (hasRating && hasElectionResult),
          isAnimatedIn: arrivalBeat >= 3
        )
      }

      // Moment #3 (Kilofaint Upset & Flip-Flop badges) + Moment #4 (Tomorrow's Front Page & Boss Dispatch)
      if !showConcludedBeforeBallot {
        if model.resultIsUpsetWin || model.resultFlipFlopCount > 0 {
          HStack(spacing: 6) {
            if model.resultIsUpsetWin {
              HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                  .font(.caption2.weight(.bold))
                Text("KILOFAINT UPSET")
                  .font(theme.typography.jewelBadge)
                  .tracking(0.5)
              }
              .foregroundStyle(theme.palette.inkOnDark)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(
                theme.palette.winEmerald,
                in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              )
              .accessibilityIdentifier("result.upsetBadge")
            }

            if model.resultFlipFlopCount > 0 {
              HStack(spacing: 4) {
                Image(systemName: "fish.fill")
                  .font(.caption2.weight(.bold))
                Text(
                  model.resultFlipFlopCount == 1
                    ? "1 FLIP-FLOP (-1%)"
                    : "\(model.resultFlipFlopCount) FLIP-FLOPS"
                )
                .font(theme.typography.jewelBadge)
                .tracking(0.4)
              }
              .foregroundStyle(theme.palette.youGoldDeep)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(
                theme.palette.youGoldSurface,
                in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              )
              .overlay(
                RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
                  theme.palette.youGold.opacity(0.75), lineWidth: 1)
              )
              .accessibilityIdentifier("result.flipFlopBadge")
            }

            Spacer(minLength: 0)
          }
        }

        if !(isCompactSE && hasRating && hasElectionResult && hasPassReward) {
          PartyBossDispatchView(
            party: model.matchYourParty,
            event: model.resultBossQuipEvent,
            kickerOverride: "TOMORROW'S FRONT PAGE",
            headline: model.resultTomorrowsFrontPageHeadline,
            pose: resultSpotlight == .leftWinner
              ? .smug : (resultSpotlight == .rightWinner ? .deadlock : .speaking),
            isActive: isActive && model.activeResultOverlay == nil,
            isCompact: isCompactSE || hasExtraPlaques
          )
          .accessibilityIdentifier("result.bossDispatch")
        }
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

      // Compact Action Row with inline Double Down countdown + `?` hint overlay trigger
      TimelineView(
        .periodic(
          from: .now,
          by: (model.isOnlineSession || model.isOnlineMatch) && model.rematchWindowDeadline != nil
            ? 0.5 : 60
        )
      ) { _ in
        let rematchOpen = model.canOfferRematch
        let waitingForRival = model.didSendRematchOffer && model.incomingRematchOffer == nil
        let seconds = model.remainingRematchSeconds()
        let countdownBadge: String? = (rematchOpen ? seconds.map { "\($0)s" } : nil)

        VStack(spacing: isCompactSE ? 6 : 8) {
          if !rematchOpen, let statusNotice = model.rematchStatusNotice {
            Text(statusNotice)
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
              .lineLimit(1)
              .minimumScaleFactor(0.80)
              .frame(maxWidth: .infinity)
              .padding(.horizontal, 10)
              .padding(.vertical, 5)
              .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
              )
              .accessibilityIdentifier("result.rematchStatusNotice")
          }

          HStack(spacing: 8) {
            Button {
              model.returnToHome()
            } label: {
              BroadsheetButtonLabel(
                "Home",
                role: .secondary,
                expandsHorizontally: !rematchOpen
              )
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
                  isEnabled: !waitingForRival,
                  leadingIcon: model.incomingRematchOffer != nil ? "flame.fill" : nil,
                  trailingBadge: countdownBadge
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
              .accessibilityLabel(
                seconds.map { "\(model.rematchButtonTitle), \($0) seconds remaining" }
                  ?? model.rematchButtonTitle
              )

              Button {
                model.openResultRematchHint()
              } label: {
                Image(systemName: "questionmark")
                  .font(.system(.subheadline, design: .serif, weight: .bold))
                  .foregroundStyle(theme.palette.inkPrimary)
                  .gazetteFloatingBadge(isSquare: true)
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .accessibilityIdentifier("result.rematchHelpButton")
              .accessibilityLabel("How Double Down and REALPOLITIK rematches work")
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
    .padding(.top, isCompactSE ? (hasRating ? 6 : 10) : 12)
    .padding(.bottom, isCompactSE ? 8 : 16)
    .frame(maxWidth: .infinity)
    .gazettePaperSheet()
  }

  private func resultSheetEyebrowHeader(series: VisibleRematchSeries?) -> some View {
    let seriesTag: String? = series.map { active in
      let stageName: String =
        switch active.stage {
        case .opening: "GAME 1"
        case .doubleDown: "DOUBLE DOWN 2×"
        case .realpolitik: "REALPOLITIK 3×"
        }
      let score =
        active.draws > 0
        ? "\(active.yourWins)–\(active.opponentWins)–\(active.draws)"
        : "\(active.yourWins)–\(active.opponentWins)"
      return "\(stageName) · \(score)"
    }

    return VStack(spacing: 4) {
      HStack(spacing: 6) {
        Text("FINAL TALLY")
          .font(theme.typography.jewelBadge)
          .tracking(1.1)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .accessibilityAddTraits(.isHeader)

        if let seriesTag {
          Text("· \(seriesTag)")
            .font(theme.typography.jewelBadge)
            .tracking(0.5)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityIdentifier("result.seriesTally")
        }
      }
      .frame(maxWidth: .infinity, alignment: .center)

      BroadsheetDoubleRule()
    }
  }

  private func passProgressBarRow(
    reward: PassMatchRewardSummary,
    compact: Bool,
    isAnimatedIn: Bool
  ) -> some View {
    let summaryLabel: String = {
      if reward.didLevelUp {
        let count = reward.unlockedTitles.count
        let suffix = count > 0 ? ", \(count) \(count == 1 ? "reward" : "rewards") unlocked" : ""
        return
          "Election Pass level up to level \(reward.newLevel), plus \(reward.pointsGained) points\(suffix). Tap for Season Pass details."
      }
      if let next = reward.nextLevelThresholdPoints {
        let remaining = max(0, next - reward.newPoints)
        return
          "Election Pass level \(reward.newLevel), plus \(reward.pointsGained) points, \(remaining) points to level \(reward.newLevel + 1). Tap for Season Pass details."
      }
      return
        "Election Pass level \(reward.newLevel) complete, plus \(reward.pointsGained) points. Tap for Season Pass details."
    }()

    return Button {
      model.openResultPassInfo()
    } label: {
      BroadsheetStagedPassXPBar(
        reward: reward,
        isAnimatedIn: isAnimatedIn,
        showDisclosure: true,
        compact: compact
      )
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .accessibilityIdentifier("result.passXpBar")
    .accessibilityLabel(summaryLabel)
  }

  private func resultPassInfoModal(
    reward: PassMatchRewardSummary,
    isCompactSE: Bool
  ) -> some View {
    let progressText: String = {
      if let next = reward.nextLevelThresholdPoints {
        return
          "\(LeagueViewModel.formatElo(reward.newPoints)) / \(LeagueViewModel.formatElo(next)) PTS"
      }
      return "\(LeagueViewModel.formatElo(reward.newPoints)) PTS · MAX"
    }()
    let subtitleText: String = {
      if reward.didLevelUp {
        return "Reached Pass Level \(reward.newLevel) (+\(reward.pointsGained) pts this match)."
      }
      if let next = reward.nextLevelThresholdPoints {
        let remaining = max(0, next - reward.newPoints)
        return
          "+\(reward.pointsGained) pts earned this match. \(LeagueViewModel.formatElo(remaining)) pts to Level \(reward.newLevel + 1)."
      }
      return "All \(reward.maxLevel) levels complete for \(reward.seasonTitle)."
    }()
    let goToWardrobe = reward.didLevelUp && reward.ownsPass

    return EditorialModalCard(
      maxWidth: 420,
      kicker: "ELECTION PASS · \(reward.seasonSubtitle)",
      sheetIdentifier: "result.passInfoSheet"
    ) {
      model.dismissResultOverlay()
    } content: {
      VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
        BroadsheetKickerHeader(
          kicker: reward.didLevelUp
            ? "LEVEL UP · PASS LEVEL \(reward.newLevel)"
            : "SEASON PROGRESS · PASS LEVEL \(reward.newLevel)",
          title: reward.seasonTitle,
          subtitle: subtitleText,
          titleIdentifier: "passInfo.title"
        )

        ScrollView {
          VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
            BroadsheetStagedPassXPBar(
              reward: reward,
              isAnimatedIn: true,
              showDisclosure: false,
              compact: isCompactSE
            )

            VStack(spacing: 0) {
              BroadsheetLedgerRow(title: "Season Points", showBottomRule: true) {
                Text(progressText)
                  .font(theme.typography.jewelBadge)
                  .monospacedDigit()
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(1)
                  .fixedSize(horizontal: true, vertical: false)
              }

              BroadsheetLedgerRow(
                title: "Pass Status",
                showBottomRule: false
              ) {
                Text(reward.ownsPass ? "ACTIVE · 2× SPEED" : "BANKED PROGRESS")
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(
                    reward.ownsPass ? theme.palette.winEmerald : theme.palette.youGoldDeep
                  )
                  .lineLimit(1)
                  .fixedSize(horizontal: true, vertical: false)
              }
            }
            .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )

            if reward.didLevelUp && !reward.unlockedTitles.isEmpty {
              VStack(alignment: .leading, spacing: 5) {
                Text("UNLOCKED THIS MATCH")
                  .font(theme.typography.jewelBadge)
                  .tracking(0.8)
                  .foregroundStyle(theme.palette.winEmerald)

                VStack(alignment: .leading, spacing: isCompactSE ? 4 : 5) {
                  ForEach(reward.unlockedTitles, id: \.self) { title in
                    HStack(spacing: 8) {
                      Image(systemName: reward.ownsPass ? "checkmark.seal.fill" : "lock.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(
                          reward.ownsPass ? theme.palette.winEmerald : theme.palette.youGoldDeep
                        )
                      Text(title)
                        .font(
                          isCompactSE
                            ? theme.typography.caption.weight(.semibold)
                            : theme.typography.sectionHeader
                        )
                        .foregroundStyle(theme.palette.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                      Spacer(minLength: 4)
                    }
                  }
                }

                Text(
                  reward.ownsPass
                    ? "Ready to equip in your Candidate Wardrobe."
                    : "Banked forever on your account. Open the Election Pass anytime to equip."
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
              }
            } else if !reward.nextLevelUnlockTitles.isEmpty {
              VStack(alignment: .leading, spacing: 4) {
                Text("UP NEXT · LEVEL \(reward.newLevel + 1)")
                  .font(theme.typography.jewelBadge)
                  .tracking(0.8)
                  .foregroundStyle(theme.palette.youGoldDeep)

                Text(reward.nextLevelUnlockTitles.joined(separator: " · "))
                  .font(theme.typography.sectionHeader)
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(2)
                  .minimumScaleFactor(0.82)
              }
            }

            Text(
              "Every completed online human debate earns Pass points, win or lose. Cosmetics only, zero gameplay advantage."
            )
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.bottom, 4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: isCompactSE ? 360 : 400)

        BroadsheetDoubleRule()

        HStack(spacing: 10) {
          Button {
            model.dismissResultOverlay()
          } label: {
            BroadsheetButtonLabel("Close", role: .secondary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("passInfo.closeButton")

          Button {
            model.dismissResultOverlay()
            if goToWardrobe {
              model.openCustomizer()
            } else {
              model.openPassHub()
            }
          } label: {
            BroadsheetButtonLabel(
              goToWardrobe ? "Wardrobe" : "Open Pass",
              role: .primary,
              trailingIcon: "arrow.right"
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("passInfo.primaryButton")
        }
      }
      .padding(isCompactSE ? 14 : 16)
    }
  }

  private func rematchLadderHintModal(isCompactSE: Bool) -> some View {
    let nextStage =
      model.incomingRematchOffer?.nextStage.coreStage ?? model.rematchSeries?.nextAvailableStage
    let activeSubtitle: String =
      if nextStage == .realpolitik {
        "Series tied 1–1. REALPOLITIK 3× settles the entire Best-of-3 match."
      } else {
        "Stay at the podium to challenge your rival to fresh arenas at double stakes."
      }

    return EditorialModalCard(
      maxWidth: 420,
      kicker: "BEST-OF-3 REMATCH LADDER",
      sheetIdentifier: "result.rematchHintSheet"
    ) {
      model.dismissResultOverlay()
    } content: {
      VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
        BroadsheetKickerHeader(
          kicker: "STAKES & VENUE ESCALATION",
          title: "Double Down & REALPOLITIK",
          subtitle: activeSubtitle,
          titleIdentifier: "rematchHint.title"
        )

        VStack(spacing: 8) {
          rematchTierRow(
            badge: "1×",
            title: "Game 1 · Opening Debate",
            detail: "Standard rating and campaign vote stakes across 5 drawn arenas.",
            accent: theme.palette.inkSecondary
          )
          rematchTierRow(
            badge: "2×",
            title: "Game 2 · Double Down",
            detail:
              "Fresh topics, swapped stage venue, and double stakes if neither candidate leaves.",
            accent: theme.palette.youGoldDeep
          )
          rematchTierRow(
            badge: "3×",
            title: "Game 3 · REALPOLITIK",
            detail: "Triggered at a 1–1 tie: winner-take-all decider at 3× stakes.",
            accent: theme.palette.loseCrimson
          )
        }

        BroadsheetDoubleRule()

        HStack {
          Button {
            model.dismissResultOverlay()
          } label: {
            BroadsheetButtonLabel("Dismiss", role: .secondary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("rematchHint.dismissButton")
        }
      }
      .padding(16)
    }
  }

  private func rematchTierRow(
    badge: String,
    title: String,
    detail: String,
    accent: Color
  ) -> some View {
    HStack(alignment: .top, spacing: 10) {
      Text(badge)
        .font(.system(.caption, design: .serif, weight: .black))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkOnDark)
        .frame(width: 32, height: 24)
        .background(accent, in: RoundedRectangle(cornerRadius: 2))

      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Text(detail)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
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
