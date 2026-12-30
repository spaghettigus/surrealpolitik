import Foundation
import GameCore
import Testing

private let parties = PoliticalPartyCatalog.all.map(\.id)

private func member(
  _ key: String,
  party: Int = 0,
  elo: Int = 1_000,
  publicVotes: Int = 100,
  friendVotes: Int = 0,
  publicGEMatches: Int = 25,
  publicGEWins: Int = 15,
  crossPartyWins: Int? = nil,
  firstGE25: Int64? = 1_700_000_000
) -> PartyMemberSnapshot {
  PartyMemberSnapshot(
    memberKey: key,
    partyId: parties[party],
    seasonalElo: elo,
    publicNetVotes: publicVotes,
    friendNetVotes: friendVotes,
    publicGEMatches: publicGEMatches,
    publicGEWins: publicGEWins,
    crossPartyWinsTotal: crossPartyWins ?? publicGEWins,
    firstGE25MatchEpochSec: firstGE25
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

// MARK: - Scenario 1: Hour-0 Exact Parity & Config Constants

@Suite("Scenario 1: Hour-0 parity and v1.0 constants")
struct HourZeroParityTests {
  @Test("Hour-0 empty season yields exact 1,250 bps per party, sum 10,000, all mult_rank 1")
  func hourZeroExactParity() {
    let result = PartyElectionCalculator.evaluateSeason(members: [])
    #expect(result.standings.count == 8)
    #expect(result.winningPartyId == nil)
    #expect(result.presidentMemberKey == nil)
    #expect(result.vicePresidentMemberKey == nil)
    #expect(result.activeMemberCount == 0)
    #expect(result.k2SlateSize == 10)
    #expect(result.k3SlateSize == 3)
    #expect(!result.usedCabinetFallback)

    let totalSum = result.standings.reduce(0) { $0 + $1.totalBps }
    #expect(totalSum == 10_000)

    for (idx, standing) in result.standings.enumerated() {
      #expect(standing.displayRank == idx + 1)
      #expect(standing.multiplierRank == 1)
      #expect(standing.tier1Bps == 450)
      #expect(standing.tier2Bps == 500)
      #expect(standing.tier3Bps == 300)
      #expect(standing.totalBps == 1_250)
      #expect(standing.rawPartyVotes == 0)
    }

    // Hour-0 match between two rank-1 parties has d == 0 -> 1.00x (10_000 bps).
    let hourZeroAward = PartyElectionCalculator.voteAward(
      kind: .generalElection,
      winnerPartyId: parties[0],
      loserPartyId: parties[1],
      winnerMultRank: 1,
      loserMultRank: 1
    )
    #expect(hourZeroAward.multiplierBps == 10_000)
    #expect(hourZeroAward.winnerVotesDelta == 100)
    #expect(!hourZeroAward.isUnderdogUpset)
    // Per-player balance floor keeps a 0-vote Hour-0 loser at 0.
    #expect(
      PartyElectionCalculator.applyPlayerVoteDelta(
        currentBalance: 0, delta: hourZeroAward.loserVotesDelta) == 0)
  }

  @Test("v1.0 config constants match locked 10,000-bps specification")
  func configInvariants() {
    let cfg = PartyElectionConfig.v1
    #expect(cfg.electoralTotalBps == 10_000)
    #expect(cfg.tier1TurnoutBps + cfg.tier2DepthBps + cfg.tier3VanguardBps == 10_000)
    #expect(cfg.tier1TurnoutBps % 8 == 0)
    #expect(cfg.tier2DepthBps % 8 == 0)
    #expect(cfg.tier3VanguardBps % 8 == 0)
    #expect(cfg.hysteresisOvertakeBps == 25)
    #expect(cfg.seriesMaxNetVotes == 450)
    #expect(cfg.minConsentedCandidatesForPublicBreakdown == 10)
    #expect(CabinetSeat.allCases.map(\.displayName) == ["President", "Vice President"])

    let fCfg = FriendMatchConfig.v1
    #expect(fCfg.weeklyFullMatchesGlobal == 10)
    #expect(fCfg.weeklyHardCapGlobal == 22)
    #expect(fCfg.weeklyFullMatchesPerPair == 3)
    #expect(fCfg.weeklyHardCapPerPair == 6)
    #expect(fCfg.reducedEfficiencyBps == 3_333)
    #expect(fCfg.favoriteLeadTaperStartElo == 250)
    #expect(fCfg.favoriteLeadTaperZeroElo == 350)
    #expect(fCfg.maxFriendMatchesTowardFiveGameStandings == 2)
    #expect(fCfg.inviteExpirationSeconds == 900)
  }
}

// MARK: - Scenario 2: Last-Week Bandwagon Carpetbagging

@Suite("Scenario 2: Anti-carpetbagger party switch & 25-match Cabinet gate")
struct AntiCarpetbaggerTests {
  @Test("Grace switch, Day-7 frontrunner embargo, 14-day filing freeze, and 1 mid-season cap")
  func partySwitchGuardrails() {
    // Same party always denied.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[0],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 0,
        graceSwitchUsed: false,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 1,
        daysUntilRollover: 80
      ) == .deniedSameParty
    )

    // < 5 human matches and unused grace switch -> allowedGrace.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[1],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 4,
        graceSwitchUsed: false,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 10,
        daysUntilRollover: 60
      ) == .allowedGrace
    )

    // Day 6 (< 7): switching into frontrunner still allowed if >= 5 matches and outside freeze.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[1],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 12,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 6,
        daysUntilRollover: 80
      ) == .allowedMidSeason
    )

    // Day 7 (>= 7): frontrunner embargo blocks bandwagoning into #1.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[1],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 12,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 7,
        daysUntilRollover: 79
      ) == .deniedFrontrunnerEmbargo
    )

    // Day 7 into a non-frontrunner is allowed once.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[2],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 12,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 7,
        daysUntilRollover: 79
      ) == .allowedMidSeason
    )

    // Second mid-season switch denied.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[2],
        targetPartyId: parties[3],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 20,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 1,
        seasonDayZeroIndexed: 30,
        daysUntilRollover: 50
      ) == .deniedAlreadyUsedMidSeasonSwitch
    )

    // Last 14 days (daysUntilRollover <= 14): filing freeze blocks all mid-season switches.
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[2],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 30,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 76,
        daysUntilRollover: 14
      ) == .deniedFilingFreeze
    )
    #expect(
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0],
        targetPartyId: parties[2],
        currentFrontrunnerPartyId: parties[1],
        seasonalHumanMatches: 30,
        graceSwitchUsed: true,
        midSeasonSwitchCount: 0,
        seasonDayZeroIndexed: 75,
        daysUntilRollover: 15
      ) == .allowedMidSeason
    )
  }

  @Test("25-match Cabinet gate blocks high-Elo carpetbagger with fewer than 25 public GE matches")
  func twentyFiveMatchCabinetGate() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("carpetbagger", party: 0, elo: 2_200, publicVotes: 6_000, publicGEMatches: 24),
      member("veteran1", party: 0, elo: 1_500, publicVotes: 2_500, publicGEMatches: 25),
      member("veteran2", party: 0, elo: 1_450, publicVotes: 2_500, publicGEMatches: 30),
    ])
    #expect(!result.usedCabinetFallback)
    #expect(result.presidentMemberKey == "veteran1")
    #expect(result.vicePresidentMemberKey == "veteran2")
  }
}

