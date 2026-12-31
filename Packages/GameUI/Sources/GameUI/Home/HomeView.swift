import GameCore
import SwiftUI
import UIKit

/// Fine Cotton Broadsheet Option A Home screen: live full-body Rive candidate center stage,
/// editorial white-paper top pills (Brand, Account/Sign In, Mute), primary Play Online CTA,
/// Practice + Strategy menu row, and Alignment Quiz / Wardrobe utility row.
public struct HomeView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(
    model: MatchFlowModel,
    accountModel: AccountSessionModel? = nil,
    isActive: Bool = true
  ) {
    self.model = model
    self.accountModel = accountModel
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
      let stageFloorH: CGFloat = isRegular ? 84 : (isCompactSE ? 44 : 56)

      VStack(spacing: 0) {
        // Unified 5-Plane Stage Box (Backdrop -> Curtains clipped dead-flush at floor -> Floor -> Candidate -> Foreground Podium)
        VStack(spacing: 0) {
          StageValanceBannerBar(
            maxContentWidth: contentMaxW,
            isDarkStageBackdrop: isDarkStage
          ) {
            VStack(spacing: 0.5) {
              Text("THE GAZETTE")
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
            .accessibilityLabel("The Surrealpolitik Gazette")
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
                    isActive: isActive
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
            dimmed: false,
            spotlightSide: .centerSolo,
            ignoresTopSafeArea: true,
            stageLook: model.playerStageLook,
            isActive: isActive
          )
        }

        // Bottom Gazette Lobby Deck (solid backing prevents curtains from bleeding beside the card on iPad)
        ZStack {
          (theme.isDarkChrome ? theme.palette.vellumSheet : theme.palette.vellumSheet)
            .ignoresSafeArea(edges: .bottom)
          homeSheet(isCompactSE: isCompactSE, isRegular: isRegular)
            .frame(maxWidth: contentMaxW)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      .frame(width: w, height: h)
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

      // Primary Front-Page Gazette CTA row: PLAY ONLINE -> + FRIEND invite button
      HStack(spacing: 8) {
        Button {
          if let accountModel {
            accountModel.requestPlayOnline()
          } else {
            model.startOnlineMatch()
          }
        } label: {
          BroadsheetButtonLabel(
            "Play Online",
            role: .primary,
            trailingIcon: "arrow.right"
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("home.playOnlineButton")

        if let accountModel {
          Button {
            accountModel.requestFriendChallenge()
          } label: {
            HStack(spacing: 5) {
              Image(systemName: "person.2.fill")
                .font(.caption.weight(.bold))
              Text("FRIEND")
                .font(.system(.caption, design: .serif, weight: .bold))
                .tracking(0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, isCompactSE ? 10 : 12)
            .frame(minWidth: isCompactSE ? 92 : 104, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(
                  theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.68),
                  lineWidth: 1.3
                )
            )
            .overlay(
              RoundedRectangle(cornerRadius: 1)
                .stroke(theme.palette.doubleRule.opacity(0.72), lineWidth: 0.6)
                .padding(2.5)
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("home.friendChallengeButton")
          .accessibilityLabel("Challenge a Friend with a private code")
        }
      }

      // Secondary row: PRACTICE + Strategy menu ticket
      HStack(spacing: 10) {
        Button {
          model.startMatch(
            assistiveTimer: UIAccessibility.isVoiceOverRunning
              || UIAccessibility.isSwitchControlRunning
          )
        } label: {
          BroadsheetButtonLabel("Practice", role: .secondary)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("home.startDebateButton")
        .accessibilityLabel(
          "Practice against computer, \(model.strategyDisplayName(model.selectedStrategy))")

        Menu {
          ForEach(ComputerStrategy.allCases, id: \.self) { strategy in
            Button {
              model.selectStrategy(strategy)
            } label: {
              if model.selectedStrategy == strategy {
                Label(model.strategyDisplayName(strategy), systemImage: "checkmark")
              } else {
                Text(model.strategyDisplayName(strategy))
              }
            }
            .accessibilityIdentifier("home.strategy.\(strategy.rawValue)")
          }
        } label: {
          HStack(spacing: 5) {
            Text(model.strategyDisplayName(model.selectedStrategy).uppercased())
              .font(.system(.caption, design: .serif, weight: .bold))
              .tracking(0.5)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
            Image(systemName: "chevron.down")
              .font(.caption2.weight(.bold))
          }
          .foregroundStyle(theme.palette.inkPrimary)
          .padding(.horizontal, 12)
          .frame(minWidth: 124, minHeight: theme.metrics.minTapTarget)
          .background(
            theme.palette.vellumElevated,
            in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          )
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              .stroke(
                theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.68),
                lineWidth: 1.3
              )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 1)
              .stroke(theme.palette.doubleRule.opacity(0.72), lineWidth: 0.65)
              .padding(2.5)
          )
          .shadow(
            color: .black.opacity(theme.isDarkChrome ? 0.22 : 0.06),
            radius: 2,
            y: 1
          )
        }
        .accessibilityIdentifier("home.strategyMenu")
        .accessibilityLabel(
          "Practice rival style, \(model.strategyDisplayName(model.selectedStrategy))")
      }

      // Utility row: Quiz, Wardrobe, Pass, and League
      HStack(spacing: isCompactSE ? 5 : 8) {
        homeUtilityPill(
          icon: "sparkles",
          title: "Quiz",
          accessibilityLabel: "Alignment Quiz",
          identifier: "home.quizButton",
          isCompactSE: isCompactSE
        ) {
          model.openAlignmentQuiz()
        }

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
          accessibilityLabel: "Election Pass",
          identifier: "home.passButton",
          isCompactSE: isCompactSE
        ) {
          model.openPassHub()
        }

        homeUtilityPill(
          icon: "trophy",
          title: "League",
          accessibilityLabel: "League Standings and Reports",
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
}
