/// Which kind of match was played, as far as the Party election cares.
public enum MatchElectionKind: String, Codable, Hashable, Sendable, CaseIterable {
  /// Public human match between two different parties.
  case generalElection
  /// Public human match inside one party.
  case partyPrimary
  /// Direct friend invite match.
  case friendMatch
  /// The 30-second Clockwork Automaton fallback.
  case computerFallback
}

public enum CabinetSeat: String, Codable, Hashable, Sendable, CaseIterable {
  case president
  case vicePresident

  public var displayName: String {
    switch self {
    case .president: "President"
    case .vicePresident: "Vice President"
    }
  }
}

/// Decision returned by the anti-carpetbagger party switch validator.
public enum PartySwitchDecision: String, Codable, Hashable, Sendable, CaseIterable {
  case allowedGrace
  case allowedMidSeason
  case deniedSameParty
  case deniedFrontrunnerEmbargo
  case deniedFilingFreeze
  case deniedAlreadyUsedMidSeasonSwitch
}

/// Every tunable number of the seasonal Party General Election.
/// All basis-point (`Bps`) constants use `10_000 == 1.00×` (`10 bps == 1.0 EV`).
public struct PartyElectionConfig: Codable, Hashable, Sendable {
  public var electoralTotalBps: Int
  public var tier1TurnoutBps: Int
  public var tier2DepthBps: Int
  public var tier3VanguardBps: Int
  public var baseCrossPartyWinVotes: Int
  public var underdogStepBps: Int
  public var underdogMaxBps: Int
  public var favoriteStepBps: Int
  public var favoriteMinBps: Int
  public var frontrunnerBaseLossMax: Int
  public var upsetExtraLossMax: Int
  public var seriesVoteBpsG1: Int
  public var seriesVoteBpsG2: Int
  public var seriesVoteBpsG3: Int
  public var seriesMaxNetVotes: Int
  public var hysteresisOvertakeBps: Int
  public var microScale: Int64
  public var tier1PriorUnits: Int64
  public var voterUnitMaxPerPlayer: Int
  public var defaultHourZeroMicroMean: Int64
  public var tier2PriorVotes: Int64
  public var tier3PriorVotes: Int64
  public var k2Divisor: Int
  public var k2Min: Int
  public var k2Max: Int
  public var k3Divisor: Int
  public var k3Min: Int
  public var k3Max: Int
  public var cabinetMinPublicGEMatches: Int
  public var cabinetFallbackMinPublicGEMatches: Int
  public var cabinetVoteDivisor: Int
  public var cabinetMaxBonus: Int
  public var friendVoteParityBase: Int
  public var graceSwitchMaxHumanMatches: Int
  public var maxMidSeasonSwitches: Int
  public var frontrunnerEmbargoStartDay: Int
  public var filingFreezeDaysBeforeRollover: Int
  public var mmCrossHoldSec: Int
  /// The `w = 0` intercept of the same-party penalty `floor(360 * (22 - w) / 22)`: `196` at
  /// `w = 10s`, decaying to `0` at `w = 22s` (Deep Research §3 verbatim).
  public var mmPenT0: Int
  public var mmPenZeroSec: Int
  public var mmTolBase: Int
  public var mmTolPerSec: Int
  public var mmRescueStartSec: Int
  public var mmRescueTol: Int
  public var minConsentedCandidatesForPublicBreakdown: Int