// MARK: - Scenario 3: Two-Account iPad Alt Farm

@Suite("Scenario 3: Two-account iPad alt farm defense")
struct AltFarmDefenseTests {
  @Test(
    "Pair caps (3 full / 6 hard), favorite-lead taper (+250..+350 -> 0), and 400 + pub/2 parity")
  func altFarmBlocked() {
    // Pair games 1..3 -> 10_000 bps (.full); 4..6 -> 3_333 bps (.reduced); 7+ -> 0 (.salonExhibition).
    let g3 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 2, priorGlobalMatchesPlayerB: 2, priorPairMatchesThisWeek: 2)
    #expect(g3.tier == .full)
    #expect(g3.efficiencyBps == 10_000)
    #expect(g3.remainingFullPairAfter == 0)

    let g4 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 3, priorGlobalMatchesPlayerB: 3, priorPairMatchesThisWeek: 3)
    #expect(g4.tier == .reduced)
    #expect(g4.efficiencyBps == 3_333)

    let g7 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 6, priorGlobalMatchesPlayerB: 6, priorPairMatchesThisWeek: 6)
    #expect(g7.tier == .salonExhibition)
    #expect(g7.efficiencyBps == 0)

    // Favorite-lead taper: +250 full, +300 half (5_000), +350 collapses to 0 (.salonExhibition).
    let at250 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0,
      winnerPriorElo: 1_550, loserPriorElo: 1_300)
    #expect(at250.efficiencyBps == 10_000)
    #expect(at250.tier == .full)

    let at300 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0,
      winnerPriorElo: 1_600, loserPriorElo: 1_300)
    #expect(at300.efficiencyBps == 5_000)
    #expect(at300.tier == .reduced)

    let at350 = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0,
      winnerPriorElo: 1_650, loserPriorElo: 1_300)
    #expect(at350.efficiencyBps == 0)
    #expect(at350.tier == .salonExhibition)

    // Underdog winning against a +400 Elo favorite ALWAYS keeps full base efficiency.
    let underdogWin = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0,
      winnerPriorElo: 1_100, loserPriorElo: 1_500)
    #expect(underdogWin.efficiencyBps == 10_000)
    #expect(underdogWin.tier == .full)

    // Custom friend matches award 0 Campaign / Electoral Votes regardless of series game or rank.
    let friendG3 = PartyElectionCalculator.voteAward(
      kind: .friendMatch,
      winnerPartyId: parties[0],
      loserPartyId: parties[1],
      winnerMultRank: 4,
      loserMultRank: 4,
      seriesGameNumber: 3,
      friendEfficiencyBps: 10_000
    )
    #expect(friendG3.winnerVotesDelta == 0)
    #expect(friendG3.loserVotesDelta == 0)

    // Parity gate caps pure-friend alt farm at 400 votes when publicNetVotes == 0.
    #expect(
      PartyElectionCalculator.effectiveVotes(publicNetVotes: 0, friendNetVotes: 5_000) == 400)
    #expect(
      PartyElectionCalculator.effectiveVotes(publicNetVotes: 1_000, friendNetVotes: 5_000) == 1_900)
  }
}

// MARK: - Scenario 4: 10-Person Discord Collusion Ring

@Suite("Scenario 4: 10-person Discord collusion ring defense")
struct CollusionRingTests {
  @Test("Symmetric max(gA, gB) blocks burner-alt hubbing, parity cuts >95%, 0 Cabinet benefit")
  func collusionRingBlocked() {
    // Hub player has 22 prior global friend matches; fresh burner alt has 0.
    // Symmetric max(22, 0) == 22 -> salonExhibition (0 bps).
    let hubVsBurner = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 22,
      priorGlobalMatchesPlayerB: 0,
      priorPairMatchesThisWeek: 0
    )
    #expect(hubVsBurner.tier == .salonExhibition)
    #expect(hubVsBurner.efficiencyBps == 0)

    // Symmetry in reverse order (burner as A, hub as B).
    let burnerVsHub = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0,
      priorGlobalMatchesPlayerB: 10,
      priorPairMatchesThisWeek: 0
    )
    #expect(burnerVsHub.tier == .reduced)
    #expect(burnerVsHub.efficiencyBps == 3_333)

    // 10-person ring farming 10,000 friend votes each with 0 public votes:
    // effectiveVotes = 400 each -> 96% of farmed votes discarded (>95%).
    let rawFarmed = 10_000
    let eff = PartyElectionCalculator.effectiveVotes(publicNetVotes: 0, friendNetVotes: rawFarmed)
    #expect(eff == 400)
    #expect(eff * 20 < rawFarmed)  // < 5% kept -> > 95% cut

    // Friend votes grant 0 Cabinet score bonus and 0 publicGEMatches tenure.
    #expect(PartyElectionCalculator.cabinetScore(seasonalElo: 1_500, publicNetVotes: 0) == 1_500)
    let ringElection = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "ring_leader", party: 0, elo: 2_000, publicVotes: 0, friendVotes: 10_000,
        publicGEMatches: 0, publicGEWins: 0, crossPartyWins: 0),
      member(
        "honest_voter", party: 0, elo: 1_200, publicVotes: 500, friendVotes: 0,
        publicGEMatches: 5, publicGEWins: 3, crossPartyWins: 3),
    ])
    #expect(ringElection.presidentMemberKey == "honest_voter")
    #expect(ringElection.vicePresidentMemberKey == nil)
  }
}

