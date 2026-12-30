import GameClient
import GameCore
import SwiftUI

/// Full scrollable editorial "Your Stats" sheet inside LeagueView:
/// Record Summary, Season Rating History Sparkline (`Canvas`), Skill vs. Luck, By Topic,
/// By Base Matchup, and Play Tendencies (heading & tabs stay pinned outside).
public struct YourStatsTabView: View {
  public let model: LeagueViewModel
  public let isCompactSE: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: LeagueViewModel, isCompactSE: Bool) {
    self.model = model
    self.isCompactSE = isCompactSE
  }

  public var body: some View {
    if let stats = model.yourStats {
      ScrollView {
        VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
          recordSummaryCard(stats: stats)
          ratingSparklineCard(history: stats.ratingHistory)
          skillVsLuckCard(summary: stats.summary)
          byTopicCard(lines: stats.summary.categoryStats)
          byBaseMatchupCard(lines: stats.summary.baseMatchupStats)
          playTendenciesCard(summary: stats.summary)
        }
        .padding(.bottom, 20)
      }
      .scrollIndicators(.visible)
      .refreshable {
        await model.refreshActiveTab()
      }
      .accessibilityIdentifier("league.yourStatsContent")
    } else if model.isLoading {
      VStack(spacing: 12) {
        ProgressView()
          .tint(theme.palette.inkPrimary)
        Text("Loading your stats…")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 12) {
        Text("Your Stats Unavailable")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Button {
          Task { await model.retryActiveTab() }
        } label: {
          BroadsheetButtonLabel("Retry", role: .primary, expandsHorizontally: false)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("league.statsRetryButton")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func recordSummaryCard(stats: ClientYourStats) -> some View {
    let summary = stats.summary
    let total = max(1, summary.wins + summary.losses + summary.draws)
    let winPct =
      summary.completedHumanMatches > 0
      ? Int((Double(summary.wins) / Double(total) * 100.0).rounded()) : 0
    let capFraction =
      stats.seasonComputerNetGainCap > 0
      ? min(
        1.0,
        max(0.0, CGFloat(stats.seasonComputerNetGain) / CGFloat(stats.seasonComputerNetGainCap)))
      : 0

    return sectionCard(title: "RECORD SUMMARY") {
      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .firstTextBaseline) {
          Text("\(summary.wins)W – \(summary.losses)L – \(summary.draws)D")
            .font(theme.typography.stageTitle)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
          Spacer(minLength: 4)
          Text("\(winPct)% WIN")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
        }

        HStack(spacing: 8) {
          compactStatPill(label: "COMEBACKS", value: "\(summary.comebackWins)")
          compactStatPill(
            label: "CLOSE GAMES",
            value: "\(summary.closeMatchWins)/\(summary.closeMatches)"
          )
          compactStatPill(label: "MANUAL TURNS", value: "\(summary.totalManualTurns)")
        }

        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text("SEASON AUTOMATON GAIN")
              .font(.caption2.weight(.bold))
              .foregroundStyle(theme.palette.inkSecondary)
            Spacer()
            Text("+\(stats.seasonComputerNetGain) / +\(stats.seasonComputerNetGainCap)")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkPrimary)
          }
          GeometryReader { proxy in
            ZStack(alignment: .leading) {
              Rectangle().fill(theme.palette.chartTrack)
              Rectangle()
                .fill(theme.palette.youOxblood)
                .frame(width: max(4, proxy.size.width * capFraction))
            }
          }
          .frame(height: 6)
        }
      }
    }
    .accessibilityIdentifier("stats.recordSummary")
  }

  private func ratingSparklineCard(history: [ClientRatingHistoryPoint]) -> some View {
    let minElo = history.map(\.rating).min() ?? 1_200
    let maxElo = history.map(\.rating).max() ?? 1_200
    let latestElo = history.last?.rating ?? 1_200
    let firstElo = history.first?.rating ?? latestElo

    return sectionCard(title: "SEASON RATING HISTORY") {
      if history.count < 2 {
        Text("Complete at least 2 rated debates this season to plot your rating curve.")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
      } else {
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("Low \(LeagueViewModel.formatElo(minElo))")
              .font(.caption2)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
            Spacer()
            Text("High \(LeagueViewModel.formatElo(maxElo))")
              .font(.caption2)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
          }

          Canvas { ctx, size in
            let span = max(1, maxElo - minElo)
            let padX: CGFloat = 6
            let padY: CGFloat = 8
            let usableW = max(1, size.width - padX * 2)
            let usableH = max(1, size.height - padY * 2)
            let stepX = usableW / CGFloat(max(1, history.count - 1))

            var line = Path()
            var points: [CGPoint] = []
            for (idx, pt) in history.enumerated() {
              let x = padX + CGFloat(idx) * stepX
              let norm = CGFloat(pt.rating - minElo) / CGFloat(span)
              let y = size.height - padY - norm * usableH
              let cg = CGPoint(x: x, y: y)
              points.append(cg)
              if idx == 0 {
                line.move(to: cg)
              } else {
                line.addLine(to: cg)
              }
            }

            // Soft fill under line
            if let first = points.first, let last = points.last {
              var area = line
              area.addLine(to: CGPoint(x: last.x, y: size.height))
              area.addLine(to: CGPoint(x: first.x, y: size.height))
              area.closeSubpath()
              ctx.fill(
                area,
                with: .linearGradient(
                  Gradient(colors: [
                    theme.palette.youGold.opacity(0.24),
                    theme.palette.youGold.opacity(0.02),
                  ]),
                  startPoint: CGPoint(x: 0, y: 0),
                  endPoint: CGPoint(x: 0, y: size.height)
                )
              )
            }

            ctx.stroke(
              line,
              with: .color(theme.palette.chartInkStrong),
              style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            )

            for (idx, pt) in points.enumerated() {
              let isHighStakes = history[idx].stakesMultiplier > 1
              let r: CGFloat = isHighStakes ? 3.8 : 2.6
              let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
              ctx.fill(
                Path(ellipseIn: rect),
                with: .color(isHighStakes ? theme.palette.youGold : theme.palette.chartInkStrong)
              )
            }
          }
          .frame(height: 84)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(
            "Season rating sparkline across \(history.count) debates, from \(LeagueViewModel.formatElo(firstElo)) to \(LeagueViewModel.formatElo(latestElo)), low \(LeagueViewModel.formatElo(minElo)), high \(LeagueViewModel.formatElo(maxElo))"
          )
        }
      }
    }
    .accessibilityIdentifier("stats.ratingSparkline")
  }

  private func skillVsLuckCard(summary: YourStatsSummary) -> some View {
    let diff = summary.halfPointsAboveExpected
    let diffColor: Color =
      diff > 0
      ? theme.palette.winEmerald
      : (diff < 0 ? theme.palette.loseCrimson : theme.palette.inkSecondary)

    return sectionCard(title: "SKILL VS. LUCK") {
      HStack(spacing: 8) {
        compactStatPill(
          label: "ACTUAL PTS",
          value: HalfPointFormatter.formatScore(summary.actualHalfPointsScored, rules: .v5Offline)
        )
        compactStatPill(
          label: "EXPECTED",
          value: HalfPointFormatter.formatScore(summary.expectedHalfPointsScored, rules: .v5Offline)
        )
        VStack(alignment: .leading, spacing: 2) {
          Text("DIFFERENTIAL")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
          Text(HalfPointFormatter.formatDelta(diff, rules: .v5Offline))
            .font(theme.typography.sectionHeader)
            .monospacedDigit()
            .foregroundStyle(diffColor)
            .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )
      }
    }
    .accessibilityIdentifier("stats.skillVsLuck")
  }

  private func byTopicCard(lines: [CategoryStatLine]) -> some View {
    sectionCard(title: "BY TOPIC") {
      VStack(spacing: 6) {
        ForEach(lines, id: \.category) { line in
          let avg = HalfPointFormatter.formatAveragePoints(
            halfPoints: line.halfPointsScored,
            turns: line.turnsPlayed
          )
          HStack(spacing: 6) {
            Text(line.category.shortName)
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
            GazetteDottedLeader()
            Text("\(line.turnsWon)W-\(line.turnsLost)L")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkSecondary)
            Text("avg \(avg)")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.partyBrass)
              .frame(width: 62, alignment: .trailing)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        }
      }
    }
    .accessibilityIdentifier("stats.byTopic")
  }

  private func byBaseMatchupCard(lines: [BaseMatchupStatLine]) -> some View {
    sectionCard(title: "BY BASE MATCHUP") {
      VStack(spacing: 6) {
        ForEach(lines, id: \.gap) { line in
          let label: String =
            switch line.gap {
            case 0: "Mirror Base (Gap 0)"
            case 1: "Adjacent Base (Gap 1)"
            default: "Far Base (Gap 2)"
            }
          let winPct = (line.winRateBps + 50) / 100
          HStack(spacing: 8) {
            Text(label)
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
            GazetteDottedLeader()
            Text("\(line.turnsPlayed) turns")
              .font(.caption2)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
            Text("\(winPct)%")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(width: 42, alignment: .trailing)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        }
      }
    }
    .accessibilityIdentifier("stats.byBaseMatchup")
  }

  private func playTendenciesCard(summary: YourStatsSummary) -> some View {
    let columns = [
      GridItem(.flexible(), spacing: 6),
      GridItem(.flexible(), spacing: 6),
    ]
    return sectionCard(title: "PLAY TENDENCIES") {
      VStack(alignment: .leading, spacing: 8) {
        LazyVGrid(columns: columns, spacing: 6) {
          compactStatPill(label: "LOYALTY 2×", value: formatBps(summary.loyaltyRateBps))
          compactStatPill(label: "HOLD RATE", value: formatBps(summary.holdRateBps))
          compactStatPill(label: "POST-WIN HOLD", value: formatBps(summary.postWinHoldRateBps))
          compactStatPill(label: "POST-LOSS SHIFT", value: formatBps(summary.postLossShiftRateBps))
        }

        if !summary.speedBucketStats.isEmpty {
          HStack(spacing: 6) {
            ForEach(summary.speedBucketStats, id: \.bucket) { item in
              let label: String =
                switch item.bucket {
                case .lightning: "FAST"
                case .measured: "STEADY"
                case .deliberate: "DELIBERATE"
                }
              compactStatPill(
                label: label,
                value: "\(item.turnsPlayed)t · \((item.winRateBps + 50) / 100)%"
              )
            }
          }
        }
      }
    }
    .accessibilityIdentifier("stats.playTendencies")
  }

  private func sectionCard<Content: View>(
    title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .font(theme.typography.jewelBadge)
          .tracking(0.8)
          .foregroundStyle(theme.palette.youGoldDeep)
        BroadsheetDoubleRule()
      }
      content()
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  private func compactStatPill(label: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label)
        .font(.caption2.weight(.bold))
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
      Text(value)
        .font(theme.typography.sectionHeader)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  private func formatBps(_ bps: Int?) -> String {
    guard let bps else { return "-" }
    return "\((bps + 50) / 100)%"
  }
}