  public init(
    electoralTotalBps: Int = 10_000,
    tier1TurnoutBps: Int = 3_600,
    tier2DepthBps: Int = 4_000,
    tier3VanguardBps: Int = 2_400,
    baseCrossPartyWinVotes: Int = 100,
    underdogStepBps: Int = 750,
    underdogMaxBps: Int = 15_000,
    favoriteStepBps: Int = 250,
    favoriteMinBps: Int = 8_500,
    frontrunnerBaseLossMax: Int = 18,
    upsetExtraLossMax: Int = 10,
    seriesVoteBpsG1: Int = 10_000,
    seriesVoteBpsG2: Int = 15_000,
    seriesVoteBpsG3: Int = 20_000,
    seriesMaxNetVotes: Int = 450,
    hysteresisOvertakeBps: Int = 25,
    microScale: Int64 = 1_000_000,
    tier1PriorUnits: Int64 = 100,
    voterUnitMaxPerPlayer: Int = 4,
    defaultHourZeroMicroMean: Int64 = 25_000_000,
    tier2PriorVotes: Int64 = 1_000,
    tier3PriorVotes: Int64 = 300,
    k2Divisor: Int = 16,
    k2Min: Int = 10,
    k2Max: Int = 100,
    k3Divisor: Int = 120,
    k3Min: Int = 3,
    k3Max: Int = 10,
    cabinetMinPublicGEMatches: Int = 25,
    cabinetFallbackMinPublicGEMatches: Int = 5,
    cabinetVoteDivisor: Int = 25,
    cabinetMaxBonus: Int = 200,
    friendVoteParityBase: Int = 400,
    graceSwitchMaxHumanMatches: Int = 5,
    maxMidSeasonSwitches: Int = 1,
    frontrunnerEmbargoStartDay: Int = 7,
    filingFreezeDaysBeforeRollover: Int = 14,
    mmCrossHoldSec: Int = 10,
    mmPenT0: Int = 360,
    mmPenZeroSec: Int = 22,
    mmTolBase: Int = 75,
    mmTolPerSec: Int = 25,
    mmRescueStartSec: Int = 26,
    mmRescueTol: Int = 1_000,
    minConsentedCandidatesForPublicBreakdown: Int = 10
  ) {
    self.electoralTotalBps = electoralTotalBps
    self.tier1TurnoutBps = tier1TurnoutBps
    self.tier2DepthBps = tier2DepthBps
    self.tier3VanguardBps = tier3VanguardBps
    self.baseCrossPartyWinVotes = baseCrossPartyWinVotes
    self.underdogStepBps = underdogStepBps
    self.underdogMaxBps = underdogMaxBps
    self.favoriteStepBps = favoriteStepBps
    self.favoriteMinBps = favoriteMinBps
    self.frontrunnerBaseLossMax = frontrunnerBaseLossMax
    self.upsetExtraLossMax = upsetExtraLossMax
    self.seriesVoteBpsG1 = seriesVoteBpsG1
    self.seriesVoteBpsG2 = seriesVoteBpsG2
    self.seriesVoteBpsG3 = seriesVoteBpsG3
    self.seriesMaxNetVotes = seriesMaxNetVotes
    self.hysteresisOvertakeBps = hysteresisOvertakeBps
    self.microScale = microScale
    self.tier1PriorUnits = tier1PriorUnits
    self.voterUnitMaxPerPlayer = voterUnitMaxPerPlayer
    self.defaultHourZeroMicroMean = defaultHourZeroMicroMean
    self.tier2PriorVotes = tier2PriorVotes
    self.tier3PriorVotes = tier3PriorVotes
    self.k2Divisor = k2Divisor
    self.k2Min = k2Min
    self.k2Max = k2Max
    self.k3Divisor = k3Divisor
    self.k3Min = k3Min
    self.k3Max = k3Max
    self.cabinetMinPublicGEMatches = cabinetMinPublicGEMatches
    self.cabinetFallbackMinPublicGEMatches = cabinetFallbackMinPublicGEMatches
    self.cabinetVoteDivisor = cabinetVoteDivisor
    self.cabinetMaxBonus = cabinetMaxBonus
    self.friendVoteParityBase = friendVoteParityBase
    self.graceSwitchMaxHumanMatches = graceSwitchMaxHumanMatches
    self.maxMidSeasonSwitches = maxMidSeasonSwitches
    self.frontrunnerEmbargoStartDay = frontrunnerEmbargoStartDay
    self.filingFreezeDaysBeforeRollover = filingFreezeDaysBeforeRollover
    self.mmCrossHoldSec = mmCrossHoldSec
    self.mmPenT0 = mmPenT0
    self.mmPenZeroSec = mmPenZeroSec
    self.mmTolBase = mmTolBase
    self.mmTolPerSec = mmTolPerSec
    self.mmRescueStartSec = mmRescueStartSec
    self.mmRescueTol = mmRescueTol
    self.minConsentedCandidatesForPublicBreakdown = minConsentedCandidatesForPublicBreakdown
  }

  public static let v1 = PartyElectionConfig()
}

/// What one finished match does to the two players' Party Vote tallies.
public struct PartyVoteAward: Codable, Hashable, Sendable {
  public let winnerVotesDelta: Int
  /// Zero or negative (frontrunner scrutiny). Apply `applyPlayerVoteDelta` so no player drops below 0.
  public let loserVotesDelta: Int
  /// The underdog/favorite rank multiplier alone (`10_000 == 1.00×`), or `0` for non-election matches.
  public let multiplierBps: Int
  public let isUnderdogUpset: Bool

  public init(
    winnerVotesDelta: Int,
    loserVotesDelta: Int,
    multiplierBps: Int,
    isUnderdogUpset: Bool
  ) {
    self.winnerVotesDelta = winnerVotesDelta
    self.loserVotesDelta = loserVotesDelta
    self.multiplierBps = multiplierBps
    self.isUnderdogUpset = isUnderdogUpset
  }
}

/// One active player's seasonal record inside one party.
public struct PartyMemberSnapshot: Codable, Hashable, Sendable {
  public let memberKey: String
  public let partyId: String
  public let seasonalElo: Int
  public let publicNetVotes: Int
  public let friendNetVotes: Int
  public let publicGEMatches: Int
  public let publicGEWins: Int
  /// ALL cross-party wins: public General Election wins and rated cross-party friend wins. Tier 1
  /// voter units come from this, so friend votes cannot enter Tier 1 with 0 voter units.
  public let crossPartyWinsTotal: Int
  public let firstGE25MatchEpochSec: Int64?

  public init(
    memberKey: String,
    partyId: String,
    seasonalElo: Int,
    publicNetVotes: Int,
    friendNetVotes: Int = 0,
    publicGEMatches: Int = 0,
    publicGEWins: Int = 0,
    crossPartyWinsTotal: Int = 0,
    firstGE25MatchEpochSec: Int64? = nil
  ) {
    self.memberKey = memberKey
    self.partyId = partyId
    self.seasonalElo = seasonalElo
    self.publicNetVotes = publicNetVotes
    self.friendNetVotes = friendNetVotes
    self.publicGEMatches = publicGEMatches
    self.publicGEWins = publicGEWins
    self.crossPartyWinsTotal = crossPartyWinsTotal
    self.firstGE25MatchEpochSec = firstGE25MatchEpochSec
  }
}

/// Anonymous per-party vote & voter-unit rollups preserved from mid-season deletions,
/// Consent v3 withdrawals, and party switches.
public struct PartyAnonRollup: Codable, Hashable, Sendable {
  public let partyId: String
  public let anonVotesTotal: Int64
  public let anonVoterUnits: Int64
  /// Cross-party wins of the folded players, counted in the party's `crossPartyWins` tie-breaker.
  public let anonCrossPartyWins: Int64

  public init(
    partyId: String,
    anonVotesTotal: Int64,
    anonVoterUnits: Int64,
    anonCrossPartyWins: Int64 = 0
  ) {
    self.partyId = partyId
    self.anonVotesTotal = anonVotesTotal
    self.anonVoterUnits = anonVoterUnits
    self.anonCrossPartyWins = anonCrossPartyWins
  }
}

