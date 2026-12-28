import Foundation
import GameCore
import GameWire
import Testing

@Suite("Wire Golden Fixtures")
struct WireGoldenFixturesTests {
  private static let fixedMatchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

  private static func sortedEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return encoder
  }

  private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
    let data = try sortedEncoder().encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSON<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  private static var sampleBasesAllFive: [TopicCategory: Ideology] {
    [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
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
    #expect(GameWire.protocolVersion == 1)
    #expect(WireCloseCode.roomMoved.rawValue == 4001)
    #expect(WireCloseCode.serverDraining.rawValue == 4002)
    #expect(WireCloseCode.sessionReplaced.rawValue == 4003)
    #expect(WireCloseCode.unauthorized.rawValue == 4004)
    #expect(WireCloseCode.protocolError.rawValue == 4005)
  }

  @Test("Golden round-trip for every ClientMessage variant")
  func clientMessageGoldenRoundTrips() throws {
    let cases: [(WireEnvelope<ClientMessage>, String)] = [
      (
        WireEnvelope(
          matchId: nil,
          seq: 1,
          message: .joinQueue(JoinQueue(bases: Self.sampleBasesAllFive, look: .boarMagnate))
        ),
        "joinQueue"
      ),
      (
        WireEnvelope(matchId: nil, seq: 2, message: .leaveQueue),
        "leaveQueue"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 3,
          message: .submitMove(SubmitMove(turnIndex: 0, ideology: .radical))
        ),
        "submitMove"
      ),
      (
        WireEnvelope(matchId: Self.fixedMatchId, seq: 4, message: .quitMatch),
        "quitMatch"
      ),
      (
        WireEnvelope(matchId: Self.fixedMatchId, seq: 5, message: .requestSnapshot),
        "requestSnapshot"
      ),
    ]

    for (envelope, expectedType) in cases {
      let json = try Self.encodeJSON(envelope)
      #expect(json.contains("\"protocolVersion\":1"))
      #expect(json.contains("\"type\":\"\(expectedType)\""))
      #expect(json.contains("\"payload\":"))
      #expect(!json.contains("\"_0\""))

      let decoded = try Self.decodeJSON(json, as: WireEnvelope<ClientMessage>.self)
      #expect(decoded == envelope)
    }

    // Verify exact flat JSON shape for submitMove
    let submitEnvelope = WireEnvelope(
      matchId: Self.fixedMatchId,
      seq: 3,
      message: ClientMessage.submitMove(SubmitMove(turnIndex: 2, ideology: .liberal))
    )
    let submitJSON = try Self.encodeJSON(submitEnvelope)
    let expectedSubmit =
      #"{"matchId":"11111111-2222-3333-4444-555555555555","payload":{"ideology":1,"turnIndex":2},"protocolVersion":1,"seq":3,"type":"submitMove"}"#
    #expect(submitJSON == expectedSubmit)

    // Verify joinQueue encodes bases as string-keyed JSON object and matchId as null
    let joinEnvelope = WireEnvelope(
      matchId: nil,
      seq: 1,
      message: ClientMessage.joinQueue(
        JoinQueue(bases: Self.sampleBasesAllFive, look: .boarMagnate))
    )
    let joinJSON = try Self.encodeJSON(joinEnvelope)
    #expect(joinJSON.contains("\"matchId\":null"))
    #expect(joinJSON.contains("\"monetarySurrealism\":0"))
    #expect(joinJSON.contains("\"impossibleTransit\":1"))
    #expect(joinJSON.contains("\"publicSpectacle\":2"))
    #expect(joinJSON.contains("\"parlorBureaucracy\":3"))
    #expect(joinJSON.contains("\"celestialCustoms\":4"))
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
        #"{"matchId":null,"payload":{},"protocolVersion":1,"seq":1,"type":"\#(typeName)"}"#
      #expect(json == expected)

      let withNull =
        #"{"matchId":null,"payload":null,"protocolVersion":1,"seq":1,"type":"\#(typeName)"}"#
      let withOmitted =
        #"{"matchId":null,"protocolVersion":1,"seq":1,"type":"\#(typeName)"}"#

      #expect(try Self.decodeJSON(json, as: WireEnvelope<ClientMessage>.self) == envelope)
      #expect(try Self.decodeJSON(withNull, as: WireEnvelope<ClientMessage>.self) == envelope)
      #expect(try Self.decodeJSON(withOmitted, as: WireEnvelope<ClientMessage>.self) == envelope)
    }
  }

  @Test("Golden round-trip for every ServerMessage variant")
  func serverMessageGoldenRoundTrips() throws {
    let cases: [(WireEnvelope<ServerMessage>, String)] = [
      (
        WireEnvelope(
          matchId: nil,
          seq: 1,
          message: .hello(Hello(supportedProtocolVersions: [1], hasActiveMatch: false))
        ),
        "hello"
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 2,
          message: .queueStatus(QueueStatus(waitedMs: 10_000, ratingBracket: 150))
        ),
        "queueStatus"
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 3,
          message: .queueLeft(QueueLeft(reason: .requested))
        ),
        "queueLeft"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 4,
          message: .matchFound(MatchFound(setup: Self.sampleSetup, progress: Self.sampleProgress))
        ),
        "matchFound"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 5,
          message: .matchSnapshot(
            MatchSnapshot(
              setup: Self.sampleSetup,
              progress: Self.sampleProgress,
              history: [Self.sampleTurnResult]
            )
          )
        ),
        "matchSnapshot"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 6,
          message: .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 3))
        ),
        "moveAccepted"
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
        "moveRejected"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 8,
          message: .opponentLocked(TurnRef(turnIndex: 0))
        ),
        "opponentLocked"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 9,
          message: .opponentPresence(Presence(isConnected: true))
        ),
        "opponentPresence"
      ),
      (
        WireEnvelope(
          matchId: Self.fixedMatchId,
          seq: 10,
          message: .turnResolved(
            TurnResolved(result: Self.sampleTurnResult, progress: Self.sampleProgress)
          )
        ),
        "turnResolved"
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
        "matchFinished"
      ),
      (
        WireEnvelope(
          matchId: nil,
          seq: 12,
          message: .error(
            WireError(
              code: .invalidLook,
              clientSeq: 1,
              unknownParts: ["face": "kraken"]
            )
          )
        ),
        "error"
      ),
    ]

    for (envelope, expectedType) in cases {
      let json = try Self.encodeJSON(envelope)
      #expect(json.contains("\"protocolVersion\":1"))
      #expect(json.contains("\"type\":\"\(expectedType)\""))
      #expect(json.contains("\"payload\":"))
      #expect(!json.contains("\"_0\""))

      let decoded = try Self.decodeJSON(json, as: WireEnvelope<ServerMessage>.self)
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
}
