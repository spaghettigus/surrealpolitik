import GameClient
import SwiftUI

/// Seasonal Top 100 Standings tab with unified AA rank seals, sticky Your Standing card
/// (or 5-pip qualification progress card), and two-column iPad Regular split.
public struct StandingsTabView: View {
  public let model: LeagueViewModel
  public let badges: [ClientSeasonBadge]
  public let isCompactSE: Bool
  public let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    model: LeagueViewModel,
    badges: [ClientSeasonBadge] = [],
    isCompactSE: Bool,
    isRegular: Bool
  ) {
    self.model = model
    self.badges = badges
    self.isCompactSE = isCompactSE
    self.isRegular = isRegular
  }

  public var body: some View {
    if let leaderboard = model.leaderboard {
      if isRegular {
        HStack(alignment: .top, spacing: 14) {
          standingsListColumn(leaderboard: leaderboard)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

          VStack(alignment: .leading, spacing: 12) {
            yourStandingSection(leaderboard: leaderboard)
            if !badges.isEmpty {
              SeasonBadgesShelfView(badges: badges)
            }
            Spacer(minLength: 0)
          }
          .frame(width: 248)
        }
      } else {
        VStack(spacing: isCompactSE ? 8 : 10) {
          standingsListColumn(leaderboard: leaderboard)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

          yourStandingSection(leaderboard: leaderboard)
        }
      }
    } else if model.isLoading {
      loadingPlaceholder
    } else {
      retryPlaceholder
    }
  }

  private func standingsListColumn(leaderboard: ClientLeaderboard) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text("TOP 100 · MIN \(leaderboard.minimumMatches) RATED")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)

        Spacer(minLength: 4)

        Text(LeagueViewModel.utcResetDateLabel(leaderboard.seasonEndsAt))
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .padding(.horizontal, 4)

      if leaderboard.entries.isEmpty {
        VStack(spacing: 6) {
          Text("No Ranked Candidates Yet")
            .font(theme.typography.sectionHeader)
            .foregroundStyle(theme.palette.inkPrimary)
          Text(
            "Complete \(leaderboard.minimumMatches) rated debates this season to claim the opening rank."
          )
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
          RoundedRectangle(cornerRadius: 14)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(leaderboard.entries, id: \.rank) { entry in
              standingRow(entry)
            }
          }
          .padding(.bottom, 18)
        }
        .scrollIndicators(.visible)
        .overlay(alignment: .bottom) {
          LinearGradient(
            colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
            startPoint: .top,
            endPoint: .bottom
          )
          .frame(height: 20)
          .allowsHitTesting(false)
        }
      }
    }
    .accessibilityIdentifier("league.standingsList")
  }

  private func standingRow(_ entry: ClientSeasonStandingEntry) -> some View {
    let tier = LeagueViewModel.standingTierLabel(for: entry.rank)
    return HStack(spacing: 10) {
      RankSealBadge(rank: entry.rank)

      VStack(alignment: .leading, spacing: 2) {
        Text(entry.username)
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)

        Text("Peak \(entry.lifetimeBestElo) · \(tier)")
          .font(theme.typography.questionDetail)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
      }

      Spacer(minLength: 4)

      VStack(alignment: .trailing, spacing: 1) {
        Text("\(entry.currentSeasonElo)")
          .font(.system(.headline, design: .serif, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
        Text("\(entry.matchesPlayed) rated")
          .font(.caption2)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkMuted)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, isCompactSE ? 8 : 10)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Rank \(entry.rank), \(entry.username), rating \(entry.currentSeasonElo), peak \(entry.lifetimeBestElo), \(tier)"
    )
  }

  @ViewBuilder
  private func yourStandingSection(leaderboard: ClientLeaderboard) -> some View {
    let standing = leaderboard.yourStanding
    if let rank = standing.rank, model.isQualifiedForStandings {
      // Sticky Burnt Sienna "Your Standing" archival card
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("YOUR STANDING")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.youGoldDeep)
          Spacer()
          Text("RANK #\(rank)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(theme.palette.youGold, in: Capsule())
        }

        HStack(alignment: .firstTextBaseline) {
          VStack(alignment: .leading, spacing: 2) {
            Text(standing.username ?? "Your Candidate")
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.8)
            Text(
              "Peak \(standing.lifetimeBestElo) · \(standing.matchesPlayed) rated \(standing.matchesPlayed == 1 ? "debate" : "debates")"
            )
            .font(theme.typography.questionDetail)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
          }

          Spacer(minLength: 8)

          Text("\(standing.currentSeasonElo)")
            .font(.system(.title3, design: .serif, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, isCompactSE ? 10 : 12)
      .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 14))
      .overlay(
        RoundedRectangle(cornerRadius: 14)
          .stroke(theme.palette.youGold.opacity(0.65), lineWidth: 1.2)
      )
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("league.yourStandingCard")
    } else {
      // 5-pip Qualification Progress card
      let remaining = model.remainingQualificationMatches
      let totalPips = max(1, standing.minimumMatches)
      let filledPips = min(totalPips, max(0, standing.matchesPlayed))

      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("QUALIFICATION PROGRESS")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.youGoldDeep)
          Spacer()
          Text("RATING \(standing.currentSeasonElo)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
        }

        HStack(spacing: 6) {
          ForEach(0..<totalPips, id: \.self) { index in
            Capsule()
              .fill(index < filledPips ? theme.palette.youGold : theme.palette.hairline)
              .frame(height: 8)
          }
        }
        .accessibilityHidden(true)

        Text(
          remaining == 1
            ? "Play 1 more rated debate to rank (\(filledPips) of \(totalPips) played)."
            : "Play \(remaining) more rated debates to rank (\(filledPips) of \(totalPips) played)."
        )
        .font(theme.typography.questionDetail)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, isCompactSE ? 10 : 12)
      .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 14))
      .overlay(
        RoundedRectangle(cornerRadius: 14)
          .stroke(theme.palette.youGold.opacity(0.55), lineWidth: 1)
      )
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("league.qualificationCard")
    }
  }

  private var loadingPlaceholder: some View {
    VStack(spacing: 12) {
      ProgressView()
        .tint(theme.palette.inkPrimary)
      Text("Loading season standings...")
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var retryPlaceholder: some View {
    VStack(spacing: 12) {
      Text("Standings Unavailable")
        .font(theme.typography.sectionHeader)
        .foregroundStyle(theme.palette.inkPrimary)
      Button {
        Task { await model.refreshActiveTab() }
      } label: {
        Text("Retry")
          .font(theme.typography.actionButton)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 24)
          .frame(minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.hudEspresso, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("league.retryButton")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