public struct PartyElectionStanding: Codable, Hashable, Sendable, Identifiable {
  public var id: String { partyId }
  public let partyId: String
  public let displayRank: Int
  public let multiplierRank: Int
  public let activeMembers: Int
  public let rawPartyVotes: Int64
  public let totalVoterUnits: Int64
  public let crossPartyWins: Int64
  public let tier1Bps: Int
  public let tier2Bps: Int
  public let tier3Bps: Int
  public let totalBps: Int

  public init(
    partyId: String,
    displayRank: Int,
    multiplierRank: Int,
    activeMembers: Int,
    rawPartyVotes: Int64,
    totalVoterUnits: Int64,
    crossPartyWins: Int64,
    tier1Bps: Int,
    tier2Bps: Int,
    tier3Bps: Int,
    totalBps: Int
  ) {
    self.partyId = partyId
    self.displayRank = displayRank
    self.multiplierRank = multiplierRank
    self.activeMembers = activeMembers
    self.rawPartyVotes = rawPartyVotes
    self.totalVoterUnits = totalVoterUnits
    self.crossPartyWins = crossPartyWins
    self.tier1Bps = tier1Bps
    self.tier2Bps = tier2Bps
    self.tier3Bps = tier3Bps
    self.totalBps = totalBps
  }
}

public struct SeasonElectionResult: Codable, Hashable, Sendable {
  /// All 8 parties in the catalog, ordered by `displayRank` (`1...8`).
  public let standings: [PartyElectionStanding]
  /// `nil` at Hour-0 when all 8 parties have zero `rawPartyVotes`.
  public let winningPartyId: String?
  public let presidentMemberKey: String?
  public let vicePresidentMemberKey: String?
  public let activeMemberCount: Int
  public let k2SlateSize: Int
  public let k3SlateSize: Int
  public let usedCabinetFallback: Bool

  public init(
    standings: [PartyElectionStanding],
    winningPartyId: String?,
    presidentMemberKey: String?,
    vicePresidentMemberKey: String?,
    activeMemberCount: Int,
    k2SlateSize: Int,
    k3SlateSize: Int,
    usedCabinetFallback: Bool
  ) {
    self.standings = standings
    self.winningPartyId = winningPartyId
    self.presidentMemberKey = presidentMemberKey
    self.vicePresidentMemberKey = vicePresidentMemberKey
    self.activeMemberCount = activeMemberCount
    self.k2SlateSize = k2SlateSize
    self.k3SlateSize = k3SlateSize
    self.usedCabinetFallback = usedCabinetFallback
  }
}

/// Pure-integer evaluation of a candidate pair in the 4-phase cross-party matchmaker.
public struct MatchPairEvaluation: Codable, Hashable, Sendable {
  public let isEligible: Bool
  public let matchKind: MatchElectionKind
  public let score: Int
  public let tolerance: Int
  public let samePartyPenalty: Int

  public init(
    isEligible: Bool,
    matchKind: MatchElectionKind,
    score: Int,
    tolerance: Int,
    samePartyPenalty: Int
  ) {
    self.isEligible = isEligible
    self.matchKind = matchKind
    self.score = score
    self.tolerance = tolerance
    self.samePartyPenalty = samePartyPenalty
  }
}

/// 4-phase pure-integer cross-party matchmaker scorer.
public enum CrossPartyMatchmaker {
  public static func evaluatePair(
    eloA: Int,
    partyA: String,
    waitSecA: Int,
    eloB: Int,
    partyB: String,
    waitSecB: Int,
    config: PartyElectionConfig = .v1
  ) -> MatchPairEvaluation {
    let w = max(0, max(waitSecA, waitSecB))
    let sameParty = partyA == partyB
    let matchKind: MatchElectionKind = sameParty ? .partyPrimary : .generalElection

    // Larger minus smaller can only overflow upward, so an overflow means "further than Int.max".
    let (gap, gapOverflow) = max(eloA, eloB).subtractingReportingOverflow(min(eloA, eloB))
    let eloDiff = gapOverflow ? Int.max : gap

    let crossHold = max(0, config.mmCrossHoldSec)
    let penZero = max(crossHold, config.mmPenZeroSec)
    let rescueStart = max(penZero, config.mmRescueStartSec)

    if w < crossHold {
      let tol = PartyElectionCalculator.clampedAdd(
        max(0, config.mmTolBase),
        PartyElectionCalculator.clampedMul(max(0, config.mmTolPerSec), w)
      )
      return MatchPairEvaluation(
        isEligible: !sameParty && eloDiff <= tol,
        matchKind: matchKind,
        score: eloDiff,
        tolerance: tol,
        samePartyPenalty: 0
      )
    }

    if w < penZero {
      let tol = PartyElectionCalculator.clampedAdd(
        max(0, config.mmTolBase),
        PartyElectionCalculator.clampedMul(max(0, config.mmTolPerSec), w)
      )
      let pen =
        sameParty
        ? PartyElectionCalculator.clampedMulDiv(
          max(0, config.mmPenT0), penZero - w, by: max(1, penZero))
        : 0
      let score = PartyElectionCalculator.clampedAdd(eloDiff, pen)
      return MatchPairEvaluation(
        isEligible: score <= tol,
        matchKind: matchKind,
        score: score,
        tolerance: tol,
        samePartyPenalty: pen
      )
    }

    if w < rescueStart {
      let tol = PartyElectionCalculator.clampedAdd(
        max(0, config.mmTolBase),
        PartyElectionCalculator.clampedMul(max(0, config.mmTolPerSec), w)
      )
      return MatchPairEvaluation(
        isEligible: eloDiff <= tol,
        matchKind: matchKind,
        score: eloDiff,
        tolerance: tol,
        samePartyPenalty: 0
      )
    }

    let rescueTol = max(0, config.mmRescueTol)
    return MatchPairEvaluation(
      isEligible: eloDiff <= rescueTol,
      matchKind: matchKind,
      score: eloDiff,
      tolerance: rescueTol,
      samePartyPenalty: 0
    )
  }
}

