import Foundation
import GameCore
import GameWire
import Testing

@Suite("Wire v4 Golden Fixtures, Forward Compatibility & Privacy")
struct WireV4GoldenAndCompatTests {
  private static let fixedMatchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
  private static let fixedUserId = UUID(uuidString: "22222222-3333-4444-5555-666666666666")!
  private static let fixedReportId = UUID(uuidString: "33333333-4444-5555-6666-777777777777")!
  private static let fixedDate = Date(timeIntervalSince1970: 1_775_001_600)

  private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
    let data = try WireJSON.makeEncoder(sortedKeys: true).encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSON<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try WireJSON.makeDecoder().decode(type, from: Data(json.utf8))
  }

  @Test("Exact sorted-key JSON fixtures for every new v4 ClientMessage and ServerMessage")
  func v4SocketMessageGoldenFixtures() throws {
    let acceptComputer = WireEnvelope(
      matchId: nil,
      seq: 3,
      message: ClientMessage.acceptComputerMatch(AcceptComputerMatch(difficulty: .hard))
    )
    let acceptComputerJSON =
      #"{"matchId":null,"payload":{"difficulty":"hard"},"protocolVersion":3,"seq":3,"type":"acceptComputerMatch"}"#
    #expect(try Self.encodeJSON(acceptComputer) == acceptComputerJSON)
    #expect(
      try Self.decodeJSON(acceptComputerJSON, as: WireEnvelope<ClientMessage>.self)
        == acceptComputer
    )

    let offerRematch = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 4,
      message: ClientMessage.offerRematch
    )
    let offerRematchJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{},"protocolVersion":3,"seq":4,"type":"offerRematch"}"#
    #expect(try Self.encodeJSON(offerRematch) == offerRematchJSON)
    #expect(
      try Self.decodeJSON(offerRematchJSON, as: WireEnvelope<ClientMessage>.self) == offerRematch
    )

    let acceptRematch = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 5,
      message: ClientMessage.acceptRematch
    )
    let acceptRematchJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{},"protocolVersion":3,"seq":5,"type":"acceptRematch"}"#
    #expect(try Self.encodeJSON(acceptRematch) == acceptRematchJSON)
    #expect(
      try Self.decodeJSON(acceptRematchJSON, as: WireEnvelope<ClientMessage>.self) == acceptRematch
    )

    let declineRematch = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 6,
      message: ClientMessage.declineRematch
    )
    let declineRematchJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{},"protocolVersion":3,"seq":6,"type":"declineRematch"}"#
    #expect(try Self.encodeJSON(declineRematch) == declineRematchJSON)
    #expect(
      try Self.decodeJSON(declineRematchJSON, as: WireEnvelope<ClientMessage>.self)
        == declineRematch
    )

    let rematchOffer = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 11,
      message: ServerMessage.rematchOffer(
        RematchOffer(
          seriesId: "ser-1",
          nextStage: .doubleDown,
          stakesMultiplier: 2,
          offeredByOpponent: true,
          expiresInMs: 12_000
        )
      )
    )
    let rematchOfferJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"expiresInMs":12000,"nextStage":"doubleDown","offeredByOpponent":true,"seriesId":"ser-1","stakesMultiplier":2},"protocolVersion":3,"seq":11,"type":"rematchOffer"}"#
    #expect(try Self.encodeJSON(rematchOffer) == rematchOfferJSON)
    #expect(
      try Self.decodeJSON(rematchOfferJSON, as: WireEnvelope<ServerMessage>.self) == rematchOffer
    )

    let rematchUnavailable = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 12,
      message: ServerMessage.rematchUnavailable(RematchUnavailable(reason: .opponentDeclined))
    )
    let rematchUnavailableJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"reason":"opponentDeclined"},"protocolVersion":3,"seq":12,"type":"rematchUnavailable"}"#
    #expect(try Self.encodeJSON(rematchUnavailable) == rematchUnavailableJSON)
    #expect(
      try Self.decodeJSON(rematchUnavailableJSON, as: WireEnvelope<ServerMessage>.self)
        == rematchUnavailable
    )
  }

  @Test(
    "v4 WireRules, QueueStatus computerOffer, MatchFinished rematchWindow, and WireError golden JSON"
  )
  func v4PayloadGoldenFixtures() throws {
    let v4Rules = WireRules(from: .v4Online)
    let v4RulesJSON =
      #"{"adjacentWinHalfPoints":2,"autoPickOnTimeout":true,"baseWinHalfPoints":4,"categoriesPerMatch":5,"enforceDialWindow":true,"farWinHalfPoints":1,"fastForwardAutoPickThreshold":2,"maxSuddenDeathTurns":3,"missedTurnOpponentHalfPoints":2,"questionsPerCategory":3,"samePickHalfPoints":0,"standardTurns":15,"targetHalfPoints":24,"turnTimeLimitMs":20000,"version":4}"#
    #expect(try Self.encodeJSON(v4Rules) == v4RulesJSON)
    #expect(try Self.decodeJSON(v4RulesJSON, as: WireRules.self).ruleSet == RuleSet.v4Online)

    let v5Rules = WireRules(from: .v5Online)
    let v5RulesJSON =
      #"{"adjacentWinHalfPoints":2,"autoPickOnTimeout":true,"baseWinHalfPoints":4,"categoriesPerMatch":5,"enforceDialWindow":true,"farWinHalfPoints":1,"fastForwardAutoPickThreshold":2,"maxSuddenDeathTurns":3,"missedTurnOpponentHalfPoints":2,"partyMatchBonusHalfPoints":2,"personalMatchBonusHalfPoints":2,"questionsPerCategory":3,"samePickHalfPoints":0,"standardTurns":15,"targetHalfPoints":30,"turnTimeLimitMs":20000,"unalignedWinHalfPoints":2,"useDualPartyScoring":true,"version":5}"#
    #expect(try Self.encodeJSON(v5Rules) == v5RulesJSON)
    #expect(try Self.decodeJSON(v5RulesJSON, as: WireRules.self).ruleSet == RuleSet.v5Online)

    let queueWithOffer = QueueStatus(
      waitedMs: 30_000,
      ratingBracket: 250,
      hold: nil,
      computerOffer: WireComputerOffer(
        options: [
          WireComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
          WireComputerStakeOption(difficulty: .medium, winDelta: 3, lossDelta: -5),
          WireComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
        ],
        isCapped: false,
        seasonNetGain: 9,
        seasonCap: 30
      )
    )
    let queueJSON =
      #"{"computerOffer":{"isCapped":false,"options":[{"difficulty":"easy","lossDelta":-4,"winDelta":1},{"difficulty":"medium","lossDelta":-5,"winDelta":3},{"difficulty":"hard","lossDelta":-6,"winDelta":6}],"seasonCap":30,"seasonNetGain":9},"ratingBracket":250,"waitedMs":30000}"#
    #expect(try Self.encodeJSON(queueWithOffer) == queueJSON)
    #expect(try Self.decodeJSON(queueJSON, as: QueueStatus.self) == queueWithOffer)

    let series = WireRematchSeries(
      seriesId: "ser-42",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    let finished = MatchFinished(
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      yourRating: WireRatingChange(before: 1200, after: 1218),
      series: series,
      rematchWindowMs: 15_000,
      opponentIsComputer: false
    )
    let finishedJSON =
      #"{"opponentIsComputer":false,"opponentTotalHalfPoints":16,"outcome":"youWon","reason":"completed","rematchWindowMs":15000,"series":{"draws":0,"gameNumber":1,"nextAvailableStage":"doubleDown","opponentWins":0,"seriesId":"ser-42","stage":"opening","stakesMultiplier":1,"yourWins":1},"yourRating":{"after":1218,"before":1200},"yourTotalHalfPoints":24}"#
    #expect(try Self.encodeJSON(finished) == finishedJSON)
    #expect(try Self.decodeJSON(finishedJSON, as: MatchFinished.self) == finished)

    let wireErr = WireError(code: .queueCooldown, clientSeq: 2, retryAfterSeconds: 45)
    let wireErrJSON = #"{"clientSeq":2,"code":"queueCooldown","retryAfterSeconds":45}"#
    #expect(try Self.encodeJSON(wireErr) == wireErrJSON)
    #expect(try Self.decodeJSON(wireErrJSON, as: WireError.self) == wireErr)
  }

  @Test("WireMatchSetup, WireMatchProgress, and WireTurnResult encode v4 fields cleanly")
  func v4MatchSetupProgressTurnResultGoldenFixtures() throws {
    let prompt = DebatePrompt(
      id: "m1",
      category: .monetarySurrealism,
      headline: "H1",
      detail: "D1"
    )
    let schedule = TopicSchedule(
      blocks: [TopicBlock(category: .monetarySurrealism, prompts: [prompt])],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: [prompt]
    )
    let reportCard = WirePlayerReportCard(
      completedHumanMatches: 12,
      minimumMatchesRequired: 10,
      hasEnoughData: true,
      wins: 7,
      losses: 4,
      draws: 1,
      recentForm: [.you, .opponent],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .celestialCustoms,
      loyaltyRateBps: 5_500,
      holdRateBps: 4_000,
      averagePickMilliseconds: 3_200,
      postWinHoldRateBps: 6_000,
      postLossShiftRateBps: 7_500,
      comebackWins: 2
    )
    let setup = WireMatchSetup(
      rules: WireRules(from: .v4Online),
      schedule: schedule,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      yourBases: [.monetarySurrealism: .radical],
      opponentBases: [.monetarySurrealism: .conservative],
      yourUsername: "Ada",
      opponentUsername: "Babbage",
      stage: nil,
      opponentIsComputer: false,
      opponentComputerDifficulty: nil,
      series: WireRematchSeries(
        seriesId: "ser-9",
        stage: .doubleDown,
        gameNumber: 2,
        stakesMultiplier: 2,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: nil
      ),
      opponentReportCard: reportCard,
      opponentStageLook: .midnightGrandOpera
    )
    let setupJSON = try Self.encodeJSON(setup)
    #expect(try Self.decodeJSON(setupJSON, as: WireMatchSetup.self) == setup)
    #expect(setupJSON.contains(#""opponentIsComputer":false"#))
    #expect(setupJSON.contains(#""opponentStageLook":{"chromeId":"velvet_playbill""#))
    #expect(setupJSON.contains(#""strongestCategory":"monetarySurrealism""#))

    let turnResult = WireTurnResult(
      turnIndex: 0,
      isSuddenDeath: false,
      category: .monetarySurrealism,
      promptId: "m1",
      yourBase: .radical,
      opponentBase: .conservative,
      yourMove: .radical,
      opponentMove: .conservative,
      yourAnchorAfter: .radical,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 4,
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 4,
      winner: .opponent,
      yourMoveWasAutoPick: true,
      opponentMoveWasAutoPick: nil
    )
    let turnResultJSON = try Self.encodeJSON(turnResult)
    #expect(turnResultJSON.contains(#""yourMoveWasAutoPick":true"#))
    #expect(!turnResultJSON.contains("opponentMoveWasAutoPick"))
    #expect(try Self.decodeJSON(turnResultJSON, as: WireTurnResult.self) == turnResult)
  }

  @Test("Stats & Moderation HTTP DTOs match exact sorted-key golden JSON")
  func statsAndModerationGoldenFixtures() throws {
    let point = WireRatingHistoryPoint(
      recordedAt: Date(timeIntervalSince1970: 1_775_001_600.75),
      rating: 1224,
      delta: 24,
      stakesMultiplier: 2
    )
    let pointJSON =
      #"{"delta":24,"rating":1224,"recordedAt":"2026-04-01T00:00:00Z","stakesMultiplier":2}"#
    #expect(try Self.encodeJSON(point) == pointJSON)
    #expect(try Self.decodeJSON(pointJSON, as: WireRatingHistoryPoint.self) == point)

    let summary = PlayerStatsAggregator.buildSummary(from: [])
    let yourStats = WireYourStatsResponse(
      summary: summary,
      ratingHistory: [point],
      seasonComputerNetGain: 6,
      seasonComputerNetGainCap: 30,
      stageLook: .standardBroadsheet
    )
    let yourStatsJSON = try Self.encodeJSON(yourStats)
    #expect(try Self.decodeJSON(yourStatsJSON, as: WireYourStatsResponse.self) == yourStats)
    #expect(yourStatsJSON.contains(#""seasonComputerNetGain":6,"seasonComputerNetGainCap":30"#))

    let card = WirePlayerReportCard(
      completedHumanMatches: 4,
      minimumMatchesRequired: 10,
      hasEnoughData: false,
      wins: 2,
      losses: 2,
      draws: 0,
      recentForm: [.you, .opponent],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .celestialCustoms,
      loyaltyRateBps: 5_000,
      holdRateBps: 5_000,
      averagePickMilliseconds: 2_500,
      postWinHoldRateBps: 5_000,
      postLossShiftRateBps: 5_000,
      comebackWins: 1
    )
    let cardJSON =
      #"{"comebackWins":0,"completedHumanMatches":4,"draws":0,"hasEnoughData":false,"losses":0,"minimumMatchesRequired":10,"recentForm":[],"wins":0}"#
    #expect(try Self.encodeJSON(card) == cardJSON)
    #expect(card.wins == 0)
    #expect(card.losses == 0)
    #expect(card.draws == 0)
    #expect(card.recentForm.isEmpty)
    #expect(card.comebackWins == 0)
    #expect(card.strongestCategory == nil)
    #expect(card.loyaltyRateBps == nil)

    let profile = WirePlayerProfileResponse(
      userId: Self.fixedUserId,
      username: "Ada",
      currentSeasonElo: 1320,
      lifetimeBestElo: 1400,
      look: .boarMagnate,
      stageLook: .standardBroadsheet,
      badges: [
        WireSeasonBadge(seasonId: "2026-Q1", badge: .seasonChampion, awardedAt: Self.fixedDate)
      ],
      reportCard: card,
      isBlocked: false
    )
    let profileJSON = try Self.encodeJSON(profile)
    #expect(try Self.decodeJSON(profileJSON, as: WirePlayerProfileResponse.self) == profile)

    let reportReq = ReportPlayerRequest(
      reportedUserId: Self.fixedUserId,
      reason: .inappropriateUsername,
      details: "Offensive name"
    )
    let reportReqJSON =
      #"{"details":"Offensive name","reason":"inappropriateUsername","reportedUserId":"22222222-3333-4444-5555-666666666666"}"#
    #expect(try Self.encodeJSON(reportReq) == reportReqJSON)
    #expect(try Self.decodeJSON(reportReqJSON, as: ReportPlayerRequest.self) == reportReq)

    let reportRes = ReportPlayerResponse(reportId: Self.fixedReportId, status: "received")
    let reportResJSON =
      #"{"reportId":"33333333-4444-5555-6666-777777777777","status":"received"}"#
    #expect(try Self.encodeJSON(reportRes) == reportResJSON)
    #expect(try Self.decodeJSON(reportResJSON, as: ReportPlayerResponse.self) == reportRes)

    let blockReq = BlockPlayerRequest(blockedUserId: Self.fixedUserId)
    let blockReqJSON = #"{"blockedUserId":"22222222-3333-4444-5555-666666666666"}"#
    #expect(try Self.encodeJSON(blockReq) == blockReqJSON)
    #expect(try Self.decodeJSON(blockReqJSON, as: BlockPlayerRequest.self) == blockReq)

    let blockedRes = BlockedPlayersResponse(blockedUserIds: [Self.fixedUserId])
    let blockedResJSON = #"{"blockedUserIds":["22222222-3333-4444-5555-666666666666"]}"#
    #expect(try Self.encodeJSON(blockedRes) == blockedResJSON)
    #expect(try Self.decodeJSON(blockedResJSON, as: BlockedPlayersResponse.self) == blockedRes)
  }

  @Test("New v4 enums decode unknown strings safely and pin known string literals")
  func v4EnumForwardCompatibility() throws {
    #expect(
      try Self.decodeJSON(#""grandmaster""#, as: WireComputerDifficulty.self)
        == .unknown("grandmaster")
    )
    #expect(WireComputerDifficulty.unknown("grandmaster").coreDifficulty == nil)
    #expect(WireComputerDifficulty(core: .medium).coreDifficulty == .medium)

    #expect(
      try Self.decodeJSON(#""quadrupleDown""#, as: WireRematchStage.self)
        == .unknown("quadrupleDown")
    )
    #expect(WireRematchStage.unknown("quadrupleDown").coreStage == nil)
    #expect(WireRematchStage(core: .realpolitik).coreStage == .realpolitik)

    #expect(
      try Self.decodeJSON(#""serverRestart""#, as: WireRematchUnavailableReason.self)
        == .unknown("serverRestart")
    )
    #expect(
      try Self.decodeJSON(#""spam""#, as: WireReportReason.self) == .unknown("spam")
    )
    #expect(
      try Self.decodeJSON(#""computerOfferNotReady""#, as: WireErrorCode.self)
        == .computerOfferNotReady
    )
    #expect(
      try Self.decodeJSON(#""queueCooldown""#, as: WireErrorCode.self) == .queueCooldown
    )
    #expect(
      try Self.decodeJSON(#""rematchUnavailable""#, as: WireErrorCode.self) == .rematchUnavailable
    )
    #expect(
      try Self.decodeJSON(#""inappropriateUsername""#, as: HTTPErrorCode.self)
        == .inappropriateUsername
    )
    #expect(
      try Self.decodeJSON(#""playerNotFound""#, as: HTTPErrorCode.self) == .playerNotFound
    )
    #expect(
      try Self.decodeJSON(#""cannotReportSelf""#, as: HTTPErrorCode.self) == .cannotReportSelf
    )
    #expect(
      try Self.decodeJSON(#""reportAlreadySubmitted""#, as: HTTPErrorCode.self)
        == .reportAlreadySubmitted
    )
    #expect(
      try Self.decodeJSON(#""userBlocked""#, as: HTTPErrorCode.self) == .userBlocked
    )
  }

  @Test("WireProjector.setup strips tendencies for <10 matches and omits report card for computer")
  func projectorPrivacyGuards() throws {
    var rng = SeededWireRNG(seed: 77)
    let state = MatchState.start(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.conservative),
      rules: .v4Online,
      using: &rng
    )

    let rawCard = PlayerReportCard(
      completedHumanMatches: 9,
      minimumMatchesRequired: 10,
      hasEnoughData: false,
      wins: 5,
      losses: 4,
      draws: 0,
      recentForm: [.you],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .publicSpectacle,
      loyaltyRateBps: 8_000,
      holdRateBps: 6_000,
      averagePickMilliseconds: 2_000,
      postWinHoldRateBps: 7_000,
      postLossShiftRateBps: 4_000,
      comebackWins: 1
    )
    let humanSetup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      opponentIsComputer: false,
      opponentReportCard: WirePlayerReportCard(from: rawCard)
    )
    #expect(humanSetup.opponentReportCard?.hasEnoughData == false)
    #expect(humanSetup.opponentReportCard?.wins == 0)
    #expect(humanSetup.opponentReportCard?.losses == 0)
    #expect(humanSetup.opponentReportCard?.draws == 0)
    #expect(humanSetup.opponentReportCard?.recentForm.isEmpty == true)
    #expect(humanSetup.opponentReportCard?.comebackWins == 0)
    #expect(humanSetup.opponentReportCard?.strongestCategory == nil)
    #expect(humanSetup.opponentReportCard?.loyaltyRateBps == nil)

    let fullCard = WirePlayerReportCard(
      completedHumanMatches: 15,
      minimumMatchesRequired: 10,
      hasEnoughData: true,
      wins: 10,
      losses: 5,
      draws: 0,
      recentForm: [.you],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .publicSpectacle,
      loyaltyRateBps: 8_000,
      holdRateBps: 6_000,
      averagePickMilliseconds: 2_000,
      postWinHoldRateBps: 7_000,
      postLossShiftRateBps: 4_000,
      comebackWins: 2
    )
    let computerSetup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      opponentUserId: UUID(),
      opponentIsComputer: true,
      opponentComputerDifficulty: .hard,
      opponentReportCard: fullCard
    )
    #expect(computerSetup.opponentReportCard == nil)
    #expect(computerSetup.opponentUserId == nil)

    // Defense-in-depth: mismatched hasEnoughData == true with < 10 matches still strips tendencies
    let mismatchedCard = WirePlayerReportCard(
      completedHumanMatches: 5,
      minimumMatchesRequired: 10,
      hasEnoughData: true,
      wins: 3,
      losses: 2,
      draws: 0,
      recentForm: [.you],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .publicSpectacle,
      loyaltyRateBps: 8_000,
      holdRateBps: 6_000,
      averagePickMilliseconds: 2_000,
      postWinHoldRateBps: 7_000,
      postLossShiftRateBps: 4_000,
      comebackWins: 1
    )
    #expect(mismatchedCard.hasEnoughData == false)
    #expect(mismatchedCard.wins == 0)
    #expect(mismatchedCard.losses == 0)
    #expect(mismatchedCard.draws == 0)
    #expect(mismatchedCard.recentForm.isEmpty)
    #expect(mismatchedCard.comebackWins == 0)
    #expect(mismatchedCard.strongestCategory == nil)
    #expect(mismatchedCard.loyaltyRateBps == nil)

    // Human setup preserves opponentUserId for report/block/profile actions
    let oppId = UUID()
    let humanWithId = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      opponentUserId: oppId,
      opponentIsComputer: false
    )
    #expect(humanWithId.opponentUserId == oppId)

    // BlockedPlayersResponse with named WireBlockedPlayer profiles round-trips cleanly
    let blockedPayload = BlockedPlayersResponse(
      blockedUserIds: [oppId],
      blockedPlayers: [
        WireBlockedPlayer(
          userId: oppId,
          username: "Rival_One",
          blockedAt: Date(timeIntervalSince1970: 1_775_001_600)
        )
      ]
    )
    let decodedBlocked = try WireJSON.makeDecoder().decode(
      BlockedPlayersResponse.self,
      from: try WireJSON.makeEncoder().encode(blockedPayload)
    )
    #expect(decodedBlocked == blockedPayload)

    // v4 progress includes auto-pick telemetry; legacy v3 omits it.
    let v4Progress = WireProjector.progress(state: state, seat: .playerOne)
    #expect(v4Progress.yourConsecutiveAutoPicks == 0)
    #expect(v4Progress.yourFastForwardActive == false)

    var rng2 = SeededWireRNG(seed: 77)
    let v3State = MatchState.start(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.conservative),
      rules: .legacyV3Online,
      using: &rng2
    )
    let v3Progress = WireProjector.progress(state: v3State, seat: .playerOne)
    #expect(v3Progress.yourConsecutiveAutoPicks == nil)
    #expect(v3Progress.opponentConsecutiveAutoPicks == nil)
    #expect(v3Progress.yourFastForwardActive == nil)
    #expect(v3Progress.opponentFastForwardActive == nil)
  }

  @Test("v5 WireRules dual-scoring false round-trip and golden JSON for party wire & HTTP payloads")
  func v5PartyAndRulesGoldenFixtures() throws {
    // v5 with useDualPartyScoring == false must encode explicit false and round-trip faithfully.
    let v5NoDual = RuleSet(
      version: 5,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      turnTimeLimitMilliseconds: 20_000,
      targetHalfPoints: 24,
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2,
      useDualPartyScoring: false
    )
    let wireV5NoDual = WireRules(from: v5NoDual)
    let v5NoDualJSON = try Self.encodeJSON(wireV5NoDual)
    #expect(v5NoDualJSON.contains(#""useDualPartyScoring":false"#))
    let decodedV5NoDual = try Self.decodeJSON(v5NoDualJSON, as: WireRules.self).ruleSet
    #expect(decodedV5NoDual.version == 5)
    #expect(decodedV5NoDual.useDualPartyScoring == false)

    // JoinQueue golden JSON with partyId
    let joinQueue = WireEnvelope(
      matchId: nil,
      seq: 1,
      message: ClientMessage.joinQueue(
        JoinQueue(
          bases: [.monetarySurrealism: .radical],
          look: .boarMagnate,
          partyId: PoliticalPartyCatalog.breadAndBarricadesID
        )
      )
    )
    let joinQueueJSON = try Self.encodeJSON(joinQueue)
    #expect(joinQueueJSON.contains(#""partyId":"bread_and_barricades""#))
    #expect(
      try Self.decodeJSON(joinQueueJSON, as: WireEnvelope<ClientMessage>.self) == joinQueue
    )

    // WireTurnResult golden JSON with party bases
    let turnResult = WireTurnResult(
      turnIndex: 0,
      isSuddenDeath: false,
      category: .monetarySurrealism,
      promptId: "ms-1",
      yourBase: .radical,
      opponentBase: .conservative,
      yourPartyBase: .radical,
      opponentPartyBase: .conservative,
      yourMove: .radical,
      opponentMove: .conservative,
      yourAnchorAfter: .radical,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 6,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 6,
      opponentTotalHalfPoints: 0,
      winner: .you
    )
    let turnResultJSON =
      #"{"category":"monetarySurrealism","isSuddenDeath":false,"opponentAnchorAfter":3,"opponentBase":3,"opponentDeltaHalfPoints":0,"opponentMove":3,"opponentPartyBase":3,"opponentTotalHalfPoints":0,"promptId":"ms-1","turnIndex":0,"winner":"you","yourAnchorAfter":0,"yourBase":0,"yourDeltaHalfPoints":6,"yourMove":0,"yourPartyBase":0,"yourTotalHalfPoints":6}"#
    #expect(try Self.encodeJSON(turnResult) == turnResultJSON)
    #expect(try Self.decodeJSON(turnResultJSON, as: WireTurnResult.self) == turnResult)

    // WireMatchSetup golden JSON carries party IDs and pruned party bases
    var rng = SeededWireRNG(seed: 55)
    let p1Bases = CategoryBaseProfile.uniform(.liberal)
    let p2Bases = CategoryBaseProfile.uniform(.conservative)
    let p1Party = PoliticalPartyCatalog.civicLanternLeague
    let p2Party = PoliticalPartyCatalog.brassLedgerUnion
    let v5State = MatchState.start(
      p1Bases: p1Bases,
      p2Bases: p2Bases,
      rules: .v5Online,
      using: &rng,
      p1PartyId: p1Party.id,
      p2PartyId: p2Party.id,
      p1PartyBases: p1Party.platformProfile(for: p1Bases),
      p2PartyBases: p2Party.platformProfile(for: p2Bases)
    )
    let setup = WireProjector.setup(
      state: v5State,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let setupJSON = try Self.encodeJSON(setup)
    #expect(setupJSON.contains(#""yourPartyId":"civic_lantern_league""#))
    #expect(setupJSON.contains(#""opponentPartyId":"brass_ledger_union""#))
    #expect(setupJSON.contains(#""yourPartyBases":{"#))
    #expect(setupJSON.contains(#""opponentPartyBases":{"#))
    #expect(try Self.decodeJSON(setupJSON, as: WireMatchSetup.self) == setup)

    // HTTP AccountProfile, SeasonStandingEntry, HallOfFameEntry, and WirePlayerProfileResponse golden JSON
    let accountProfile = AccountProfile(
      userId: Self.fixedUserId,
      username: "Senator_X",
      usernameNextChangeAt: nil,
      currentSeasonElo: 1250,
      lifetimeBestElo: 1300,
      consentVersion: 3,
      requiredConsentVersion: 3,
      activeMatchId: nil,
      lastMatch: nil,
      partyId: PoliticalPartyCatalog.civicLanternLeagueID
    )
    let accountJSON =
      #"{"badges":[],"consentVersion":3,"currentSeasonElo":1250,"lifetimeBestElo":1300,"partyId":"civic_lantern_league","requiredConsentVersion":3,"userId":"22222222-3333-4444-5555-666666666666","username":"Senator_X"}"#
    #expect(try Self.encodeJSON(accountProfile) == accountJSON)
    #expect(try Self.decodeJSON(accountJSON, as: AccountProfile.self) == accountProfile)

    let standing = SeasonStandingEntry(
      rank: 1,
      userId: Self.fixedUserId,
      username: "Senator_X",
      currentSeasonElo: 1400,
      lifetimeBestElo: 1450,
      matchesPlayed: 12,
      partyId: PoliticalPartyCatalog.brassLedgerUnionID
    )
    let standingJSON =
      #"{"currentSeasonElo":1400,"lifetimeBestElo":1450,"matchesPlayed":12,"partyId":"brass_ledger_union","rank":1,"userId":"22222222-3333-4444-5555-666666666666","username":"Senator_X"}"#
    #expect(try Self.encodeJSON(standing) == standingJSON)
    #expect(try Self.decodeJSON(standingJSON, as: SeasonStandingEntry.self) == standing)

    let hofEntry = HallOfFameEntry(
      rank: 1,
      userId: Self.fixedUserId,
      displayName: "Senator_X",
      isFormerCandidate: false,
      finalElo: 1500,
      badge: .seasonChampion,
      partyId: PoliticalPartyCatalog.ironMonocleOrderID
    )
    let hofJSON =
      #"{"badge":"season_champion","displayName":"Senator_X","finalElo":1500,"isFormerCandidate":false,"partyId":"iron_monocle_order","rank":1,"userId":"22222222-3333-4444-5555-666666666666"}"#
    #expect(try Self.encodeJSON(hofEntry) == hofJSON)
    #expect(try Self.decodeJSON(hofJSON, as: HallOfFameEntry.self) == hofEntry)

    let playerProfile = WirePlayerProfileResponse(
      userId: Self.fixedUserId,
      username: "Senator_X",
      currentSeasonElo: 1250,
      lifetimeBestElo: 1300,
      look: .boarMagnate,
      stageLook: .standardBroadsheet,
      badges: [],
      reportCard: WirePlayerReportCard(from: PlayerStatsAccumulator().reportCard()),
      isBlocked: false,
      partyId: PoliticalPartyCatalog.velvetTechnocratCaucusID
    )
    let profileJSON = try Self.encodeJSON(playerProfile)
    #expect(profileJSON.contains(#""partyId":"velvet_technocrat_caucus""#))
    #expect(
      try Self.decodeJSON(profileJSON, as: WirePlayerProfileResponse.self) == playerProfile
    )
  }
}

private struct SeededWireRNG: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state
  }
}
