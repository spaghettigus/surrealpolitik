import GameClient
import GameCore
import SwiftUI

/// Unified AA-contrast archival rank seal shared across Standings, Hall of Fame, and Account badges.
public struct RankSealBadge: View {
  public let label: String
  public let style: Style

  public nonisolated enum Style: Equatable, Sendable {
    case gold
    case silver
    case bronze
    case neutral

    public static func forRank(_ rank: Int) -> Style {
      switch rank {
      case 1: .gold
      case 2: .silver
      case 3: .bronze
      default: .neutral
      }
    }

    public static func forBadge(_ tier: ClientBadgeTier) -> Style {
      switch tier {
      case .seasonChampion: .gold
      case .seasonPodium: .silver
      case .seasonTopTen: .neutral
      case .unknown: .neutral
      }
    }
  }

  @Environment(\.surrealpolitikTheme) private var theme

  public init(rank: Int) {
    self.label = "#\(rank)"
    self.style = .forRank(rank)
  }

  public init(label: String, style: Style) {
    self.label = label
    self.style = style
  }

  public var body: some View {
    Text(label)
      .font(theme.typography.jewelBadge)
      .monospacedDigit()
      .foregroundStyle(foregroundColor)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .frame(minWidth: 34)
      .background(surfaceColor, in: RoundedRectangle(cornerRadius: 2))
      .overlay(RoundedRectangle(cornerRadius: 2).stroke(borderColor, lineWidth: 1))
  }

  private var foregroundColor: Color {
    switch style {
    case .gold: theme.palette.medalGold
    case .silver: theme.palette.medalSilver
    case .bronze: theme.palette.medalBronze
    case .neutral: theme.palette.medalSlate
    }
  }

  private var surfaceColor: Color {
    switch style {
    case .gold: theme.palette.medalGoldSurface
    case .silver: theme.palette.medalSilverSurface
    case .bronze: theme.palette.medalBronzeSurface
    case .neutral: theme.palette.medalSlateSurface
    }
  }

  private var borderColor: Color {
    switch style {
    case .gold: theme.palette.medalGold.opacity(0.45)
    case .silver: theme.palette.medalSilver.opacity(0.45)
    case .bronze: theme.palette.medalBronzeBorder
    case .neutral: theme.palette.medalSlateBorder
    }
  }
}

/// Shared earned season badges shelf rendered in AccountSheet and iPad League sidebar.
public struct SeasonBadgesShelfView: View {
  public let badges: [ClientSeasonBadge]

  @Environment(\.surrealpolitikTheme) private var theme

  public init(badges: [ClientSeasonBadge]) {
    self.badges = badges
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("SEASON BADGES")
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkSecondary)

      VStack(spacing: 6) {
        ForEach(badges, id: \.self) { badge in
          HStack(spacing: 10) {
            RankSealBadge(
              label: badgeSealShortLabel(badge.badge),
              style: .forBadge(badge.badge)
            )
            VStack(alignment: .leading, spacing: 1) {
              Text(LeagueViewModel.badgeTitle(badge.badge))
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
              Text(badge.seasonId)
                .font(theme.typography.questionDetail)
                .monospacedDigit()
                .foregroundStyle(theme.palette.inkSecondary)
            }
            Spacer(minLength: 4)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
          .accessibilityElement(children: .combine)
        }
      }
    }
    .accessibilityIdentifier("league.seasonBadgesShelf")
  }

  private func badgeSealShortLabel(_ tier: ClientBadgeTier) -> String {
    switch tier {
    case .seasonChampion: "#1"
    case .seasonPodium: "PODIUM"
    case .seasonTopTen: "TOP 10"
    case .unknown: "HONOR"
    }
  }
}

