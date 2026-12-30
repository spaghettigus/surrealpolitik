import GameClient
import GameCore
import SwiftUI

/// Snapshot of a ranked or Hall of Fame candidate's look, equipped 5-slot debate stage, and stats
/// rendered inside `CandidateShowcaseSheet` when inspected from Leaderboards or Stats.
public struct CandidateShowcaseProfile: Equatable, Hashable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let subtitle: String
  public let rank: Int?
  public let seasonElo: Int?
  public let peakElo: Int?
  public let matchesPlayed: Int?
  public let look: CandidateLook
  public let stageLook: StageLook
  public let badge: ClientBadgeTier?

  public init(
    id: String,
    displayName: String,
    subtitle: String,
    rank: Int? = nil,
    seasonElo: Int? = nil,
    peakElo: Int? = nil,
    matchesPlayed: Int? = nil,
    look: CandidateLook,
    stageLook: StageLook,
    badge: ClientBadgeTier? = nil
  ) {
    self.id = id
    self.displayName = displayName
    self.subtitle = subtitle
    self.rank = rank
    self.seasonElo = seasonElo
    self.peakElo = peakElo
    self.matchesPlayed = matchesPlayed
    self.look = look
    self.stageLook = stageLook
    self.badge = badge
  }
}

/// Theatrical modal dossier displaying any Leaderboard or Hall of Fame candidate standing inside
/// THEIR OWN equipped 5-slot Debate Stage (Theater, Lighting, Personal Podium, UI Chrome, and
/// Pinwheel Finish) with live animated Rive emotes and strict `dialog-row` two-button ergonomics.
public struct CandidateShowcaseSheet: View {
  public let profile: CandidateShowcaseProfile
  public let onDismiss: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @State private var poseMode: ShowcasePoseMode = .celebrate

  private enum ShowcasePoseMode: CaseIterable {
    case celebrate
    case dance
    case idle

    var candidatePose: CandidatePose {
      switch self {
      case .celebrate: .victorious
      case .dance: .dancing
      case .idle: .idle
      }
    }

    var buttonLabel: String {
      switch self {
      case .celebrate: "Dance"
      case .dance: "Idle"
      case .idle: "Celebrate"
      }
    }

    var symbolName: String {
      switch self {
      case .celebrate: "music.note"
      case .dance: "person.fill"
      case .idle: "sparkles"
      }
    }

    var next: ShowcasePoseMode {
      switch self {
      case .celebrate: .dance
      case .dance: .idle
      case .idle: .celebrate
      }
    }
  }

  public init(
    profile: CandidateShowcaseProfile,
    onDismiss: @escaping () -> Void
  ) {
    self.profile = profile
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let showcaseTheme = SurrealpolitikTheme.resolve(for: profile.stageLook)
    let isRegular = horizontalSizeClass == .regular

    showcaseCard(theme: showcaseTheme, isRegular: isRegular)
      .environment(\.surrealpolitikTheme, showcaseTheme)
      .task(id: profile.stageLook) {
        await StageArtAsset.prewarm(stageLook: profile.stageLook)
      }
  }

