import GameClient
import GameCore
import SwiftUI

/// Pre-debate Front-Page Gazette masthead overlay framing General Election Debates (cross-party
/// upset stakes) vs. Party Primary Caucuses (internal Cabinet race, 0 Electoral Votes) vs. Friend
/// Challenges. Overlays cleanly without shifting stage or dial layout (`motion-presence`, `steady`).
public struct ElectionContextSplashCard: View {
  public let banner: ClientMatchElectionBanner
  public let yourParty: PoliticalParty
  public let opponentParty: PoliticalParty?
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(
    banner: ClientMatchElectionBanner,
    yourParty: PoliticalParty,
    opponentParty: PoliticalParty?,
    onDismiss: @escaping () -> Void
  ) {
    self.banner = banner
    self.yourParty = yourParty
    self.opponentParty = opponentParty
    self.onDismiss = onDismiss
  }

  private var isPrimary: Bool {
    banner.context == .partyPrimary
  }

  private var isExhibition: Bool {
    banner.context == .friendSalonExhibition
  }

  private var mastheadKicker: String {
    switch banner.context {
    case .generalElection:
      return "ELECTORAL COLLEGE BALLOT"
    case .partyPrimary:
      return "INTERNAL CAUCUS HALL"
    case .friendMatch:
      switch banner.friendEfficiencyTier {
      case .full: return "FRIEND CHALLENGE · FULL STAKES 1.0×"
      case .reduced: return "FRIEND CHALLENGE · REDUCED 0.33×"
      case .salonExhibition: return "SALON EXHIBITION · 0×"
      case .unknown, .none: return "FRIEND CHALLENGE"
      }
    case .friendSalonExhibition:
      return "PRIVATE SALON · UNRATED"
    case .computerFallback:
      return "CLOCKWORK AUTOMATON"
    case .unknown:
      return "CHAMBER DEBATE"
    }
  }

  private var headlineTitle: String {
    switch banner.context {
    case .generalElection:
      return "GENERAL ELECTION DEBATE"
    case .partyPrimary:
      return "PARTY PRIMARY CAUCUS"
    case .friendMatch:
      return "PRIVATE FRIEND DEBATE"
    case .friendSalonExhibition:
      return "SALON EXHIBITION"
    case .computerFallback:
      return "AUTOMATON EXHIBITION"
    case .unknown:
      return "ONLINE DEBATE"
    }
  }

  private var accentStripColor: Color {
    if isPrimary {
      return theme.palette.partyBrass
    }
    if isExhibition {
      return theme.palette.inkSecondary
    }
    return theme.palette.youOxblood
  }

