import Foundation
import GameCore
import GameWire
import Testing

@Suite("Wire Golden Fixtures")
struct WireGoldenFixturesTests {
  private static let fixedMatchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

  private static func sortedEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return encoder
  }

  private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
    let data = try sortedEncoder().encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSON<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  private static var sampleBasesAllSeven: [TopicCategory: Ideology] {
    [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
      .landAndIndustry: .liberal,
      .healthAndWelfare: .moderate,
    ]
  }

  private static var sampleScheduledBases: [TopicCategory: Ideology] {
    [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
    ]
  }

  private static var sampleOpponentScheduledBases: [TopicCategory: Ideology] {
    [
      .monetarySurrealism: .conservative,
      .impossibleTransit: .reactionary,
      .publicSpectacle: .liberal,
    ]
  }

  private static var sampleSchedule: TopicSchedule {
    let p1 = DebatePrompt(
      id: "gold-standard-butter",
      category: .monetarySurrealism,
      headline: "Pegging Currency to Salted Butter",
      detail: "Economists split over whether churns can back the treasury."
    )
    let p2 = DebatePrompt(
      id: "clockwork-tram",
      category: .impossibleTransit,
      headline: "The Clockwork Tramway Strike",
      detail: "Automaton conductors demand Tuesdays off for existential maintenance."
    )
    let p3 = DebatePrompt(
      id: "gaslamp-curfew",
      category: .publicSpectacle,
      headline: "Dimming the Boulevard Gaslamps",
      detail: "Poets petition for twilight; merchants demand full wattage."
    )
    let sd = DebatePrompt(
      id: "monocle-subsidy",
      category: .publicSpectacle,
      headline: "Universal Monocle Endowment",
      detail: "Critics argue one-eyed clarity leaves half the electorate squinting."
    )
    return TopicSchedule(
      blocks: [
        TopicBlock(category: .monetarySurrealism, prompts: [p1]),
        TopicBlock(category: .impossibleTransit, prompts: [p2]),
        TopicBlock(category: .publicSpectacle, prompts: [p3]),
      ],
      suddenDeathCategory: .publicSpectacle,
      suddenDeathPrompts: [sd]
    )
  }

  private static var sampleSetup: WireMatchSetup {
    WireMatchSetup(
      rules: WireRules(from: .standardOnline),
      schedule: sampleSchedule,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      yourBases: sampleScheduledBases,
      opponentBases: sampleOpponentScheduledBases
    )
  }

  private static var sampleProgress: WireMatchProgress {
    WireMatchProgress(
      phase: .awaitingMoves(turnIndex: 0, isSuddenDeath: false),
      currentCategory: .monetarySurrealism,
      currentPromptId: "gold-standard-butter",
      yourAnchor: .radical,
      opponentAnchor: .conservative,
      yourOptions: [.reactionary, .radical, .liberal],
      opponentOptions: [.moderate, .conservative, .reactionary],
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 0,
      yourPendingMove: nil,
      opponentHasLocked: false,
      yourConsecutiveMisses: 0,
      opponentConsecutiveMisses: 0,
      timer: WireTurnTimer(turnIndex: 0, opensInMs: 0, remainingMs: 15_000, limitMs: 15_000)
    )
  }

  private static var sampleTurnResult: WireTurnResult {
    WireTurnResult(
      turnIndex: 0,
      isSuddenDeath: false,
      category: .monetarySurrealism,
      promptId: "gold-standard-butter",
      yourBase: .radical,
      opponentBase: .conservative,
      yourMove: .radical,
      opponentMove: .conservative,
      yourAnchorAfter: .radical,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 4,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 0,
      winner: .you
    )
  }

  @Test("Protocol version and close code raw values")
  func protocolVersionAndCloseCodes() throws {
    #expect(GameWire.protocolVersion == 3)
    #expect(WireCloseCode.roomMoved.rawValue == 4001)
    #expect(WireCloseCode.serverDraining.rawValue == 4002)
    #expect(WireCloseCode.sessionReplaced.rawValue == 4003)
    #expect(WireCloseCode.unauthorized.rawValue == 4004)
    #expect(WireCloseCode.protocolError.rawValue == 4005)
  }

  @Test("Exact literal sorted-key JSON fixtures for every ClientMessage variant")
  func clientMessageLiteralFixtures() throws {
    let fixtures: [(WireEnvelope<ClientMessage>, String)] = [
      (
        WireEnvelope(
          matchId: nil,
          seq: 1,
          message: .joinQueue(JoinQueue(bases: Self.sampleBasesAllSeven, look: .boarMagnate))
        ),
        #"{"matchId":null,"payload":{"bases":{"celestialCustoms":4,"healthAndWelfare":2,"impossibleTransit":1,"landAndIndustry":1,"monetarySurrealism":0,"parlorBureaucracy":3,"publicSpectacle":2},"look":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"claws"},"body":{"item":"boar_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"top_hat"},"head":{"item":"boar"},"lapel":{"item":"none"},"legs":{"item":"spats"},"outfit":{"item":"morning_coat"}},"silkColor":"vermilion"}},"protocolVersion":3,"seq":1,"type":"joinQueue"}"#
      ),
      (
        WireEnvelope(matchId: nil, seq: 2, message: .leaveQueue),
        #"{"matchId":null,"payload":{},"protocolVersion":3,"seq":2,"type":"leaveQueue"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 3,
          message: .submitMove(SubmitMove(turnIndex: 2, ideology: .liberal))
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"ideology":1,"turnIndex":2},"protocolVersion":3,"seq":3,"type":"submitMove"}"#
      ),
      (
        WireEnvelope(matchId: Self.fixedMatchId, seq: 4, message: .quitMatch),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{},"protocolVersion":3,"seq":4,"type":"quitMatch"}"#
      ),
      (
        WireEnvelope(matchId: Self.fixedMatchId, seq: 5, message: .requestSnapshot),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{},"protocolVersion":3,"seq":5,"type":"requestSnapshot"}"#
      ),
    ]

    for (envelope, expectedJSON) in fixtures {
      let encoded = try Self.encodeJSON(envelope)
      #expect(encoded == expectedJSON)
      let decoded = try Self.decodeJSON(expectedJSON, as: WireEnvelope<ClientMessage>.self)
      #expect(decoded == envelope)
    }
  }

  @Test(
    "Payloadless client messages encode empty object and accept empty, null, or omitted payload")
  func payloadlessClientMessages() throws {
    let payloadless: [(ClientMessage, String)] = [
      (.leaveQueue, "leaveQueue"),
      (.quitMatch, "quitMatch"),
      (.requestSnapshot, "requestSnapshot"),
    ]

    for (message, typeName) in payloadless {
      let envelope = WireEnvelope(matchId: nil, seq: 1, message: message)
      let json = try Self.encodeJSON(envelope)
      let expected =
        #"{"matchId":null,"payload":{},"protocolVersion":3,"seq":1,"type":"\#(typeName)"}"#
      #expect(json == expected)

      let withNull =
        #"{"matchId":null,"payload":null,"protocolVersion":3,"seq":1,"type":"\#(typeName)"}"#
      let withOmitted =
        #"{"matchId":null,"protocolVersion":3,"seq":1,"type":"\#(typeName)"}"#

      #expect(try Self.decodeJSON(json, as: WireEnvelope<ClientMessage>.self) == envelope)
      #expect(try Self.decodeJSON(withNull, as: WireEnvelope<ClientMessage>.self) == envelope)
      #expect(try Self.decodeJSON(withOmitted, as: WireEnvelope<ClientMessage>.self) == envelope)
    }
  }

  @Test("Exact literal sorted-key JSON fixtures for every ServerMessage variant")
  func serverMessageLiteralFixtures() throws {
    let expectedSetupJSON =
      #"{"opponentBases":{"impossibleTransit":4,"monetarySurrealism":3,"publicSpectacle":1},"opponentLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"feathered_claws"},"body":{"item":"vulture_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"bowler"},"head":{"item":"vulture"},"lapel":{"item":"none"},"legs":{"item":"talons"},"outfit":{"item":"velvet_cape"}},"silkColor":"gold"},"rules":{"adjacentWinHalfPoints":2,"baseWinHalfPoints":4,"categoriesPerMatch":3,"enforceDialWindow":true,"farWinHalfPoints":1,"forfeitAfterConsecutiveMisses":2,"maxSuddenDeathTurns":3,"missedTurnOpponentHalfPoints":2,"questionsPerCategory":3,"samePickHalfPoints":0,"standardTurns":9,"turnTimeLimitMs":15000,"version":3},"schedule":{"blocks":[{"category":"monetarySurrealism","prompts":[{"category":"monetarySurrealism","detail":"Economists split over whether churns can back the treasury.","headline":"Pegging Currency to Salted Butter","id":"gold-standard-butter"}]},{"category":"impossibleTransit","prompts":[{"category":"impossibleTransit","detail":"Automaton conductors demand Tuesdays off for existential maintenance.","headline":"The Clockwork Tramway Strike","id":"clockwork-tram"}]},{"category":"publicSpectacle","prompts":[{"category":"publicSpectacle","detail":"Poets petition for twilight; merchants demand full wattage.","headline":"Dimming the Boulevard Gaslamps","id":"gaslamp-curfew"}]}],"suddenDeathCategory":"publicSpectacle","suddenDeathPrompts":[{"category":"publicSpectacle","detail":"Critics argue one-eyed clarity leaves half the electorate squinting.","headline":"Universal Monocle Endowment","id":"monocle-subsidy"}]},"yourBases":{"impossibleTransit":1,"monetarySurrealism":0,"publicSpectacle":2},"yourLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"claws"},"body":{"item":"boar_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"top_hat"},"head":{"item":"boar"},"lapel":{"item":"none"},"legs":{"item":"spats"},"outfit":{"item":"morning_coat"}},"silkColor":"vermilion"}}"#

    let expectedProgressJSON =
      #"{"currentCategory":"monetarySurrealism","currentPromptId":"gold-standard-butter","opponentAnchor":3,"opponentConsecutiveMisses":0,"opponentHasLocked":false,"opponentOptions":[2,3,4],"opponentTotalHalfPoints":0,"phase":{"isSuddenDeath":false,"kind":"awaitingMoves","turnIndex":0},"timer":{"limitMs":15000,"opensInMs":0,"remainingMs":15000,"turnIndex":0},"yourAnchor":0,"yourConsecutiveMisses":0,"yourOptions":[4,0,1],"yourTotalHalfPoints":0}"#

    let expectedProgressWithPendingJSON =
      #"{"currentCategory":"monetarySurrealism","currentPromptId":"gold-standard-butter","opponentAnchor":3,"opponentConsecutiveMisses":0,"opponentHasLocked":true,"opponentOptions":[2,3,4],"opponentTotalHalfPoints":0,"phase":{"isSuddenDeath":false,"kind":"awaitingMoves","turnIndex":0},"timer":{"limitMs":15000,"opensInMs":0,"remainingMs":15000,"turnIndex":0},"yourAnchor":0,"yourConsecutiveMisses":0,"yourOptions":[4,0,1],"yourPendingMove":0,"yourTotalHalfPoints":0}"#

    let sampleProgressWithPending = WireMatchProgress(
      phase: .awaitingMoves(turnIndex: 0, isSuddenDeath: false),
      currentCategory: .monetarySurrealism,
      currentPromptId: "gold-standard-butter",
      yourAnchor: .radical,
      opponentAnchor: .conservative,
      yourOptions: [.reactionary, .radical, .liberal],
      opponentOptions: [.moderate, .conservative, .reactionary],
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 0,
      yourPendingMove: .radical,
      opponentHasLocked: true,
      yourConsecutiveMisses: 0,
      opponentConsecutiveMisses: 0,
      timer: WireTurnTimer(turnIndex: 0, opensInMs: 0, remainingMs: 15_000, limitMs: 15_000)
    )

    let expectedTurnResultJSON =
      #"{"category":"monetarySurrealism","isSuddenDeath":false,"opponentAnchorAfter":3,"opponentBase":3,"opponentDeltaHalfPoints":0,"opponentMove":3,"opponentTotalHalfPoints":0,"promptId":"gold-standard-butter","turnIndex":0,"winner":"you","yourAnchorAfter":0,"yourBase":0,"yourDeltaHalfPoints":4,"yourMove":0,"yourTotalHalfPoints":4}"#

    let fixtures: [(WireEnvelope<ServerMessage>, String)] = [
      (
        WireEnvelope(
          matchId: nil,
          seq: 1,
          message: .hello(Hello(supportedProtocolVersions: [3], hasActiveMatch: false))
        ),
        #"{"matchId":null,"payload":{"hasActiveMatch":false,"supportedProtocolVersions":[3]},"protocolVersion":3,"seq":1,"type":"hello"}"#
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 2,
          message: .queueStatus(QueueStatus(waitedMs: 10_000, ratingBracket: 150))
        ),
        #"{"matchId":null,"payload":{"ratingBracket":150,"waitedMs":10000},"protocolVersion":3,"seq":2,"type":"queueStatus"}"#
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 3,
          message: .queueLeft(QueueLeft(reason: .requested))
        ),
        #"{"matchId":null,"payload":{"reason":"requested"},"protocolVersion":3,"seq":3,"type":"queueLeft"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 4,
          message: .matchFound(MatchFound(setup: Self.sampleSetup, progress: Self.sampleProgress))
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"progress":\#(expectedProgressJSON),"setup":\#(expectedSetupJSON)},"protocolVersion":3,"seq":4,"type":"matchFound"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 5,
          message: .matchSnapshot(
            MatchSnapshot(
              setup: Self.sampleSetup,
              progress: sampleProgressWithPending,
              history: [Self.sampleTurnResult]
            )
          )
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"history":[\#(expectedTurnResultJSON)],"progress":\#(expectedProgressWithPendingJSON),"setup":\#(expectedSetupJSON)},"protocolVersion":3,"seq":5,"type":"matchSnapshot"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 6,
          message: .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 3))
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"clientSeq":3,"turnIndex":0},"protocolVersion":3,"seq":6,"type":"moveAccepted"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 7,
          message: .moveRejected(
            MoveRejection(
              turnIndex: 0,
              clientSeq: 4,
              reason: .outOfWindow,
              allowed: [.reactionary, .radical, .liberal]
            )
          )
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"allowed":[4,0,1],"clientSeq":4,"reason":"outOfWindow","turnIndex":0},"protocolVersion":3,"seq":7,"type":"moveRejected"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 8,
          message: .opponentLocked(TurnRef(turnIndex: 0))
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"turnIndex":0},"protocolVersion":3,"seq":8,"type":"opponentLocked"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 9,
          message: .opponentPresence(Presence(isConnected: true))
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"isConnected":true},"protocolVersion":3,"seq":9,"type":"opponentPresence"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 10,
          message: .turnResolved(
            TurnResolved(result: Self.sampleTurnResult, progress: Self.sampleProgress)
          )
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"progress":\#(expectedProgressJSON),"result":\#(expectedTurnResultJSON)},"protocolVersion":3,"seq":10,"type":"turnResolved"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 11,
          message: .matchFinished(
            MatchFinished(
              outcome: .youWon,
              reason: .completed,
              forfeitedBy: nil,
              yourTotalHalfPoints: 12,
              opponentTotalHalfPoints: 8
            )
          )
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"opponentTotalHalfPoints":8,"outcome":"youWon","reason":"completed","yourTotalHalfPoints":12},"protocolVersion":3,"seq":11,"type":"matchFinished"}"#
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 12,
          message: .matchFinished(
            MatchFinished(
              outcome: .youWon,
              reason: .forfeitQuit,
              forfeitedBy: .opponent,
              yourTotalHalfPoints: 6,
              opponentTotalHalfPoints: 2
            )
          )
        ),
        #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"forfeitedBy":"opponent","opponentTotalHalfPoints":2,"outcome":"youWon","reason":"forfeitQuit","yourTotalHalfPoints":6},"protocolVersion":3,"seq":12,"type":"matchFinished"}"#
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 13,
          message: .error(
            WireError(
              code: .invalidLook,
              clientSeq: 1,
              unknownParts: ["head": "kraken"]
            )
          )
        ),
        #"{"matchId":null,"payload":{"clientSeq":1,"code":"invalidLook","unknownParts":{"head":"kraken"}},"protocolVersion":3,"seq":13,"type":"error"}"#
      ),
    ]

    for (envelope, expectedJSON) in fixtures {
      let encoded = try Self.encodeJSON(envelope)
      #expect(encoded == expectedJSON)
      let decoded = try Self.decodeJSON(expectedJSON, as: WireEnvelope<ServerMessage>.self)
      #expect(decoded == envelope)
    }
  }

  @Test("WirePhase encodes exact hand-coded JSON with kind discriminator")
  func wirePhaseExactJSON() throws {
    let awaiting = WirePhase.awaitingMoves(turnIndex: 3, isSuddenDeath: false)
    let awaitingJSON = try Self.encodeJSON(awaiting)
    #expect(awaitingJSON == #"{"isSuddenDeath":false,"kind":"awaitingMoves","turnIndex":3}"#)
    #expect(try Self.decodeJSON(awaitingJSON, as: WirePhase.self) == awaiting)

    let finished = WirePhase.finished(outcome: .youWon, reason: .completed)
    let finishedJSON = try Self.encodeJSON(finished)
    #expect(finishedJSON == #"{"kind":"finished","outcome":"youWon","reason":"completed"}"#)
    #expect(try Self.decodeJSON(finishedJSON, as: WirePhase.self) == finished)
  }

  @Test("WireRules round-trips with GameCore RuleSet")
  func wireRulesConversion() throws {
    let online = RuleSet.standardOnline
    let wireRules = WireRules(from: online)
    #expect(wireRules.version == online.version)
    #expect(wireRules.turnTimeLimitMs == 15_000)
    #expect(wireRules.forfeitAfterConsecutiveMisses == 2)
    #expect(wireRules.ruleSet == online)

    let json = try Self.encodeJSON(wireRules)
    let decoded = try Self.decodeJSON(json, as: WireRules.self)
    #expect(decoded == wireRules)
  }

  @Test("WireMatchSetup encodes optional stage names when present and omits them when nil")
  func wireMatchSetupOptionalStageNames() throws {
    let setupWithNames = WireMatchSetup(
      rules: WireRules(from: .standardOnline),
      schedule: Self.sampleSchedule,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      yourBases: Self.sampleScheduledBases,
      opponentBases: Self.sampleOpponentScheduledBases,
      yourUsername: "Duke_Boar",
      opponentUsername: "Senator_V"
    )
    let expectedWithNames =
      #"{"opponentBases":{"impossibleTransit":4,"monetarySurrealism":3,"publicSpectacle":1},"opponentLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"feathered_claws"},"body":{"item":"vulture_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"bowler"},"head":{"item":"vulture"},"lapel":{"item":"none"},"legs":{"item":"talons"},"outfit":{"item":"velvet_cape"}},"silkColor":"gold"},"opponentUsername":"Senator_V","rules":{"adjacentWinHalfPoints":2,"baseWinHalfPoints":4,"categoriesPerMatch":3,"enforceDialWindow":true,"farWinHalfPoints":1,"forfeitAfterConsecutiveMisses":2,"maxSuddenDeathTurns":3,"missedTurnOpponentHalfPoints":2,"questionsPerCategory":3,"samePickHalfPoints":0,"standardTurns":9,"turnTimeLimitMs":15000,"version":3},"schedule":{"blocks":[{"category":"monetarySurrealism","prompts":[{"category":"monetarySurrealism","detail":"Economists split over whether churns can back the treasury.","headline":"Pegging Currency to Salted Butter","id":"gold-standard-butter"}]},{"category":"impossibleTransit","prompts":[{"category":"impossibleTransit","detail":"Automaton conductors demand Tuesdays off for existential maintenance.","headline":"The Clockwork Tramway Strike","id":"clockwork-tram"}]},{"category":"publicSpectacle","prompts":[{"category":"publicSpectacle","detail":"Poets petition for twilight; merchants demand full wattage.","headline":"Dimming the Boulevard Gaslamps","id":"gaslamp-curfew"}]}],"suddenDeathCategory":"publicSpectacle","suddenDeathPrompts":[{"category":"publicSpectacle","detail":"Critics argue one-eyed clarity leaves half the electorate squinting.","headline":"Universal Monocle Endowment","id":"monocle-subsidy"}]},"yourBases":{"impossibleTransit":1,"monetarySurrealism":0,"publicSpectacle":2},"yourLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"claws"},"body":{"item":"boar_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"top_hat"},"head":{"item":"boar"},"lapel":{"item":"none"},"legs":{"item":"spats"},"outfit":{"item":"morning_coat"}},"silkColor":"vermilion"},"yourUsername":"Duke_Boar"}"#

    #expect(try Self.encodeJSON(setupWithNames) == expectedWithNames)
    #expect(try Self.decodeJSON(expectedWithNames, as: WireMatchSetup.self) == setupWithNames)

    let state = MatchState(
      p1Bases: CategoryBaseProfile(bases: Self.sampleBasesAllSeven),
      p2Bases: CategoryBaseProfile(bases: Self.sampleBasesAllSeven),
      rules: .standardOnline,
      schedule: Self.sampleSchedule
    )
    let projectedDefault = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    #expect(projectedDefault.yourUsername == nil)
    #expect(projectedDefault.opponentUsername == nil)

    let projectedNamed = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      yourUsername: "Duke_Boar",
      opponentUsername: "Senator_V"
    )
    #expect(projectedNamed.yourUsername == "Duke_Boar")
    #expect(projectedNamed.opponentUsername == "Senator_V")
  }

  @Test(
    "QueueStatus carries a hold reason only while held, and reads ones it does not know",
    arguments: [
      (#""ratingBracket":150,"waitedMs":10000"#, nil, true),
      (
        #""hold":"seasonRollingOver","ratingBracket":150,"waitedMs":10000"#,
        WireQueueHoldReason.seasonRollingOver, true
      ),
      (
        #""hold":"serverMaintenance","ratingBracket":150,"waitedMs":10000"#,
        WireQueueHoldReason.unknown, false
      ),
    ] as [(String, WireQueueHoldReason?, Bool)])
  func queueStatusHold(payload: String, hold: WireQueueHoldReason?, isExact: Bool) throws {
    let json =
      #"{"matchId":null,"payload":{\#(payload)},"protocolVersion":3,"seq":2,"type":"queueStatus"}"#
    let envelope = WireEnvelope<ServerMessage>(
      matchId: nil, seq: 2,
      message: .queueStatus(QueueStatus(waitedMs: 10_000, ratingBracket: 150, hold: hold)))
    #expect(try Self.decodeJSON(json, as: WireEnvelope<ServerMessage>.self) == envelope)
    // A reason this build does not know cannot be written back as it was.
    if isExact { #expect(try Self.encodeJSON(envelope) == json) }
  }

  @Test("MatchFinished encodes optional yourRating when present and decodes legacy payloads")
  func matchFinishedOptionalYourRating() throws {
    let legacyJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"opponentTotalHalfPoints":8,"outcome":"youWon","reason":"completed","yourTotalHalfPoints":12},"protocolVersion":3,"seq":11,"type":"matchFinished"}"#
    let decodedLegacy = try Self.decodeJSON(legacyJSON, as: WireEnvelope<ServerMessage>.self)
    #expect(
      decodedLegacy
        == WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 11,
          message: .matchFinished(
            MatchFinished(
              outcome: .youWon,
              reason: .completed,
              forfeitedBy: nil,
              yourTotalHalfPoints: 12,
              opponentTotalHalfPoints: 8,
              yourRating: nil
            )
          )
        )
    )

    let withRating = WireEnvelope<ServerMessage>(
      matchId: Self.fixedMatchId,
      seq: 11,
      message: .matchFinished(
        MatchFinished(
          outcome: .youWon,
          reason: .completed,
          forfeitedBy: nil,
          yourTotalHalfPoints: 12,
          opponentTotalHalfPoints: 8,
          yourRating: WireRatingChange(before: 1200, after: 1216)
        )
      )
    )
    let expectedWithRatingJSON =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"opponentTotalHalfPoints":8,"outcome":"youWon","reason":"completed","yourRating":{"after":1216,"before":1200},"yourTotalHalfPoints":12},"protocolVersion":3,"seq":11,"type":"matchFinished"}"#
    #expect(try Self.encodeJSON(withRating) == expectedWithRatingJSON)
    #expect(
      try Self.decodeJSON(expectedWithRatingJSON, as: WireEnvelope<ServerMessage>.self)
        == withRating
    )
  }
}