/// The seasonal Party General Election as pure 64-bit integer arithmetic (no floating-point).
public enum PartyElectionCalculator {
  /// Effective seasonal votes with friend-vote parity gate:
  /// `PublicVotes + min(FriendVotes, 400 + PublicVotes / 2)`.
  public static func effectiveVotes(
    publicNetVotes: Int,
    friendNetVotes: Int,
    config: PartyElectionConfig = .v1
  ) -> Int {
    let pub = max(0, publicNetVotes)
    let fr = max(0, friendNetVotes)
    let parityCap = clampedAdd(max(0, config.friendVoteParityBase), pub / 2)
    return clampedAdd(pub, min(fr, parityCap))
  }

  /// Progressive voter units `min(4, max(0, crossPartyWins))`.
  /// Zero-win saboteurs carry zero denominator weight in Tier 1.
  public static func voterUnits(
    crossPartyWins: Int,
    config: PartyElectionConfig = .v1
  ) -> Int {
    min(max(0, config.voterUnitMaxPerPlayer), max(0, crossPartyWins))
  }

  /// Cabinet score: `max(0, seasonalElo) + min(200, max(0, publicNetVotes) / 25)`.
  public static func cabinetScore(
    seasonalElo: Int,
    publicNetVotes: Int,
    config: PartyElectionConfig = .v1
  ) -> Int {
    let elo = max(0, seasonalElo)
    let divisor = max(1, config.cabinetVoteDivisor)
    let bonus = min(max(0, config.cabinetMaxBonus), max(0, publicNetVotes) / divisor)
    return clampedAdd(elo, bonus)
  }

  /// Enforces the cumulative `seriesMaxNetVotes` (`450`) cap per player per Bo3 series.
  public static func cappedSeriesNetAward(
    rawWinDelta: Int,
    priorSeriesNetVotes: Int,
    config: PartyElectionConfig = .v1
  ) -> Int {
    let cap = max(0, config.seriesMaxNetVotes)
    let prior = max(0, priorSeriesNetVotes)
    let win = max(0, rawWinDelta)
    let headroom = max(0, cap - prior)
    return min(win, headroom)
  }

  /// Applies a vote delta to a player's personal balance with a strict floor at `0`.
  public static func applyPlayerVoteDelta(currentBalance: Int, delta: Int) -> Int {
    max(0, clampedAdd(max(0, currentBalance), delta))
  }

  /// Anti-carpetbagger party switch validator.
  public static func evaluatePartySwitch(
    currentPartyId: String,
    targetPartyId: String,
    currentFrontrunnerPartyId: String?,
    seasonalHumanMatches: Int,
    graceSwitchUsed: Bool,
    midSeasonSwitchCount: Int,
    seasonDayZeroIndexed: Int,
    daysUntilRollover: Int,
    config: PartyElectionConfig = .v1
  ) -> PartySwitchDecision {
    if currentPartyId == targetPartyId {
      return .deniedSameParty
    }
    // The freeze comes first, so a fresh account cannot use its grace switch to snipe the frontrunner.
    if daysUntilRollover <= config.filingFreezeDaysBeforeRollover {
      return .deniedFilingFreeze
    }
    if seasonalHumanMatches < config.graceSwitchMaxHumanMatches && !graceSwitchUsed {
      return .allowedGrace
    }
    if midSeasonSwitchCount >= config.maxMidSeasonSwitches {
      return .deniedAlreadyUsedMidSeasonSwitch
    }
    if seasonDayZeroIndexed >= config.frontrunnerEmbargoStartDay,
      let frontrunner = currentFrontrunnerPartyId,
      frontrunner == targetPartyId
    {
      return .deniedFrontrunnerEmbargo
    }
    return .allowedMidSeason
  }

  /// Computes Party Vote deltas for a finished match.
  /// Ranks are 1-indexed `multiplierRank` (`1...8`, where `8` is the biggest underdog).
  public static func voteAward(
    kind: MatchElectionKind,
    winnerPartyId: String,
    loserPartyId: String,
    winnerMultRank: Int,
    loserMultRank: Int,
    seriesGameNumber: Int = 1,
    friendEfficiencyBps: Int = 10_000,
    config: PartyElectionConfig = .v1
  ) -> PartyVoteAward {
    if kind == .computerFallback || kind == .partyPrimary || winnerPartyId == loserPartyId {
      return PartyVoteAward(
        winnerVotesDelta: 0, loserVotesDelta: 0, multiplierBps: 0, isUnderdogUpset: false)
    }

    let validRanks = (1...8).contains(winnerMultRank) && (1...8).contains(loserMultRank)
    let d = validRanks ? (winnerMultRank - loserMultRank) : 0

    let maxUnderdog = max(10_000, config.underdogMaxBps)
    let minFavorite = min(10_000, max(0, config.favoriteMinBps))
    let uBps: Int
    if d > 0 {
      let bonus = clampedMul(max(0, config.underdogStepBps), d)
      uBps = min(maxUnderdog, clampedAdd(10_000, bonus))
    } else if d < 0 {
      let drop = clampedMul(max(0, config.favoriteStepBps), -d)
      uBps = max(minFavorite, 10_000 - min(10_000, drop))
    } else {
      uBps = 10_000
    }

    // Friend matches never escalate Bo3.
    let seriesBps: Int
    if kind == .friendMatch {
      seriesBps = 10_000
    } else if seriesGameNumber >= 3 {
      seriesBps = max(0, config.seriesVoteBpsG3)
    } else if seriesGameNumber == 2 {
      seriesBps = max(0, config.seriesVoteBpsG2)
    } else {
      seriesBps = max(0, config.seriesVoteBpsG1)
    }

    // One division by 10_000 * 10_000, so the two multipliers never truncate twice.
    let baseTimesRank = UInt64(max(0, config.baseCrossPartyWinVotes))
      .multipliedFullWidth(by: UInt64(uBps))
    let winQuotient = divFullWidth(
      mulFullWidthByUInt64(baseTimesRank, UInt64(seriesBps)), by: 100_000_000)
    let rawWin = winQuotient >= UInt64(Int.max) ? Int.max : Int(winQuotient)

    let lRaw: Int
    if validRanks {
      let baseLoss = clampedMulDiv(8 - loserMultRank, config.frontrunnerBaseLossMax, by: 7)
      let upsetExtra = clampedMulDiv(d, config.upsetExtraLossMax, by: 7)
      lRaw = clampedAdd(baseLoss, upsetExtra)
    } else {
      lRaw = 0
    }
    let rawLoss = clampedMulDiv(lRaw, seriesBps, by: 10_000)
    let clampedFriendBps = min(10_000, max(0, friendEfficiencyBps))

    func scaleForKind(_ delta: Int) -> Int {
      guard kind == .friendMatch else { return delta }
      return FriendMatchPolicy.applyEfficiency(delta: delta, efficiencyBps: clampedFriendBps)
    }

    return PartyVoteAward(
      winnerVotesDelta: scaleForKind(rawWin),
      loserVotesDelta: rawLoss > 0 ? scaleForKind(-rawLoss) : 0,
      multiplierBps: uBps,
      isUnderdogUpset: d > 0
    )
  }