// MARK: - Scenario 5: 5-Shark Micro-Party Cheese + 0-Win Saboteur Wave

@Suite("Scenario 5: 5-shark micro-party & 0-win saboteur wave")
struct MicroPartyAndSaboteurTests {
  @Test("0-win saboteurs carry 0 voter units & 0 vote floor; 5 sharks shrunk 83.3% in Tier 1")
  func sharksAndSaboteurs() throws {
    // Mature league (N_active >= 1,600 -> K2 == 100): 5 sharks in party 0 vs 230 players in each
    // of the other 7 parties (1,615 total active players).
    let sharks = (0..<5).map { i in
      member(
        "shark_\(i)", party: 0, elo: 1_800, publicVotes: 5_000, publicGEMatches: 40,
        publicGEWins: 30, crossPartyWins: 30)
    }
    var broadLeague: [PartyMemberSnapshot] = []
    for p in 1..<8 {
      for i in 0..<230 {
        broadLeague.append(
          member(
            "p\(p)_m\(i)", party: p, elo: 1_300, publicVotes: 2_000, publicGEMatches: 25,
            publicGEWins: 15, crossPartyWins: 15)
        )
      }
    }

    let baseline = PartyElectionCalculator.evaluateSeason(members: sharks + broadLeague)
    #expect(baseline.k2SlateSize == 100)
    #expect(baseline.k3SlateSize == 10)
    let sharkBaseline = try #require(baseline.standings.first { $0.partyId == parties[0] })
    let broadBaseline = try #require(baseline.standings.first { $0.partyId == parties[1] })

    // Broad party beats 5-shark micro-party overall (5 sharks get 20/(20+100) = 16.7% weight in T1
    // i.e. 83.3% shrinkage toward league mean, and only fill 5 of 100 seats in Tier 2).
    #expect(broadBaseline.totalBps > sharkBaseline.totalBps)
    #expect(sharkBaseline.totalVoterUnits == 20)
    #expect(broadBaseline.totalVoterUnits == 920)
    #expect(broadBaseline.tier2Bps > sharkBaseline.tier2Bps * 5)

    // Inject 200 zero-win saboteurs into party 1 -> 0 voter units, 0 votes -> 0 bps change!
    let saboteurs = (0..<200).map { i in
      let flooredBalance = PartyElectionCalculator.applyPlayerVoteDelta(
        currentBalance: 0, delta: -28)
      return member(
        "saboteur_\(i)", party: 1, elo: 900, publicVotes: flooredBalance,
        publicGEMatches: 10, publicGEWins: 0, crossPartyWins: 0)
    }
    #expect(
      saboteurs.allSatisfy {
        PartyElectionCalculator.voterUnits(crossPartyWins: $0.crossPartyWinsTotal) == 0
      })

    let withSaboteurs = PartyElectionCalculator.evaluateSeason(
      members: sharks + broadLeague + saboteurs)
    let broadAfter = try #require(withSaboteurs.standings.first { $0.partyId == parties[1] })
    #expect(broadAfter.tier1Bps == broadBaseline.tier1Bps)
    #expect(broadAfter.totalBps == broadBaseline.totalBps)
    #expect(broadAfter.totalVoterUnits == broadBaseline.totalVoterUnits)
  }
}

// MARK: - Scenario 6: Dead-Queue 30-DAU Launch Week

@Suite("Scenario 6: 30-DAU launch week, 4-phase matchmaker, Automaton 0 EV, Cabinet fallback")
struct LaunchWeekTests {
  @Test("30 active players yield K2=10, K3=3 and trigger 25->5 Cabinet fallback when < 2 reach 25")
  func launchWeekSlatesAndFallback() {
    var members: [PartyMemberSnapshot] = []
    for i in 0..<30 {
      members.append(
        member(
          "dau_\(i)",
          party: i % 8,
          elo: 1_100 + i * 10,
          publicVotes: 300 + i * 20,
          publicGEMatches: i == 0 ? 25 : 6,
          publicGEWins: 4,
          crossPartyWins: 4
        )
      )
    }

    let result = PartyElectionCalculator.evaluateSeason(members: members)
    #expect(result.activeMemberCount == 30)
    #expect(result.k2SlateSize == 10)
    #expect(result.k3SlateSize == 3)
    #expect(result.usedCabinetFallback)
    #expect(result.presidentMemberKey != nil)
    #expect(result.vicePresidentMemberKey != nil)
    #expect(result.standings.reduce(0) { $0 + $1.totalBps } == 10_000)
  }

  @Test(
    "4-phase cross-party matchmaker: 0..9s hold, 10..21s decay, 22..25s parity, 26+ 1000 rescue")
  func fourPhaseMatchmaker() {
    // Phase 1 (0..9s): same party ineligible even at 0 Elo gap; cross-party tol = 75 + 25*w.
    let p1Same = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 9,
      eloB: 1_200, partyB: parties[0], waitSecB: 0)
    #expect(!p1Same.isEligible)
    #expect(p1Same.matchKind == .partyPrimary)
    #expect(p1Same.tolerance == 300)

