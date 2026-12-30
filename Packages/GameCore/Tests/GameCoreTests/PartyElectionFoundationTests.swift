import Foundation
import GameCore
import Testing

private let parties = PoliticalPartyCatalog.all.map(\.id)

private func member(
  _ key: String,
  party: Int = 0,
  elo: Int = 1_000,
  votes: Int = 100,
  matches: Int = 5,
  eligible: Bool = true
) -> PartyMemberSnapshot {
  PartyMemberSnapshot(
    memberKey: key,
    partyId: parties[party],
    seasonalElo: elo,
    votes: votes,
    publicHumanMatches: matches,
    isCabinetEligible: eligible
  )
}

private func award(
  _ winnerRank: Int,
  beats loserRank: Int,
  kind: MatchElectionKind = .generalElection,
  stakes: Int = 1,
  friendBps: Int = 1_000,
  forfeit: Bool = false,
  config: PartyElectionConfig = .proposedV1
) -> PartyVoteAward {
  PartyElectionCalculator.voteAward(
    kind: kind,
    winnerPartyId: parties[0],
    loserPartyId: parties[1],
    winnerPartyRank: winnerRank,
    loserPartyRank: loserRank,
    stakesMultiplier: stakes,
    friendEfficiencyBps: friendBps,
    isForfeitLoss: forfeit,
    config: config
  )
}

private struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    return mixed ^ (mixed >> 31)
  }
}

@Suite("Party vote awards")
struct PartyVoteAwardTests {
  @Test(
    "Matches outside the election move no votes",
    arguments: [MatchElectionKind.partyPrimary, .computerFallback])
  func excludedKinds(kind: MatchElectionKind) {
    let result = award(8, beats: 1, kind: kind, stakes: 3)
    #expect(result.winnerVotesDelta == 0)
    #expect(result.loserVotesDelta == 0)
    #expect(result.multiplierBps == 0)
    #expect(!result.isUnderdogUpset)
  }

