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

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
          Text("SURREALPOLITIK")
            .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
            .tracking(isCompactSE ? 1.0 : 1.3)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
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
                    accountModel.isSignedIn ? theme.palette.youGold : theme.palette.inkSecondary
                  )
                  Text(accountModel.homeAccountPillTitle)
                    .font(theme.typography.hudPill)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
                }
                .padding(.horizontal, isCompactSE ? 10 : 12)
                .frame(minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.vellumElevated, in: Capsule())
                .overlay(
                  Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
                )
              }
              .buttonStyle(.plain)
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
                .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
                .background(theme.palette.vellumElevated, in: Circle())
                .overlay(
                  Circle().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.muteButton")
            .accessibilityLabel(model.isMuted ? "Unmute sound effects" : "Mute sound effects")
          }
        }
        .zIndex(2)

        ZStack(alignment: .top) {
          TheaterStageBackdrop(
            route: .home,
            showBoardFloor: false,
            dimmed: false,
            spotlightSide: .centerSolo,
            ignoresTopSafeArea: false,
            stageLook: model.playerStageLook,
            isActive: isActive
          )

          VStack(spacing: 0) {
            // Stage viewport: fills exact room above sheet; floor, podium & avatar always grounded!
            GeometryReader { stageProxy in
              let stageH = stageProxy.size.height
              let avatarH = min(max(150, stageH - 28), isRegular ? 560 : 355)

              ZStack(alignment: .bottom) {
                StageFloorBand(
                  height: isRegular ? 64 : 44,
                  horizontalInset: theme.curtainWidth(for: .home, containerWidth: w),
                  stageThemeId: model.playerStageLook.resolvedThemeForRendering.id,
                  isFootlightsEnabled: model.playerStageLook.resolvedLightingForRendering.id
                    == StageCatalog.gildedFootlightsId
                )

                HStack(alignment: .bottom, spacing: isCompactSE ? -18 : -10) {
                  AvatarView(
                    look: model.playerLook,
                    pose: .idle,
                    mirrored: true,
                    shoutTriggerCount: model.playerShoutCount,
                    isActive: isActive
                  )
                  .frame(height: avatarH)

                  StagePodiumView(
                    podiumId: model.playerStageLook.resolvedPodiumForRendering.id,
                    height: max(68, avatarH * 0.34)
                  )
                  .padding(.bottom, 2)
                }
                .padding(.bottom, isRegular ? 14 : 4)
              }
              .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            homeSheet(isCompactSE: isCompactSE)
              .frame(maxWidth: contentMaxW)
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
      .frame(width: w, height: h)
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }

  private var activeBannerMessage: String? {
    let parts = [model.errorMessage, accountModel?.bannerNotice].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " ")
  }

  private func homeSheet(isCompactSE: Bool) -> some View {
    VStack(spacing: isCompactSE ? 10 : 12) {
      VStack(spacing: 3) {
        Text("The Grand Debate")
          .font(
            isCompactSE
              ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle
          )
          .foregroundStyle(theme.palette.inkPrimary)

        Text("5 of 7 political arenas · 15 turns · first to 15 wins")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(1)
          .minimumScaleFactor(0.78)

        Button {
          model.openAlignmentQuiz()
        } label: {
          HStack(spacing: 6) {
            Image(systemName: model.activeParty.crestSymbol)
              .font(.caption2.weight(.bold))
              .foregroundStyle(theme.palette.youGoldDeep)
            Text(model.activeParty.name)
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
            Image(systemName: "chevron.right")
              .font(.caption2.weight(.bold))
              .foregroundStyle(theme.palette.inkSecondary)
          }
          .padding(.horizontal, 14)
          .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 4))
          .overlay(
            RoundedRectangle(cornerRadius: 4)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.partyBadge")
        .accessibilityLabel("Political party \(model.activeParty.name), tap to retake quiz")
      }

      // Primary full-width Editorial Ink Black CTA: Play Online
      Button {
        if let accountModel {
          accountModel.requestPlayOnline()
        } else {
          model.startOnlineMatch()
        }
      } label: {
        HStack(spacing: 8) {
          Text("Play Online")
          Image(systemName: "arrow.right")
            .font(.subheadline.weight(.bold))
        }
        .font(theme.typography.actionButton)
        .foregroundStyle(theme.palette.inkOnDark)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(theme.palette.hudEspresso, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("home.playOnlineButton")

      // Secondary row: Practice + Strategy menu pill
      HStack(spacing: 10) {
        Button {
          model.startMatch(
            assistiveTimer: UIAccessibility.isVoiceOverRunning
              || UIAccessibility.isSwitchControlRunning
          )
        } label: {
          Text("Practice")
            .font(theme.typography.actionButton)
            .foregroundStyle(theme.palette.inkPrimary)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(
              Capsule().stroke(theme.palette.inkPrimary.opacity(0.65), lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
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
            Text(model.strategyDisplayName(model.selectedStrategy))
              .font(theme.typography.actionButton)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
            Image(systemName: "chevron.down")
              .font(.caption2.weight(.bold))
          }
          .foregroundStyle(theme.palette.inkPrimary)
          .padding(.horizontal, 14)
          .frame(minWidth: 124, minHeight: 46)
          .background(theme.palette.lockedStone, in: Capsule())
          .overlay(
            Capsule().stroke(theme.palette.doubleRule, lineWidth: 1.2)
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
    .editorialPaperSheet()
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
        Text(title)
          .font(theme.typography.jewelBadge)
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
      .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
      .overlay(
        RoundedRectangle(cornerRadius: 14).stroke(theme.palette.hairline, lineWidth: 1)
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(identifier)
    .accessibilityLabel(accessibilityLabel)
  }
}
