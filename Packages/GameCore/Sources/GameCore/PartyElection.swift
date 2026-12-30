/// Which kind of match was played, as far as the Party election cares.
public enum MatchElectionKind: String, Codable, Hashable, Sendable, CaseIterable {
  /// Public human match between two parties.
  case generalElection
  /// Public human match inside one party.
  case partyPrimary
  /// Direct friend invite.
  case friendMatch
  /// The 30-second computer fallback.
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

/// How the winning party's members are ordered for the two cabinet seats.
public enum CabinetRankingPolicy: String, Codable, Hashable, Sendable, CaseIterable {
  case seasonalEloThenVotes
  case votesThenSeasonalElo
}

/// Every tunable number of the seasonal election. `Bps` values are basis points (`1000 == 1.00×`),
/// except the three tier weights, which are shares of `10_000`.
public struct PartyElectionConfig: Codable, Hashable, Sendable {
  public var overallWeightBps: Int
  public var top100WeightBps: Int
  public var top10WeightBps: Int
  public var totalDelegateScale: Int
  /// Bayesian priors: phantom zero-vote members that keep a tiny party from topping a tier.
  public var overallPriorK: Int
  public var top100PriorK: Int
  public var top10PriorK: Int
  public var baseWinVotes: Int
  public var baseLossVotes: Int
  public var underdogStepBps: Int
  public var favoriteStepBps: Int
  public var minFavoriteMultiplierBps: Int
  public var maxUnderdogMultiplierBps: Int
  public var topPartySetbackPerGap: Int
  /// Lowest rank (1-indexed) that still loses votes to an upset.
  public var topPartySetbackMaxRank: Int
  public var doubleDownVoteBps: Int
  public var realpolitikVoteBps: Int
  public var minPublicMatchesForCabinet: Int
  public var minPublicMatchesForPartyLock: Int
  public var crossPartyPreferredWaitMs: Int
  public var cabinetRankingPolicy: CabinetRankingPolicy

  public init(
    overallWeightBps: Int = 4_000,
    top100WeightBps: Int = 3_500,
    top10WeightBps: Int = 2_500,
    totalDelegateScale: Int = 10_000,
    overallPriorK: Int = 15,
    top100PriorK: Int = 10,
    top10PriorK: Int = 3,
    baseWinVotes: Int = 100,
    baseLossVotes: Int = 15,
    underdogStepBps: Int = 40,
    favoriteStepBps: Int = 18,
    minFavoriteMultiplierBps: Int = 820,
    maxUnderdogMultiplierBps: Int = 1_400,
    topPartySetbackPerGap: Int = 3,
    topPartySetbackMaxRank: Int = 3,
    doubleDownVoteBps: Int = 1_500,
    realpolitikVoteBps: Int = 2_000,
    minPublicMatchesForCabinet: Int = 5,
    minPublicMatchesForPartyLock: Int = 5,
    crossPartyPreferredWaitMs: Int = 8_000,
    cabinetRankingPolicy: CabinetRankingPolicy = .seasonalEloThenVotes
  ) {
    self.overallWeightBps = overallWeightBps
    self.top100WeightBps = top100WeightBps
    self.top10WeightBps = top10WeightBps
    self.totalDelegateScale = totalDelegateScale
    self.overallPriorK = overallPriorK
    self.top100PriorK = top100PriorK
    self.top10PriorK = top10PriorK
    self.baseWinVotes = baseWinVotes
    self.baseLossVotes = baseLossVotes
    self.underdogStepBps = underdogStepBps
    self.favoriteStepBps = favoriteStepBps
    self.minFavoriteMultiplierBps = minFavoriteMultiplierBps
    self.maxUnderdogMultiplierBps = maxUnderdogMultiplierBps
    self.topPartySetbackPerGap = topPartySetbackPerGap
    self.topPartySetbackMaxRank = topPartySetbackMaxRank
    self.doubleDownVoteBps = doubleDownVoteBps
    self.realpolitikVoteBps = realpolitikVoteBps
    self.minPublicMatchesForCabinet = minPublicMatchesForCabinet
    self.minPublicMatchesForPartyLock = minPublicMatchesForPartyLock
    self.crossPartyPreferredWaitMs = crossPartyPreferredWaitMs
    self.cabinetRankingPolicy = cabinetRankingPolicy
  }