  private func showcaseCard(theme: SurrealpolitikTheme, isRegular: Bool) -> some View {
    let stageTheme = profile.stageLook.resolvedThemeForRendering
    let stageChrome = profile.stageLook.resolvedChromeForRendering
    let stagePinwheel = profile.stageLook.resolvedPinwheelForRendering
    let stagePodium = profile.stageLook.resolvedPodiumForRendering
    let stageLighting = profile.stageLook.resolvedLightingForRendering
    let stageSignStyle = profile.stageLook.resolvedSignStyleForRendering
    let stageCurtainRGB = profile.stageLook.resolvedCurtainRGB

    return EditorialModalCard(
      maxWidth: isRegular ? 480 : 410,
      isBarrierDismissDisabled: false,
      onBarrierDismiss: onDismiss
    ) {
      VStack(spacing: 0) {
        // 1. Live framed miniature Debate Stage wearing THIS player's complete StageLook
        GeometryReader { stageProxy in
          let stageW = stageProxy.size.width
          let stageH = stageProxy.size.height
          let avatarH = min(max(150, stageH - 18), isRegular ? 270 : 230)
          let podiumH = max(54, avatarH * 0.34)

          ZStack(alignment: .bottom) {
            TheaterStageBackdrop(
              route: .customizer,
              showBoardFloor: false,
              floorHeight: 40,
              dimmed: false,
              spotlightSide: .centerSolo,
              ignoresTopSafeArea: true,
              stageLook: profile.stageLook,
              isActive: true
            )

            StageFloorBand(
              height: 40,
              horizontalInset: 0,
              stageThemeId: stageTheme.id,
              isFootlightsEnabled: stageLighting.id == StageCatalog.gildedFootlightsId,
              lightingId: stageLighting.id
            )

            ZStack(alignment: .bottomTrailing) {
              AvatarView(
                look: profile.look,
                pose: poseMode.candidatePose,
                mirrored: true,
                gaze: poseMode == .celebrate ? .skyward : .center,
                isActive: true
              )
              .frame(height: avatarH, alignment: .bottom)
              .frame(maxWidth: .infinity)

              StagePodiumView(
                podiumId: stagePodium.id,
                height: podiumH
              )
              .padding(.trailing, max(16, stageW * 0.12))
              .padding(.bottom, 2)
            }
            .padding(.bottom, 6)
          }
          .frame(width: stageW, height: stageH)
          .clipped()
        }
        .frame(height: isRegular ? 290 : 236)
        .clipShape(
          UnevenRoundedRectangle(
            topLeadingRadius: GazettePanelChrome.cornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: GazettePanelChrome.cornerRadius
          )
        )
        .padding(.top, 4)
        .padding(.horizontal, 4)
        .overlay(alignment: .bottom) {
          GazettePanelChrome.doubleRule(theme: theme)
            .padding(.horizontal, 4)
        }

        // 2. Dossier identity, stats, stage gear summary & strict two-button dialog row
        VStack(alignment: .leading, spacing: 10) {
          HStack(alignment: .center, spacing: 8) {
            if let rank = profile.rank {
              RankSealBadge(rank: rank)
            }
            VStack(alignment: .leading, spacing: 1) {
              Text(profile.displayName)
                .font(theme.typography.stageTitle)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
              Text(profile.subtitle)
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if let badge = profile.badge {
              RankSealBadge(
                label: badgeShortLabel(badge),
                style: .forBadge(badge)
              )
            }
          }

          if profile.seasonElo != nil || profile.peakElo != nil || profile.matchesPlayed != nil {
            HStack(spacing: 8) {
              if let elo = profile.seasonElo {
                statTile(
                  title: profile.peakElo == nil ? "FINAL RATING" : "SEASON",
                  value: LeagueViewModel.formatElo(elo),
                  theme: theme
                )
              }
              if let peak = profile.peakElo {
                statTile(
                  title: "PEAK",
                  value: LeagueViewModel.formatElo(peak),
                  theme: theme
                )
              }
              if let played = profile.matchesPlayed {
                statTile(
                  title: "RATED",
                  value: "\(played)",
                  theme: theme
                )
              }
            }
          }

          // Wrapping Front-Page Gazette Stage & UI kit stamps (zero duplicates, zero horizontal clipping)
          GazetteWrapLayout(spacing: 6, rowSpacing: 6) {
            gearChip(icon: "theatermasks.fill", label: stageTheme.shortLabel, theme: theme)
            gearChip(icon: "signpost.right.fill", label: stageSignStyle.shortLabel, theme: theme)
            if let stageCurtainRGB {
              curtainGearChip(rgb: stageCurtainRGB, theme: theme)
            }
            gearChip(
              icon: "doc.richtext", label: showcaseChromeLabel(stageChrome), theme: theme)
            gearChip(icon: "dial.medium.fill", label: stagePinwheel.shortLabel, theme: theme)
            gearChip(icon: "mic.fill", label: stagePodium.shortLabel, theme: theme)
            gearChip(icon: "sun.max.fill", label: stageLighting.shortLabel, theme: theme)
          }
          .accessibilityIdentifier("showcase.stageGearRow")

          // Strict two-control dialog action row (leading Close, trailing Pose audition)
          HStack(spacing: 10) {
            Button {
              onDismiss()
            } label: {
              Text("CLOSE")
                .font(.system(.subheadline, design: .serif, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(theme.palette.inkPrimary)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background { GazettePanelChrome.secondaryButtonBackground(theme: theme) }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("showcase.closeButton")

            Button {
              poseMode = poseMode.next
            } label: {
              HStack(spacing: 6) {
                Image(systemName: poseMode.symbolName)
                  .font(.caption.weight(.bold))
                Text(poseMode.buttonLabel.uppercased())
                  .font(.system(.subheadline, design: .serif, weight: .bold))
                  .tracking(0.7)
              }
              .foregroundStyle(theme.palette.inkOnDark)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("showcase.poseButton")
            .accessibilityLabel("Switch candidate showcase pose to \(poseMode.buttonLabel)")
          }
          .padding(.top, 2)
        }
        .padding(16)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("showcase.sheet")
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: poseMode)
  }

  private func statTile(title: String, value: String, theme: SurrealpolitikTheme) -> some View {
    VStack(spacing: 2) {
      Text(title)
        .font(theme.typography.jewelBadge)
        .tracking(0.7)
        .foregroundStyle(theme.palette.inkMuted)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
      Text(value)
        .font(.system(.headline, design: .serif, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 8)
    .padding(.horizontal, 6)
    .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.34 : 0.42),
          lineWidth: 1.0
        )
    )
  }

  private func gearChip(icon: String, label: String, theme: SurrealpolitikTheme) -> some View {
    HStack(spacing: 4) {
      Image(systemName: icon)
        .font(.caption2.weight(.semibold))
        .foregroundStyle(theme.palette.youGoldDeep)
      Text(label.uppercased())
        .font(theme.typography.jewelBadge)
        .tracking(0.4)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 4)
    .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.34 : 0.42),
        lineWidth: 1.0
      )
    )
  }

  private func curtainGearChip(rgb: Int, theme: SurrealpolitikTheme) -> some View {
    HStack(spacing: 4) {
      Circle()
        .fill(theme.palette.color(forRGB: rgb))
        .frame(width: 8, height: 8)
        .overlay(Circle().stroke(theme.palette.inkPrimary.opacity(0.6), lineWidth: 0.8))
        .accessibilityHidden(true)
      Text("CUSTOM DRAPE")
        .font(theme.typography.jewelBadge)
        .tracking(0.4)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 4)
    .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.34 : 0.42),
        lineWidth: 1.0
      )
    )
  }

  private func showcaseChromeLabel(_ chrome: StageChromeItem) -> String {
    switch chrome.id {
    case StageCatalog.fineCottonChromeId: "Fine Cotton"
    case StageCatalog.parchmentGildedChromeId: "Gilded Parchment"
    case StageCatalog.velvetPlaybillChromeId: "Velvet Playbill"
    default: chrome.displayName
    }
  }

  private func badgeShortLabel(_ tier: ClientBadgeTier) -> String {
    switch tier {
    case .seasonChampion: "CHAMPION"
    case .seasonPodium: "PODIUM"
    case .seasonTopTen: "TOP 10"
    case .unknown: "HONOR"
    }
  }
}

/// Deterministic left-to-right wrapping layout for compact Gazette stage stamps.
private struct GazetteWrapLayout: Layout {
  let spacing: CGFloat
  let rowSpacing: CGFloat

  func sizeThatFits(
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache: inout ()
  ) -> CGSize {
    let maxWidth = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var maxLineWidth: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > maxWidth {
        maxLineWidth = max(maxLineWidth, x - spacing)
        x = 0
        y += rowHeight + rowSpacing
        rowHeight = 0
      }
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    maxLineWidth = max(maxLineWidth, max(0, x - spacing))
    return CGSize(
      width: maxWidth.isFinite ? maxWidth : maxLineWidth,
      height: y + rowHeight
    )
  }

  func placeSubviews(
    in bounds: CGRect,
    proposal: ProposedViewSize,
    subviews: Subviews,
    cache: inout ()
  ) {
    var x = bounds.minX
    var y = bounds.minY
    var rowHeight: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > bounds.minX && x + size.width > bounds.maxX + 0.5 {
        x = bounds.minX
        y += rowHeight + rowSpacing
        rowHeight = 0
      }
      subview.place(
        at: CGPoint(x: x, y: y),
        anchor: .topLeading,
        proposal: ProposedViewSize(size)
      )
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
  }
}