  @Test("A mirror match moves no votes, friend or public", arguments: MatchElectionKind.allCases)
  func samePartyMovesNothing(kind: MatchElectionKind) {
    let result = PartyElectionCalculator.voteAward(
      kind: kind, winnerPartyId: parties[2], loserPartyId: parties[2],
      winnerPartyRank: 3, loserPartyRank: 3)
    #expect(
      result
        == PartyVoteAward(
          winnerVotesDelta: 0, loserVotesDelta: 0, multiplierBps: 0, isUnderdogUpset: false))
  }

  @Test("Underdog, even and favorite multipliers")
  func multipliers() {
    #expect(award(2, beats: 1).multiplierBps == 1_040)
    #expect(award(8, beats: 1).multiplierBps == 1_280)
    #expect(award(8, beats: 1).winnerVotesDelta == 128)
    #expect(award(4, beats: 4).winnerVotesDelta == 100)
    #expect(!award(4, beats: 4).isUnderdogUpset)
    #expect(award(1, beats: 2).winnerVotesDelta == 98)
    #expect(award(1, beats: 8).winnerVotesDelta == 87)
    #expect(award(2, beats: 1).isUnderdogUpset)
  }

  @Test("Multiplier floor and cap come from the config")
  func multiplierLimits() {
    let steep = PartyElectionConfig(underdogStepBps: 100, favoriteStepBps: 100)
    #expect(award(8, beats: 1, config: steep).multiplierBps == 1_400)
    #expect(award(1, beats: 8, config: steep).multiplierBps == 820)
  }

  @Test("Only the top three lose votes to an upset")
  func setbackBoundary() {
    #expect(award(8, beats: 1).loserVotesDelta == -21)
    #expect(award(4, beats: 3).loserVotesDelta == -3)
    #expect(award(5, beats: 4).loserVotesDelta == 15)
    #expect(award(3, beats: 3).loserVotesDelta == 15)
    #expect(award(1, beats: 3).loserVotesDelta == 15)
    let off = PartyElectionConfig(topPartySetbackPerGap: 0)
    #expect(award(8, beats: 1, config: off).loserVotesDelta == 15)
  }

  @Test("A forfeit earns no participation credit but keeps the setback")
  func forfeit() {
    #expect(award(5, beats: 4, forfeit: true).loserVotesDelta == 0)
    #expect(award(1, beats: 2, forfeit: true).loserVotesDelta == 0)
    #expect(award(4, beats: 2, forfeit: true).loserVotesDelta == -6)
  }

  @Test("Double Down is 1.5× and REALPOLITIK is 2×")
  func stakes() {
    #expect(award(4, beats: 4, stakes: 2).winnerVotesDelta == 150)
    #expect(award(4, beats: 4, stakes: 3).winnerVotesDelta == 200)
    #expect(award(4, beats: 4, stakes: 4).winnerVotesDelta == 200)
    #expect(award(4, beats: 4, stakes: 0).winnerVotesDelta == 100)
    #expect(award(8, beats: 1, stakes: 2).loserVotesDelta == -31)
    #expect(award(8, beats: 1, stakes: 3).loserVotesDelta == -42)
    #expect(award(4, beats: 4, stakes: 3).loserVotesDelta == 15)
  }

  @Test("Friend efficiency scales friend matches only")
  func friendEfficiency() {
    let reduced = award(4, beats: 4, kind: .friendMatch, friendBps: 330)
    #expect(reduced.winnerVotesDelta == 33)
    #expect(reduced.loserVotesDelta == 4)
    #expect(award(4, beats: 3, kind: .friendMatch, friendBps: 330).loserVotesDelta == -1)
    let friendly = award(8, beats: 1, kind: .friendMatch, friendBps: 0)
    #expect(friendly.winnerVotesDelta == 0)
    #expect(friendly.loserVotesDelta == 0)
    #expect(award(4, beats: 4, friendBps: 330).winnerVotesDelta == 100)
  }
}

@Suite("Season election")
struct SeasonElectionTests {
  @Test("A cold start ranks all eight parties in catalog order with no winner")
  func coldStart() {
    let result = PartyElectionCalculator.evaluateSeason(members: [])
    #expect(result.standings.map(\.partyId) == parties)
    #expect(result.standings.map(\.rank) == Array(1...8))
    #expect(result.standings.allSatisfy { $0.totalDelegates == 0 })
    #expect(result.winningPartyId == nil)
    #expect(result.presidentMemberKey == nil)
    #expect(result.vicePresidentMemberKey == nil)
  }

  @Test("Members with matches but no votes elect nobody")
  func noVotes() {
    let result = PartyElectionCalculator.evaluateSeason(members: [member("a", votes: 0)])
    #expect(result.winningPartyId == nil)
    #expect(result.presidentMemberKey == nil)
  }