    let p1Cross = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 9,
      eloB: 1_500, partyB: parties[1], waitSecB: 0)
    #expect(p1Cross.isEligible)
    #expect(p1Cross.matchKind == .generalElection)
    #expect(p1Cross.score == 300)

    // Phase 2 (10..21s): same-party penalty = (360 * (22 - w)) / 22.
    let p2SameW10 = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 10,
      eloB: 1_350, partyB: parties[0], waitSecB: 5)
    #expect(p2SameW10.samePartyPenalty == (360 * 12) / 22)  // 196
    #expect(p2SameW10.tolerance == 325)  // 75 + 250
    #expect(p2SameW10.score == 150 + 196)  // 346 > 325 -> ineligible
    #expect(!p2SameW10.isEligible)

    let p2CrossW10 = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 10,
      eloB: 1_350, partyB: parties[1], waitSecB: 5)
    #expect(p2CrossW10.samePartyPenalty == 0)
    #expect(p2CrossW10.isEligible)

    // Phase 3 (22..25s): penalty == 0, tol = 75 + 25*w.
    let p3SameW22 = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 22,
      eloB: 1_800, partyB: parties[0], waitSecB: 0)
    #expect(p3SameW22.samePartyPenalty == 0)
    #expect(p3SameW22.tolerance == 625)
    #expect(p3SameW22.isEligible)

    // Phase 4 (26..29s+): 1,000 Elo rescue tolerance.
    let p4Rescue = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_000, partyA: parties[0], waitSecA: 26,
      eloB: 2_000, partyB: parties[1], waitSecB: 0)
    #expect(p4Rescue.tolerance == 1_000)
    #expect(p4Rescue.samePartyPenalty == 0)
    #expect(p4Rescue.isEligible)

    let p4TooFar = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_000, partyA: parties[0], waitSecA: 29,
      eloB: 2_001, partyB: parties[1], waitSecB: 0)
    #expect(!p4TooFar.isEligible)
  }

  @Test("Clockwork Automaton fallback and Party Primary award 0 Party Votes")
  func automatonAndPrimaryZeroVotes() {
    for kind in [MatchElectionKind.computerFallback, .partyPrimary] {
      let award = PartyElectionCalculator.voteAward(
        kind: kind,
        winnerPartyId: parties[0],
        loserPartyId: parties[1],
        winnerMultRank: 8,
        loserMultRank: 1,
        seriesGameNumber: 3
      )
      #expect(
        award
          == PartyVoteAward(
            winnerVotesDelta: 0, loserVotesDelta: 0, multiplierBps: 0, isUnderdogUpset: false))
    }
  }
}

// MARK: - Scenario 7: Hysteresis Oscillation Dampening, Bo3 Cap & Frontrunner Positive EV

@Suite("Scenario 7: 25-bps hysteresis, Bo3 +450 cap, and #1 frontrunner positive EV")
struct HysteresisAndBo3Tests {
  @Test("20 alternating wins within < 25 bps produce 0 mult_rank flips until lead >= 25 bps")
  func hysteresisDampensOscillation() throws {
    // Seed a tight race between party 0 (#1) and party 1 (#2), with 6 other parties trailing.
    var votes0 = 5_000
    var votes1 = 4_950
    let baseline = PartyElectionCalculator.evaluateSeason(members: [
      member("p0", party: 0, publicVotes: votes0, crossPartyWins: 4),
      member("p1", party: 1, publicVotes: votes1, crossPartyWins: 4),
    ])
    var prevMult = Dictionary(
      uniqueKeysWithValues: baseline.standings.map { ($0.partyId, $0.multiplierRank) })
    #expect(prevMult[parties[0]] == 1)
    #expect(prevMult[parties[1]] == 2)

    // 20 alternating micro-swings where party 1 leads display by < 25 bps, then falls back.
    var flips = 0
    for step in 0..<20 {
      if step % 2 == 0 {
        votes1 = votes0 + 20  // small lead, well under 25 bps EV overtake
      } else {
        votes0 = votes1 + 10
      }
      let snap = PartyElectionCalculator.evaluateSeason(
        members: [
          member("p0", party: 0, publicVotes: votes0, crossPartyWins: 4),
          member("p1", party: 1, publicVotes: votes1, crossPartyWins: 4),
        ],
        previousMultiplierRanks: prevMult
      )
      let p0 = try #require(snap.standings.first { $0.partyId == parties[0] })
      let p1 = try #require(snap.standings.first { $0.partyId == parties[1] })
      #expect(abs(p1.totalBps - p0.totalBps) < 25)
      if p1.multiplierRank != prevMult[parties[1]] {
        flips += 1
      }
      prevMult = Dictionary(
        uniqueKeysWithValues: snap.standings.map { ($0.partyId, $0.multiplierRank) })
    }
    #expect(flips == 0)

    // Now give party 1 a decisive >= 25 bps lead -> multiplierRank flips cleanly to #1.
    let decisive = PartyElectionCalculator.evaluateSeason(
      members: [
        member("p0", party: 0, publicVotes: 5_000, crossPartyWins: 4),
        member("p1", party: 1, publicVotes: 5_500, crossPartyWins: 4),
      ],
      previousMultiplierRanks: prevMult
    )
    let p0Final = try #require(decisive.standings.first { $0.partyId == parties[0] })
    let p1Final = try #require(decisive.standings.first { $0.partyId == parties[1] })
    #expect(p1Final.totalBps >= p0Final.totalBps + 25)
    #expect(p1Final.multiplierRank == 1)
    #expect(p0Final.multiplierRank == 2)
  }

  @Test("Bo3 sub-linear 1.0x/1.5x/2.0x capped at +450 and #1 frontrunner maintains +28.5 EV")
  func bo3CapAndFrontrunnerPositiveEV() {
    // #8 beating #1 across G1 (150), G2 (225), G3 (300 raw -> capped to 75 -> 450 total).
    let g1 = PartyElectionCalculator.voteAward(
      kind: .generalElection, winnerPartyId: parties[7], loserPartyId: parties[0],
      winnerMultRank: 8, loserMultRank: 1, seriesGameNumber: 1)
    let g2 = PartyElectionCalculator.voteAward(
      kind: .generalElection, winnerPartyId: parties[7], loserPartyId: parties[0],
      winnerMultRank: 8, loserMultRank: 1, seriesGameNumber: 2)
    let g3 = PartyElectionCalculator.voteAward(
      kind: .generalElection, winnerPartyId: parties[7], loserPartyId: parties[0],
      winnerMultRank: 8, loserMultRank: 1, seriesGameNumber: 3)

    #expect(g1.multiplierBps == 15_000)
    #expect(g1.isUnderdogUpset)
    #expect(g1.winnerVotesDelta == 150)
    #expect(g2.winnerVotesDelta == 225)
    #expect(g3.winnerVotesDelta == 300)
    #expect(g1.loserVotesDelta == -28)
    #expect(g2.loserVotesDelta == -42)
    #expect(g3.loserVotesDelta == -56)

    var cumNet = 0
    cumNet += PartyElectionCalculator.cappedSeriesNetAward(
      rawWinDelta: g1.winnerVotesDelta, priorSeriesNetVotes: cumNet)
    #expect(cumNet == 150)
    cumNet += PartyElectionCalculator.cappedSeriesNetAward(
      rawWinDelta: g2.winnerVotesDelta, priorSeriesNetVotes: cumNet)
    #expect(cumNet == 375)
    let g3Capped = PartyElectionCalculator.cappedSeriesNetAward(
      rawWinDelta: g3.winnerVotesDelta, priorSeriesNetVotes: cumNet)
    #expect(g3Capped == 75)
    cumNet += g3Capped
    #expect(cumNet == 450)

    // #1 beating #8 earns +85 (0.85x), loses -28 when upset -> +57 over 2 games (+28.5 avg).
    let favWin = PartyElectionCalculator.voteAward(
      kind: .generalElection, winnerPartyId: parties[0], loserPartyId: parties[7],
      winnerMultRank: 1, loserMultRank: 8, seriesGameNumber: 1)
    #expect(favWin.multiplierBps == 8_500)
    #expect(!favWin.isUnderdogUpset)
    #expect(favWin.winnerVotesDelta == 85)
    #expect(favWin.loserVotesDelta == 0)
    #expect(favWin.winnerVotesDelta + g1.loserVotesDelta == 57)  // +28.5 per game at 50% win rate
  }
}

