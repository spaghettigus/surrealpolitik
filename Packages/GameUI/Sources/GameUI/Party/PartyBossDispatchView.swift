import GameCore
import SwiftUI

/// Compact, non-blocking 1920s newspaper-clipping Boss Dispatch telegram strip displaying a
/// miniature `.bossPortrait` live-reacting Party Boss portrait, Party Wax-Seal Crest, kicker,
/// optional Tomorrow's Front Page headline, and 1-2 line satirical Boss quip.
public struct PartyBossDispatchView: View {
  public let party: PoliticalParty
  public let event: PartyBossQuipEvent
  public let kickerOverride: String?
  public let headline: String?
  public let pose: CandidatePose
  public let reactionTriggerCount: Int
  public let isActive: Bool
  public let isCompact: Bool
  public let onTap: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    party: PoliticalParty,
    event: PartyBossQuipEvent,
    kickerOverride: String? = nil,
    headline: String? = nil,
    pose: CandidatePose = .speaking,
    reactionTriggerCount: Int = 0,
    isActive: Bool = true,
    isCompact: Bool = false,
    onTap: (() -> Void)? = nil
  ) {
    self.party = party
    self.event = event
    self.kickerOverride = kickerOverride
    self.headline = headline
    self.pose = pose
    self.reactionTriggerCount = reactionTriggerCount
    self.isActive = isActive
    self.isCompact = isCompact
    self.onTap = onTap
  }

  private var boss: PartyBoss {
    PartyBossCatalog.boss(for: party)
  }

  private var kickerText: String {
    if let kickerOverride {
      return kickerOverride
    }
    return "\(boss.shortName.uppercased()) · DISPATCH"
  }

  private var quipText: String {
    boss.quip(for: event)
  }

  public var body: some View {
    let content = HStack(alignment: .center, spacing: isCompact ? 8 : 10) {
      ZStack(alignment: .bottom) {
        theme.palette.vellumSheet
        AvatarView(
          look: boss.look,
          pose: pose,
          mirrored: true,
          framing: .bossPortrait,
          shoutTriggerCount: reactionTriggerCount,
          isActive: isActive
        )
        .frame(width: isCompact ? 46 : 54, height: isCompact ? 50 : 58)
        .clipped()
      }
      .frame(width: isCompact ? 46 : 54, height: isCompact ? 50 : 58)
      .clipShape(RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
      .overlay(
        RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          .stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.65), lineWidth: 1.2)
      )
      .overlay(alignment: .bottomTrailing) {
        PartyCrestBadgeView(party: party, size: isCompact ? 17 : 20)
          .offset(x: 4, y: 4)
      }
      .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: isCompact ? 2 : 3) {
        HStack(spacing: 4) {
          Text(kickerText)
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.74)

          Spacer(minLength: 2)

          if onTap != nil {
            Image(systemName: "quote.bubble")
              .font(.caption2.weight(.bold))
              .foregroundStyle(theme.palette.inkMuted)
              .accessibilityHidden(true)
          }
        }

        if let headline, !headline.isEmpty {
          Text(headline)
            .font(.system(.caption, design: .serif, weight: .bold))
            .tracking(0.35)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(2)
            .minimumScaleFactor(0.78)
            .fixedSize(horizontal: false, vertical: true)
        }

        Text("\"\(quipText)\"")
          .font(isCompact ? theme.typography.caption : theme.typography.questionDetail)
          .italic()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(isCompact ? 2 : 3)
          .minimumScaleFactor(0.80)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, isCompact ? 10 : 12)
    .padding(.vertical, isCompact ? 7 : 9)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.60), lineWidth: 1.2)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 1)
        .stroke(theme.palette.doubleRule.opacity(0.68), lineWidth: 0.6)
        .padding(2.5)
    )

    if let onTap {
      Button(action: onTap) {
        content
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("\(boss.name): \(headline ?? "") \(quipText)")
    } else {
      content
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(boss.name): \(headline ?? "") \(quipText)")
    }
  }
}