  @Test("Ghosts are ignored and negative votes count as zero")
  func ghostsAndNegatives() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("ghost", votes: 0, matches: 0),
      member("debtor", votes: -50, matches: 2),
      member("voter", votes: 40),
    ])
    #expect(result.standings[0].activeMembers == 2)
    #expect(result.standings[0].totalVotes == 40)
  }

  @Test("A lone player takes the whole college and the presidency, with no vice president")
  func singlePlayer() {
    let result = PartyElectionCalculator.evaluateSeason(members: [member("solo", party: 5)])
    #expect(result.winningPartyId == parties[5])
    #expect(result.standings[0].overallDelegates == 4_000)
    #expect(result.standings[0].top100Delegates == 3_500)
    #expect(result.standings[0].top10Delegates == 2_500)
    #expect(result.standings[0].totalDelegates == 10_000)
    #expect(result.presidentMemberKey == "solo")
    #expect(result.vicePresidentMemberKey == nil)
  }

  @Test("Priors shrink a tiny party below a broad one with the same average")
  func priors() {
    let tiny = [member("t", party: 0, votes: 100)]
    let broad = (0..<30).map { member("b\($0)", party: 1, votes: 100) }
    let result = PartyElectionCalculator.evaluateSeason(members: tiny + broad)
    #expect(result.standings[0].partyId == parties[1])
    // Tier 1: 100_000 / 16 = 6_250 against 3_000_000 / 45 = 66_666.
    #expect(result.standings[1].overallDelegates == 6_250 * 4_000 / (6_250 + 66_666))
  }

  @Test("Top 100 and Top 10 count only the highest tallies")
  func tierCutoffs() {
    let members = (1...101).map { member("m\($0)", votes: $0) }
    let result = PartyElectionCalculator.evaluateSeason(members: members)
    #expect(result.standings[0].totalVotes == 5_151)
    #expect(result.standings[0].top100Votes == 5_150)
    #expect(result.standings[0].top10Votes == 965)
  }

  @Test("An exact tie falls back to catalog order")
  func catalogTieBreak() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("late", party: 6),
      member("early", party: 2),
    ])
    #expect(result.standings[0].partyId == parties[2])
    #expect(result.standings[1].partyId == parties[6])
    #expect(result.standings[0].totalDelegates == result.standings[1].totalDelegates)
  }

  @Test("With equal delegates and no tier 1 difference, total votes decide")
  func overallTieBreak() {
    // Only tier weights for Top 10, so both delegate columns except the last are zero.
    let config = PartyElectionConfig(
      overallWeightBps: 0, top100WeightBps: 0, top10WeightBps: 10_000, top10PriorK: 0)
    let many = (0..<20).map { member("b\($0)", party: 4, votes: 50) }
    let result = PartyElectionCalculator.evaluateSeason(
      members: [member("a", party: 1, votes: 50)] + many, config: config)
    #expect(result.standings[0].totalDelegates == result.standings[1].totalDelegates)
    #expect(result.standings[0].partyId == parties[4])
  }

  @Test("Equal delegate totals go to the party with more tier 1 delegates, not more votes")
  func overallDelegatesTieBreak() {
    let config = PartyElectionConfig(
      overallWeightBps: 5_000, top100WeightBps: 0, top10WeightBps: 5_000,
      overallPriorK: 0, top10PriorK: 0)
    // Tier 1 averages are 30 against 10, Top 10 averages 30 against 90.
    let deep = (0..<90).map { member("d\($0)", party: 1, votes: $0 < 10 ? 90 : 0) }
    let result = PartyElectionCalculator.evaluateSeason(
      members: deep + [member("solo", party: 6, votes: 30)], config: config)
    #expect(result.standings[0].totalDelegates == result.standings[1].totalDelegates)
    #expect(result.standings[0].partyId == parties[6])
    #expect(result.standings[0].totalVotes < result.standings[1].totalVotes)
  }

  @Test("Member order does not change the result")
  func orderIndependent() {
    let members = (0..<40).map { member("m\($0)", party: $0 % 3, elo: 900 + $0, votes: $0 * 7) }
    #expect(
      PartyElectionCalculator.evaluateSeason(members: members)
        == PartyElectionCalculator.evaluateSeason(members: members.reversed()))
  }

  @Test("Each ranking policy seats its own cabinet")
  func rankingPolicies() {
    let members = [
      member("sharp", elo: 1_600, votes: 100),
      member("grinder", elo: 1_100, votes: 900),
      member("steady", elo: 1_400, votes: 500),
    ]
    let byElo = PartyElectionCalculator.evaluateSeason(members: members)
    #expect(byElo.presidentMemberKey == "sharp")
    #expect(byElo.vicePresidentMemberKey == "steady")
    let byVotes = PartyElectionCalculator.evaluateSeason(
      members: members,
      config: PartyElectionConfig(cabinetRankingPolicy: .votesThenSeasonalElo))
    #expect(byVotes.presidentMemberKey == "grinder")
    #expect(byVotes.vicePresidentMemberKey == "steady")
  }

  @Test("Cabinet ties go to the next figure, then the lower key", arguments: [0, 1])
  func cabinetTieBreaks(policyIndex: Int) {
    let config = PartyElectionConfig(
      cabinetRankingPolicy: CabinetRankingPolicy.allCases[policyIndex])
    let secondKey = PartyElectionCalculator.evaluateSeason(
      members: [
        member("a", elo: 1_200, votes: 100),
        config.cabinetRankingPolicy == .seasonalEloThenVotes
          ? member("b", elo: 1_200, votes: 101) : member("b", elo: 1_201, votes: 100),
      ], config: config)
    #expect(secondKey.presidentMemberKey == "b")
    let matches = PartyElectionCalculator.evaluateSeason(
      members: [member("a", matches: 5), member("b", matches: 6)], config: config)
    #expect(matches.presidentMemberKey == "b")
    let key = PartyElectionCalculator.evaluateSeason(
      members: [member("b"), member("a")], config: config)
    #expect(key.presidentMemberKey == "a")
    #expect(key.vicePresidentMemberKey == "b")
  }

  @Test("Too few public matches or an ineligible flag keeps a member out of the cabinet")
  func cabinetExclusions() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("newcomer", elo: 2_000, matches: 4),
      member("switcher", elo: 1_900, eligible: false),
      member("qualified", elo: 1_000, matches: 5),
    ])
    #expect(result.presidentMemberKey == "qualified")
    #expect(result.vicePresidentMemberKey == nil)
    #expect(result.standings[0].activeMembers == 3)
  }

  @Test("A winning party with nobody qualified has no cabinet")
  func emptyCabinet() {
    let result = PartyElectionCalculator.evaluateSeason(members: [member("new", matches: 1)])
    #expect(result.winningPartyId == parties[0])
    #expect(result.presidentMemberKey == nil)
  }
}