  public var body: some View {
    let activeRivalry: PartyMatchupBanner? =
      isPrimary
      ? nil
      : PartyBossCatalog.matchupBanner(
        partyAId: yourParty.id,
        partyBId: opponentParty?.id
      )

    VStack(spacing: 10) {
      VStack(spacing: 4) {
        if let rivalry = activeRivalry {
          let isGrudge = rivalry.kind == .rivalGrudge
          let rivalryTint = isGrudge ? theme.palette.youOxblood : theme.palette.youGoldDeep

          Text(rivalry.kicker)
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(rivalryTint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityIdentifier("debate.electionSplashTitle")

          Text(rivalry.headline)
            .font(.system(.title3, design: .serif, weight: .bold))
            .tracking(0.5)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.78)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("debate.rivalryMatchupBanner")

          Text(rivalry.subhead)
            .font(theme.typography.caption)
            .italic()
            .foregroundStyle(theme.palette.inkSecondary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.76)
        } else {
          Text(mastheadKicker)
            .font(theme.typography.jewelBadge)
            .tracking(1.0)
            .foregroundStyle(isPrimary ? theme.palette.youGoldDeep : accentStripColor)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Text(headlineTitle)
            .font(.system(.title3, design: .serif, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("debate.electionSplashTitle")
        }

        BroadsheetDoubleRule()
          .padding(.top, 2)
      }

      if isPrimary {
        primaryMatchupBand
      } else {
        crossPartyMatchupBand
      }

      stakesSummaryRow

      Button {
        onDismiss()
      } label: {
        BroadsheetButtonLabel("Take the Floor", role: .primary)
      }
      .buttonStyle(BroadsheetPressButtonStyle())
      .accessibilityIdentifier("debate.electionSplashDismiss")
    }
    .padding(16)
    .frame(maxWidth: horizontalSizeClass == .regular ? 420 : 356)
    .background { BroadsheetCardBackground() }
    .accessibilityIdentifier("debate.electionSplashCard")
  }

  private var crossPartyMatchupBand: some View {
    HStack(spacing: 10) {
      partyChip(
        party: yourParty,
        rankText: banner.yourPartyRank.map { "Party #\($0)" } ?? "Your Party",
        isLeft: true
      )

      Text("VS")
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.partyBrass)

      partyChip(
        party: opponentParty,
        rankText: banner.opponentPartyRank.map { "Party #\($0)" } ?? "Rival Party",
        isLeft: false
      )
    }
  }

  private var matchupSeatColors: MatchupPartyColors {
    PartyColorPalette.resolveMatchup(
      yourPartyId: yourParty.id,
      opponentPartyId: opponentParty?.id,
      isDarkChrome: theme.isDarkChrome,
      isDarkDial: theme.pinwheel.isDarkDial
    )
  }

  private var primaryMatchupBand: some View {
    let seatColors = matchupSeatColors
    return VStack(spacing: 6) {
      HStack(spacing: 6) {
        PartyCrestBadgeView(party: yourParty, size: 24)
        Text(yourParty.name.uppercased())
          .font(.system(.caption, design: .serif, weight: .bold))
          .tracking(0.6)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
      }

      HStack(spacing: 8) {
        caucusChip(
          label: "YOU",
          rank: banner.yourCaucusRank,
          accent: seatColors.you.fill
        )
        Text("VS")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.partyBrass)
        caucusChip(
          label: "RIVAL",
          rank: banner.opponentCaucusRank,
          accent: seatColors.opponent.fill
        )
      }
    }
  }