// MARK: - Scenario 8: Deletion Invariance, Tie-Breakers, Vowel-Free Codes & Overflow Stress

@Suite("Scenario 8: Deletion invariance, tie-breakers, vowel-free codes, and overflow safety")
struct DeletionTieBreakAndHardeningTests {
  @Test("Folding #1 star into PartyAnonRollup keeps Tier 1 EV unchanged (0 bps) & promotes #2/#3")
  func midSeasonDeletionInvariance() throws {
    var members: [PartyMemberSnapshot] = []
    for i in 1...12 {
      members.append(
        member(
          "star_\(i)",
          party: 0,
          elo: 2_000 - i * 20,
          publicVotes: 1_500 - i * 50,
          publicGEMatches: 30,
          publicGEWins: 20,
          crossPartyWins: 20
        )
      )
    }
    for i in 1...12 {
      members.append(
        member(
          "rival_\(i)",
          party: 1,
          elo: 1_500 - i * 10,
          publicVotes: 900 - i * 30,
          publicGEMatches: 30,
          publicGEWins: 15,
          crossPartyWins: 15
        )
      )
    }

    let before = PartyElectionCalculator.evaluateSeason(members: members)
    #expect(before.presidentMemberKey == "star_1")
    #expect(before.vicePresidentMemberKey == "star_2")
    let p0Before = try #require(before.standings.first { $0.partyId == parties[0] })

    // Delete star_1 and fold effectiveVotes + voterUnits into PartyAnonRollup.
    let deleted = members[0]
    let foldedVotes = Int64(
      PartyElectionCalculator.effectiveVotes(
        publicNetVotes: deleted.publicNetVotes, friendNetVotes: deleted.friendNetVotes))
    let foldedUnits = Int64(
      PartyElectionCalculator.voterUnits(crossPartyWins: deleted.crossPartyWinsTotal))
    let remaining = Array(members.dropFirst())
    let rollup = PartyAnonRollup(
      partyId: parties[0], anonVotesTotal: foldedVotes, anonVoterUnits: foldedUnits)

    let after = PartyElectionCalculator.evaluateSeason(
      members: remaining, anonRollups: [rollup])
    let p0After = try #require(after.standings.first { $0.partyId == parties[0] })

    // Tier 1 EV is 100% invariant (0 bps drift)!
    #expect(p0After.tier1Bps == p0Before.tier1Bps)
    #expect(p0After.rawPartyVotes == p0Before.rawPartyVotes)
    #expect(p0After.totalVoterUnits == p0Before.totalVoterUnits)
    // Cabinet promotes #2 and #3 cleanly.
    #expect(after.presidentMemberKey == "star_2")
    #expect(after.vicePresidentMemberKey == "star_3")
  }