@Suite("Friend match policy")
struct FriendMatchPolicyTests {
  private func evaluate(global: Int, pair: Int) -> FriendMatchEfficiencyResult {
    FriendMatchPolicy.evaluate(
      priorGlobalMatchesThisWeek: global, priorPairMatchesThisWeek: pair)
  }

  @Test("The tenth match of the week is full and the eleventh is reduced")
  func globalBudget() {
    #expect(evaluate(global: 9, pair: 0).tier == .full)
    #expect(evaluate(global: 9, pair: 0).efficiencyBps == 1_000)
    #expect(evaluate(global: 9, pair: 0).remainingFullGlobalAfter == 0)
    #expect(evaluate(global: 10, pair: 0).tier == .reduced)
    #expect(evaluate(global: 10, pair: 0).efficiencyBps == 330)
  }

  @Test("The fourth match against one friend is reduced")
  func pairBudget() {
    #expect(evaluate(global: 2, pair: 2).tier == .full)
    #expect(evaluate(global: 2, pair: 2).remainingFullPairAfter == 0)
    #expect(evaluate(global: 3, pair: 3).tier == .reduced)
  }

  @Test("Past either hard cap a match is friendly only")
  func hardCaps() {
    #expect(evaluate(global: 9, pair: 9).tier == .reduced)
    #expect(evaluate(global: 10, pair: 10).tier == .friendlyOnly)
    #expect(evaluate(global: 24, pair: 0).tier == .reduced)
    #expect(evaluate(global: 25, pair: 0).tier == .friendlyOnly)
    #expect(evaluate(global: 25, pair: 0).efficiencyBps == 0)
  }

