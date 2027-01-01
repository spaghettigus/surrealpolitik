import Foundation
import GameCore
import GameWire
import Testing

@Suite("Track 4 Party Election & Friend Challenge Wire")
struct Track4ElectionAndFriendWireTests {
  private static let matchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
  private static let userId = UUID(uuidString: "22222222-3333-4444-5555-666666666666")!
  /// 2026-04-01T00:00:00Z, plus a fraction that must be truncated away.
  private static let date = Date(timeIntervalSince1970: 1_775_001_600.9)
  private static let dateText = "2026-04-01T00:00:00Z"

  private static func encode<T: Encodable>(_ value: T) throws -> String {
    let data = try WireJSON.makeEncoder(sortedKeys: true).encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decode<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try WireJSON.makeDecoder().decode(type, from: Data(json.utf8))
  }

  private static func expectGolden<T: Codable & Equatable>(_ value: T, _ json: String) throws {
    #expect(try encode(value) == json)
    #expect(try decode(json, as: T.self) == value)
  }

  private static func expectRawValues<T: Codable & Equatable>(
    _ known: [(T, String)], unknown: T
  ) throws {
    for (value, raw) in known {
      try expectGolden([value], "[\"\(raw)\"]")
    }
    try expectGolden([unknown], #"["from_the_future"]"#)
  }

  @Test("Every new enum has exact raw values and preserves an unknown one")
  func enumRawValues() throws {
    try Self.expectRawValues(
      [
        (WireMatchElectionContext.generalElection, "general_election"),
        (.partyPrimary, "party_primary"), (.friendMatch, "friend_match"),
        (.friendSalonExhibition, "friend_salon_exhibition"),
        (.computerFallback, "computer_fallback"),
      ], unknown: .unknown("from_the_future"))
    try Self.expectRawValues(
      [
        (WireFriendEfficiencyTier.full, "full"), (.reduced, "reduced"),
        (.salonExhibition, "salon_exhibition"),
      ], unknown: .unknown("from_the_future"))
    try Self.expectRawValues(
      [
        (WireFriendChallengeStatus.open, "open"), (.accepted, "accepted"),
        (.cancelled, "cancelled"), (.expired, "expired"),
      ], unknown: .unknown("from_the_future"))
    try Self.expectRawValues(
      [(WireCabinetRole.president, "president"), (.vicePresident, "vice_president")],
      unknown: .unknown("from_the_future"))
    try Self.expectRawValues(
      [
        (WirePartySwitchDenialReason.sameParty, "same_party"),
        (.frontrunnerEmbargo, "frontrunner_embargo"), (.filingFreeze, "filing_freeze"),
        (.alreadyUsedMidSeasonSwitch, "already_used_mid_season_switch"),
        (.invalidParty, "invalid_party"),
      ], unknown: .unknown("from_the_future"))
    try Self.expectRawValues(
      [
        (HTTPErrorCode.challengeNotFound, "challengeNotFound"),
        (.challengeExpired, "challengeExpired"),
        (.cannotChallengeSelf, "cannotChallengeSelf"),
        (.partySwitchDenied, "partySwitchDenied"),
        (.filingFreezeActive, "filingFreezeActive"),
        (.frontrunnerEmbargo, "frontrunnerEmbargo"),
      ], unknown: .unknown("from_the_future"))
  }

  @Test("Election banner and result golden fixtures, omitting every nil")
  func bannerAndResult() throws {
    try Self.expectGolden(
      WireMatchElectionBanner(
        context: .generalElection, yourPartyRank: 6, opponentPartyRank: 2, winPartyVotes: 130,
        lossPartyVotes: -3, yourCaucusRank: 4, opponentCaucusRank: 9, friendEfficiencyBps: 3_333,
        friendEfficiencyTier: .reduced, seriesVoteMultBps: 15_000),
      #"{"context":"general_election","friendEfficiencyBps":3333,"friendEfficiencyTier":"reduced","lossPartyVotes":-3,"opponentCaucusRank":9,"opponentPartyRank":2,"seriesVoteMultBps":15000,"winPartyVotes":130,"yourCaucusRank":4,"yourPartyRank":6}"#
    )
    try Self.expectGolden(
      WireMatchElectionBanner(context: .partyPrimary, winPartyVotes: 0, lossPartyVotes: 0),
      #"{"context":"party_primary","lossPartyVotes":0,"winPartyVotes":0}"#
    )
    try Self.expectGolden(
      WireMatchElectionResult(
        context: .friendMatch, yourPartyVotesDelta: 33, yourPartyVotesTotal: 533,
        yourEffectiveVotes: 500, partyDisplayRankAfter: 3, friendEfficiencyBps: 3_333),
      #"{"context":"friend_match","friendEfficiencyBps":3333,"partyDisplayRankAfter":3,"yourEffectiveVotes":500,"yourPartyVotesDelta":33,"yourPartyVotesTotal":533}"#
    )
  }

  @Test("WireMatchSetup and MatchFinished omit the new keys when nil and carry them when set")
  func additiveSocketPayloads() throws {
    let finishedJSON =
      #"{"opponentTotalHalfPoints":8,"outcome":"youWon","reason":"completed","yourTotalHalfPoints":12}"#
    let finished = MatchFinished(
      outcome: .youWon, reason: .completed, forfeitedBy: nil, yourTotalHalfPoints: 12,
      opponentTotalHalfPoints: 8)
    try Self.expectGolden(finished, finishedJSON)

    let result = WireMatchElectionResult(
      context: .generalElection, yourPartyVotesDelta: 100, yourPartyVotesTotal: 100,
      yourEffectiveVotes: 100)
    let withResult = MatchFinished(
      outcome: .youWon, reason: .completed, forfeitedBy: nil, yourTotalHalfPoints: 12,
      opponentTotalHalfPoints: 8, electionResult: result)
    #expect(
      try Self.encode(withResult).contains(#""electionResult":{"context":"general_election""#))
    #expect(try Self.decode(try Self.encode(withResult), as: MatchFinished.self) == withResult)

    let plain = Self.setup(banner: nil)
    let plainJSON = try Self.encode(plain)
    #expect(!plainJSON.contains("electionBanner"))
    #expect(try Self.decode(plainJSON, as: WireMatchSetup.self) == plain)

    let bannered = Self.setup(
      banner: WireMatchElectionBanner(
        context: .partyPrimary, winPartyVotes: 0, lossPartyVotes: 0))
    let banneredJSON = try Self.encode(bannered)
    #expect(banneredJSON.contains(#""electionBanner":{"context":"party_primary""#))
    #expect(try Self.decode(banneredJSON, as: WireMatchSetup.self) == bannered)
  }

  private static func setup(banner: WireMatchElectionBanner?) -> WireMatchSetup {
    var rng = SystemRandomNumberGenerator()
    return WireMatchSetup(
      rules: WireRules(from: RuleSet()),
      schedule: TopicSchedule.make(using: &rng),
      yourLook: .vultureSenator,
      opponentLook: .boarMagnate,
      yourBases: [.landAndIndustry: .radical],
      opponentBases: [.landAndIndustry: .liberal],
      electionBanner: banner)
  }

  @Test("Hall of Fame stays byte-identical without Cabinet fields and carries them when set")
  func hallOfFame() throws {
    try Self.expectGolden(
      HallOfFameResponse(
        seasonId: "2026-Q1", status: .final, availableSeasons: [],
        entries: [HallOfFameEntry(rank: 1, displayName: "Ada", isFormerCandidate: false)]),
      #"{"availableSeasons":[],"entries":[{"displayName":"Ada","isFormerCandidate":false,"rank":1}],"seasonId":"2026-Q1","status":"final"}"#
    )
    try Self.expectGolden(
      HallOfFameResponse(
        seasonId: "2026-Q1", status: .final, availableSeasons: [],
        entries: [
          HallOfFameEntry(
            rank: 1, displayName: "Ada", isFormerCandidate: false, cabinetRole: .president,
            cabinetScore: 1_500)
        ],
        winningPartyId: "horned_up"),
      #"{"availableSeasons":[],"entries":[{"cabinetRole":"president","cabinetScore":1500,"displayName":"Ada","isFormerCandidate":false,"rank":1}],"seasonId":"2026-Q1","status":"final","winningPartyId":"horned_up"}"#
    )
  }

  @Test("Standings response golden fixture truncates dates to whole seconds")
  func standings() throws {
    let response = ElectionStandingsResponse(
      seasonId: "2026-Q1", seasonEndsAt: Self.date, k2SlateSize: 10, k3SlateSize: 3,
      totalActiveVoters: 42, computedAt: Self.date,
      standings: [
        WirePartyElectionStanding(
          partyId: "horned_up", displayRank: 1, multiplierRank: 2, activeMembers: 12,
          effectiveVotes: 900, tier1Bps: 450, tier2Bps: 500, tier3Bps: 300, totalBps: 1_250,
          meetsPrivacyThreshold: true,
          cabinetLeaders: [
            WireCabinetLeader(
              role: .vicePresident, userId: Self.userId, username: "Ada", cabinetScore: 1_420,
              seasonalElo: 1_400, publicNetVotes: 500, publicGEMatches: 26)
          ])
      ],
      yourPublicNetVotes: 10, yourFriendNetVotes: 5, yourEffectiveVotes: 15,
      yourPublicGEMatches: 2,
      partySwitchStatus: WirePartySwitchStatus(
        canSwitch: false, denialReason: .filingFreeze, graceSwitchUsed: true,
        midSeasonSwitchCount: 1, filingFreezeActive: true, daysUntilRollover: 9))
    let d = Self.dateText
    let u = Self.userId.uuidString
    let json =
      #"{"computedAt":"\#(d)","k2SlateSize":10,"k3SlateSize":3,"partySwitchStatus":{"canSwitch":false,"daysUntilRollover":9,"denialReason":"filing_freeze","filingFreezeActive":true,"graceSwitchUsed":true,"midSeasonSwitchCount":1},"seasonEndsAt":"\#(d)","seasonId":"2026-Q1","standings":[{"activeMembers":12,"cabinetLeaders":[{"cabinetScore":1420,"publicGEMatches":26,"publicNetVotes":500,"role":"vice_president","seasonalElo":1400,"userId":"\#(u)","username":"Ada"}],"displayRank":1,"effectiveVotes":900,"meetsPrivacyThreshold":true,"multiplierRank":2,"partyId":"horned_up","tier1Bps":450,"tier2Bps":500,"tier3Bps":300,"totalBps":1250}],"totalActiveVoters":42,"yourEffectiveVotes":15,"yourFriendNetVotes":5,"yourPublicGEMatches":2,"yourPublicNetVotes":10}"#
    #expect(response.seasonEndsAt == Date(timeIntervalSince1970: 1_775_001_600))
    try Self.expectGolden(response, json)

    // Additive Party HQ seasonal lore metrics pinned via golden JSON key names and omitted when nil
    let enriched = ElectionStandingsResponse(
      seasonId: "2026-Q1", seasonEndsAt: Self.date, k2SlateSize: 10, k3SlateSize: 3,
      totalActiveVoters: 42, computedAt: Self.date, standings: response.standings,
      yourPartyId: "horned_up", yourPublicNetVotes: 10, yourFriendNetVotes: 5,
      yourEffectiveVotes: 15, yourPublicGEMatches: 2,
      yourBestArena: .monetarySurrealism, yourWorstArena: .publicSpectacle,
      yourSeasonUpsets: 4, yourLoyaltyRateBps: 7_250,
      partySwitchStatus: response.partySwitchStatus)
    let enrichedJSON =
      #"{"computedAt":"\#(d)","k2SlateSize":10,"k3SlateSize":3,"partySwitchStatus":{"canSwitch":false,"daysUntilRollover":9,"denialReason":"filing_freeze","filingFreezeActive":true,"graceSwitchUsed":true,"midSeasonSwitchCount":1},"seasonEndsAt":"\#(d)","seasonId":"2026-Q1","standings":[{"activeMembers":12,"cabinetLeaders":[{"cabinetScore":1420,"publicGEMatches":26,"publicNetVotes":500,"role":"vice_president","seasonalElo":1400,"userId":"\#(u)","username":"Ada"}],"displayRank":1,"effectiveVotes":900,"meetsPrivacyThreshold":true,"multiplierRank":2,"partyId":"horned_up","tier1Bps":450,"tier2Bps":500,"tier3Bps":300,"totalBps":1250}],"totalActiveVoters":42,"yourBestArena":"monetarySurrealism","yourEffectiveVotes":15,"yourFriendNetVotes":5,"yourLoyaltyRateBps":7250,"yourPartyId":"horned_up","yourPublicGEMatches":2,"yourPublicNetVotes":10,"yourSeasonUpsets":4,"yourWorstArena":"publicSpectacle"}"#
    try Self.expectGolden(enriched, enrichedJSON)
  }

  @Test("Party switch and friend challenge golden fixtures")
  func switchAndChallenge() throws {
    let d = Self.dateText
    let m = Self.matchId.uuidString
    let look = try Self.encode(CandidateLook.vultureSenator)

    try Self.expectGolden(
      SwitchPartyRequest(partyId: "horned_up", bases: [.landAndIndustry: .radical]),
      #"{"bases":{"landAndIndustry":0},"partyId":"horned_up"}"#)
    try Self.expectGolden(
      SwitchPartyResponse(
        partyId: "horned_up", switchKind: "grace",
        partySwitchStatus: WirePartySwitchStatus(
          canSwitch: true, graceSwitchUsed: true, midSeasonSwitchCount: 0,
          filingFreezeActive: false, daysUntilRollover: 60, frontrunnerPartyId: "bleached_brass")),
      #"{"partyId":"horned_up","partySwitchStatus":{"canSwitch":true,"daysUntilRollover":60,"filingFreezeActive":false,"frontrunnerPartyId":"bleached_brass","graceSwitchUsed":true,"midSeasonSwitchCount":0},"switchKind":"grace"}"#
    )
    try Self.expectGolden(
      CreateFriendChallengeRequest(
        bases: [.landAndIndustry: .radical], partyId: "horned_up", look: .vultureSenator),
      #"{"bases":{"landAndIndustry":0},"look":\#(look),"partyId":"horned_up"}"#)
    try Self.expectGolden(
      AcceptFriendChallengeRequest(
        bases: [.landAndIndustry: .radical], partyId: "horned_up", look: .vultureSenator),
      #"{"bases":{"landAndIndustry":0},"look":\#(look),"partyId":"horned_up"}"#)
    try Self.expectGolden(
      CreateFriendChallengeResponse(
        code: "BCDFGH", shareUrl: "https://surrealpolitik.app/c/BCDFGH", expiresAt: Self.date,
        starterEfficiencyBps: 10_000, starterEfficiencyTier: .full, weeklyFriendMatchesUsed: 2,
        weeklyFullCap: 10, weeklyHardCap: 22),
      #"{"code":"BCDFGH","expiresAt":"\#(d)","shareUrl":"https://surrealpolitik.app/c/BCDFGH","starterEfficiencyBps":10000,"starterEfficiencyTier":"full","weeklyFriendMatchesUsed":2,"weeklyFullCap":10,"weeklyHardCap":22}"#
    )
    try Self.expectGolden(
      FriendChallengeStatusResponse(code: "BCDFGH", status: .open, expiresAt: Self.date),
      #"{"code":"BCDFGH","expiresAt":"\#(d)","status":"open"}"#)
    try Self.expectGolden(
      FriendChallengeStatusResponse(
        code: "BCDFGH", status: .accepted, expiresAt: Self.date, matchId: Self.matchId,
        efficiencyBps: 0, efficiencyTier: .salonExhibition, challengerUsername: "Ada",
        challengerPartyId: "horned_up"),
      #"{"challengerPartyId":"horned_up","challengerUsername":"Ada","code":"BCDFGH","efficiencyBps":0,"efficiencyTier":"salon_exhibition","expiresAt":"\#(d)","matchId":"\#(m)","status":"accepted"}"#
    )
    try Self.expectGolden(
      AcceptFriendChallengeResponse(
        matchId: Self.matchId, efficiencyBps: 10_000, efficiencyTier: .full),
      #"{"efficiencyBps":10000,"efficiencyTier":"full","matchId":"\#(m)"}"#)
  }

  @Test(
    "Friend challenge validation allows any known party while refusing missing bases, bad looks, and unknown party IDs"
  )
  func challengeValidator() throws {
    let profile = CategoryBaseProfile.uniform(.radical)
    let qualified = try #require(PoliticalPartyCatalog.qualifiedParties(for: profile).first)
    let unqualified = try #require(
      PoliticalPartyCatalog.all.first { !$0.isQualified(by: profile) })
    var missingOne = profile.bases
    missingOne[.healthAndWelfare] = nil
    var badLook = CandidateLook.vultureSenator
    badLook.hat = "from_the_future"

    func verdicts(
      _ bases: [TopicCategory: Ideology], _ partyId: String, _ look: CandidateLook
    ) -> [JoinQueueValidationResult] {
      [
        FriendChallengeRequestValidator.validate(
          CreateFriendChallengeRequest(bases: bases, partyId: partyId, look: look)),
        FriendChallengeRequestValidator.validate(
          AcceptFriendChallengeRequest(bases: bases, partyId: partyId, look: look)),
      ]
    }

    for verdict in verdicts(profile.bases, qualified.id, .vultureSenator) {
      #expect(
        verdict
          == .valid(
            CategoryBaseProfile(bases: profile.bases), .vultureSenator, .standardBroadsheet,
            qualified))
    }
    // Custom friend matches let players try any known party for that round only.
    for verdict in verdicts(profile.bases, unqualified.id, .vultureSenator) {
      #expect(
        verdict
          == .valid(
            CategoryBaseProfile(bases: profile.bases), .vultureSenator, .standardBroadsheet,
            unqualified))
    }
    #expect(
      verdicts(missingOne, qualified.id, .vultureSenator) == [.incompleteBases, .incompleteBases])
    for partyId in ["no_such_party", ""] {
      #expect(
        verdicts(profile.bases, partyId, .vultureSenator) == [.invalidParty, .invalidParty])
    }
    for verdict in verdicts(profile.bases, qualified.id, badLook) {
      #expect(verdict == .invalidLook(unknownParts: badLook.validationIssues))
    }
  }

  @Test(
    "RuleSet v6 WireRules and WireTurnResult round-trip Horseshoe, Flip-Flop, and 50/50 Poll fields"
  )
  func v6WireRulesAndTurnResultRoundTrip() throws {
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    let wireRules = WireRules(from: .v6Online)
    let encodedRules = try encoder.encode(wireRules)
    let decodedRules = try decoder.decode(WireRules.self, from: encodedRules)
    #expect(decodedRules.ruleSet == RuleSet.v6Online)
    #expect(decodedRules.useHorseshoeRules == true)
    #expect(decodedRules.usePollTugOfWar == true)
    #expect(decodedRules.startingPollHalfPoints == 100)
    #expect(decodedRules.allowFlipFlop == true)
    #expect(decodedRules.mirrorAuthenticWinHalfPoints == 2)

    let prompts = DebatePrompts.prompts(for: .monetarySurrealism)
    let schedule = TopicSchedule(
      blocks: [TopicBlock(category: .monetarySurrealism, prompts: Array(prompts.prefix(3)))],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: [prompts[3]]
    )
    var state = MatchState(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.conservative),
      rules: .v6Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      p2PartyId: PoliticalPartyCatalog.bleachedBrassID,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.conservative)
    )
    (state, _) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    let resolved: TurnResolution?
    (state, resolved) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .radical))
    let turn0 = try #require(resolved)
    #expect(turn0.p2WasFlipFlop == true)
    let p2Wire = WireProjector.turnResult(turn0, for: .playerTwo)
    #expect(p2Wire.yourMoveWasFlipFlop == true)
    #expect(p2Wire.opponentMoveWasFlipFlop == nil)
    let encodedTurn = try encoder.encode(p2Wire)
    let decodedTurn = try decoder.decode(WireTurnResult.self, from: encodedTurn)
    #expect(decodedTurn == p2Wire)

    (state, _) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .liberal))
    let resolved1: TurnResolution?
    (state, resolved1) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .conservative))
    let turn1 = try #require(resolved1)
    #expect(turn1.resolutionKind == .convictionClash)
    let p1Wire1 = WireProjector.turnResult(turn1, for: .playerOne)
    #expect(p1Wire1.resolutionKind == .convictionClash)
    #expect(p1Wire1.opponentMoveWasFlipFlop == true)
    #expect(p1Wire1.yourTotalHalfPoints + p1Wire1.opponentTotalHalfPoints == 200)
  }
}
