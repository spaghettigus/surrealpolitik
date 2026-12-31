import GameClient
import GameCore
import SwiftUI

/// Front-Page Gazette Electoral College race tab: live 1,000.0 EV standings across all 8 parties,
/// 3-tier breakdown (360 Grassroots Turnout / 400 House Delegation / 240 Senate Vanguard),
/// adaptive slate sizes (K2/K3), President & VP Cabinet leaders, and `< 10` privacy masking.
public struct ElectionTabView: View {
  public let model: LeagueViewModel
  public let isCompactSE: Bool
  public let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var isExplainerExpanded: Bool = false

  public init(model: LeagueViewModel, isCompactSE: Bool, isRegular: Bool = false) {
    self.model = model
    self.isCompactSE = isCompactSE
    self.isRegular = isRegular
  }

  public var body: some View {
    if let election = model.electionStandings {
      ScrollView {
        VStack(spacing: isCompactSE ? 10 : 12) {
          mastheadSummary(election: election)
          yourMandateCard(election: election)
          explainerDisclosure()
          partyStandingsLedger(election: election)
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 22)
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
      .accessibilityIdentifier("league.electionContent")
    } else if model.isLoading {
      VStack(spacing: 12) {
        ProgressView()
          .tint(theme.palette.inkPrimary)
        Text("Tallying Electoral College...")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 12) {
        Text("Election Tally Unavailable")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Button {
          Task { await model.retryActiveTab() }
        } label: {
          BroadsheetButtonLabel("Retry", role: .primary, expandsHorizontally: false)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("league.electionRetryButton")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  // MARK: - Masthead Summary

  private func mastheadSummary(election: ClientElectionStandings) -> some View {
    let cfg = PartyElectionConfig.v1
    let totalEV = (cfg.electoralTotalBps / 10).formatted(.number)
    let t1EV = cfg.tier1TurnoutBps / 10
    let t2EV = cfg.tier2DepthBps / 10
    let t3EV = cfg.tier3VanguardBps / 10

    return VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text("\(totalEV) ELECTORAL VOTES")
          .font(theme.typography.jewelBadge)
          .tracking(0.8)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.76)

        Spacer(minLength: 4)

        Text(LeagueViewModel.utcResetDateLabel(election.seasonEndsAt))
          .font(.caption2.weight(.bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
      }

      HStack(spacing: 6) {
        slateStamp(label: "TURNOUT", value: "\(t1EV) EV")
        slateStamp(label: "HOUSE TOP \(election.k2SlateSize)", value: "\(t2EV) EV")
        slateStamp(label: "SENATE TOP \(election.k3SlateSize)", value: "\(t3EV) EV")
      }
      .accessibilityIdentifier("league.electionSlates")
    }
    .padding(isCompactSE ? 10 : 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.doubleRule, lineWidth: 1.2)
    )
  }

  private func slateStamp(label: String, value: String) -> some View {
    VStack(spacing: 2) {
      Text(label)
        .font(.caption2.weight(.bold))
        .tracking(0.4)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
      Text(value)
        .font(theme.typography.jewelBadge)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 5)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  // MARK: - Viewer's Campaign Mandate

  private func yourMandateCard(election: ClientElectionStandings) -> some View {
    let yourParty = election.yourPartyId.flatMap { PoliticalPartyCatalog.party(id: $0) }
    let yourStanding = election.standings.first { $0.partyId == election.yourPartyId }
    let cabinetGate = PartyElectionConfig.v1.cabinetMinPublicGEMatches
    let clampedMatches = min(cabinetGate, max(0, election.yourPublicGEMatches))

    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        if let yourParty {
          Image(systemName: yourParty.crestSymbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(theme.palette.partyBrass)
        }
        VStack(alignment: .leading, spacing: 1) {
          Text("YOUR TICKET")
            .font(.caption2.weight(.bold))
            .tracking(0.7)
            .foregroundStyle(theme.palette.inkSecondary)
          Text(yourParty?.name ?? "No Party Selected Yet")
            .font(theme.typography.sectionHeader)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
        }

        Spacer(minLength: 4)

        if let yourStanding {
          RankSealBadge(rank: yourStanding.displayRank)
        }
      }

      HStack(spacing: 6) {
        metricBox(
          label: "PARTY VOTES",
          value: election.yourEffectiveVotes.formatted(.number),
          detail: election.yourFriendNetVotes > 0
            ? "\(election.yourPublicNetVotes.formatted(.number)) pub · \(election.yourFriendNetVotes.formatted(.number)) fr"
            : "Public GE"
        )
        metricBox(
          label: "CAUCUS",
          value: election.yourCaucusRank.map { "#\($0)" } ?? "--",
          detail: election.yourCabinetScore.map { "Score \($0)" } ?? "Unranked"
        )
        metricBox(
          label: "CABINET GATE",
          value: "\(clampedMatches)/\(cabinetGate)",
          detail: election.yourPublicGEMatches >= cabinetGate ? "Qualified" : "Public GE"
        )
      }
    }
    .padding(isCompactSE ? 10 : 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.inkPrimary.opacity(0.62), lineWidth: 1.3)
    )
    .accessibilityIdentifier("league.electionYourMandate")
  }

  private func metricBox(label: String, value: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label)
        .font(.caption2.weight(.bold))
        .tracking(0.3)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
      Text(value)
        .font(.system(.subheadline, design: .serif, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
      Text(detail)
        .font(.caption2)
        .foregroundStyle(theme.palette.inkMuted)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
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

  // MARK: - Canonical 2-Sentence Explainer

  private func explainerDisclosure() -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Button {
        isExplainerExpanded.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "newspaper")
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.palette.partyBrass)
          Text("HOW THE ELECTORAL COLLEGE WORKS")
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
          Spacer(minLength: 4)
          Image(systemName: isExplainerExpanded ? "chevron.up" : "chevron.down")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.inkSecondary)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: theme.metrics.minTapTarget)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("league.electionExplainerToggle")

      if isExplainerExpanded {
        let cfg = PartyElectionConfig.v1
        let totalEV = (cfg.electoralTotalBps / 10).formatted(.number)
        Text(
          "All quarter, the \(PoliticalPartyCatalog.all.count) Political Parties compete for \(totalEV) Electoral Votes split across Grassroots Turnout (\(cfg.tier1TurnoutBps / 10) EV, average votes per active party voter), House Delegation (\(cfg.tier2DepthBps / 10) EV, your party's Top \(cfg.k2Max) candidates, scaling from Top \(cfg.k2Min) early in the season), and Senate Vanguard (\(cfg.tier3VanguardBps / 10) EV, your party's Top \(cfg.k3Max) leaders, scaling from Top \(cfg.k3Min) early on). Winning cross-party General Election debates, especially upsets against higher-ranked parties, earns bonus Party Votes, and at season rollover the winning party's top two statesmen are crowned President and Vice President."
        )
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .accessibilityIdentifier("league.electionExplainerBody")
      }
    }
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  // MARK: - 8-Party Electoral College Ledger