  /// Evaluates the 3-tier 1,000.0 EV Electoral College, Hamilton apportionment, `25-bps`
  /// `multiplierRank` hysteresis, and President/Vice President Cabinet seating.
  public static func evaluateSeason(
    members: [PartyMemberSnapshot],
    anonRollups: [PartyAnonRollup] = [],
    previousMultiplierRanks: [String: Int]? = nil,
    config: PartyElectionConfig = .v1
  ) -> SeasonElectionResult {
    let catalogIds = Set(PoliticalPartyCatalog.all.map(\.id))

    // One row per memberKey. `isBetterDuplicate` orders every field, so input order never matters.
    var dedupByKey: [String: (member: PartyMemberSnapshot, effVotes: Int)] = [:]
    for member in members where catalogIds.contains(member.partyId) {
      let eff = effectiveVotes(
        publicNetVotes: member.publicNetVotes,
        friendNetVotes: member.friendNetVotes,
        config: config
      )
      if let existing = dedupByKey[member.memberKey] {
        if isBetterDuplicate(
          lhs: member, lhsEff: eff, rhs: existing.member, rhsEff: existing.effVotes)
        {
          dedupByKey[member.memberKey] = (member, eff)
        }
      } else {
        dedupByKey[member.memberKey] = (member, eff)
      }
    }

    let uniqueMembers = Array(dedupByKey.values)
    let activeMemberCount = uniqueMembers.count { $0.effVotes > 0 }

    let k2 = min(
      max(1, config.k2Max),
      max(max(1, config.k2Min), activeMemberCount / max(1, config.k2Divisor))
    )
    let k3 = min(
      max(1, config.k3Max),
      max(max(1, config.k3Min), activeMemberCount / max(1, config.k3Divisor))
    )

    var membersByParty: [String: [(member: PartyMemberSnapshot, effVotes: Int)]] = [:]
    for entry in uniqueMembers {
      membersByParty[entry.member.partyId, default: []].append(entry)
    }

    var anonVotesByParty: [String: Int64] = [:]
    var anonUnitsByParty: [String: Int64] = [:]
    var anonWinsByParty: [String: Int64] = [:]
    for rollup in anonRollups where catalogIds.contains(rollup.partyId) {
      let v = max(Int64(0), rollup.anonVotesTotal)
      let u = max(Int64(0), rollup.anonVoterUnits)
      anonVotesByParty[rollup.partyId] = clampedAdd64(anonVotesByParty[rollup.partyId] ?? 0, v)
      anonUnitsByParty[rollup.partyId] = clampedAdd64(anonUnitsByParty[rollup.partyId] ?? 0, u)
      anonWinsByParty[rollup.partyId] = clampedAdd64(
        anonWinsByParty[rollup.partyId] ?? 0, max(Int64(0), rollup.anonCrossPartyWins))
    }

    let microScale = max(Int64(1), config.microScale)
    let tier1Prior = max(Int64(0), config.tier1PriorUnits)
    let tier2Prior = max(Int64(0), config.tier2PriorVotes)
    let tier3Prior = max(Int64(0), config.tier3PriorVotes)

    struct PartyTotals {
      let partyId: String
      let activeMembers: Int
      let rawVotes: Int64
      let totalUnits: Int64
      let crossPartyWins: Int64
      let m2: Int64
      let m3: Int64
    }

    let partyTotals: [PartyTotals] = PoliticalPartyCatalog.all.map { party in
      let list = membersByParty[party.id] ?? []
      let activeCount = list.count { $0.effVotes > 0 }
      let sortedEff = list.map(\.effVotes).sorted(by: >)

      var sumVotes = anonVotesByParty[party.id] ?? 0
      var sumUnits = anonUnitsByParty[party.id] ?? 0
      var sumWins = anonWinsByParty[party.id] ?? 0
      for entry in list {
        sumVotes = clampedAdd64(sumVotes, Int64(entry.effVotes))
        let u = voterUnits(crossPartyWins: entry.member.crossPartyWinsTotal, config: config)
        sumUnits = clampedAdd64(sumUnits, Int64(u))
        sumWins = clampedAdd64(sumWins, Int64(max(0, entry.member.crossPartyWinsTotal)))
      }

      var topK2Sum: Int64 = tier2Prior
      for v in sortedEff.prefix(k2) {
        topK2Sum = clampedAdd64(topK2Sum, Int64(v))
      }
      var topK3Sum: Int64 = tier3Prior
      for v in sortedEff.prefix(k3) {
        topK3Sum = clampedAdd64(topK3Sum, Int64(v))
      }

      return PartyTotals(
        partyId: party.id,
        activeMembers: activeCount,
        rawVotes: sumVotes,
        totalUnits: sumUnits,
        crossPartyWins: sumWins,
        m2: topK2Sum,
        m3: topK3Sum
      )
    }

    // Compute league-wide micro-vote mean muMicro.
    var totalLeagueVotes: (high: UInt64, low: UInt64) = (0, 0)
    var totalLeagueUnits: UInt64 = 0
    for p in partyTotals {
      totalLeagueVotes = addFullWidth(totalLeagueVotes, (0, UInt64(max(Int64(0), p.rawVotes))))
      let (uSum, uOverflow) = totalLeagueUnits.addingReportingOverflow(
        UInt64(max(Int64(0), p.totalUnits)))
      totalLeagueUnits = uOverflow ? UInt64.max : uSum
    }

    let muMicro: UInt64
    if totalLeagueUnits == 0 {
      muMicro = UInt64(max(Int64(0), config.defaultHourZeroMicroMean))
    } else {
      let scaledVotes = mulFullWidthByUInt64(totalLeagueVotes, UInt64(microScale))
      muMicro = divFullWidth(scaledVotes, by: totalLeagueUnits)
    }

    // Compute Tier 1 metric M1_p = (V_p * microScale + tier1PriorUnits * muMicro) / (U_p + tier1PriorUnits).
    let m1Scores: [UInt64] = partyTotals.map { p in
      let term1 = UInt64(max(Int64(0), p.rawVotes)).multipliedFullWidth(by: UInt64(microScale))
      let term2 = UInt64(tier1Prior).multipliedFullWidth(by: muMicro)
      let num = addFullWidth(term1, term2)
      let (denom, denomOverflow) = UInt64(max(Int64(0), p.totalUnits))
        .addingReportingOverflow(UInt64(tier1Prior))
      let safeDenom = denomOverflow ? UInt64.max : denom
      guard safeDenom > 0 else { return 0 }
      return divFullWidth(num, by: safeDenom)
    }
    let m2Scores: [UInt64] = partyTotals.map { UInt64(max(Int64(0), $0.m2)) }
    let m3Scores: [UInt64] = partyTotals.map { UInt64(max(Int64(0), $0.m3)) }

    let tieKeys = partyTotals.map {
      ApportionmentTieKey(
        rawPartyVotes: $0.rawVotes,
        crossPartyWins: $0.crossPartyWins,
        partyId: $0.partyId
      )
    }

    let t1Bps = hamiltonApportion(
      pool: max(0, config.tier1TurnoutBps), scores: m1Scores, tieKeys: tieKeys)
    let t2Bps = hamiltonApportion(
      pool: max(0, config.tier2DepthBps), scores: m2Scores, tieKeys: tieKeys)
    let t3Bps = hamiltonApportion(
      pool: max(0, config.tier3VanguardBps), scores: m3Scores, tieKeys: tieKeys)

    struct RawStanding {
      let partyId: String
      let activeMembers: Int
      let rawPartyVotes: Int64
      let totalVoterUnits: Int64
      let crossPartyWins: Int64
      let tier1Bps: Int
      let tier2Bps: Int
      let tier3Bps: Int
      var totalBps: Int { tier1Bps + tier2Bps + tier3Bps }
    }

    let rawStandings: [RawStanding] = partyTotals.indices.map { i in
      RawStanding(
        partyId: partyTotals[i].partyId,
        activeMembers: partyTotals[i].activeMembers,
        rawPartyVotes: partyTotals[i].rawVotes,
        totalVoterUnits: partyTotals[i].totalUnits,
        crossPartyWins: partyTotals[i].crossPartyWins,
        tier1Bps: t1Bps[i],
        tier2Bps: t2Bps[i],
        tier3Bps: t3Bps[i]
      )
    }

    // Display rank order: (totalBps DESC, rawPartyVotes DESC, crossPartyWins DESC, partyId ASC).
    let displaySorted = rawStandings.sorted { lhs, rhs in
      if lhs.totalBps != rhs.totalBps { return lhs.totalBps > rhs.totalBps }
      if lhs.rawPartyVotes != rhs.rawPartyVotes { return lhs.rawPartyVotes > rhs.rawPartyVotes }
      if lhs.crossPartyWins != rhs.crossPartyWins {
        return lhs.crossPartyWins > rhs.crossPartyWins
      }
      return lhs.partyId < rhs.partyId
    }

    var displayRankByParty: [String: Int] = [:]
    var totalBpsByParty: [String: Int] = [:]
    for (idx, item) in displaySorted.enumerated() {
      displayRankByParty[item.partyId] = idx + 1
      totalBpsByParty[item.partyId] = item.totalBps
    }

    let isHourZero = rawStandings.allSatisfy { $0.rawPartyVotes == 0 }

    // Multiplier rank with 25-bps hysteresis.
    var multRankByParty: [String: Int] = [:]
    if isHourZero {
      for item in displaySorted {
        multRankByParty[item.partyId] = 1
      }
    } else {
      var order: [String]
      if let previous = previousMultiplierRanks, !previous.isEmpty {
        order = displaySorted.map(\.partyId).sorted { lhs, rhs in
          let lhsPrev = previous[lhs] ?? Int.max
          let rhsPrev = previous[rhs] ?? Int.max
          if lhsPrev != rhsPrev { return lhsPrev < rhsPrev }
          return (displayRankByParty[lhs] ?? Int.max) < (displayRankByParty[rhs] ?? Int.max)
        }
      } else {
        order = displaySorted.map(\.partyId)
      }

      let threshold = max(0, config.hysteresisOvertakeBps)
      var swapped = true
      while swapped {
        swapped = false
        for i in 0..<(order.count - 1) {
          let higherId = order[i]
          let trailingId = order[i + 1]
          let higherBps = totalBpsByParty[higherId] ?? 0
          let trailingBps = totalBpsByParty[trailingId] ?? 0
          let overtakes =
            threshold > 0
            ? (trailingBps >= clampedAdd(higherBps, threshold))
            : (trailingBps > higherBps)
          if overtakes {
            order.swapAt(i, i + 1)
            swapped = true
          }
        }
      }

      for (idx, partyId) in order.enumerated() {
        multRankByParty[partyId] = idx + 1
      }
    }

    let standings = displaySorted.enumerated().map { idx, item in
      PartyElectionStanding(
        partyId: item.partyId,
        displayRank: idx + 1,
        multiplierRank: multRankByParty[item.partyId] ?? (idx + 1),
        activeMembers: item.activeMembers,
        rawPartyVotes: item.rawPartyVotes,
        totalVoterUnits: item.totalVoterUnits,
        crossPartyWins: item.crossPartyWins,
        tier1Bps: item.tier1Bps,
        tier2Bps: item.tier2Bps,
        tier3Bps: item.tier3Bps,
        totalBps: item.totalBps
      )
    }

    if isHourZero {
      return SeasonElectionResult(
        standings: standings,
        winningPartyId: nil,
        presidentMemberKey: nil,
        vicePresidentMemberKey: nil,
        activeMemberCount: activeMemberCount,
        k2SlateSize: k2,
        k3SlateSize: k3,
        usedCabinetFallback: false
      )
    }

    let winningPartyId = standings[0].partyId
    let winningMembers = (membersByParty[winningPartyId] ?? []).map(\.member)
    let (cabinet, usedFallback) = rankCabinet(members: winningMembers, config: config)

    return SeasonElectionResult(
      standings: standings,
      winningPartyId: winningPartyId,
      presidentMemberKey: cabinet.first?.memberKey,
      vicePresidentMemberKey: cabinet.dropFirst().first?.memberKey,
      activeMemberCount: activeMemberCount,
      k2SlateSize: k2,
      k3SlateSize: k3,
      usedCabinetFallback: usedFallback
    )
  }