  public static let proposedV1 = PartyElectionConfig()
}

/// What one finished match does to the two players' Party Vote tallies.
public struct PartyVoteAward: Codable, Hashable, Sendable {
  public let winnerVotesDelta: Int
  /// Negative for an upset setback, positive for participation credit.
  public let loserVotesDelta: Int
  /// The rank multiplier alone, without stakes or friend efficiency.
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

/// One player's season record inside one party.
public struct PartyMemberSnapshot: Codable, Hashable, Sendable {
  public let memberKey: String
  public let partyId: String
  public let seasonalElo: Int
  public let votes: Int
  public let publicHumanMatches: Int
  public let isCabinetEligible: Bool

  public init(
    memberKey: String,
    partyId: String,
    seasonalElo: Int,
    votes: Int,
    publicHumanMatches: Int,
    isCabinetEligible: Bool
  ) {
    self.memberKey = memberKey
    self.partyId = partyId
    self.seasonalElo = seasonalElo
    self.votes = votes
    self.publicHumanMatches = publicHumanMatches
    self.isCabinetEligible = isCabinetEligible
  }
}

public struct PartyElectionStanding: Codable, Hashable, Sendable, Identifiable {
  public var id: String { partyId }
  public let partyId: String
  public let rank: Int
  public let activeMembers: Int
  public let totalVotes: Int
  public let top100Votes: Int
  public let top10Votes: Int
  public let overallDelegates: Int
  public let top100Delegates: Int
  public let top10Delegates: Int
  public let totalDelegates: Int

  public init(
    partyId: String,
    rank: Int,
    activeMembers: Int,
    totalVotes: Int,
    top100Votes: Int,
    top10Votes: Int,
    overallDelegates: Int,
    top100Delegates: Int,
    top10Delegates: Int,
    totalDelegates: Int
  ) {
    self.partyId = partyId
    self.rank = rank
    self.activeMembers = activeMembers
    self.totalVotes = totalVotes
    self.top100Votes = top100Votes
    self.top10Votes = top10Votes
    self.overallDelegates = overallDelegates
    self.top100Delegates = top100Delegates
    self.top10Delegates = top10Delegates
    self.totalDelegates = totalDelegates
  }
}

public struct SeasonElectionResult: Codable, Hashable, Sendable {
  /// All parties in the catalog, best rank first.
  public let standings: [PartyElectionStanding]
  /// `nil` when nobody has any votes.
  public let winningPartyId: String?
  public let presidentMemberKey: String?
  public let vicePresidentMemberKey: String?