  @Test("Deterministic total-ordered Cabinet tie-breakers across all 6 keys")
  func cabinetTotalOrderedTieBreakers() {
    // 1. Same cabinetScore (1_500 + 200 vs 1_550 + 150 -> both 1_700), higher seasonalElo wins.
    let byElo = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "high_votes", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 100),
      member(
        "high_elo", party: 0, elo: 1_550, publicVotes: 3_750, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 200),
    ])
    #expect(byElo.presidentMemberKey == "high_elo")

    // 2. Same cabinetScore & elo (both capped at +200 bonus), higher publicNetVotes wins.
    let byVotes = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "v1", party: 0, elo: 1_500, publicVotes: 5_500, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 100),
      member(
        "v2", party: 0, elo: 1_500, publicVotes: 6_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 200),
    ])
    #expect(byVotes.presidentMemberKey == "v2")

    // 3. Same score, elo, votes -> higher publicGEWins wins.
    let byWins = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "w1", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 18, firstGE25: 100),
      member(
        "w2", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 21, firstGE25: 200),
    ])
    #expect(byWins.presidentMemberKey == "w2")

    // 4. Same score, elo, votes, wins -> earlier firstGE25MatchEpochSec (nil last) wins.
    let byTimestamp = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "late", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 500),
      member(
        "none", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: nil),
      member(
        "early", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 250),
    ])
    #expect(byTimestamp.presidentMemberKey == "early")
    #expect(byTimestamp.vicePresidentMemberKey == "late")

    // 5. All equal -> memberKey ASC.
    let byKey = PartyElectionCalculator.evaluateSeason(members: [
      member(
        "z_user", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 250),
      member(
        "a_user", party: 0, elo: 1_500, publicVotes: 5_000, publicGEMatches: 30,
        publicGEWins: 20, firstGE25: 250),
    ])
    #expect(byKey.presidentMemberKey == "a_user")
    #expect(byKey.vicePresidentMemberKey == "z_user")
  }

  @Test(
    "27-char vowel-free FriendInviteCode rejects vowels (A,E,I,O,U,Y) and lookalikes (0,1,I,L,O)")
  func vowelFreeInviteCodes() throws {
    #expect(FriendInviteCode.alphabet.count == 27)
    #expect(Set(FriendInviteCode.alphabet).count == 27)
    #expect(Set(FriendInviteCode.alphabet).isDisjoint(with: "AEIOUY01IL"))

    #expect(FriendInviteCode(normalizing: " bcd-f gh\n")?.value == "BCDFGH")
    #expect(FriendInviteCode(normalizing: "xz2349")?.value == "XZ2349")

    let invalid = [
      "ABCDFG", "EBCDFG", "IBCDFG", "OBCDFG", "UBCDFG", "YBCDFG",
      "0BCDFG", "1BCDFG", "LBCDFG", "BCDFG", "BCDFGHJ", "", "BCDFG_", "BCDF\u{212A}G",
    ]
    for raw in invalid {
      #expect(FriendInviteCode(normalizing: raw) == nil)
    }

    var rngA = SeededGenerator(state: 7_919)
    var rngB = SeededGenerator(state: 7_919)
    var seen: Set<String> = []
    for _ in 0..<200 {
      let code = FriendInviteCode.generate(using: &rngA)
      #expect(code == FriendInviteCode.generate(using: &rngB))
      #expect(FriendInviteCode(normalizing: code.value) == code)
      seen.insert(code.value)
    }
    #expect(seen.count > 190)

    let valid = try #require(FriendInviteCode(normalizing: "BCDFGH"))
    let encoded = try JSONEncoder().encode(valid)
    #expect(try JSONDecoder().decode(FriendInviteCode.self, from: encoded) == valid)
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(FriendInviteCode.self, from: Data(#"{"value":"AEIOUY"}"#.utf8))
    }
  }

  @Test("Overflow stress near Int64.max / 10_000, deduplication, and Codable round-trips")
  func overflowStressAndCodable() throws {
    let hugeVotes = Int64.max / 10_000
    let huge = PartyElectionCalculator.evaluateSeason(
      members: [
        member("dup", party: 0, elo: 1_900, publicVotes: 1_000_000_000, crossPartyWins: 4),
        member("dup", party: 0, elo: 1_850, publicVotes: 500_000_000, crossPartyWins: 4),
        member("second", party: 0, elo: 1_600, publicVotes: 300_000_000, crossPartyWins: 4),
      ],
      anonRollups: [
        PartyAnonRollup(partyId: parties[0], anonVotesTotal: hugeVotes, anonVoterUnits: 4),
        PartyAnonRollup(partyId: parties[1], anonVotesTotal: hugeVotes / 2, anonVoterUnits: 4),
      ]
    )
    #expect(huge.standings.reduce(0) { $0 + $1.totalBps } == 10_000)
    #expect(huge.winningPartyId == parties[0])
    #expect(huge.presidentMemberKey == "dup")
    #expect(huge.vicePresidentMemberKey == "second")

    // applyEfficiency overflow and minimum-magnitude guarantees.
    #expect(FriendMatchPolicy.applyEfficiency(delta: Int.max, efficiencyBps: 3_333) > 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: Int.min, efficiencyBps: 3_333) < 0)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 1, efficiencyBps: 3_333) == 1)
    #expect(FriendMatchPolicy.applyEfficiency(delta: -1, efficiencyBps: 3_333) == -1)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 100, efficiencyBps: 3_333) == 33)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 100, efficiencyBps: 0) == 0)

    // Codable round-trips for all public election & friend types.
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    #expect(
      try decoder.decode(
        PartyElectionConfig.self, from: encoder.encode(PartyElectionConfig.v1)
      ) == .v1
    )
    #expect(
      try decoder.decode(
        FriendMatchConfig.self, from: encoder.encode(FriendMatchConfig.v1)
      ) == .v1
    )
    #expect(
      try decoder.decode(SeasonElectionResult.self, from: encoder.encode(huge)) == huge
    )
    let pairEval = CrossPartyMatchmaker.evaluatePair(
      eloA: 1_200, partyA: parties[0], waitSecA: 12,
      eloB: 1_250, partyB: parties[1], waitSecB: 4)
    #expect(
      try decoder.decode(MatchPairEvaluation.self, from: encoder.encode(pairEval)) == pairEval
    )
    let friendEval = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 5, priorGlobalMatchesPlayerB: 11, priorPairMatchesThisWeek: 2,
      winnerPriorElo: 1_500, loserPriorElo: 1_220)
    #expect(
      try decoder.decode(
        FriendMatchEfficiencyResult.self, from: encoder.encode(friendEval)
      ) == friendEval
    )
  }
}

// MARK: - Audit hardening

private func award(
  winner: Int,
  loser: Int,
  game: Int = 1,
  kind: MatchElectionKind = .generalElection,
  friendBps: Int = 10_000,
  config: PartyElectionConfig = .v1
) -> PartyVoteAward {
  PartyElectionCalculator.voteAward(
    kind: kind, winnerPartyId: parties[0], loserPartyId: parties[1], winnerMultRank: winner,
    loserMultRank: loser, seriesGameNumber: game, friendEfficiencyBps: friendBps, config: config)
}

private func pair(
  gap: Int, waitA: Int, waitB: Int = 0, sameParty: Bool = false
) -> MatchPairEvaluation {
  CrossPartyMatchmaker.evaluatePair(
    eloA: 1_000, partyA: parties[0], waitSecA: waitA,
    eloB: 1_000 + gap, partyB: parties[sameParty ? 0 : 1], waitSecB: waitB)
}

private func friend(
  global: Int = 0, pairGames: Int = 0, lead: Int = 0
) -> FriendMatchEfficiencyResult {
  FriendMatchPolicy.evaluate(
    priorGlobalMatchesPlayerA: global, priorGlobalMatchesPlayerB: 0,
    priorPairMatchesThisWeek: pairGames, winnerPriorElo: 1_300 + lead, loserPriorElo: 1_300)
}