  private func partyStandingsLedger(election: ClientElectionStandings) -> some View {
    let sharedScaleCeiling = max(2_500, election.standings.map(\.totalBps).max() ?? 2_500)
    return LazyVStack(spacing: 8) {
      ForEach(election.standings, id: \.partyId) { standing in
        partyStandingCard(
          standing: standing,
          isYourParty: standing.partyId == election.yourPartyId,
          seasonId: election.seasonId,
          scaleCeilingBps: sharedScaleCeiling
        )
      }
    }
    .accessibilityIdentifier("league.electionPartyList")
  }

  private func partyStandingCard(
    standing: ClientPartyElectionStanding,
    isYourParty: Bool,
    seasonId: String,
    scaleCeilingBps: Int
  ) -> some View {
    let party = PoliticalPartyCatalog.party(id: standing.partyId)
    let partyName = party?.name ?? standing.partyId
    let partySwatch = PartyColorPalette.swatch(
      for: standing.partyId,
      isDarkChrome: theme.isDarkChrome,
      isDarkDial: theme.pinwheel.isDarkDial
    )
    let evText = "\(LeagueViewModel.formatElectoralVotes(bps: standing.totalBps)) EV"
    let t1Text = LeagueViewModel.formatElectoralVotes(bps: standing.tier1Bps)
    let t2Text = LeagueViewModel.formatElectoralVotes(bps: standing.tier2Bps)
    let t3Text = LeagueViewModel.formatElectoralVotes(bps: standing.tier3Bps)

    return VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 8) {
        RoundedRectangle(cornerRadius: 1.5)
          .fill(partySwatch.fill)
          .frame(width: 4, height: 28)
          .accessibilityHidden(true)

        RankSealBadge(rank: standing.displayRank)

        if let party {
          Image(systemName: party.crestSymbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(partySwatch.fill)
            .accessibilityHidden(true)
        }

        VStack(alignment: .leading, spacing: 1) {
          HStack(spacing: 5) {
            Text(partyName)
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)

            if isYourParty {
              Text("YOU")
                .font(.caption2.weight(.heavy))
                .tracking(0.5)
                .foregroundStyle(theme.palette.inkOnDark)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(partySwatch.fill, in: RoundedRectangle(cornerRadius: 2))
            }
          }

          if standing.meetsPrivacyThreshold {
            Text(
              "\(standing.activeMembers.formatted(.number)) voters · \(standing.effectiveVotes.formatted(.number)) votes"
            )
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
          } else {
            Text("Under 10 active voters · voter details masked")
              .font(.caption2)
              .foregroundStyle(theme.palette.inkMuted)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
              .accessibilityIdentifier("league.electionPrivacyMask.\(standing.partyId)")
          }
        }

        Spacer(minLength: 4)

        Text(evText)
          .font(.system(.headline, design: .serif, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }

      // 3-tier proportional Electoral Vote bar (Turnout / House / Senate)
      tierBar(standing: standing, scaleCeilingBps: scaleCeilingBps)

      HStack(spacing: 8) {
        tierReadout(label: "Turnout", value: t1Text, tint: theme.palette.youOxblood)
        tierReadout(label: "House", value: t2Text, tint: theme.palette.partyBrass)
        tierReadout(label: "Senate", value: t3Text, tint: theme.palette.oppCobalt)
        Spacer(minLength: 0)
      }

      if standing.meetsPrivacyThreshold && !standing.cabinetLeaders.isEmpty {
        BroadsheetDoubleRule()
        VStack(spacing: 4) {
          ForEach(standing.cabinetLeaders, id: \.role) { leader in
            cabinetLeaderRow(
              leader: leader,
              partyId: standing.partyId,
              seasonId: seasonId
            )
          }
        }
      }
    }
    .padding(isCompactSE ? 10 : 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      isYourParty ? theme.palette.controlSelectedFill : theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: 2)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(
          isYourParty ? theme.palette.controlSelectedBorder : theme.palette.hairline,
          lineWidth: isYourParty ? 1.6 : theme.metrics.hairlineWidth
        )
    )
    .accessibilityIdentifier("league.electionParty.\(standing.partyId)")
  }

  private func tierBar(standing: ClientPartyElectionStanding, scaleCeilingBps: Int) -> some View {
    // Shared ceiling across all 8 parties so unequal totals never tie visually at full width.
    let scaleCeiling = CGFloat(max(2_500, scaleCeilingBps))
    let t1Frac = CGFloat(max(0, standing.tier1Bps)) / scaleCeiling
    let t2Frac = CGFloat(max(0, standing.tier2Bps)) / scaleCeiling
    let t3Frac = CGFloat(max(0, standing.tier3Bps)) / scaleCeiling

    return GeometryReader { proxy in
      let barW = proxy.size.width
      ZStack(alignment: .leading) {
        RoundedRectangle(cornerRadius: 1)
          .fill(theme.palette.chartTrack)
        HStack(spacing: 1.5) {
          if standing.tier1Bps > 0 {
            Rectangle()
              .fill(theme.palette.youOxblood)
              .frame(width: max(3, barW * t1Frac))
          }
          if standing.tier2Bps > 0 {
            Rectangle()
              .fill(theme.palette.partyBrass)
              .frame(width: max(3, barW * t2Frac))
          }
          if standing.tier3Bps > 0 {
            Rectangle()
              .fill(theme.palette.oppCobalt)
              .frame(width: max(3, barW * t3Frac))
          }
        }
      }
    }
    .frame(height: 6)
    .accessibilityHidden(true)
  }

  private func tierReadout(label: String, value: String, tint: Color) -> some View {
    HStack(spacing: 4) {
      Circle()
        .fill(tint)
        .frame(width: 6, height: 6)
      Text("\(label) \(value)")
        .font(.caption2.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
  }

  private func cabinetLeaderRow(
    leader: ClientCabinetLeader,
    partyId: String,
    seasonId: String
  ) -> some View {
    let badge = leader.role == .president ? "PRES" : "VP"
    let isFormer = leader.username == "Former Candidate"
    return Button {
      model.inspectCabinetLeader(leader, partyId: partyId, seasonId: seasonId)
    } label: {
      HStack(spacing: 8) {
        Text(badge)
          .font(.caption2.weight(.heavy))
          .tracking(0.5)
          .foregroundStyle(
            leader.role == .president ? theme.palette.medalGold : theme.palette.medalSilver
          )
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(
            leader.role == .president
              ? theme.palette.medalGoldSurface : theme.palette.medalSilverSurface,
            in: RoundedRectangle(cornerRadius: 2)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.doubleRule, lineWidth: 0.75)
          )

        Text(leader.username)
          .font(theme.typography.caption.weight(.semibold))
          .foregroundStyle(isFormer ? theme.palette.inkMuted : theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.78)

        Spacer(minLength: 4)

        Text("Cabinet \(leader.cabinetScore)")
          .font(.caption2.weight(.semibold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)

        if !isFormer {
          Image(systemName: "chevron.right")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(theme.palette.inkMuted)
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 8)
      .frame(minHeight: theme.metrics.minTapTarget)
      .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(isFormer)
    .accessibilityIdentifier("league.electionCabinet.\(partyId).\(badge.lowercased())")
    .accessibilityLabel(
      "\(LeagueViewModel.cabinetRoleLabel(leader.role)), \(leader.username), cabinet score \(leader.cabinetScore)"
    )
  }
}