  public init(
    standings: [PartyElectionStanding],
    winningPartyId: String?,
    presidentMemberKey: String?,
    vicePresidentMemberKey: String?
  ) {
    self.standings = standings
    self.winningPartyId = winningPartyId
    self.presidentMemberKey = presidentMemberKey
    self.vicePresidentMemberKey = vicePresidentMemberKey
  }
}

/// The seasonal election as pure integer arithmetic. Divisions round toward zero.
public enum PartyElectionCalculator {
  /// Ranks are 1-indexed, so a winner with the larger number is the underdog.
  public static func voteAward(
    kind: MatchElectionKind,
    winnerPartyId: String,
    loserPartyId: String,
    winnerPartyRank: Int,
    loserPartyRank: Int,
    stakesMultiplier: Int = 1,
    friendEfficiencyBps: Int = 1_000,
    isForfeitLoss: Bool = false,
    config: PartyElectionConfig = .proposedV1
  ) -> PartyVoteAward {
    if kind == .computerFallback || kind == .partyPrimary || winnerPartyId == loserPartyId {
      return PartyVoteAward(
        winnerVotesDelta: 0, loserVotesDelta: 0, multiplierBps: 0, isUnderdogUpset: false)
    }

    let rankGap = winnerPartyRank - loserPartyRank
    let multiplierBps =
      rankGap > 0
      ? min(config.maxUnderdogMultiplierBps, 1_000 + config.underdogStepBps * rankGap)
      : max(config.minFavoriteMultiplierBps, 1_000 + config.favoriteStepBps * rankGap)

    let stakesBps: Int
    if stakesMultiplier >= 3 {
      stakesBps = config.realpolitikVoteBps
    } else if stakesMultiplier == 2 {
      stakesBps = config.doubleDownVoteBps
    } else {
      stakesBps = 1_000
    }

    func scaledForKind(_ delta: Int) -> Int {
      guard kind == .friendMatch else { return delta }
      return FriendMatchPolicy.applyEfficiency(delta: delta, efficiencyBps: friendEfficiencyBps)
    }

    let rawWin = (config.baseWinVotes * multiplierBps / 1_000) * stakesBps / 1_000

    let takesSetback =
      rankGap > 0 && loserPartyRank <= config.topPartySetbackMaxRank
      && config.topPartySetbackPerGap > 0
    let loserDelta: Int
    if takesSetback {
      loserDelta = scaledForKind(-(config.topPartySetbackPerGap * rankGap * stakesBps / 1_000))
    } else if !isForfeitLoss {
      loserDelta = scaledForKind(config.baseLossVotes)
    } else {
      loserDelta = 0
    }

    return PartyVoteAward(
      winnerVotesDelta: scaledForKind(rawWin),
      loserVotesDelta: loserDelta,
      multiplierBps: multiplierBps,
      isUnderdogUpset: rankGap > 0
    )
  }

  /// Ranks every party and seats the winner's cabinet. The order of `members` does not matter.
  public static func evaluateSeason(
    members: [PartyMemberSnapshot],
    config: PartyElectionConfig = .proposedV1
  ) -> SeasonElectionResult {
    let active = members.filter { $0.votes > 0 || $0.publicHumanMatches > 0 }
    let membersByParty = Dictionary(grouping: active, by: \.partyId)

    let tallies = PoliticalPartyCatalog.all.enumerated().map { index, party in
      tally(
        partyId: party.id,
        catalogIndex: index,
        members: membersByParty[party.id] ?? [],
        config: config
      )
    }

    let overallSum = tallies.reduce(0) { $0 + $1.overallScore }
    let top100Sum = tallies.reduce(0) { $0 + $1.top100Score }
    let top10Sum = tallies.reduce(0) { $0 + $1.top10Score }

    func delegates(score: Int, sum: Int, weightBps: Int) -> Int {
      guard sum > 0 else { return 0 }
      return score * weightBps * config.totalDelegateScale / (sum * 10_000)
    }

    let allocated = tallies.map { tally in
      let overall = delegates(
        score: tally.overallScore, sum: overallSum, weightBps: config.overallWeightBps)
      let top100 = delegates(
        score: tally.top100Score, sum: top100Sum, weightBps: config.top100WeightBps)
      let top10 = delegates(
        score: tally.top10Score, sum: top10Sum, weightBps: config.top10WeightBps)
      return (tally: tally, overall: overall, top100: top100, top10: top10)
    }

    let sorted = allocated.sorted { lhs, rhs in
      let lhsTotal = lhs.overall + lhs.top100 + lhs.top10
      let rhsTotal = rhs.overall + rhs.top100 + rhs.top10
      if lhsTotal != rhsTotal { return lhsTotal > rhsTotal }
      if lhs.overall != rhs.overall { return lhs.overall > rhs.overall }
      if lhs.tally.totalVotes != rhs.tally.totalVotes {
        return lhs.tally.totalVotes > rhs.tally.totalVotes
      }
      return lhs.tally.catalogIndex < rhs.tally.catalogIndex
    }

    let standings = sorted.enumerated().map { position, entry in
      PartyElectionStanding(
        partyId: entry.tally.partyId,
        rank: position + 1,
        activeMembers: entry.tally.activeMembers,
        totalVotes: entry.tally.totalVotes,
        top100Votes: entry.tally.top100Votes,
        top10Votes: entry.tally.top10Votes,
        overallDelegates: entry.overall,
        top100Delegates: entry.top100,
        top10Delegates: entry.top10,
        totalDelegates: entry.overall + entry.top100 + entry.top10
      )
    }

    guard let top = standings.first, top.totalDelegates > 0 || top.totalVotes > 0 else {
      return SeasonElectionResult(
        standings: standings,
        winningPartyId: nil,
        presidentMemberKey: nil,
        vicePresidentMemberKey: nil
      )
    }

    let cabinet = cabinetOrder(members: membersByParty[top.partyId] ?? [], config: config)
    return SeasonElectionResult(
      standings: standings,
      winningPartyId: top.partyId,
      presidentMemberKey: cabinet.first?.memberKey,
      vicePresidentMemberKey: cabinet.dropFirst().first?.memberKey
    )
  }

