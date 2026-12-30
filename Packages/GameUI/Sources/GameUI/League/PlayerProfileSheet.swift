import GameClient
import GameCore
import SwiftUI

/// Interactive Player Profile Sheet for any ranked or Hall of Fame candidate with a `userId`.
/// Features a 2-segment switcher (`Stage` | `Report Card`) using `controlSelectedTabFill` /
/// `controlInactiveFill` and a strict two-control bottom action row (`Close` | `Pose` or `Report`).
public struct PlayerProfileSheet: View {
  public enum Segment: String, CaseIterable, Sendable {
    case stage
    case reportCard

    public var title: String {
      switch self {
      case .stage: "Stage"
      case .reportCard: "Report Card"
      }
    }
  }

  public let profile: ClientPlayerProfile
  public let isSelf: Bool
  public let isBusy: Bool
  public let errorMessage: String?
  public let noticeMessage: String?
  public let onReport: () -> Void
  public let onToggleBlock: () -> Void
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var segment: Segment = .reportCard
  @State private var previewPose: CandidatePose = .idle

  public init(
    profile: ClientPlayerProfile,
    isSelf: Bool,
    isBusy: Bool = false,
    errorMessage: String? = nil,
    noticeMessage: String? = nil,
    onReport: @escaping () -> Void,
    onToggleBlock: @escaping () -> Void,
    onDismiss: @escaping () -> Void
  ) {
    self.profile = profile
    self.isSelf = isSelf
    self.isBusy = isBusy
    self.errorMessage = errorMessage
    self.noticeMessage = noticeMessage
    self.onReport = onReport
    self.onToggleBlock = onToggleBlock
    self.onDismiss = onDismiss
  }

  private var displayName: String {
    profile.username ?? "Candidate"
  }

  private var previewTheme: SurrealpolitikTheme {
    SurrealpolitikTheme.resolve(for: profile.stageLook)
  }

  public var body: some View {
    EditorialModalCard(maxWidth: 440, isBarrierDismissDisabled: isBusy) {
      onDismiss()
    } content: {
      VStack(alignment: .leading, spacing: 12) {
        // Header
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          VStack(alignment: .leading, spacing: 2) {
            Text(displayName)
              .font(theme.typography.stageTitle)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
              .accessibilityAddTraits(.isHeader)

            Text(
              "Season \(LeagueViewModel.formatElo(profile.currentSeasonElo)) · Peak \(LeagueViewModel.formatElo(profile.lifetimeBestElo))"
            )
            .font(theme.typography.questionDetail)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
          }

          Spacer(minLength: 4)

          if !isSelf {
            Button(action: onToggleBlock) {
              Text(profile.isBlocked ? "Unblock" : "Block")
                .font(theme.typography.jewelBadge)
                .foregroundStyle(
                  profile.isBlocked ? theme.palette.inkPrimary : theme.palette.loseCrimson
                )
                .padding(.horizontal, 12)
                .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.vellumElevated, in: Capsule())
                .overlay(
                  Capsule().stroke(
                    profile.isBlocked
                      ? theme.palette.hairline : theme.palette.loseCrimson.opacity(0.45),
                    lineWidth: 1
                  )
                )
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("playerProfile.blockToggleButton")
          }
        }

        // 2-segment switcher: Stage | Report Card
        HStack(spacing: 6) {
          ForEach(Segment.allCases, id: \.self) { tab in
            let isSelected = segment == tab
            Button {
              segment = tab
            } label: {
              Text(tab.title)
                .font(theme.typography.sliceMeta)
                .foregroundStyle(
                  isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkPrimary
                )
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(
                  isSelected
                    ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
                  in: Capsule()
                )
                .overlay(
                  Capsule().stroke(
                    isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                    lineWidth: isSelected ? 1.4 : theme.metrics.hairlineWidth
                  )
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("playerProfile.segment.\(tab.rawValue)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }

        // Active body
        if segment == .stage {
          stagePreview
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 10) {
              RivalReportCardView(
                card: profile.reportCard,
                rivalName: nil,
                compact: false
              )

              if !profile.badges.isEmpty {
                SeasonBadgesShelfView(badges: profile.badges)
              }
            }
            .padding(.horizontal, 3)
            .padding(.top, 2)
            .padding(.bottom, 8)
          }
          .scrollIndicators(.visible)
          .frame(maxHeight: 340)
        }

        if let errorMessage {
          Text(errorMessage)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("playerProfile.errorMessage")
        } else if let noticeMessage {
          Text(noticeMessage)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.winEmerald)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("playerProfile.noticeMessage")
        }

        // Strict two-control bottom action row: Close | Pose (Stage) or Report (Report Card)
        HStack(spacing: 10) {
          Button(action: onDismiss) {
            Text("Close")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .disabled(isBusy)
          .accessibilityIdentifier("playerProfile.closeButton")

          if segment == .stage {
            Button {
              cyclePose()
            } label: {
              Text(poseButtonTitle)
                .font(theme.typography.actionButton)
                .foregroundStyle(theme.palette.inkOnDark)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.hudEspresso, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("playerProfile.poseButton")
          } else if !isSelf {
            Button(action: onReport) {
              Text("Report")
                .font(theme.typography.actionButton)
                .foregroundStyle(theme.palette.inkOnDark)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.loseCrimson, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("playerProfile.reportButton")
          }
        }
      }
      .padding(20)
    }
    .accessibilityIdentifier("league.playerProfileSheet")
  }

  private var stagePreview: some View {
    ZStack(alignment: .bottom) {
      TheaterStageBackdrop(
        route: .customizer,
        showBoardFloor: false,
        dimmed: false,
        spotlightSide: .centerSolo,
        ignoresTopSafeArea: true,
        stageLook: profile.stageLook,
        isActive: true
      )

      StageFloorBand(
        height: 44,
        horizontalInset: 0,
        stageThemeId: profile.stageLook.resolvedThemeForRendering.id,
        isFootlightsEnabled: profile.stageLook.resolvedLightingForRendering.id
          == StageCatalog.gildedFootlightsId,
        lightingId: profile.stageLook.resolvedLightingForRendering.id
      )

      HStack(alignment: .bottom, spacing: -14) {
        AvatarView(
          look: profile.look,
          pose: previewPose,
          mirrored: true,
          isActive: true
        )
        .frame(height: 220)

        StagePodiumView(
          podiumId: profile.stageLook.resolvedPodiumForRendering.id,
          height: 76
        )
      }
      .padding(.bottom, 6)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 280)
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .overlay(
      RoundedRectangle(cornerRadius: 16)
        .stroke(theme.palette.doubleRule, lineWidth: 1.2)
    )
    .environment(\.surrealpolitikTheme, previewTheme)
    .accessibilityIdentifier("playerProfile.stagePreview")
  }

  private var poseButtonTitle: String {
    switch previewPose {
    case .idle: "Dance"
    case .dancing: "Celebrate"
    default: "Idle"
    }
  }

  private func cyclePose() {
    switch previewPose {
    case .idle: previewPose = .dancing
    case .dancing: previewPose = .victorious
    default: previewPose = .idle
    }
  }
}