  @Test("Absent limits are unlimited and negative counts read as zero")
  func optionalLimits() {
    let open = FriendMatchConfig(
      weeklyFullMatchesPerPair: nil, weeklyHardCapPerPair: nil, weeklyHardCapGlobal: nil)
    let pairHeavy = FriendMatchPolicy.evaluate(
      priorGlobalMatchesThisWeek: 0, priorPairMatchesThisWeek: 500, config: open)
    #expect(pairHeavy.tier == .full)
    #expect(pairHeavy.remainingFullPairAfter == nil)
    #expect(
      FriendMatchPolicy.evaluate(
        priorGlobalMatchesThisWeek: 500, priorPairMatchesThisWeek: 0, config: open
      ).tier == .reduced)
    #expect(evaluate(global: -5, pair: -5) == evaluate(global: 0, pair: 0))
  }

  @Test("Reduced efficiency keeps the sign of a small delta")
  func signPreservation() {
    #expect(FriendMatchPolicy.applyEfficiency(delta: 1, efficiencyBps: 330) == 1)
    #expect(FriendMatchPolicy.applyEfficiency(delta: -1, efficiencyBps: 330) == -1)
    #expect(FriendMatchPolicy.applyEfficiency(delta: -10, efficiencyBps: 330) == -3)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 100, efficiencyBps: 330) == 33)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 0, efficiencyBps: 330) == 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 9, efficiencyBps: 0) == 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 9, efficiencyBps: -1) == 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 9, efficiencyBps: 1_000) == 9)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 10, efficiencyBps: 1_500) == 15)
  }
}

@Suite("Friend invite codes")
struct FriendInviteCodeTests {
  @Test("Case, spaces and hyphens are forgiven")
  func normalization() {
    #expect(FriendInviteCode(normalizing: " abc-d ef\n")?.value == "ABCDEF")
    #expect(FriendInviteCode(normalizing: "xyz234")?.value == "XYZ234")
  }

  @Test(
    "Lookalikes, other characters and wrong lengths are refused",
    arguments: [
      "ABCDE0", "ABCDEO", "ABCDE1", "ABCDEI", "ABCDEl", "ABCDE", "ABCDEFG", "", "ABCDE_",
      "ABCDEſ", "ABCſDEF", "ABCDÉF", "ＡBCDEF",
    ])
  func refused(raw: String) {
    #expect(FriendInviteCode(normalizing: raw) == nil)
  }

  @Test("The same seed gives the same valid code")
  func generation() {
    var first = SeededGenerator(state: 42)
    var second = SeededGenerator(state: 42)
    var codes: Set<String> = []
    for _ in 0..<200 {
      let code = FriendInviteCode.generate(using: &first)
      #expect(code == FriendInviteCode.generate(using: &second))
      #expect(FriendInviteCode(normalizing: code.value) == code)
      codes.insert(code.value)
    }
    #expect(codes.count > 190)
  }