@Suite("Audit hardening: switches, awards, and Cabinet")
struct HardenedElectionTests {
  @Test("Filing freeze also blocks the grace switch")
  func graceSwitchRespectsFreeze() {
    func decide(daysLeft: Int) -> PartySwitchDecision {
      PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: parties[0], targetPartyId: parties[1],
        currentFrontrunnerPartyId: parties[1], seasonalHumanMatches: 0, graceSwitchUsed: false,
        midSeasonSwitchCount: 0, seasonDayZeroIndexed: 89 - daysLeft, daysUntilRollover: daysLeft)
    }
    #expect(decide(daysLeft: 14) == .deniedFilingFreeze)
    #expect(decide(daysLeft: 0) == .deniedFilingFreeze)
    #expect(decide(daysLeft: 15) == .allowedGrace)
  }

  @Test("Series awards truncate once, and mid-rank steps and scrutiny losses scale by rank")
  func midRankAwards() {
    #expect(award(winner: 5, loser: 4).multiplierBps == 10_750)
    #expect(award(winner: 5, loser: 4, game: 1).winnerVotesDelta == 107)
    #expect(award(winner: 5, loser: 4, game: 2).winnerVotesDelta == 161)
    #expect(award(winner: 5, loser: 4, game: 3).winnerVotesDelta == 215)
    #expect(award(winner: 3, loser: 5).multiplierBps == 9_500)
    #expect(award(winner: 3, loser: 5).winnerVotesDelta == 95)
    #expect(award(winner: 1, loser: 3).loserVotesDelta == -12)
    #expect(award(winner: 3, loser: 5).loserVotesDelta == -7)
  }

  @Test("Custom friend matches always award 0 Campaign Votes even with high efficiency")
  func friendAwardZeroCampaignVotes() {
    let full = award(winner: 8, loser: 1, kind: .friendMatch)
    let amplified = award(winner: 8, loser: 1, kind: .friendMatch, friendBps: 20_000)
    #expect(amplified == full)
    #expect(amplified.winnerVotesDelta == 0)
    #expect(amplified.loserVotesDelta == 0)
    #expect(award(winner: 8, loser: 1, kind: .friendMatch, friendBps: -1).winnerVotesDelta == 0)
  }

  @Test("Cabinet vote bonus beats a higher Elo")
  func voteBonusBeatsElo() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("elo_only", elo: 1_520, publicVotes: 0),
      member("popular", elo: 1_450, publicVotes: 5_000),
    ])
    #expect(result.presidentMemberKey == "popular")
    #expect(result.vicePresidentMemberKey == "elo_only")
  }

  @Test("Earlier 25th match beats a smaller memberKey, and a missing time ranks last")
  func timestampBeatsKey() {
    let result = PartyElectionCalculator.evaluateSeason(members: [
      member("0_none", firstGE25: nil),
      member("a_late", firstGE25: 200),
      member("z_early", firstGE25: 100),
    ])
    #expect(result.presidentMemberKey == "z_early")
    #expect(result.vicePresidentMemberKey == "a_late")
  }

  @Test("A lone 25-match veteran stays President and the fallback fills only the Vice President")
  func loneVeteranKeepsPresidency() {
    let mixed = PartyElectionCalculator.evaluateSeason(members: [
      member("newcomer", elo: 2_200, publicGEMatches: 5),
      member("veteran", elo: 1_500, publicGEMatches: 25),
    ])
    #expect(mixed.presidentMemberKey == "veteran")
    #expect(mixed.vicePresidentMemberKey == "newcomer")
    #expect(mixed.usedCabinetFallback)

    let alone = PartyElectionCalculator.evaluateSeason(members: [
      member("veteran", publicGEMatches: 25)
    ])
    #expect(alone.presidentMemberKey == "veteran")
    #expect(alone.vicePresidentMemberKey == nil)
    #expect(!alone.usedCabinetFallback)

    let nobody = PartyElectionCalculator.evaluateSeason(members: [
      member("rookie", publicGEMatches: 4)
    ])
    #expect(nobody.presidentMemberKey == nil)
    #expect(!nobody.usedCabinetFallback)
  }

  @Test("Duplicate memberKey rows resolve the same way in either order")
  func dedupIgnoresInputOrder() {
    let base = member("dup", publicGEMatches: 5, publicGEWins: 3, crossPartyWins: 1, firstGE25: nil)
    let variants = [
      member("dup", publicGEMatches: 30, publicGEWins: 3, crossPartyWins: 1, firstGE25: nil),
      member("dup", publicGEMatches: 5, publicGEWins: 3, crossPartyWins: 4, firstGE25: nil),
      member("dup", publicGEMatches: 5, publicGEWins: 3, crossPartyWins: 1, firstGE25: 100),
    ]
    let rival = member("a_rival", publicGEMatches: 5, publicGEWins: 3, firstGE25: 200)
    for variant in variants {
      let forward = PartyElectionCalculator.evaluateSeason(members: [base, variant, rival])
      let backward = PartyElectionCalculator.evaluateSeason(members: [variant, base, rival])
      #expect(forward == backward)
    }
  }
}

@Suite("Audit hardening: apportionment, hysteresis, and matchmaker")
struct HardenedStandingsTests {
  @Test("Hysteresis holds at a 24-bps lead and flips at 25 bps")
  func hysteresisBoundary() throws {
    let previous = Dictionary(
      uniqueKeysWithValues: parties.enumerated().map { ($1, $0 + 1) })
    for (votes, lead, rank) in [(6_065, 24, 2), (6_067, 25, 1)] {
      let result = PartyElectionCalculator.evaluateSeason(
        members: [
          member("p0", party: 0, publicVotes: 6_000, crossPartyWins: 4),
          member("p1", party: 1, publicVotes: votes, crossPartyWins: 4),
        ],
        previousMultiplierRanks: previous)
      let incumbent = try #require(result.standings.first { $0.partyId == parties[0] })
      let challenger = try #require(result.standings.first { $0.partyId == parties[1] })
      #expect(challenger.totalBps - incumbent.totalBps == lead)
      #expect(challenger.multiplierRank == rank)
    }
  }

  @Test("Equal Hamilton remainders go to more cross-party wins, then partyId")
  func remainderTieBreak() {
    let config = PartyElectionConfig(tier1TurnoutBps: 3_601)
    func extraSeat(_ rollups: [PartyAnonRollup]) -> [String] {
      PartyElectionCalculator.evaluateSeason(members: [], anonRollups: rollups, config: config)
        .standings.filter { $0.tier1Bps == 451 }.map(\.partyId)
    }
    let last = parties[7]
    #expect(extraSeat([]) == [parties.sorted()[0]])
    let rollup = PartyAnonRollup(
      partyId: last, anonVotesTotal: 0, anonVoterUnits: 0, anonCrossPartyWins: 3)
    #expect(extraSeat([rollup]) == [last])
  }

  @Test("Slate sizes grow with the active league", arguments: [(400, 25, 3), (600, 37, 5)])
  func intermediateSlates(active: Int, k2: Int, k3: Int) {
    let members = (0..<active).map { member("m\($0)", party: $0 % 8) }
    let result = PartyElectionCalculator.evaluateSeason(members: members)
    #expect(result.k2SlateSize == k2)
    #expect(result.k3SlateSize == k3)
  }