  private func partyChip(party: PoliticalParty?, rankText: String, isLeft: Bool) -> some View {
    let seatColors = matchupSeatColors
    let accent = isLeft ? seatColors.you.fill : seatColors.opponent.fill
    return VStack(spacing: 3) {
      if let party {
        PartyCrestBadgeView(party: party, size: 28)
        Text(party.shortName)
          .font(theme.typography.caption.weight(.bold))
          .foregroundStyle(accent)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
      } else {
        Text("Rival")
          .font(theme.typography.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
      }
      Text(rankText.uppercased())
        .font(.caption2.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  private func caucusChip(label: String, rank: Int?, accent: Color) -> some View {
    VStack(spacing: 2) {
      Text(label)
        .font(.caption2.weight(.bold))
        .foregroundStyle(accent)
      Text(rank.map { "Caucus #\($0)" } ?? "Caucus Contender")
        .font(theme.typography.caption.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 7)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  private var stakesSummaryRow: some View {
    let headline: String
    let detail: String
    if isPrimary {
      headline = "INTERNAL CABINET RACE · 0 ELECTORAL VOTES"
      detail = "Personal Rating (+/- Elo) and Presidential standing are fully active."
    } else if banner.context == .friendMatch {
      headline = "PERSONAL RATING ACTIVE · 0 CAMPAIGN VOTES"
      detail =
        "Custom friend matches apply to Personal Rating only. Campaign Votes require public matchmaking."
    } else if isExhibition {
      headline = "0 ELO · 0 CAMPAIGN VOTES"
      detail = "Weekly friend limit reached. Rival Report Cards still update."
    } else if banner.winPartyVotes > 0 {
      let upsetTag =
        if let yours = banner.yourPartyRank, let theirs = banner.opponentPartyRank, yours > theirs {
          "UPSET STAKES: "
        } else {
          "STAKES: "
        }
      if banner.lossPartyVotes < 0 {
        headline = "\(upsetTag)+\(banner.winPartyVotes) WIN · \(banner.lossPartyVotes) LOSS"
      } else {
        headline = "\(upsetTag)+\(banner.winPartyVotes) PARTY VOTES ON WIN"
      }
      detail = "Party Votes active. Personal Rating is decoupled from party rank."
    } else {
      headline = "0 ELECTORAL VOTES · EXHIBITION STAKES"
      detail = "No party vote transfer on this pairing."
    }

    return VStack(spacing: 3) {
      Text(headline)
        .font(theme.typography.jewelBadge)
        .monospacedDigit()
        .foregroundStyle(isPrimary ? theme.palette.youGoldDeep : accentStripColor)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("debate.electionSplashStakes")

      Text(detail)
        .font(.caption2)
        .foregroundStyle(theme.palette.inkSecondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(accentStripColor.opacity(0.45), lineWidth: 1)
    )
  }
}

/// Compact post-match Party Votes plaque rendered on `MatchResultView` for online debates.
/// Honors `progress-earned`: rolls effective votes up from pre-match -> post-match once on arrival.
public struct PartyVotesResultPlaque: View {
  public let result: ClientMatchElectionResult
  public let party: PoliticalParty
  public let compact: Bool
  public let isAnimatedIn: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    result: ClientMatchElectionResult,
    party: PoliticalParty,
    compact: Bool = false,
    isAnimatedIn: Bool = true
  ) {
    self.result = result
    self.party = party
    self.compact = compact
    self.isAnimatedIn = isAnimatedIn
  }

  public var body: some View {
    let delta = result.yourPartyVotesDelta
    let deltaText = delta > 0 ? "+\(delta)" : "\(delta)"
    let deltaColor: Color =
      if delta > 0 {
        theme.palette.winEmerald
      } else if delta < 0 {
        theme.palette.loseCrimson
      } else {
        theme.palette.inkMuted
      }
    let priorEffectiveVotes = max(0, result.yourEffectiveVotes - delta)
    let stampVisible = reduceMotion || isAnimatedIn
    let contextCaption: String =
      switch result.context {
      case .generalElection:
        result.partyDisplayRankAfter.map { "PARTY RANK #\($0)" } ?? "GENERAL ELECTION"
      case .partyPrimary:
        "PARTY PRIMARY · 0 EV"
      case .friendMatch:
        if let bps = result.friendEfficiencyBps, bps < 10_000, bps > 0 {
          "FRIEND 0.33× · 0 CAMPAIGN VOTES"
        } else {
          "FRIEND MATCH · 0 CAMPAIGN VOTES"
        }
      case .friendSalonExhibition:
        "SALON EXHIBITION · 0 EV"
      case .computerFallback:
        "AUTOMATON · 0 EV"
      case .unknown:
        "ELECTION"
      }

    return VStack(spacing: compact ? 3 : 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        HStack(spacing: 5) {
          PartyCrestBadgeView(party: party, size: 18)
          Text("PARTY VOTES")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
        }

        Spacer(minLength: 4)

        Text(contextCaption)
          .font(.caption2.weight(.bold))
          .monospacedDigit()
          .foregroundStyle(
            result.context == .generalElection && delta > 0
              ? theme.palette.youGoldDeep : theme.palette.inkMuted
          )
          .lineLimit(1)
          .minimumScaleFactor(0.78)
      }

      HStack(alignment: .center, spacing: 8) {
        BroadsheetOdometerText(
          from: priorEffectiveVotes,
          to: result.yourEffectiveVotes,
          isActive: isAnimatedIn,
          duration: 0.50
        ) { value in
          "\(value.formatted(.number)) effective votes"
        }
        .font(.system(.subheadline, design: .serif, weight: .bold))
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)

        Spacer(minLength: 4)

        Text(deltaText)
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(delta == 0 ? theme.palette.inkSecondary : theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(
            delta == 0 ? theme.palette.lockedStone : deltaColor,
            in: RoundedRectangle(cornerRadius: 2)
          )
          .scaleEffect(stampVisible ? 1.0 : 1.18)
          .opacity(stampVisible ? 1.0 : 0.0)
          .animation(
            reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.68),
            value: isAnimatedIn
          )
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, compact ? 7 : 9)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.doubleRule, lineWidth: 1.2)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("result.partyVotesPlaque")
  }
}
