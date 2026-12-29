import GameClient
import GameCore
import SwiftUI

/// Season Meta Reports tab: symmetric Matrix / Loyalty / Parts sub-navigation, privacy gate,
/// 5x5 ideology matchup matrix with tap-to-inspect detail, neutral archival ink charts, and 9-slot parts ranking.
public struct MetaReportsTabView: View {
  public let model: LeagueViewModel
  public let isCompactSE: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: LeagueViewModel, isCompactSE: Bool) {
    self.model = model
    self.isCompactSE = isCompactSE
  }

  public var body: some View {
    if let meta = model.metaReports {
      VStack(spacing: isCompactSE ? 8 : 10) {
        subNavigationRow(meta: meta)

        if !meta.isAvailable {
          privacyGateCard(meta: meta)
          Spacer(minLength: 0)
        } else {
          switch model.activeReportSection {
          case .matrix:
            matrixSection(meta: meta)
          case .loyalty:
            loyaltyAndSpeedSection(meta: meta)
          case .parts:
            popularPartsSection(meta: meta)
          }
        }
      }
      .accessibilityIdentifier("league.metaReportsContent")
    } else if model.isLoading {
      VStack(spacing: 12) {
        ProgressView()
          .tint(theme.palette.inkPrimary)
        Text("Loading season reports...")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 12) {
        Text("Reports Unavailable")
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
        .accessibilityIdentifier("league.reportsRetryButton")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - Sub-navigation

  private func subNavigationRow(meta: ClientMetaReports) -> some View {
    HStack(spacing: 6) {
      ForEach(LeagueReportSection.allCases, id: \.self) { section in
        let isSelected = model.activeReportSection == section
        Button {
          model.selectReportSection(section)
        } label: {
          Text(section.title)
            .font(theme.typography.sliceMeta)
            .foregroundStyle(isSelected ? theme.palette.inkOnDark : theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected ? theme.palette.chartInkStrong : theme.palette.vellumElevated,
              in: Capsule()
            )
            .overlay(
              Capsule().stroke(
                isSelected ? theme.palette.chartInkStrong : theme.palette.hairline,
                lineWidth: theme.metrics.hairlineWidth
              )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("league.reportSection.\(section.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }

      if meta.availableSeasons.count > 1 {
        Menu {
          ForEach(meta.availableSeasons, id: \.self) { season in
            Button {
              model.selectMetaSeason(season)
            } label: {
              if season == meta.seasonId {
                Label(season, systemImage: "checkmark")
              } else {
                Text(season)
              }
            }
          }
        } label: {
          HStack(spacing: 4) {
            Text(meta.seasonId)
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .lineLimit(1)
            Image(systemName: "chevron.down")
              .font(.caption2.weight(.bold))
          }
          .foregroundStyle(theme.palette.inkPrimary)
          .padding(.horizontal, 10)
          .frame(minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.doubleRule, lineWidth: 1))
        }
        .accessibilityIdentifier("league.metaSeasonMenu")
        .accessibilityLabel("Select report season, currently \(meta.seasonId)")
      }
    }
  }

  // MARK: - Privacy Gate

  private func privacyGateCard(meta: ClientMetaReports) -> some View {
    let totalPips = max(1, meta.minimumPlayers)
    let filledPips = min(totalPips, max(0, meta.distinctPlayers))

    return VStack(alignment: .leading, spacing: 12) {
      Text("Gathering Season Data")
        .font(theme.typography.questionHeadline)
        .foregroundStyle(theme.palette.inkPrimary)

      Text(
        "Anonymous season charts unlock once \(meta.minimumPlayers) distinct candidates complete rated debates in \(meta.seasonId)."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .fixedSize(horizontal: false, vertical: true)

      HStack(spacing: 4) {
        ForEach(0..<totalPips, id: \.self) { index in
          Capsule()
            .fill(index < filledPips ? theme.palette.chartInkStrong : theme.palette.chartTrack)
            .frame(height: 8)
        }
      }
      .accessibilityHidden(true)

      Text("\(meta.distinctPlayers) of \(meta.minimumPlayers) candidates recorded so far")
        .font(theme.typography.caption)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 16))
    .overlay(
      RoundedRectangle(cornerRadius: 16)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("league.privacyGateCard")
  }

  // MARK: - Report 1: 5x5 Ideology Matchup Matrix

  private func matrixSection(meta: ClientMetaReports) -> some View {
    let ideologies = Ideology.allCases
    let rowHeaderWidth: CGFloat = isCompactSE ? 30 : 38
    let cellSpacing: CGFloat = isCompactSE ? 3 : 5

    return ScrollView {
      VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
        Text("Row pick vs column pick · Match win % & avg pts")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)

        // Column headers
        HStack(spacing: cellSpacing) {
          Color.clear
            .frame(width: rowHeaderWidth, height: 18)

          ForEach(ideologies, id: \.self) { col in
            Text(shortCode(for: col))
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
              .frame(maxWidth: .infinity)
              .lineLimit(1)
              .accessibilityLabel("Opponent picked \(col.displayName)")
          }
        }

        // 5x5 grid rows
        VStack(spacing: cellSpacing) {
          ForEach(ideologies, id: \.self) { row in
            HStack(spacing: cellSpacing) {
              Text(shortCode(for: row))
                .font(theme.typography.jewelBadge)
                .foregroundStyle(theme.palette.inkPrimary)
                .frame(width: rowHeaderWidth, alignment: .leading)
                .lineLimit(1)
                .accessibilityLabel("Your pick \(row.displayName)")

              ForEach(ideologies, id: \.self) { col in
                matrixCellButton(row: row, col: col)
              }
            }
          }
        }
        .padding(isCompactSE ? 6 : 10)
        .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
          RoundedRectangle(cornerRadius: 14)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )

        // Tap-to-inspect detail card
        if let pair = model.selectedMatrixPair, let cell = model.selectedMatrixCell {
          matrixInspectorCard(pair: pair, cell: cell)
        } else {
          Text("Tap any matchup cell to inspect pick counts and match outcomes.")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
        }
      }
      .padding(.bottom, 12)
    }
    .scrollIndicators(.visible)
    .accessibilityIdentifier("league.matrixSection")
  }

  private func matrixCellButton(row: Ideology, col: Ideology) -> some View {
    let cell = model.matrixCell(pick: row, opponent: col)
    let isSelected = model.selectedMatrixPair == MatrixPair(pick: row, opponent: col)
    let winPct = cell.map { model.matchWinRatePercent(for: $0) } ?? 0
    let avgText = cell.map { model.averagePointsText(for: $0) } ?? "+0.00"
    let hasData = (cell?.picks ?? 0) > 0

    let fillColor: Color = {
      guard hasData else { return theme.palette.lockedStone }
      if row == col {
        return theme.palette.chartTrack
      }
      if row.defeats(col) {
        return theme.palette.chartInkStrong.opacity(0.14)
      }
      return theme.palette.vellumSheet
    }()

    return Button {
      model.selectMatrixCell(pick: row, opponent: col)
    } label: {
      VStack(spacing: 1) {
        Text(hasData ? "\(winPct)%" : "--")
          .font(.caption2.weight(.bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.76)

        Text(hasData ? avgText : "")
          .font(.caption2)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
      .background(fillColor, in: RoundedRectangle(cornerRadius: 8))
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(
            isSelected ? theme.palette.inkPrimary : theme.palette.hairline,
            lineWidth: isSelected ? 2 : theme.metrics.hairlineWidth
          )
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("league.matrixCell.\(row.rawValue).\(col.rawValue)")
    .accessibilityLabel(
      "\(row.displayName) versus \(col.displayName), \(hasData ? "\(winPct) percent match win, \(avgText) average points" : "no picks recorded")"
    )
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func matrixInspectorCard(pair: MatrixPair, cell: ClientMatchupMatrixCell) -> some View {
    let winPct = model.matchWinRatePercent(for: cell)
    let avgText = model.averagePointsText(for: cell)
    let losses = model.matchLosses(for: cell)

    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("\(pair.pick.displayName) vs \(pair.opponent.displayName)")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Spacer()
        Text("\(cell.picks) picks")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
      }

      Text("\(winPct)% match win · \(avgText) avg pts")
        .font(theme.typography.caption)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)

      Text("Match outcomes: \(cell.matchWins) wins · \(losses) losses · \(cell.matchDraws) draws")
        .font(theme.typography.questionDetail)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("league.matrixInspector")
  }

  // MARK: - Reports 2 & 3: Base Loyalty & Pick Speed

  private func loyaltyAndSpeedSection(meta: ClientMetaReports) -> some View {
    let loyaltyBuckets = model.sortedLoyaltyBuckets
    let speedBuckets = model.normalizedPickSpeedBuckets
    let maxSpeed = max(1, model.pickSpeedMaxCount)
    let peakBucket = model.pickSpeedPeakBucket

    return ScrollView {
      VStack(spacing: isCompactSE ? 10 : 12) {
        // Base Loyalty card
        VStack(alignment: .leading, spacing: 10) {
          Text("BASE LOYALTY")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)

          ForEach(loyaltyBuckets, id: \.distance) { bucket in
            let share = model.loyaltySharePercent(for: bucket)
            let avg = model.loyaltyAveragePointsText(for: bucket)
            let winRate = model.loyaltyWinRatePercent(for: bucket)
            let barColor = loyaltyBarColor(for: bucket.distance)

            VStack(alignment: .leading, spacing: 4) {
              HStack {
                Text(LeagueViewModel.loyaltyTitle(for: bucket.distance))
                  .font(theme.typography.caption)
                  .foregroundStyle(theme.palette.inkPrimary)
                Spacer()
                Text("\(share)% · \(avg) pts · \(winRate)% win")
                  .font(theme.typography.questionDetail)
                  .monospacedDigit()
                  .foregroundStyle(theme.palette.inkSecondary)
              }

              GeometryReader { barProxy in
                ZStack(alignment: .leading) {
                  Capsule()
                    .fill(theme.palette.chartTrack)
                  Capsule()
                    .fill(barColor)
                    .frame(
                      width: max(4, barProxy.size.width * CGFloat(share) / 100.0)
                    )
                }
              }
              .frame(height: 10)
            }
            .accessibilityElement(children: .combine)
          }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
          RoundedRectangle(cornerRadius: 14)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )

        // Pick Speed 17-bucket histogram card
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text("PICK SPEED")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
            Spacer()
            Text("\(meta.distinctPlayers) candidates")
              .font(theme.typography.questionDetail)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
          }

          HStack(alignment: .bottom, spacing: 3) {
            ForEach(speedBuckets, id: \.secondBucket) { bucket in
              let ratio = CGFloat(bucket.picks) / CGFloat(maxSpeed)
              let isPeak = peakBucket?.secondBucket == bucket.secondBucket
              RoundedRectangle(cornerRadius: 3)
                .fill(isPeak ? theme.palette.chartInkStrong : theme.palette.chartInkMid)
                .frame(maxWidth: .infinity)
                .frame(height: max(4, ratio * 84))
                .accessibilityLabel(
                  "\(LeagueViewModel.pickSpeedBucketLabel(bucket.secondBucket)), \(bucket.picks) picks"
                )
            }
          }
          .frame(height: 88, alignment: .bottom)
          .padding(.top, 4)

          HStack {
            Text("Early")
            Spacer()
            Text("5s")
            Spacer()
            Text("10s")
            Spacer()
            Text("15s+")
          }
          .font(.caption2)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkMuted)

          HStack {
            if let peak = peakBucket {
              Text("Peak \(LeagueViewModel.pickSpeedBucketLabel(peak.secondBucket))")
                .font(theme.typography.questionDetail)
                .monospacedDigit()
                .foregroundStyle(theme.palette.inkPrimary)
            }
            Spacer()
            if let median = model.pickSpeedMedianBucket {
              Text("Median \(LeagueViewModel.pickSpeedBucketLabel(median))")
                .font(theme.typography.questionDetail)
                .monospacedDigit()
                .foregroundStyle(theme.palette.inkSecondary)
            }
          }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
          RoundedRectangle(cornerRadius: 14)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )
      }
      .padding(.bottom, 12)
    }
    .scrollIndicators(.visible)
    .accessibilityIdentifier("league.loyaltySection")
  }

  // MARK: - Report 4: Popular Wardrobe Parts

  private func popularPartsSection(meta: ClientMetaReports) -> some View {
    let parts = model.filteredPopularParts

    return VStack(alignment: .leading, spacing: 10) {
      // 9-slot horizontally scrollable chip strip (>= 44pt tall)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(CandidatePartSlot.allCases, id: \.self) { slot in
            let isSelected = model.selectedPartSlot == slot
            Button {
              model.selectPartSlot(slot)
            } label: {
              Text(LeagueViewModel.slotDisplayName(slot))
                .font(theme.typography.sliceMeta)
                .foregroundStyle(isSelected ? theme.palette.inkOnDark : theme.palette.inkPrimary)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: theme.metrics.minTapTarget)
                .background(
                  isSelected ? theme.palette.chartInkStrong : theme.palette.vellumElevated,
                  in: Capsule()
                )
                .overlay(
                  Capsule().stroke(
                    isSelected ? theme.palette.chartInkStrong : theme.palette.hairline,
                    lineWidth: theme.metrics.hairlineWidth
                  )
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("league.partSlot.\(slot.rawValue)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
        .padding(.vertical, 2)
      }

      if parts.isEmpty {
        Text("No wardrobe data recorded for this slot yet.")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
          .overlay(
            RoundedRectangle(cornerRadius: 14)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        Spacer(minLength: 0)
      } else {
        ScrollView {
          VStack(spacing: 8) {
            ForEach(parts, id: \.value) { part in
              let share = model.partSharePercent(for: part)
              VStack(alignment: .leading, spacing: 5) {
                HStack {
                  Text(LeagueViewModel.partDisplayName(part.value))
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .lineLimit(1)
                  Spacer()
                  Text("\(part.players) of \(meta.distinctPlayers) · \(share)%")
                    .font(theme.typography.questionDetail)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.inkSecondary)
                }

                GeometryReader { barProxy in
                  ZStack(alignment: .leading) {
                    Capsule()
                      .fill(theme.palette.chartTrack)
                    Capsule()
                      .fill(theme.palette.chartInkStrong)
                      .frame(width: max(6, barProxy.size.width * CGFloat(share) / 100.0))
                  }
                }
                .frame(height: 10)

                Text("\(part.matches) rated \(part.matches == 1 ? "debate" : "debates")")
                  .font(.caption2)
                  .monospacedDigit()
                  .foregroundStyle(theme.palette.inkMuted)
              }
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
              .overlay(
                RoundedRectangle(cornerRadius: 12)
                  .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
              )
              .accessibilityElement(children: .combine)
            }
          }
          .padding(.bottom, 12)
        }
        .scrollIndicators(.visible)
      }
    }
    .accessibilityIdentifier("league.partsSection")
  }

  // MARK: - Helpers

  private func shortCode(for ideology: Ideology) -> String {
    switch ideology {
    case .radical: "RAD"
    case .liberal: "LIB"
    case .moderate: "MOD"
    case .conservative: "CON"
    case .reactionary: "REA"
    }
  }

  private func loyaltyBarColor(for distance: Int) -> Color {
    switch distance {
    case 0: theme.palette.chartInkStrong
    case 1: theme.palette.chartInkMid
    default: theme.palette.chartInkLight
    }
  }
}
