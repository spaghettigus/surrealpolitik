import GameClient
import GameCore
import SwiftUI

/// Seasonal Top 100 Standings tab with unified AA rank seals, tappable Candidate Stage Showcases,
/// sticky Your Standing card (or 5-pip qualification progress card), and two-column iPad Regular split.
public struct StandingsTabView: View {
  public let model: LeagueViewModel
  public let playerLook: CandidateLook
  public let playerStageLook: StageLook
  public let isCompactSE: Bool
  public let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    model: LeagueViewModel,
    playerLook: CandidateLook = .boarMagnate,
    playerStageLook: StageLook = .standardBroadsheet,
    isCompactSE: Bool,
    isRegular: Bool
  ) {
    self.model = model
    self.playerLook = playerLook
    self.playerStageLook = playerStageLook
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
            seasonSummaryCard(leaderboard: leaderboard)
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
        ScrollView {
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
          .frame(maxWidth: .infinity)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        }
        .refreshable {
          await model.refreshActiveTab()
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(leaderboard.entries, id: \.rank) { entry in
              standingRow(entry, seasonId: leaderboard.seasonId)
            }
          }
          .padding(.bottom, 18)
        }
        .scrollIndicators(.visible)
        .refreshable {
          await model.refreshActiveTab()
        }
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

  private func standingRow(_ entry: ClientSeasonStandingEntry, seasonId: String) -> some View {
    let tier = LeagueViewModel.standingTierLabel(for: entry.rank)
    let eloText = LeagueViewModel.formatElo(entry.currentSeasonElo)
    let peakText = LeagueViewModel.formatElo(entry.lifetimeBestElo)
    let party = entry.partyId.flatMap { PoliticalPartyCatalog.party(id: $0) }
    let stageName = entry.stageLook?.resolvedThemeForRendering.shortLabel
    return Button {
      model.inspectStanding(entry, seasonId: seasonId)
    } label: {
      HStack(spacing: 10) {
        RankSealBadge(rank: entry.rank)

        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 5) {
            Text(entry.username)
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.8)

            if let party {
              HStack(spacing: 2.5) {
                Image(systemName: party.crestSymbol)
                  .font(.caption2.weight(.bold))
                Text(party.shortName)
                  .font(.caption2.weight(.bold))
              }
              .foregroundStyle(theme.palette.partyBrass)
              .padding(.horizontal, 5)
              .padding(.vertical, 2)
              .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.partyBrass.opacity(0.45), lineWidth: 0.75)
              )
              .lineLimit(1)
            }
          }

          Text(
            stageName.map { "Peak \(peakText) · \($0)" }
              ?? "Peak \(peakText) · \(tier)"
          )
          .font(theme.typography.questionDetail)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
        }

        Spacer(minLength: 4)

        VStack(alignment: .trailing, spacing: 1) {
          Text(eloText)
            .font(.system(.headline, design: .serif, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
          Text("\(entry.matchesPlayed) rated")
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkMuted)
        }

        Image(systemName: "chevron.right")
          .font(.caption2.weight(.semibold))
          .foregroundStyle(theme.palette.inkMuted)
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, isCompactSE ? 8 : 10)
      .frame(minHeight: theme.metrics.minTapTarget)
      .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("league.standingRow.\(entry.rank)")
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Rank \(entry.rank), \(entry.username)\(party.map { ", \($0.name)" } ?? ""), rating \(eloText), peak \(peakText), \(tier), tap to view stage showcase"
    )
  }

  @ViewBuilder
  private func yourStandingSection(leaderboard: ClientLeaderboard) -> some View {
    let standing = leaderboard.yourStanding
    let eloText = LeagueViewModel.formatElo(standing.currentSeasonElo)
    let peakText = LeagueViewModel.formatElo(standing.lifetimeBestElo)
    if model.isQualifiedForStandings {
      // Sticky Burnt Sienna "Your Standing" archival card (tappable to preview your own Stage Showcase)
      Button {
        model.inspectYourStanding(
          standing,
          seasonId: leaderboard.seasonId,
          look: playerLook,
          stageLook: playerStageLook
        )
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("YOUR STANDING")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.youGoldDeep)
            Spacer()
            Text(standing.rank.map { "RANK #\($0)" } ?? "RANKED")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkOnDark)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(theme.palette.youOxblood, in: RoundedRectangle(cornerRadius: 2))
          }

          HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
              Text(standing.username ?? "Your Candidate")
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
              Text(
                "Peak \(peakText) · \(standing.matchesPlayed) rated \(standing.matchesPlayed == 1 ? "debate" : "debates")"
              )
              .font(theme.typography.questionDetail)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkSecondary)
              .lineLimit(1)
              .minimumScaleFactor(0.82)
            }

            Spacer(minLength: 8)

            Text(eloText)
              .font(.system(.title3, design: .serif, weight: .bold))
              .monospacedDigit()
              .foregroundStyle(theme.palette.youOxblood)
          }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, isCompactSE ? 10 : 12)
        .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 2))
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.youOxblood.opacity(0.65), lineWidth: 1.2)
        )
      }
      .buttonStyle(.plain)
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
          Text("RATING \(eloText)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
        }

        HStack(spacing: 6) {
          ForEach(0..<totalPips, id: \.self) { index in
            RoundedRectangle(cornerRadius: 1)
              .fill(index < filledPips ? theme.palette.youOxblood : theme.palette.hairline)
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
      .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(theme.palette.partyBrass.opacity(0.55), lineWidth: 1.1)
      )
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("league.qualificationCard")
    }
  }

  private func seasonSummaryCard(leaderboard: ClientLeaderboard) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("SEASON SUMMARY")
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkSecondary)

      VStack(alignment: .leading, spacing: 6) {
        summaryRow(label: "Quarter", value: leaderboard.seasonId)
        summaryRow(
          label: "Qualification",
          value: "\(leaderboard.minimumMatches) rated debates"
        )
        summaryRow(
          label: "Ranked",
          value: "\(leaderboard.entries.count) listed"
        )
        summaryRow(
          label: "Schedule",
          value: LeagueViewModel.utcResetDateLabel(leaderboard.seasonEndsAt)
        )
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("league.seasonSummaryCard")
  }

  private func summaryRow(label: String, value: String) -> some View {
    HStack {
      Text(label)
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
      Spacer(minLength: 6)
      Text(value)
        .font(theme.typography.caption)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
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
        Task { await model.retryActiveTab() }
      } label: {
        BroadsheetButtonLabel("Retry", role: .primary, expandsHorizontally: false)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("league.retryButton")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