  // MARK: - Internal Helpers

  private struct ApportionmentTieKey {
    let rawPartyVotes: Int64
    let crossPartyWins: Int64
    let partyId: String
  }

  private static func isBetterDuplicate(
    lhs: PartyMemberSnapshot,
    lhsEff: Int,
    rhs: PartyMemberSnapshot,
    rhsEff: Int
  ) -> Bool {
    if lhsEff != rhsEff { return lhsEff > rhsEff }
    if lhs.seasonalElo != rhs.seasonalElo { return lhs.seasonalElo > rhs.seasonalElo }
    if lhs.publicNetVotes != rhs.publicNetVotes { return lhs.publicNetVotes > rhs.publicNetVotes }
    if lhs.publicGEMatches != rhs.publicGEMatches {
      return lhs.publicGEMatches > rhs.publicGEMatches
    }
    if lhs.publicGEWins != rhs.publicGEWins { return lhs.publicGEWins > rhs.publicGEWins }
    if lhs.crossPartyWinsTotal != rhs.crossPartyWinsTotal {
      return lhs.crossPartyWinsTotal > rhs.crossPartyWinsTotal
    }
    switch (lhs.firstGE25MatchEpochSec, rhs.firstGE25MatchEpochSec) {
    case (let l?, let r?) where l != r: return l < r
    case (_?, nil): return true
    case (nil, _?): return false
    default: break
    }
    if lhs.friendNetVotes != rhs.friendNetVotes { return lhs.friendNetVotes > rhs.friendNetVotes }
    return lhs.partyId < rhs.partyId
  }