  @Test("Decoding validates the code")
  func decoding() throws {
    let code = try #require(FriendInviteCode(normalizing: "ABCDEF"))
    let data = try JSONEncoder().encode(code)
    #expect(try JSONDecoder().decode(FriendInviteCode.self, from: data) == code)
    #expect(
      try JSONDecoder().decode(FriendInviteCode.self, from: Data(#"{"value":"abc-def"}"#.utf8))
        == code
    )
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(FriendInviteCode.self, from: Data(#"{"value":"OOOOOO"}"#.utf8))
    }
    #expect(FriendInviteCode(normalizing: "ABCDE\u{212A}") == nil)
  }

  @Test(
    "Hardening: Int128 overflow safety, negative priors, duplicate cabinet keys, rank 0, and Codable round-trips"
  )
  func overflowEdgeAndCodableHardening() throws {
    // 1. Massive vote totals (1.5B+) never trap in Int128 delegate allocation
    let huge = PartyElectionCalculator.evaluateSeason(members: [
      member("giant", party: 0, elo: 1_900, votes: 1_500_000_000, matches: 20),
      member("challenger", party: 1, elo: 1_800, votes: 750_000_000, matches: 20),
    ])
    #expect(huge.winningPartyId == parties[0])
    #expect(huge.standings[0].totalDelegates > huge.standings[1].totalDelegates)

    // 2. Negative priorK does not divide by zero or flip signs
    var badPrior = PartyElectionConfig.proposedV1
    badPrior.overallPriorK = -1
    badPrior.top100PriorK = -1
    badPrior.top10PriorK = -1
    let safeNeg = PartyElectionCalculator.evaluateSeason(
      members: [member("solo", party: 0, votes: 100, matches: 5)],
      config: badPrior
    )
    #expect(safeNeg.standings[0].totalDelegates == 10_000)

    // 3. Duplicate memberKey cannot occupy both President and Vice President
    let dupCab = PartyElectionCalculator.evaluateSeason(members: [
      member("dup", party: 0, elo: 1_900, votes: 500, matches: 10),
      member("dup", party: 0, elo: 1_850, votes: 400, matches: 10),
      member("second", party: 0, elo: 1_600, votes: 300, matches: 10),
    ])
    #expect(dupCab.presidentMemberKey == "dup")
    #expect(dupCab.vicePresidentMemberKey == "second")

    // 4. Unranked sentinel rank 0 does not trigger underdog upset or setback
    let unranked = PartyElectionCalculator.voteAward(
      kind: .generalElection,
      winnerPartyId: parties[1],
      loserPartyId: parties[0],
      winnerPartyRank: 1,
      loserPartyRank: 0
    )
    #expect(!unranked.isUnderdogUpset)
    #expect(unranked.loserVotesDelta == PartyElectionConfig.proposedV1.baseLossVotes)

    // 5. Int.max prior counts and extreme deltas never trap in FriendMatchPolicy
    let maxed = FriendMatchPolicy.evaluate(
      priorGlobalMatchesThisWeek: Int.max,
      priorPairMatchesThisWeek: Int.max
    )
    #expect(maxed.tier == .friendlyOnly)
    #expect(maxed.efficiencyBps == 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: Int.max, efficiencyBps: 330) > 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: Int.min, efficiencyBps: 330) < 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 500, efficiencyBps: 1) == 1)
    #expect(FriendMatchPolicy.applyEfficiency(delta: -500, efficiencyBps: 1) == -1)

    // 6. Codable round-trips for all election and friend config/result types
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    #expect(
      try decoder.decode(
        PartyElectionConfig.self, from: encoder.encode(PartyElectionConfig.proposedV1)
      ) == .proposedV1
    )
    #expect(
      try decoder.decode(
        FriendMatchConfig.self, from: encoder.encode(FriendMatchConfig.proposedV1)
      ) == .proposedV1
    )
    #expect(
      try decoder.decode(SeasonElectionResult.self, from: encoder.encode(huge)) == huge
    )
    #expect(
      try decoder.decode(FriendMatchEfficiencyResult.self, from: encoder.encode(maxed)) == maxed
    )
    #expect(
      try decoder.decode(PartyVoteAward.self, from: encoder.encode(unranked)) == unranked
    )
  }
}

@Suite("Election defaults")
struct ElectionDefaultsTests {
  @Test("Cabinet seats have their printed titles")
  func seatNames() {
    #expect(CabinetSeat.allCases.map(\.displayName) == ["President", "Vice President"])
  }

  @Test("The tier weights cover the whole college and the alphabet has no lookalikes")
  func invariants() {
    let config = PartyElectionConfig.proposedV1
    #expect(config.overallWeightBps + config.top100WeightBps + config.top10WeightBps == 10_000)
    #expect(!FriendMatchConfig.proposedV1.countsTowardPublicStandingsGate)
    #expect(Set(FriendInviteCode.alphabet).count == 31)
    #expect(Set(FriendInviteCode.alphabet).isDisjoint(with: "0O1IL"))
  }
}