  @Test("Tier priors shrink small parties by the exact v1.0 amounts")
  func tierPriors() throws {
    let members = [
      member("voter", party: 0, publicVotes: 1_000, crossPartyWins: 4),
      member("silent", party: 1, publicVotes: 0, crossPartyWins: 4),
    ]
    func standing(_ config: PartyElectionConfig, party: Int) throws -> PartyElectionStanding {
      let result = PartyElectionCalculator.evaluateSeason(members: members, config: config)
      return try #require(result.standings.first { $0.partyId == parties[party] })
    }
    let voter = try standing(.v1, party: 0)
    #expect(voter.tier1Bps == 467)
    #expect(voter.tier2Bps == 889)
    #expect(voter.tier3Bps == 917)
    #expect(try standing(.v1, party: 1).tier1Bps == 433)
    #expect(try standing(PartyElectionConfig(tier1PriorUnits: 0), party: 0).tier1Bps == 3_600)
  }

  @Test("Matchmaker rejects wide Elo gaps and uses the longer wait from either side")
  func matchmakerRejectionAndSymmetry() {
    #expect(pair(gap: 300, waitA: 9).isEligible)
    #expect(!pair(gap: 301, waitA: 9).isEligible)
    #expect(pair(gap: 625, waitA: 22).isEligible)
    #expect(!pair(gap: 626, waitA: 22).isEligible)
    #expect(pair(gap: 100, waitA: 0, waitB: 22) == pair(gap: 100, waitA: 22, waitB: 0))
    #expect(pair(gap: 100, waitA: 0, waitB: 22).tolerance == 625)
  }

  @Test("Matchmaker phase boundaries at 21, 22, 25, and 26 seconds")
  func matchmakerBoundaries() {
    #expect(pair(gap: 0, waitA: 21, sameParty: true).samePartyPenalty == 16)
    #expect(pair(gap: 0, waitA: 22, sameParty: true).samePartyPenalty == 0)
    #expect(pair(gap: 701, waitA: 25).tolerance == 700)
    #expect(!pair(gap: 701, waitA: 25).isEligible)
    #expect(pair(gap: 701, waitA: 26).tolerance == 1_000)
    #expect(pair(gap: 701, waitA: 26).isEligible)
  }
}

@Suite("Audit hardening: friend policy and overflow")
struct HardenedFriendAndOverflowTests {
  @Test("Global cap boundaries and a tapered reduced match")
  func friendBoundaries() {
    #expect(friend(global: 9).efficiencyBps == 10_000)
    #expect(friend(global: 10).efficiencyBps == 3_333)
    #expect(friend(global: 21).efficiencyBps == 3_333)
    #expect(friend(global: 22).efficiencyBps == 0)
    #expect(friend(global: 10, lead: 300).efficiencyBps == 1_666)
    #expect(FriendMatchPolicy.applyEfficiency(delta: 100, efficiencyBps: 20_000) == 100)
    #expect(FriendMatchPolicy.applyEfficiency(delta: -100, efficiencyBps: 20_000) == -100)
  }

  @Test("An exhibition does not use up a full-stakes slot")
  func exhibitionKeepsSlots() {
    let tapered = friend(global: 4, pairGames: 1, lead: 350)
    #expect(tapered.tier == .salonExhibition)
    #expect(tapered.remainingFullGlobalAfter == 6)
    #expect(tapered.remainingFullPairAfter == 2)
    let rated = friend(global: 4, pairGames: 1)
    #expect(rated.remainingFullGlobalAfter == 5)
    #expect(rated.remainingFullPairAfter == 1)
  }

  @Test(
    "Five-game standings need 3 public matches and count at most 2 friend matches",
    arguments: [(2, 3, false), (3, 1, false), (3, 2, true), (5, 0, true), (Int.max, 2, true)])
  func fiveGameStandings(publicMatches: Int, friendMatches: Int, qualified: Bool) {
    #expect(
      FriendMatchPolicy.isQualifiedForFiveGameStandings(
        publicHumanMatches: publicMatches, ratedFriendMatches: friendMatches) == qualified)
  }

  @Test("The friend-match cap still binds when the public minimum is lowered")
  func friendCapBinds() {
    let noMinimum = FriendMatchConfig(minPublicMatchesForFiveGameStandings: 0)
    #expect(
      !FriendMatchPolicy.isQualifiedForFiveGameStandings(
        publicHumanMatches: 2, ratedFriendMatches: 9, config: noMinimum))
    #expect(
      FriendMatchPolicy.isQualifiedForFiveGameStandings(
        publicHumanMatches: 3, ratedFriendMatches: 9, config: noMinimum))
  }

  @Test("Extreme Elo gaps and taper limits never trap")
  func extremeElo() {
    for (a, b) in [(Int.max, -1), (-1, Int.max), (0, Int.min), (Int.min, Int.max)] {
      let result = CrossPartyMatchmaker.evaluatePair(
        eloA: a, partyA: parties[0], waitSecA: 0, eloB: b, partyB: parties[1], waitSecB: 0)
      #expect(result.score == Int.max)
      #expect(!result.isEligible)
    }
    func efficiency(winner: Int, loser: Int, config: FriendMatchConfig = .v1) -> Int {
      FriendMatchPolicy.evaluate(
        priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0,
        winnerPriorElo: winner, loserPriorElo: loser, config: config
      ).efficiencyBps
    }
    #expect(efficiency(winner: .max, loser: -1) == 0)
    #expect(efficiency(winner: .min, loser: 1) == 10_000)
    let widest = FriendMatchConfig(favoriteLeadTaperStartElo: .min, favoriteLeadTaperZeroElo: .max)
    #expect(efficiency(winner: 0, loser: 0, config: widest) == 4_999)
  }

  @Test("Extreme vote config saturates instead of trapping")
  func extremeVoteConfig() {
    let config = PartyElectionConfig(
      baseCrossPartyWinVotes: .max, underdogStepBps: .max, underdogMaxBps: .max,
      frontrunnerBaseLossMax: .max, upsetExtraLossMax: .max, seriesVoteBpsG3: .max)
    let result = award(winner: 8, loser: 1, game: 3, config: config)
    #expect(result.winnerVotesDelta == Int.max)
    #expect(result.loserVotesDelta == -Int.max)
  }
}