  private static func rankCabinet(
    members: [PartyMemberSnapshot],
    config: PartyElectionConfig
  ) -> (ordered: [PartyMemberSnapshot], usedFallback: Bool) {
    let primaryMin = max(0, config.cabinetMinPublicGEMatches)
    let fallbackMin = max(0, config.cabinetFallbackMinPublicGEMatches)

    let primary = members.filter { $0.publicGEMatches >= primaryMin }
    if primary.count >= 2 {
      return (rankForCabinet(primary, config: config), false)
    }

    let fallback = members.filter { $0.publicGEMatches >= fallbackMin }
    if let veteran = primary.first {
      // The lone veteran keeps the Presidency; the fallback fills only the Vice Presidency.
      let others = fallback.filter { $0.memberKey != veteran.memberKey }
      let runnerUp = rankForCabinet(others, config: config).prefix(1)
      return ([veteran] + runnerUp, !runnerUp.isEmpty)
    }

    let ranked = rankForCabinet(fallback, config: config)
    return (ranked, !ranked.isEmpty)
  }

  private static func rankForCabinet(
    _ pool: [PartyMemberSnapshot],
    config: PartyElectionConfig
  ) -> [PartyMemberSnapshot] {
    pool.sorted { lhs, rhs in
      let lhsScore = cabinetScore(
        seasonalElo: lhs.seasonalElo, publicNetVotes: lhs.publicNetVotes, config: config)
      let rhsScore = cabinetScore(
        seasonalElo: rhs.seasonalElo, publicNetVotes: rhs.publicNetVotes, config: config)
      if lhsScore != rhsScore { return lhsScore > rhsScore }
      if lhs.seasonalElo != rhs.seasonalElo { return lhs.seasonalElo > rhs.seasonalElo }
      if lhs.publicNetVotes != rhs.publicNetVotes { return lhs.publicNetVotes > rhs.publicNetVotes }
      if lhs.publicGEWins != rhs.publicGEWins { return lhs.publicGEWins > rhs.publicGEWins }
      switch (lhs.firstGE25MatchEpochSec, rhs.firstGE25MatchEpochSec) {
      case (let l?, let r?) where l != r:
        return l < r
      case (_?, nil):
        return true
      case (nil, _?):
        return false
      default:
        break
      }
      return lhs.memberKey < rhs.memberKey
    }
  }

