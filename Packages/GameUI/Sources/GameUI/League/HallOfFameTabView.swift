import GameClient
import GameCore
import SwiftUI

/// Hall of Fame tab: season selector pill, FINAL/CLOSING status stamp, Top-3 Quarterly Podium
/// with portrait medallions, and scrollable #4-100 ledger preserving Former Candidate rows.
public struct HallOfFameTabView: View {
  public let model: LeagueViewModel
  public let isCompactSE: Bool
  public let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: LeagueViewModel, isCompactSE: Bool, isRegular: Bool = false) {
    self.model = model
    self.isCompactSE = isCompactSE
    self.isRegular = isRegular
  }

  public var body: some View {
    if let hall = model.hallOfFame {
      VStack(spacing: isCompactSE ? 10 : 12) {
        headerControls(hall: hall)

        if hall.status == .closing {
          ScrollView {
            closingCard(seasonId: hall.seasonId)
          }
          .refreshable {
            await model.refreshActiveTab()
          }
        } else if hall.entries.isEmpty {
          ScrollView {
            emptyFinalCard(seasonId: hall.seasonId)
          }
          .refreshable {
            await model.refreshActiveTab()
          }
        } else {
          let podium = hall.entries.filter { $0.rank <= 3 }
          let remainder = hall.entries.filter { $0.rank > 3 }

          ScrollView {
            VStack(spacing: isCompactSE ? 10 : 12) {
              if hall.winningPartyId != nil || !hall.cabinet.isEmpty {
                cabinetPlaque(hall: hall)
              }

              if !podium.isEmpty {
                podiumView(entries: podium, seasonId: hall.seasonId)
              }

              if !remainder.isEmpty {
                LazyVStack(spacing: 6) {
                  ForEach(remainder, id: \.rank) { entry in
                    hallRow(entry, seasonId: hall.seasonId)
                  }
                }
              }
            }
            .padding(.horizontal, 2)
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
      .accessibilityIdentifier("league.hallOfFameContent")
    } else if model.isLoading {
      VStack(spacing: 12) {
        ProgressView()
          .tint(theme.palette.inkPrimary)
        Text("Loading Hall of Fame...")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 12) {
        Text("Hall of Fame Unavailable")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Button {
          Task { await model.retryActiveTab() }
        } label: {
          BroadsheetButtonLabel("Retry", role: .primary, expandsHorizontally: false)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("league.hallRetryButton")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func headerControls(hall: ClientHallOfFame) -> some View {
    HStack(spacing: 10) {
      if hall.availableSeasons.count > 1 {
        Menu {
          ForEach(hall.availableSeasons, id: \.self) { season in
            Button {
              model.selectHallSeason(season)
            } label: {
              if season == hall.seasonId {
                Label(season, systemImage: "checkmark")
              } else {
                Text(season)
              }
            }
          }
        } label: {
          HStack(spacing: 6) {
            Text(hall.seasonId)
              .font(theme.typography.actionButton)
              .monospacedDigit()
              .lineLimit(1)
            Image(systemName: "chevron.down")
              .font(.caption2.weight(.bold))
          }
          .foregroundStyle(theme.palette.inkPrimary)
          .padding(.horizontal, 14)
          .frame(minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.palette.doubleRule, lineWidth: 1))
        }
        .accessibilityIdentifier("league.hallSeasonMenu")
        .accessibilityLabel("Select Hall of Fame season, currently \(hall.seasonId)")
      } else {
        Text(hall.seasonId)
          .font(theme.typography.actionButton)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .padding(.horizontal, 14)
          .frame(minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
          .overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.palette.hairline, lineWidth: 1))
      }

      Spacer(minLength: 4)

      statusStamp(hall.status)
    }
  }

  private func statusStamp(_ status: ClientHallOfFameStatus) -> some View {
    let isClosing = status == .closing
    let text = isClosing ? "CLOSING" : "FINAL"
    let tint = isClosing ? theme.palette.medalGold : theme.palette.inkPrimary
    let fill = isClosing ? theme.palette.medalGoldSurface : theme.palette.vellumSheet
    let border = isClosing ? theme.palette.medalGold.opacity(0.65) : theme.palette.doubleRule

    return Text(text)
      .font(theme.typography.jewelBadge)
      .tracking(0.8)
      .foregroundStyle(tint)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(fill, in: RoundedRectangle(cornerRadius: 2))
      .overlay(RoundedRectangle(cornerRadius: 2).stroke(border, lineWidth: 1))
      .accessibilityIdentifier("league.hallStatusStamp")
  }

  private func closingCard(seasonId: String) -> some View {
    VStack(spacing: 10) {
      Image(systemName: "hourglass")
        .font(.title2)
        .foregroundStyle(theme.palette.medalGold)

      Text("Finalizing Season \(seasonId)")
        .font(theme.typography.questionHeadline)
        .foregroundStyle(theme.palette.inkPrimary)
        .multilineTextAlignment(.center)

      Text(
        "Active debates from the closing quarter are finishing up. Final podium placements and badges will publish once the last ballot clears."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)

      Text("This page refreshes automatically.")
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkMuted)
    }
    .padding(20)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityIdentifier("league.hallClosingCard")
  }

  private func emptyFinalCard(seasonId: String) -> some View {
    VStack(spacing: 8) {
      Text("No Finalized Placements for \(seasonId)")
        .font(theme.typography.sectionHeader)
        .foregroundStyle(theme.palette.inkPrimary)
      Text("No candidates met the minimum rated debates for this season archive.")
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
        .multilineTextAlignment(.center)
    }
    .padding(20)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: 1)
    )
  }

  private func cabinetPlaque(hall: ClientHallOfFame) -> some View {
    let winningParty = hall.winningPartyId.flatMap { PoliticalPartyCatalog.party(id: $0) }
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        if let winningParty {
          Image(systemName: winningParty.crestSymbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(theme.palette.medalGold)
        }
        VStack(alignment: .leading, spacing: 1) {
          Text("WINNING COALITION & CABINET")
            .font(.caption2.weight(.heavy))
            .tracking(0.8)
            .foregroundStyle(theme.palette.medalGold)
          Text(winningParty?.name ?? "Seasonal Administration")
            .font(theme.typography.sectionHeader)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        Spacer(minLength: 4)
      }

      if !hall.cabinet.isEmpty {
        HStack(spacing: 6) {
          ForEach(hall.cabinet, id: \.role) { leader in
            let isFormer = leader.username == "Former Candidate"
            let roleTitle = leader.role == .president ? "PRESIDENT" : "VICE PRESIDENT"
            Button {
              if let partyId = hall.winningPartyId {
                model.inspectCabinetLeader(leader, partyId: partyId, seasonId: hall.seasonId)
              }
            } label: {
              VStack(alignment: .leading, spacing: 2) {
                Text(roleTitle)
                  .font(.caption2.weight(.heavy))
                  .tracking(0.5)
                  .foregroundStyle(
                    leader.role == .president ? theme.palette.medalGold : theme.palette.medalSilver
                  )
                  .lineLimit(1)
                  .minimumScaleFactor(0.74)
                Text(leader.username)
                  .font(theme.typography.caption.weight(.bold))
                  .foregroundStyle(isFormer ? theme.palette.inkMuted : theme.palette.inkPrimary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.78)
                if !isFormer && leader.cabinetScore > 0 {
                  Text("Score \(leader.cabinetScore)")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.inkSecondary)
                }
              }
              .padding(.horizontal, 10)
              .padding(.vertical, 8)
              .frame(
                maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading
              )
              .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.doubleRule, lineWidth: 1)
              )
            }
            .buttonStyle(.plain)
            .disabled(isFormer)
            .accessibilityIdentifier(
              "league.hallCabinet.\(leader.role == .president ? "president" : "vp")"
            )
          }
        }
      }
    }
    .padding(isCompactSE ? 10 : 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.medalGold.opacity(0.65), lineWidth: 1.4)
    )
    .accessibilityIdentifier("league.hallCabinetPlaque")
  }

  private func podiumView(entries: [ClientHallOfFameEntry], seasonId: String) -> some View {
    let first = entries.first { $0.rank == 1 }
    let second = entries.first { $0.rank == 2 }
    let third = entries.first { $0.rank == 3 }
    let ordered = [second, first, third].compactMap { $0 }

    return HStack(alignment: .bottom, spacing: isCompactSE ? 6 : 10) {
      ForEach(ordered, id: \.rank) { entry in
        podiumCard(entry: entry, seasonId: seasonId, isChampion: entry.rank == 1)
          .id("\(seasonId).\(entry.rank)")
      }
    }
    .accessibilityIdentifier("league.hallPodium")
  }

  private func podiumCard(
    entry: ClientHallOfFameEntry,
    seasonId: String,
    isChampion: Bool
  ) -> some View {
    let portraitSize: CGFloat =
      isRegular
      ? (isChampion ? 76 : 64)
      : (isChampion ? 64 : 54)
    let ringColor: Color =
      switch entry.rank {
      case 1: theme.palette.medalGold
      case 2: theme.palette.medalSilver
      default: theme.palette.medalBronze
      }
    let titleLabel = entry.rank == 1 ? "Champion" : "Podium"
    let eloText = entry.finalElo.map(LeagueViewModel.formatElo) ?? "--"

    return Button {
      model.inspectHallEntry(entry, seasonId: seasonId)
    } label: {
      VStack(spacing: isCompactSE ? 4 : 6) {
        RankSealBadge(rank: entry.rank)

        portraitMedallion(entry: entry, size: portraitSize, ringColor: ringColor)

        Text(entry.isFormerCandidate ? "Former Candidate" : entry.displayName)
          .font(theme.typography.sliceMeta)
          .foregroundStyle(
            entry.isFormerCandidate ? theme.palette.inkMuted : theme.palette.inkPrimary
          )
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        Text(eloText)
          .font(.system(.subheadline, design: .serif, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)

        Text(titleLabel)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(ringColor)
          .lineLimit(1)
      }
      .padding(.horizontal, isCompactSE ? 6 : 8)
      .padding(.vertical, isChampion ? (isCompactSE ? 10 : 12) : (isCompactSE ? 8 : 10))
      .frame(maxWidth: .infinity)
      .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(ringColor.opacity(isChampion ? 0.75 : 0.48), lineWidth: isChampion ? 1.5 : 1)
      )
    }
    .buttonStyle(.plain)
    .disabled(entry.isFormerCandidate)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Rank \(entry.rank), \(titleLabel), \(entry.isFormerCandidate ? "Former Candidate" : entry.displayName), final rating \(entry.finalElo.map(LeagueViewModel.formatElo) ?? "unavailable")"
    )
  }

  @ViewBuilder
  private func portraitMedallion(
    entry: ClientHallOfFameEntry,
    size: CGFloat,
    ringColor: Color
  ) -> some View {
    if !entry.isFormerCandidate, let look = entry.look {
      ZStack {
        Circle()
          .fill(theme.palette.stageSunlitBottom)
        // Paused settled portrait eliminates 3 simultaneous 60 FPS Metal ticks while scrolling;
        // tapping the podium opens the full live animated CandidateShowcaseSheet.
        AvatarView(
          look: look,
          pose: .idle,
          mirrored: entry.rank == 1,
          isActive: false
        )
        .frame(width: size * 2.25, height: size * 2.25)
        .offset(y: size * 0.44)
      }
      .frame(width: size, height: size)
      .clipShape(Circle())
      .overlay(Circle().stroke(ringColor, lineWidth: 2))
    } else {
      ZStack {
        Circle()
          .fill(theme.palette.lockedStone)
        Image(systemName: "person.fill")
          .font(.system(size: size * 0.42, weight: .semibold))
          .foregroundStyle(theme.palette.inkMuted)
      }
      .frame(width: size, height: size)
      .overlay(Circle().stroke(ringColor.opacity(0.6), lineWidth: 1.5))
    }
  }

  private func hallRow(_ entry: ClientHallOfFameEntry, seasonId: String) -> some View {
    let eloText = entry.finalElo.map(LeagueViewModel.formatElo) ?? "--"
    return Button {
      model.inspectHallEntry(entry, seasonId: seasonId)
    } label: {
      HStack(spacing: 10) {
        RankSealBadge(rank: entry.rank)

        VStack(alignment: .leading, spacing: 2) {
          Text(entry.isFormerCandidate ? "Former Candidate" : entry.displayName)
            .font(theme.typography.sectionHeader)
            .foregroundStyle(
              entry.isFormerCandidate ? theme.palette.inkMuted : theme.palette.inkPrimary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.8)

          if let badge = entry.badge, !entry.isFormerCandidate {
            Text(LeagueViewModel.badgeTitle(badge))
              .font(.caption2)
              .foregroundStyle(theme.palette.inkSecondary)
          }
        }

        Spacer(minLength: 4)

        Text(eloText)
          .font(.system(.headline, design: .serif, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(
            entry.isFormerCandidate ? theme.palette.inkMuted : theme.palette.inkPrimary
          )

        if !entry.isFormerCandidate {
          Image(systemName: "chevron.right")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(theme.palette.inkMuted)
            .accessibilityHidden(true)
        }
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
    .disabled(entry.isFormerCandidate)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Rank \(entry.rank), \(entry.isFormerCandidate ? "Former Candidate" : entry.displayName), final rating \(entry.finalElo.map(LeagueViewModel.formatElo) ?? "unavailable")"
    )
  }
}