  private struct PartyTally {
    let partyId: String
    let catalogIndex: Int
    let activeMembers: Int
    let totalVotes: Int
    let top100Votes: Int
    let top10Votes: Int
    let overallScore: Int
    let top100Score: Int
    let top10Score: Int
  }

  private static func tally(
    partyId: String,
    catalogIndex: Int,
    members: [PartyMemberSnapshot],
    config: PartyElectionConfig
  ) -> PartyTally {
    let votes = members.map { max(0, $0.votes) }.sorted(by: >)
    let count = votes.count
    let total = votes.reduce(0, +)
    let top100 = votes.prefix(100).reduce(0, +)
    let top10 = votes.prefix(10).reduce(0, +)

    func score(_ sum: Int, seats: Int, priorK: Int) -> Int {
      guard count > 0 else { return 0 }
      return sum * 1_000 / (seats + priorK)
    }

    return PartyTally(
      partyId: partyId,
      catalogIndex: catalogIndex,
      activeMembers: count,
      totalVotes: total,
      top100Votes: top100,
      top10Votes: top10,
      overallScore: score(total, seats: count, priorK: config.overallPriorK),
      top100Score: score(top100, seats: min(count, 100), priorK: config.top100PriorK),
      top10Score: score(top10, seats: min(count, 10), priorK: config.top10PriorK)
    )
  }

  private static func cabinetOrder(
    members: [PartyMemberSnapshot],
    config: PartyElectionConfig
  ) -> [PartyMemberSnapshot] {
    let eligible = members.filter {
      $0.isCabinetEligible && $0.publicHumanMatches >= config.minPublicMatchesForCabinet
    }
    return eligible.sorted { lhs, rhs in
      let lhsVotes = max(0, lhs.votes)
      let rhsVotes = max(0, rhs.votes)
      let lhsKeys: (Int, Int, Int)
      let rhsKeys: (Int, Int, Int)
      switch config.cabinetRankingPolicy {
      case .seasonalEloThenVotes:
        lhsKeys = (lhs.seasonalElo, lhsVotes, lhs.publicHumanMatches)
        rhsKeys = (rhs.seasonalElo, rhsVotes, rhs.publicHumanMatches)
      case .votesThenSeasonalElo:
        lhsKeys = (lhsVotes, lhs.seasonalElo, lhs.publicHumanMatches)
        rhsKeys = (rhsVotes, rhs.seasonalElo, rhs.publicHumanMatches)
      }
      if lhsKeys != rhsKeys { return lhsKeys > rhsKeys }
      return lhs.memberKey < rhs.memberKey
    }
  }
}
