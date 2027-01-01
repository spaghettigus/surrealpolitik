import GameCore
import SwiftUI
import UIKit

/// Fine Cotton / Velvet Playbill Home screen: live full-body Rive candidate center stage,
/// top masthead plaque (`THE SPECTACLE · SURREALPOLITIK`), Account/Mute pills, centered
/// Debate Online CTA, Practice + Friend row, 3-tile utility dock (Wardrobe, Pass, Election),
/// and the Practice Setup Gazette modal for picking the offline computer strategy.
public struct HomeView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?
  public let unclaimedPassCount: Int
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    model: MatchFlowModel,
    accountModel: AccountSessionModel? = nil,
    unclaimedPassCount: Int = 0,
    isActive: Bool = true
  ) {
    self.model = model
    self.accountModel = accountModel
    self.unclaimedPassCount = unclaimedPassCount
    self.isActive = isActive
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w

      let isDarkStage = model.playerStageLook.resolvedThemeForRendering.isDarkBackdrop
      let stageActive = isActive && !model.isShowingPracticeSetup
      let stageFloorH: CGFloat = isRegular ? 84 : (isCompactSE ? 44 : 56)

      ZStack {
        VStack(spacing: 0) {
          // Unified 5-Plane Stage Box (Backdrop -> Curtains clipped dead-flush at floor -> Floor -> Candidate -> Foreground Podium)
          VStack(spacing: 0) {
            StageValanceBannerBar(
              maxContentWidth: contentMaxW,
              isDarkStageBackdrop: isDarkStage
            ) {
              VStack(spacing: 0.5) {
                Text("THE SPECTACLE")
                  .font(.system(.caption2, design: .serif, weight: .bold))
                  .tracking(isCompactSE ? 0.8 : 1.1)
                  .foregroundStyle(theme.palette.partyBrass)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)
                Text("SURREALPOLITIK")
                  .font(
                    .system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .black)
                  )
                  .tracking(isCompactSE ? 0.9 : 1.2)
                  .foregroundStyle(theme.palette.inkPrimary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.78)
              }
              .padding(.horizontal, isCompactSE ? 8 : 11)
              .gazetteFloatingBadge()
              .accessibilityElement(children: .combine)
              .accessibilityLabel("The Spectacle, Surrealpolitik")
              .accessibilityAddTraits(.isHeader)
            } center: {
              EmptyView()
            } trailing: {
              HStack(spacing: 6) {
                if let accountModel {
                  Button {
                    accountModel.openAccountOrSignIn()
                  } label: {
                    HStack(spacing: 5) {
                      Image(
                        systemName: accountModel.isSignedIn
                          ? "person.crop.circle.fill" : "person.crop.circle"
                      )
                      .font(.caption.weight(.bold))
                      .foregroundStyle(
                        accountModel.isSignedIn
                          ? theme.palette.youOxblood : theme.palette.inkSecondary
                      )
                      Text(accountModel.homeAccountPillTitle.uppercased())
                        .font(.system(.caption, design: .serif, weight: .bold))
                        .tracking(0.2)
                        .foregroundStyle(theme.palette.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    }
                    .padding(.horizontal, isCompactSE ? 8 : 10)
                    .gazetteFloatingBadge()
                    .layoutPriority(1)
                  }
                  .buttonStyle(BroadsheetPressButtonStyle())
                  .accessibilityIdentifier("home.accountButton")
                  .accessibilityLabel(
                    accountModel.isSignedIn
                      ? "Account, \(accountModel.homeAccountPillTitle)"
                      : "Sign In"
                  )
                }

                Button {
                  model.toggleMute()
                } label: {
                  Image(systemName: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.palette.inkPrimary)
                    .gazetteFloatingBadge(isSquare: true)
                }
                .buttonStyle(BroadsheetPressButtonStyle())
                .accessibilityIdentifier("home.muteButton")
                .accessibilityLabel(model.isMuted ? "Unmute sound effects" : "Mute sound effects")
              }
            }
            .zIndex(2)

            ZStack(alignment: .top) {
              GeometryReader { stageProxy in
                let stageH = stageProxy.size.height
                let avatarH = min(max(150, stageH - 28), isRegular ? 540 : 345)
                let avatarW = avatarH * (680.0 / 880.0)
                let podiumH = max(68, avatarH * 0.34)

                ZStack(alignment: .bottom) {
                  // Plane 4 (Candidate) + Plane 5 (Foreground Podium anchored right beside speaker on wooden apron)
                  ZStack(alignment: .bottom) {
                    AvatarView(
                      look: model.playerLook,
                      pose: .idle,
                      mirrored: true,
                      shoutTriggerCount: model.playerShoutCount,
                      isActive: stageActive
                    )
                    .frame(width: avatarW, height: avatarH, alignment: .bottom)
                    .offset(x: -avatarW * 0.10)

                    StagePodiumView(
                      podiumId: model.playerStageLook.resolvedPodiumForRendering.id,
                      height: podiumH
                    )
                    .offset(x: avatarW * 0.28, y: isRegular ? 10 : 6)
                  }
                  .padding(.bottom, stageFloorH * 0.34)
                }
                .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
              }
              .frame(maxWidth: .infinity, maxHeight: .infinity)

              if let notice = activeBannerMessage {
                SurrealErrorBanner(message: notice) {
                  model.dismissError()
                  accountModel?.dismissBannerNotice()
                }
                .frame(maxWidth: contentMaxW)
                .padding(.horizontal, 16)
                .padding(.top, 8)
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            TheaterStageBackdrop(
              route: .home,
              showBoardFloor: true,
              floorHeight: stageFloorH,
              dimmed: model.isShowingPracticeSetup,
              spotlightSide: .centerSolo,
              ignoresTopSafeArea: true,
              stageLook: model.playerStageLook,
              isActive: stageActive
            )
          }

          // Bottom Gazette Lobby Deck (solid backing prevents curtains from bleeding beside the card on iPad)
          ZStack {
            theme.palette.vellumSheet
              .ignoresSafeArea(edges: .bottom)
            homeSheet(isCompactSE: isCompactSE, isRegular: isRegular)
              .frame(maxWidth: contentMaxW)
          }
          .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: w, height: h)
        .disabled(model.isShowingPracticeSetup)
        .accessibilityHidden(model.isShowingPracticeSetup)

        if model.isShowingPracticeSetup {
          practiceSetupModal(isCompactSE: isCompactSE)
            .transition(.opacity)
            .zIndex(20)
        }
      }
      .frame(width: w, height: h)
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.18),
        value: model.isShowingPracticeSetup
      )
      .onChange(of: isActive) { _, active in
        if !active && model.isShowingPracticeSetup {
          model.dismissPracticeSetup()
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }

  private var activeBannerMessage: String? {
    let parts = [model.errorMessage, accountModel?.bannerNotice].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " ")
  }

  private func homeSheet(isCompactSE: Bool, isRegular: Bool) -> some View {
    VStack(spacing: isCompactSE ? 10 : (isRegular ? 14 : 12)) {
      VStack(spacing: isRegular ? 5 : 3) {
        Text("The Grand Debate")
          .font(
            isRegular
              ? .system(.largeTitle, design: .serif, weight: .bold)
              : (isCompactSE
                ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle)
          )
          .foregroundStyle(theme.palette.inkPrimary)

        Text("5 of 7 arenas · 15 turns · 50/50 live poll")
          .font(
            isRegular ? .system(.body, design: .default) : theme.typography.questionDetail
          )
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(1)
          .minimumScaleFactor(0.78)

        let partySwatch = PartyColorPalette.swatch(
          for: model.activeParty.id,
          isDarkChrome: theme.isDarkChrome,
          isDarkDial: theme.pinwheel.isDarkDial
        )
        let needsFirstQuiz = !model.hasCompletedQuiz
        Button {
          model.openAlignmentQuiz()
        } label: {
          HStack(spacing: 6) {
            if needsFirstQuiz {
              Image(systemName: "sparkles")
                .font((isRegular ? Font.subheadline : Font.caption2).weight(.bold))
                .foregroundStyle(theme.palette.youGoldDeep)
              Text("TAKE PARTY QUIZ")
                .font(.system(isRegular ? .subheadline : .caption2, design: .serif, weight: .bold))
                .tracking(0.55)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            } else {
              RoundedRectangle(cornerRadius: 1)
                .fill(partySwatch.fill)
                .frame(width: 4, height: isRegular ? 20 : 16)
              Image(systemName: model.activeParty.crestSymbol)
                .font((isRegular ? Font.subheadline : Font.caption2).weight(.bold))
                .foregroundStyle(partySwatch.fill)
              Text(model.activeParty.name.uppercased())
                .font(.system(isRegular ? .subheadline : .caption2, design: .serif, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            }
            Image(systemName: "chevron.right")
              .font((isRegular ? Font.footnote : Font.caption2).weight(.bold))
              .foregroundStyle(theme.palette.inkSecondary)
          }
          .padding(.horizontal, 14)
          .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(
                needsFirstQuiz
                  ? theme.palette.youGoldDeep.opacity(0.85)
                  : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.65),
                lineWidth: needsFirstQuiz ? 1.5 : 1.2
              )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 1)
              .stroke(theme.palette.doubleRule.opacity(0.70), lineWidth: 0.6)
              .padding(2.5)
          )
          .overlay(alignment: .topTrailing) {
            if needsFirstQuiz {
              Circle()
                .fill(theme.palette.youGold)
                .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
                .frame(width: 9, height: 9)
                .offset(x: 3, y: -3)
                .accessibilityHidden(true)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("home.partyBadge")
        .accessibilityLabel(
          needsFirstQuiz
            ? "Take the alignment quiz to pick your political party"
            : "Political party \(model.activeParty.name), tap to retake quiz"
        )
      }

      // Primary Hero Marquee CTA: centered full-width DEBATE ONLINE ->
      Button {
        if let accountModel {
          accountModel.requestPlayOnline()
        } else {
          model.startOnlineMatch()
        }
      } label: {
        BroadsheetButtonLabel(
          "Debate Online",
          role: .primary,
          trailingIcon: "arrow.right"
        )
      }
      .buttonStyle(BroadsheetPressButtonStyle())
      .accessibilityIdentifier("home.playOnlineButton")

      // Balanced 50/50 secondary row: PRACTICE (opens strategy dialog) | FRIEND (private invite)
      HStack(spacing: 10) {
        Button {
          model.openPracticeSetup()
        } label: {
          BroadsheetButtonLabel("Practice", role: .secondary)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("home.startDebateButton")
        .accessibilityLabel("Practice against computer, choose rival style")

        if let accountModel {
          Button {
            accountModel.requestFriendChallenge()
          } label: {
            BroadsheetButtonLabel(
              "Friend",
              role: .secondary,
              leadingIcon: "person.2.fill"
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("home.friendChallengeButton")
          .accessibilityLabel("Challenge a Friend with a private code")
        }
      }

      // Clean 3-tile utility dock: Wardrobe, Pass, Election (Quiz launches via the Party pill above)
      HStack(spacing: isCompactSE ? 8 : 10) {
        homeUtilityPill(
          icon: "theatermasks",
          title: "Wardrobe",
          accessibilityLabel: "Candidate Wardrobe",
          identifier: "home.wardrobeButton",
          isCompactSE: isCompactSE
        ) {
          model.openCustomizer()
        }

        homeUtilityPill(
          icon: "ticket",
          title: "Pass",
          accessibilityLabel: unclaimedPassCount > 0
            ? "Election Pass, \(unclaimedPassCount) unclaimed \(unclaimedPassCount == 1 ? "reward" : "rewards") ready"
            : "Election Pass",
          identifier: "home.passButton",
          badgeCount: unclaimedPassCount,
          isCompactSE: isCompactSE
        ) {
          model.openPassHub()
        }

        homeUtilityPill(
          icon: "building.columns",
          title: "Election",
          accessibilityLabel: "Election Standings and Reports",
          identifier: "home.leagueButton",
          isCompactSE: isCompactSE
        ) {
          if let accountModel {
            accountModel.requestOpenLeague()
          } else {
            model.openLeague()
          }
        }
      }

      if let account = accountModel?.account {
        Text(
          "Season Rating \(LeagueViewModel.formatElo(account.currentSeasonElo)) · Best \(LeagueViewModel.formatElo(account.lifetimeBestElo))"
        )
        .font(theme.typography.questionDetail)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .accessibilityIdentifier("home.seasonStandingCaption")
      }
    }
    .padding(.horizontal, 18)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 16)
    .frame(maxWidth: .infinity)
    .gazettePaperSheet()
  }

  private func homeUtilityPill(
    icon: String,
    title: String,
    accessibilityLabel: String,
    identifier: String,
    badgeCount: Int = 0,
    isCompactSE: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      VStack(spacing: isCompactSE ? 2 : 3) {
        Image(systemName: icon)
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
        Text(title.uppercased())
          .font(.system(.caption2, design: .serif, weight: .bold))
          .tracking(0.45)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .padding(.horizontal, 4)
      .frame(
        minWidth: theme.metrics.minTapTarget,
        maxWidth: .infinity,
        minHeight: isCompactSE ? 44 : 48
      )
      .background(
        theme.palette.vellumElevated,
        in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      )
      .overlay(
        RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          .stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.68),
            lineWidth: 1.25
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 1)
          .stroke(theme.palette.doubleRule.opacity(0.72), lineWidth: 0.6)
          .padding(2.5)
      )
      .overlay(alignment: .topTrailing) {
        if badgeCount > 0 {
          Text(badgeCount > 9 ? "9+" : "\(badgeCount)")
            .font(.system(.caption2, design: .serif, weight: .black))
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(theme.palette.youOxblood, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(theme.palette.youGold, lineWidth: 1.1)
            )
            .offset(x: 4, y: -5)
            .accessibilityHidden(true)
        }
      }
      .shadow(
        color: .black.opacity(theme.isDarkChrome ? 0.20 : 0.05),
        radius: 2,
        y: 1
      )
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .accessibilityIdentifier(identifier)
    .accessibilityLabel(accessibilityLabel)
  }

  private func practiceSetupModal(isCompactSE: Bool) -> some View {
    EditorialModalCard(
      maxWidth: 420,
      kicker: "PRACTICE FLOOR",
      sheetIdentifier: "home.practiceSetupSheet"
    ) {
      model.dismissPracticeSetup()
    } content: {
      VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
        BroadsheetKickerHeader(
          kicker: "OFFLINE REHEARSAL",
          title: "Choose Rival Style",
          subtitle:
            "Pick how the clockwork opponent debates. Practice matches do not affect rating or votes.",
          titleIdentifier: "practiceSetup.title"
        )

        VStack(spacing: isCompactSE ? 6 : 8) {
          ForEach(ComputerStrategy.allCases, id: \.self) { strategy in
            let isSelected = model.selectedStrategy == strategy
            Button {
              model.selectStrategy(strategy)
            } label: {
              BroadsheetBallotRow(
                text: model.strategyDisplayName(strategy),
                subtitle: model.strategySummary(strategy),
                isSelected: isSelected,
                isCompact: isCompactSE,
                selectionStyle: .radio,
                verticalPadding: isCompactSE ? 6 : 8
              )
            }
            .buttonStyle(BroadsheetPressButtonStyle())
            .accessibilityIdentifier("home.strategy.\(strategy.rawValue)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }

        BroadsheetDoubleRule()

        HStack(spacing: 10) {
          Button {
            model.dismissPracticeSetup()
          } label: {
            BroadsheetButtonLabel("Cancel", role: .secondary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("practiceSetup.cancelButton")

          Button {
            model.startMatch(
              assistiveTimer: UIAccessibility.isVoiceOverRunning
                || UIAccessibility.isSwitchControlRunning
            )
          } label: {
            BroadsheetButtonLabel(
              "Debate",
              role: .primary,
              trailingIcon: "arrow.right"
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("practiceSetup.startButton")
          .accessibilityLabel("Start practice debate")
        }
      }
      .padding(isCompactSE ? 14 : 16)
    }
  }
}