  /// Deterministic Hamilton largest-remainder apportionment.
  private static func hamiltonApportion(
    pool: Int,
    scores: [UInt64],
    tieKeys: [ApportionmentTieKey]
  ) -> [Int] {
    let count = scores.count
    guard count > 0, pool > 0 else { return Array(repeating: 0, count: count) }

    // Ensure sum(scores) fits in UInt64 by right-shifting uniformly only if needed.
    var workingScores = scores
    let maxSafePerItem = UInt64.max / UInt64(max(1, count))
    var shift = 0
    while workingScores.contains(where: { $0 > maxSafePerItem }) && shift < 63 {
      shift += 1
      workingScores = workingScores.map { $0 >> 1 }
    }

    let sumM = workingScores.reduce(UInt64(0), +)
    if sumM == 0 {
      let base = pool / count
      let rem = pool % count
      var result = Array(repeating: base, count: count)
      let order = (0..<count).sorted { lhs, rhs in
        compareTieKeys(tieKeys[lhs], tieKeys[rhs])
      }
      for i in 0..<rem {
        result[order[i]] += 1
      }
      return result
    }

    var quotients = Array(repeating: 0, count: count)
    var remainders = Array(repeating: UInt64(0), count: count)
    var allocated = 0

    for i in 0..<count {
      let product = UInt64(pool).multipliedFullWidth(by: workingScores[i])
      let (q, r) = sumM.dividingFullWidth(product)
      let qi = Int(q)
      quotients[i] = qi
      remainders[i] = r
      allocated += qi
    }

    let leftover = max(0, pool - allocated)
    if leftover > 0 {
      let order = (0..<count).sorted { lhs, rhs in
        if remainders[lhs] != remainders[rhs] {
          return remainders[lhs] > remainders[rhs]
        }
        return compareTieKeys(tieKeys[lhs], tieKeys[rhs])
      }
      for i in 0..<min(leftover, count) {
        quotients[order[i]] += 1
      }
    }

    return quotients
  }

  private static func compareTieKeys(_ lhs: ApportionmentTieKey, _ rhs: ApportionmentTieKey) -> Bool
  {
    if lhs.rawPartyVotes != rhs.rawPartyVotes { return lhs.rawPartyVotes > rhs.rawPartyVotes }
    if lhs.crossPartyWins != rhs.crossPartyWins { return lhs.crossPartyWins > rhs.crossPartyWins }
    return lhs.partyId < rhs.partyId
  }

  // MARK: - Overflow-Safe 64-bit / 128-bit Integer Arithmetic (macOS 14+ & Linux)

  internal static func clampedAdd(_ lhs: Int, _ rhs: Int) -> Int {
    let (sum, overflow) = lhs.addingReportingOverflow(rhs)
    if overflow { return lhs >= 0 ? Int.max : Int.min }
    return sum
  }

  internal static func clampedAdd64(_ lhs: Int64, _ rhs: Int64) -> Int64 {
    let (sum, overflow) = lhs.addingReportingOverflow(rhs)
    if overflow { return lhs >= 0 ? Int64.max : Int64.min }
    return sum
  }

  internal static func clampedMul(_ lhs: Int, _ rhs: Int) -> Int {
    guard lhs > 0, rhs > 0 else { return 0 }
    let (prod, overflow) = lhs.multipliedReportingOverflow(by: rhs)
    return overflow ? Int.max : prod
  }

  internal static func clampedMulDiv(_ a: Int, _ b: Int, by divisor: Int) -> Int {
    guard a > 0, b > 0, divisor > 0 else { return 0 }
    let product = UInt64(a).multipliedFullWidth(by: UInt64(b))
    let d = UInt64(divisor)
    if product.high >= d { return Int.max }
    let (quotient, _) = d.dividingFullWidth(product)
    return quotient >= UInt64(Int.max) ? Int.max : Int(quotient)
  }

  private static func addFullWidth(
    _ lhs: (high: UInt64, low: UInt64),
    _ rhs: (high: UInt64, low: UInt64)
  ) -> (high: UInt64, low: UInt64) {
    let (low, carry) = lhs.low.addingReportingOverflow(rhs.low)
    let (high1, ov1) = lhs.high.addingReportingOverflow(rhs.high)
    let (high2, ov2) = high1.addingReportingOverflow(carry ? 1 : 0)
    if ov1 || ov2 {
      return (UInt64.max, UInt64.max)
    }
    return (high2, low)
  }

  private static func mulFullWidthByUInt64(
    _ lhs: (high: UInt64, low: UInt64),
    _ rhs: UInt64
  ) -> (high: UInt64, low: UInt64) {
    let lowProd = lhs.low.multipliedFullWidth(by: rhs)
    let (highProd, highOv) = lhs.high.multipliedReportingOverflow(by: rhs)
    if highOv {
      return (UInt64.max, UInt64.max)
    }
    let (high, carryOv) = highProd.addingReportingOverflow(lowProd.high)
    if carryOv {
      return (UInt64.max, UInt64.max)
    }
    return (high, lowProd.low)
  }

  private static func divFullWidth(
    _ dividend: (high: UInt64, low: UInt64),
    by divisor: UInt64
  ) -> UInt64 {
    guard divisor > 0 else { return 0 }
    if dividend.high >= divisor {
      return UInt64.max
    }
    let (quotient, _) = divisor.dividingFullWidth(dividend)
    return quotient
  }
}