/// Top-level Fine Cotton / Velvet Playbill League screen: Standings, Hall of Fame, Meta Reports,
/// and interactive Candidate Stage Showcases.
public struct LeagueView: View {
  public let model: LeagueViewModel
  public let accountModel: AccountSessionModel?
  public let playerLook: CandidateLook
  public let playerStageLook: StageLook
  public let isActive: Bool
  public let onClose: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    model: LeagueViewModel,
    accountModel: AccountSessionModel? = nil,
    playerLook: CandidateLook = .boarMagnate,
    playerStageLook: StageLook = .standardBroadsheet,
    isActive: Bool = true,
    onClose: @escaping () -> Void
  ) {
    self.model = model
    self.accountModel = accountModel
    self.playerLook = playerLook
    self.playerStageLook = playerStageLook
    self.isActive = isActive
    self.onClose = onClose
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w

      ZStack(alignment: .top) {
        VStack(spacing: 0) {
          PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
            Text("\(model.activeSeasonLabel) ELECTION")
              .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
              .tracking(isCompactSE ? 1.0 : 1.4)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.8)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("league.headerTitle")
          } center: {
            EmptyView()
          } trailing: {
            Button {
              onClose()
            } label: {
              Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(theme.palette.inkPrimary)
                .gazetteFloatingBadge(isSquare: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("league.closeButton")
            .accessibilityLabel("Close Election")
          }
          .zIndex(2)

          ZStack(alignment: .top) {
            if isRegular {
              TheaterStageBackdrop(
                route: .league,
                showBoardFloor: false,
                dimmed: false,
                spotlightSide: .balanced,
                ignoresTopSafeArea: false,
                stageLook: playerStageLook,
                isActive: isActive && model.inspectedShowcase == nil
                  && model.inspectedPlayerProfile == nil
              )
            } else {
              ZStack {
                theme.palette.vellumSheet
                if theme.palette.paperGrainOpacity > 0,
                  let grain = StageArtAsset.image(for: .cottonPaperGrain)
                {
                  Image(uiImage: grain)
                    .resizable(resizingMode: .tile)
                    .opacity(theme.palette.paperGrainOpacity * 0.55)
                }
              }
              .ignoresSafeArea(edges: .bottom)
              .accessibilityHidden(true)
            }

            // Main Front-Page Gazette editorial sheet
            VStack(spacing: isCompactSE ? 10 : 12) {
              tabBar(isRegular: isRegular)

              Group {
                switch model.activeTab {
                case .standings:
                  StandingsTabView(
                    model: model,
                    playerLook: playerLook,
                    playerStageLook: playerStageLook,
                    isCompactSE: isCompactSE,
                    isRegular: isRegular
                  )
                case .election:
                  ElectionTabView(
                    model: model,
                    isCompactSE: isCompactSE,
                    isRegular: isRegular
                  )
                case .stats:
                  YourStatsTabView(
                    model: model,
                    isCompactSE: isCompactSE
                  )
                case .hallOfFame:
                  HallOfFameTabView(
                    model: model,
                    isCompactSE: isCompactSE,
                    isRegular: isRegular
                  )
                case .reports:
                  MetaReportsTabView(
                    model: model,
                    isCompactSE: isCompactSE
                  )
                }
              }
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 12 : 16)
            .padding(.bottom, isCompactSE ? 8 : 14)
            .frame(maxWidth: contentMaxW, maxHeight: .infinity, alignment: .top)
            .gazettePaperSheet()
            .padding(.top, isRegular ? 8 : 0)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: w, height: h)
        .disabled(model.inspectedShowcase != nil || model.inspectedPlayerProfile != nil)
        .accessibilityHidden(model.inspectedShowcase != nil || model.inspectedPlayerProfile != nil)

        if model.errorMessage != nil || accountModel?.bannerNotice != nil {
          VStack(spacing: 6) {
            Spacer(minLength: 0)
            if let error = model.errorMessage {
              SurrealErrorBanner(message: error, onDismiss: { model.dismissError() })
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
              .accessibilityIdentifier("league.accountNoticeBanner")
            }
          }
          .padding(.bottom, 16)
          .frame(width: w, height: h)
        }

        if model.isLoadingPlayerProfile && model.inspectedPlayerProfile == nil {
          VStack {
            Spacer(minLength: 0)
            HStack(spacing: 8) {
              ProgressView()
                .controlSize(.small)
                .tint(theme.palette.inkPrimary)
              Text("Loading profile…")
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .gazetteFloatingBadge()
            Spacer(minLength: 0)
          }
          .frame(width: w, height: h)
          .allowsHitTesting(false)
          .zIndex(24)
        }

        if let showcase = model.inspectedShowcase {
          CandidateShowcaseSheet(
            profile: showcase,
            onDismiss: { model.dismissShowcase() }
          )
          .transition(.opacity)
          .zIndex(25)
        }

        if let profile = model.inspectedPlayerProfile {
          let isSelf = accountModel?.account?.userId == profile.userId
          PlayerProfileSheet(
            profile: profile,
            isSelf: isSelf,
            isBusy: model.isLoadingProfile,
            errorMessage: model.profileActionError,
            noticeMessage: model.profileActionNotice,
            onReport: {
              let userId = profile.userId
              let username = profile.username
              model.dismissPlayerProfile()
              accountModel?.openReportPlayer(userId: userId, username: username)
            },
            onToggleBlock: {
              Task {
                await model.toggleBlockInspectedPlayer()
              }
            },
            onDismiss: { model.dismissPlayerProfile() }
          )
          .transition(.opacity)
          .zIndex(26)
        }
      }
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.activeTab)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.inspectedShowcase)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.inspectedPlayerProfile)
    .task {
      await model.loadInitialIfNeeded()
    }
  }

  private func tabBar(isRegular: Bool) -> some View {
    HStack(spacing: isRegular ? 5 : 3) {
      ForEach(LeagueTab.allCases, id: \.self) { tab in
        let isSelected = model.activeTab == tab
        Button {
          model.selectTab(tab)
        } label: {
          Text(tab.title.uppercased())
            .font(.system(.caption, design: .serif, weight: isSelected ? .bold : .semibold))
            .tracking(isRegular ? 0.4 : 0.05)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .allowsTightening(true)
            .padding(.horizontal, isRegular ? 6 : 2)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected
                ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
              in: RoundedRectangle(cornerRadius: 2)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 2).stroke(
                isSelected ? theme.palette.inkPrimary.opacity(0.75) : theme.palette.hairline,
                lineWidth: isSelected ? 1.2 : theme.metrics.hairlineWidth
              )
            )
            .overlay(alignment: .bottom) {
              if isSelected {
                Rectangle()
                  .fill(theme.palette.inkPrimary)
                  .frame(height: 2.5)
              }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("league.tab.\(tab.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }
}
