import Foundation
import GameCore
import GameWire
import Testing

private enum JSONValue: Decodable, Equatable {
  case object([String: JSONValue])
  case array([JSONValue])
  case string(String)
  case int(Int)
  case double(Double)
  case bool(Bool)
  case null

  init(from decoder: any Decoder) throws {
    if let container = try? decoder.container(keyedBy: DynamicCodingKey.self) {
      var dict: [String: JSONValue] = [:]
      for key in container.allKeys {
        dict[key.stringValue] = try container.decode(JSONValue.self, forKey: key)
      }
      self = .object(dict)
      return
    }
    if var container = try? decoder.unkeyedContainer() {
      var elements: [JSONValue] = []
      while !container.isAtEnd {
        elements.append(try container.decode(JSONValue.self))
      }
      self = .array(elements)
      return
    }
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let bool = try? container.decode(Bool.self) {
      self = .bool(bool)
    } else if let int = try? container.decode(Int.self) {
      self = .int(int)
    } else if let double = try? container.decode(Double.self) {
      self = .double(double)
    } else if let string = try? container.decode(String.self) {
      self = .string(string)
    } else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "Unsupported JSON value"
      )
    }
  }

  var objectKeys: Set<String>? {
    guard case .object(let dict) = self else { return nil }
    return Set(dict.keys)
  }

  subscript(key: String) -> JSONValue? {
    guard case .object(let dict) = self else { return nil }
    return dict[key]
  }
}

private struct DynamicCodingKey: CodingKey {
  var stringValue: String
  var intValue: Int?

  init?(stringValue: String) {
    self.stringValue = stringValue
    self.intValue = nil
  }

  init?(intValue: Int) {
    self.stringValue = String(intValue)
    self.intValue = intValue
  }
}

@Suite("Wire Privacy, Projection & Validation")
struct WirePrivacyAndProjectionTests {
  private static func makeSampleSchedule() -> TopicSchedule {
    let b1 = TopicBlock(
      category: .monetarySurrealism,
      prompts: [
        DebatePrompt(id: "m1", category: .monetarySurrealism, headline: "M1", detail: "D1"),
        DebatePrompt(id: "m2", category: .monetarySurrealism, headline: "M2", detail: "D2"),
      ]
    )
    let b2 = TopicBlock(
      category: .impossibleTransit,
      prompts: [
        DebatePrompt(id: "t1", category: .impossibleTransit, headline: "T1", detail: "D1"),
        DebatePrompt(id: "t2", category: .impossibleTransit, headline: "T2", detail: "D2"),
      ]
    )
    let b3 = TopicBlock(
      category: .publicSpectacle,
      prompts: [
        DebatePrompt(id: "s1", category: .publicSpectacle, headline: "S1", detail: "D1"),
        DebatePrompt(id: "s2", category: .publicSpectacle, headline: "S2", detail: "D2"),
      ]
    )
    return TopicSchedule(
      blocks: [b1, b2, b3],
      suddenDeathCategory: .publicSpectacle,
      suddenDeathPrompts: [
        DebatePrompt(id: "sd1", category: .publicSpectacle, headline: "SD1", detail: "D1")
      ]
    )
  }

  private static func makeFullProfile(
    monetary: Ideology,
    transit: Ideology,
    spectacle: Ideology,
    bureaucracy: Ideology,
    customs: Ideology
  ) -> CategoryBaseProfile {
    CategoryBaseProfile(
      bases: [
        .monetarySurrealism: monetary,
        .impossibleTransit: transit,
        .publicSpectacle: spectacle,
        .parlorBureaucracy: bureaucracy,
        .celestialCustoms: customs,
      ]
    )
  }

  private static func sortedJSON<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSONValue<T: Encodable>(_ value: T) throws -> JSONValue {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(value)
    return try JSONDecoder().decode(JSONValue.self, from: data)
  }

  @Test("Every ClientMessage envelope and payload has the exact allowed key set")
  func clientMessagesHaveExactKeySets() throws {
    let expectedEnvelopeKeys: Set<String> = [
      "matchId", "payload", "protocolVersion", "seq", "type",
    ]
    let expectedLookKeys: Set<String> = [
      "emotes", "parts", "silkColor",
    ]
    let expectedBasesKeys: Set<String> = [
      "celestialCustoms", "healthAndWelfare", "impossibleTransit", "landAndIndustry",
      "monetarySurrealism", "parlorBureaucracy", "publicSpectacle",
    ]

    let join = JoinQueue(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .liberal,
        .healthAndWelfare: .moderate,
      ],
      look: .boarMagnate
    )
    let submit = SubmitMove(turnIndex: 0, ideology: .radical)

    let joinRoot = try Self.decodeJSONValue(
      WireEnvelope(seq: 1, message: ClientMessage.joinQueue(join)))
    #expect(joinRoot.objectKeys == expectedEnvelopeKeys)
    let joinPayload = try #require(joinRoot["payload"])
    #expect(joinPayload.objectKeys == ["bases", "look"])
    #expect(joinPayload["look"]?.objectKeys == expectedLookKeys)
    #expect(joinPayload["bases"]?.objectKeys == expectedBasesKeys)

    let submitRoot = try Self.decodeJSONValue(
      WireEnvelope(seq: 2, message: ClientMessage.submitMove(submit))
    )
    #expect(submitRoot.objectKeys == expectedEnvelopeKeys)
    #expect(submitRoot["payload"]?.objectKeys == ["ideology", "turnIndex"])

    let payloadless: [ClientMessage] = [.leaveQueue, .quitMatch, .requestSnapshot]
    for (index, message) in payloadless.enumerated() {
      let root = try Self.decodeJSONValue(WireEnvelope(seq: index + 3, message: message))
      #expect(root.objectKeys == expectedEnvelopeKeys)
      #expect(root["payload"]?.objectKeys == [])
    }
  }

  @Test(
    "WireProjector.setup includes only the 3 scheduled categories and excludes unscheduled ones")
  func setupPrunesUnscheduledCategories() {
    let schedule = Self.makeSampleSchedule()
    let p1Profile = Self.makeFullProfile(
      monetary: .radical,
      transit: .liberal,
      spectacle: .moderate,
      bureaucracy: .conservative,
      customs: .reactionary
    )
    let p2Profile = Self.makeFullProfile(
      monetary: .conservative,
      transit: .reactionary,
      spectacle: .radical,
      bureaucracy: .liberal,
      customs: .moderate
    )
    let state = MatchState(
      p1Bases: p1Profile,
      p2Bases: p2Profile,
      rules: .standardOnline,
      schedule: schedule
    )

    let scheduled = WireProjector.scheduledCategories(in: schedule)
    #expect(scheduled == [.monetarySurrealism, .impossibleTransit, .publicSpectacle])

    let p1Setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    #expect(Set(p1Setup.yourBases.keys) == scheduled)
    #expect(Set(p1Setup.opponentBases.keys) == scheduled)
    #expect(p1Setup.yourBases[.parlorBureaucracy] == nil)
    #expect(p1Setup.yourBases[.celestialCustoms] == nil)
    #expect(p1Setup.opponentBases[.parlorBureaucracy] == nil)
    #expect(p1Setup.opponentBases[.celestialCustoms] == nil)
    #expect(p1Setup.yourBases[.monetarySurrealism] == .radical)
    #expect(p1Setup.opponentBases[.monetarySurrealism] == .conservative)

    let p2Setup = WireProjector.setup(
      state: state,
      seat: .playerTwo,
      yourLook: .vultureSenator,
      opponentLook: .boarMagnate
    )
    #expect(p2Setup.yourBases == p1Setup.opponentBases)
    #expect(p2Setup.opponentBases == p1Setup.yourBases)
  }

  @Test("WireProjector.progress never leaks seat A pending ideology to seat B")
  func progressDoesNotLeakPendingMove() throws {
    let schedule = Self.makeSampleSchedule()
    let p1Profile = Self.makeFullProfile(
      monetary: .moderate,
      transit: .liberal,
      spectacle: .radical,
      bureaucracy: .conservative,
      customs: .reactionary
    )
    let p2Profile = Self.makeFullProfile(
      monetary: .conservative,
      transit: .reactionary,
      spectacle: .liberal,
      bureaucracy: .moderate,
      customs: .radical
    )
    let baseState = MatchState(
      p1Bases: p1Profile,
      p2Bases: p2Profile,
      rules: .standardOnline,
      schedule: schedule
    )
    let timer = WireTurnTimer(turnIndex: 0, opensInMs: 0, remainingMs: 12_000, limitMs: 15_000)

    let beforeProgress = WireProjector.progress(state: baseState, seat: .playerTwo, timer: timer)
    #expect(beforeProgress.opponentHasLocked == false)
    #expect(beforeProgress.yourPendingMove == nil)

    // Player 1 submits each of their 3 legal dial options: .liberal, .moderate, .conservative
    let (stateLiberal, _) = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal)
    )
    let (stateModerate, _) = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate)
    )
    let (stateConservative, _) = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .conservative)
    )

    let p2FromLiberal = WireProjector.progress(state: stateLiberal, seat: .playerTwo, timer: timer)
    let p2FromModerate = WireProjector.progress(
      state: stateModerate, seat: .playerTwo, timer: timer)
    let p2FromConservative = WireProjector.progress(
      state: stateConservative, seat: .playerTwo, timer: timer)

    #expect(p2FromLiberal.opponentHasLocked == true)
    #expect(p2FromLiberal.yourPendingMove == nil)

    let jsonLiberal = try Self.sortedJSON(p2FromLiberal)
    let jsonModerate = try Self.sortedJSON(p2FromModerate)
    let jsonConservative = try Self.sortedJSON(p2FromConservative)

    #expect(jsonLiberal == jsonModerate)
    #expect(jsonModerate == jsonConservative)

    // Meanwhile player 1 sees their own pending move
    let p1Progress = WireProjector.progress(state: stateLiberal, seat: .playerOne, timer: timer)
    #expect(p1Progress.yourPendingMove == .liberal)
    #expect(p1Progress.opponentHasLocked == false)
  }

  @Test(
    "WireProjector.progress projects every field accurately for both seats in a multi-turn match")
  func progressProjectsEveryFieldForBothSeats() throws {
    let schedule = Self.makeSampleSchedule()
    let rules = RuleSet(
      categoriesPerMatch: 3,
      questionsPerCategory: 2,
      standardTurns: 6,
      maxSuddenDeathTurns: 1,
      turnTimeLimitMilliseconds: 15_000,
      forfeitAfterConsecutiveMisses: 2
    )
    let p1Profile = Self.makeFullProfile(
      monetary: .radical,
      transit: .liberal,
      spectacle: .moderate,
      bureaucracy: .conservative,
      customs: .reactionary
    )
    let p2Profile = Self.makeFullProfile(
      monetary: .conservative,
      transit: .reactionary,
      spectacle: .radical,
      bureaucracy: .liberal,
      customs: .moderate
    )
    var state = MatchState(
      p1Bases: p1Profile,
      p2Bases: p2Profile,
      rules: rules,
      schedule: schedule
    )

    // Turn 0 (.monetarySurrealism, "m1"): P1 plays .radical, P2 plays .conservative -> P1 wins +4.
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .conservative)
    )

    // Turn 1 (.monetarySurrealism, "m2"): P1 misses, P2 plays .moderate -> P2 wins +2, P1 misses=1, P2 anchor=.moderate.
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate)
    )
    (state, _) = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 1))

    // Turn 2 (.impossibleTransit, "t1"): P1 locks .liberal while P2 has not submitted.
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 2, ideology: .liberal)
    )

    let timer = WireTurnTimer(turnIndex: 2, opensInMs: 0, remainingMs: 9_500, limitMs: 15_000)
    let p1 = WireProjector.progress(state: state, seat: .playerOne, timer: timer)
    let p2 = WireProjector.progress(state: state, seat: .playerTwo, timer: timer)

    #expect(p1.phase == .awaitingMoves(turnIndex: 2, isSuddenDeath: false))
    #expect(p1.currentCategory == .impossibleTransit)
    #expect(p1.currentPromptId == "t1")
    #expect(p1.yourAnchor == .radical)
    #expect(p1.opponentAnchor == .moderate)
    #expect(p1.yourOptions == [.reactionary, .radical, .liberal])
    #expect(p1.opponentOptions == [.liberal, .moderate, .conservative])
    #expect(p1.yourTotalHalfPoints == 4)
    #expect(p1.opponentTotalHalfPoints == 2)
    #expect(p1.yourPendingMove == .liberal)
    #expect(p1.opponentHasLocked == false)
    #expect(p1.yourConsecutiveMisses == 1)
    #expect(p1.opponentConsecutiveMisses == 0)
    #expect(p1.timer == timer)

    #expect(p2.phase == .awaitingMoves(turnIndex: 2, isSuddenDeath: false))
    #expect(p2.currentCategory == .impossibleTransit)
    #expect(p2.currentPromptId == "t1")
    #expect(p2.yourAnchor == .moderate)
    #expect(p2.opponentAnchor == .radical)
    #expect(p2.yourOptions == [.liberal, .moderate, .conservative])
    #expect(p2.opponentOptions == [.reactionary, .radical, .liberal])
    #expect(p2.yourTotalHalfPoints == 2)
    #expect(p2.opponentTotalHalfPoints == 4)
    #expect(p2.yourPendingMove == nil)
    #expect(p2.opponentHasLocked == true)
    #expect(p2.yourConsecutiveMisses == 0)
    #expect(p2.opponentConsecutiveMisses == 1)
    #expect(p2.timer == timer)
  }

  @Test("WireProjector.progress projects finished phase for normal completion and forfeit")
  func progressProjectsFinishedPhaseForBothSeats() throws {
    let schedule = Self.makeSampleSchedule()
    let oneTurnRules = RuleSet(
      categoriesPerMatch: 1,
      questionsPerCategory: 1,
      standardTurns: 1,
      maxSuddenDeathTurns: 0,
      turnTimeLimitMilliseconds: 15_000,
      forfeitAfterConsecutiveMisses: 2
    )
    let initial = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.conservative),
      rules: oneTurnRules,
      schedule: schedule
    )

    // Normal completion: P1 wins 4-0
    let (afterP1, _) = try MatchReducer.reduce(
      state: initial,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    let (completedState, _) = try MatchReducer.reduce(
      state: afterP1,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .conservative)
    )

    let completedP1 = WireProjector.progress(state: completedState, seat: .playerOne, timer: nil)
    let completedP2 = WireProjector.progress(state: completedState, seat: .playerTwo, timer: nil)
    #expect(
      completedP1
        == WireMatchProgress(
          phase: .finished(outcome: .youWon, reason: .completed),
          currentCategory: .monetarySurrealism,
          currentPromptId: nil,
          yourAnchor: .radical,
          opponentAnchor: .conservative,
          yourOptions: [.reactionary, .radical, .liberal],
          opponentOptions: [.moderate, .conservative, .reactionary],
          yourTotalHalfPoints: 4,
          opponentTotalHalfPoints: 0,
          yourPendingMove: nil,
          opponentHasLocked: false,
          yourConsecutiveMisses: 0,
          opponentConsecutiveMisses: 0,
          timer: nil
        )
    )
    #expect(
      completedP2
        == WireMatchProgress(
          phase: .finished(outcome: .opponentWon, reason: .completed),
          currentCategory: .monetarySurrealism,
          currentPromptId: nil,
          yourAnchor: .conservative,
          opponentAnchor: .radical,
          yourOptions: [.moderate, .conservative, .reactionary],
          opponentOptions: [.reactionary, .radical, .liberal],
          yourTotalHalfPoints: 0,
          opponentTotalHalfPoints: 4,
          yourPendingMove: nil,
          opponentHasLocked: false,
          yourConsecutiveMisses: 0,
          opponentConsecutiveMisses: 0,
          timer: nil
        )
    )

    // Forfeit: P1 quits -> P2 wins by forfeitQuit
    let (forfeitState, _) = try MatchReducer.reduce(
      state: initial,
      event: .forfeit(seat: .playerOne, turnIndex: 0)
    )
    let forfeitP1 = WireProjector.progress(state: forfeitState, seat: .playerOne, timer: nil)
    let forfeitP2 = WireProjector.progress(state: forfeitState, seat: .playerTwo, timer: nil)
    #expect(
      forfeitP1
        == WireMatchProgress(
          phase: .finished(outcome: .opponentWon, reason: .forfeitQuit),
          currentCategory: .monetarySurrealism,
          currentPromptId: nil,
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
          timer: nil
        )
    )
    #expect(
      forfeitP2
        == WireMatchProgress(
          phase: .finished(outcome: .youWon, reason: .forfeitQuit),
          currentCategory: .monetarySurrealism,
          currentPromptId: nil,
          yourAnchor: .conservative,
          opponentAnchor: .radical,
          yourOptions: [.moderate, .conservative, .reactionary],
          opponentOptions: [.reactionary, .radical, .liberal],
          yourTotalHalfPoints: 0,
          opponentTotalHalfPoints: 0,
          yourPendingMove: nil,
          opponentHasLocked: false,
          yourConsecutiveMisses: 0,
          opponentConsecutiveMisses: 0,
          timer: nil
        )
    )
  }

  @Test("WireProjector maps tie winner (.none) and sudden death (isSuddenDeath == true)")
  func tieWinnerAndSuddenDeathProjection() throws {
    let schedule = Self.makeSampleSchedule()
    let rules = RuleSet(
      categoriesPerMatch: 1,
      questionsPerCategory: 1,
      standardTurns: 1,
      maxSuddenDeathTurns: 1,
      turnTimeLimitMilliseconds: 15_000,
      forfeitAfterConsecutiveMisses: 2
    )
    var state = MatchState(
      p1Bases: .uniform(.moderate),
      p2Bases: .uniform(.moderate),
      rules: rules,
      schedule: schedule
    )

    // Turn 0: both pick .moderate -> same pick standoff (winner == .none), enters sudden death
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate)
    )
    let tieResolution: TurnResolution?
    (state, tieResolution) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate)
    )
    let tieResolved = try #require(tieResolution)
    #expect(WireProjector.turnResult(tieResolved, for: .playerOne).winner == .none)
    #expect(WireProjector.turnResult(tieResolved, for: .playerTwo).winner == .none)

    // Now awaiting sudden death turn 1
    let sdProgressP1 = WireProjector.progress(state: state, seat: .playerOne, timer: nil)
    let sdProgressP2 = WireProjector.progress(state: state, seat: .playerTwo, timer: nil)
    #expect(sdProgressP1.phase == .awaitingMoves(turnIndex: 1, isSuddenDeath: true))
    #expect(sdProgressP2.phase == .awaitingMoves(turnIndex: 1, isSuddenDeath: true))
    #expect(sdProgressP1.currentCategory == .publicSpectacle)
    #expect(sdProgressP1.currentPromptId == "sd1")

    // Turn 1 (sudden death): P1 picks .moderate, P2 picks .liberal -> P2 wins in sudden death
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .moderate)
    )
    let sdResolution: TurnResolution?
    (state, sdResolution) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .liberal)
    )
    let sdResolved = try #require(sdResolution)
    let sdP1 = WireProjector.turnResult(sdResolved, for: .playerOne)
    let sdP2 = WireProjector.turnResult(sdResolved, for: .playerTwo)
    #expect(sdP1.isSuddenDeath == true)
    #expect(sdP1.turnIndex == 1)
    #expect(sdP1.promptId == "sd1")
    #expect(sdP1.winner == .opponent)
    #expect(sdP2.isSuddenDeath == true)
    #expect(sdP2.turnIndex == 1)
    #expect(sdP2.promptId == "sd1")
    #expect(sdP2.winner == .you)
  }

  @Test("WireProjector.turnResult projects every field symmetrically for both seats")
  func turnResultProjection() throws {
    let schedule = Self.makeSampleSchedule()
    let rules = RuleSet(
      categoriesPerMatch: 3,
      questionsPerCategory: 2,
      standardTurns: 6,
      maxSuddenDeathTurns: 1,
      turnTimeLimitMilliseconds: 15_000,
      forfeitAfterConsecutiveMisses: 2
    )
    let p1Profile = Self.makeFullProfile(
      monetary: .radical,
      transit: .liberal,
      spectacle: .moderate,
      bureaucracy: .conservative,
      customs: .reactionary
    )
    let p2Profile = Self.makeFullProfile(
      monetary: .conservative,
      transit: .reactionary,
      spectacle: .radical,
      bureaucracy: .liberal,
      customs: .moderate
    )
    var state = MatchState(
      p1Bases: p1Profile,
      p2Bases: p2Profile,
      rules: rules,
      schedule: schedule
    )

    // Turn 0: P1 plays .radical, P2 plays .conservative -> P1 wins +4 (totals 4-0)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    let turn0Resolution: TurnResolution?
    (state, turn0Resolution) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .conservative)
    )
    let resolved0 = try #require(turn0Resolution)

    let p1Turn0 = WireProjector.turnResult(resolved0, for: .playerOne)
    let p2Turn0 = WireProjector.turnResult(resolved0, for: .playerTwo)

    #expect(p1Turn0.turnIndex == 0)
    #expect(p1Turn0.isSuddenDeath == false)
    #expect(p1Turn0.category == .monetarySurrealism)
    #expect(p1Turn0.promptId == "m1")
    #expect(p1Turn0.yourBase == .radical)
    #expect(p1Turn0.opponentBase == .conservative)
    #expect(p1Turn0.yourMove == .radical)
    #expect(p1Turn0.opponentMove == .conservative)
    #expect(p1Turn0.yourAnchorAfter == .radical)
    #expect(p1Turn0.opponentAnchorAfter == .conservative)
    #expect(p1Turn0.yourDeltaHalfPoints == 4)
    #expect(p1Turn0.opponentDeltaHalfPoints == 0)
    #expect(p1Turn0.yourTotalHalfPoints == 4)
    #expect(p1Turn0.opponentTotalHalfPoints == 0)
    #expect(p1Turn0.winner == .you)

    #expect(p2Turn0.turnIndex == 0)
    #expect(p2Turn0.isSuddenDeath == false)
    #expect(p2Turn0.category == .monetarySurrealism)
    #expect(p2Turn0.promptId == "m1")
    #expect(p2Turn0.yourBase == .conservative)
    #expect(p2Turn0.opponentBase == .radical)
    #expect(p2Turn0.yourMove == .conservative)
    #expect(p2Turn0.opponentMove == .radical)
    #expect(p2Turn0.yourAnchorAfter == .conservative)
    #expect(p2Turn0.opponentAnchorAfter == .radical)
    #expect(p2Turn0.yourDeltaHalfPoints == 0)
    #expect(p2Turn0.opponentDeltaHalfPoints == 4)
    #expect(p2Turn0.yourTotalHalfPoints == 0)
    #expect(p2Turn0.opponentTotalHalfPoints == 4)
    #expect(p2Turn0.winner == .opponent)

    // Turn 1: P1 misses, P2 plays .moderate -> P2 wins +2 (totals 4-2, P2 anchor moves to .moderate)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .moderate)
    )
    let turn1Resolution: TurnResolution?
    (state, turn1Resolution) = try MatchReducer.reduce(
      state: state,
      event: .turnTimedOut(turnIndex: 1)
    )
    let resolved1 = try #require(turn1Resolution)

    let p1Turn1 = WireProjector.turnResult(resolved1, for: .playerOne)
    let p2Turn1 = WireProjector.turnResult(resolved1, for: .playerTwo)

    #expect(p1Turn1.turnIndex == 1)
    #expect(p1Turn1.isSuddenDeath == false)
    #expect(p1Turn1.category == .monetarySurrealism)
    #expect(p1Turn1.promptId == "m2")
    #expect(p1Turn1.yourBase == .radical)
    #expect(p1Turn1.opponentBase == .conservative)
    #expect(p1Turn1.yourMove == nil)
    #expect(p1Turn1.opponentMove == .moderate)
    #expect(p1Turn1.yourAnchorAfter == .radical)
    #expect(p1Turn1.opponentAnchorAfter == .moderate)
    #expect(p1Turn1.yourDeltaHalfPoints == 0)
    #expect(p1Turn1.opponentDeltaHalfPoints == 2)
    #expect(p1Turn1.yourTotalHalfPoints == 4)
    #expect(p1Turn1.opponentTotalHalfPoints == 2)
    #expect(p1Turn1.winner == .opponent)

    #expect(p2Turn1.turnIndex == 1)
    #expect(p2Turn1.isSuddenDeath == false)
    #expect(p2Turn1.category == .monetarySurrealism)
    #expect(p2Turn1.promptId == "m2")
    #expect(p2Turn1.yourBase == .conservative)
    #expect(p2Turn1.opponentBase == .radical)
    #expect(p2Turn1.yourMove == .moderate)
    #expect(p2Turn1.opponentMove == nil)
    #expect(p2Turn1.yourAnchorAfter == .moderate)
    #expect(p2Turn1.opponentAnchorAfter == .radical)
    #expect(p2Turn1.yourDeltaHalfPoints == 2)
    #expect(p2Turn1.opponentDeltaHalfPoints == 0)
    #expect(p2Turn1.yourTotalHalfPoints == 2)
    #expect(p2Turn1.opponentTotalHalfPoints == 4)
    #expect(p2Turn1.winner == .you)
  }

  @Test("WireProjector.matchFinished maps all four end reasons for both seats")
  func matchFinishedAllEndReasons() throws {
    let schedule = Self.makeSampleSchedule()

    // 1. In-progress match returns nil
    let inProgress = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.liberal),
      rules: RuleSet(
        categoriesPerMatch: 1,
        questionsPerCategory: 1,
        standardTurns: 1,
        maxSuddenDeathTurns: 0,
        turnTimeLimitMilliseconds: 15_000,
        forfeitAfterConsecutiveMisses: 2
      ),
      schedule: schedule
    )
    #expect(WireProjector.matchFinished(state: inProgress, seat: .playerOne) == nil)

    // 2. .completed (P1 wins)
    let (afterP1, _) = try MatchReducer.reduce(
      state: inProgress,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    let (completedState, _) = try MatchReducer.reduce(
      state: afterP1,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .liberal)
    )
    let completedP1 = try #require(
      WireProjector.matchFinished(state: completedState, seat: .playerOne))
    let completedP2 = try #require(
      WireProjector.matchFinished(state: completedState, seat: .playerTwo))
    #expect(completedP1.outcome == .youWon)
    #expect(completedP1.reason == .completed)
    #expect(completedP1.forfeitedBy == nil)
    #expect(completedP1.yourTotalHalfPoints == 4)
    #expect(completedP1.opponentTotalHalfPoints == 0)
    #expect(completedP2.outcome == .opponentWon)
    #expect(completedP2.reason == .completed)
    #expect(completedP2.forfeitedBy == nil)

    // 3. .forfeitQuit (P1 quits -> P2 wins)
    let (quitState, _) = try MatchReducer.reduce(
      state: inProgress,
      event: .forfeit(seat: .playerOne, turnIndex: 0)
    )
    let quitP1 = try #require(WireProjector.matchFinished(state: quitState, seat: .playerOne))
    let quitP2 = try #require(WireProjector.matchFinished(state: quitState, seat: .playerTwo))
    #expect(quitP1.outcome == .opponentWon)
    #expect(quitP1.reason == .forfeitQuit)
    #expect(quitP1.forfeitedBy == .you)
    #expect(quitP2.outcome == .youWon)
    #expect(quitP2.reason == .forfeitQuit)
    #expect(quitP2.forfeitedBy == .opponent)

    // 4. .forfeitMissedTurns (P2 misses 2 turns in a row -> P1 wins)
    let onlineRules = RuleSet.standardOnline
    var missedState = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.liberal),
      rules: onlineRules,
      schedule: schedule
    )
    (missedState, _) = try MatchReducer.reduce(
      state: missedState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    (missedState, _) = try MatchReducer.reduce(
      state: missedState, event: .turnTimedOut(turnIndex: 0))
    (missedState, _) = try MatchReducer.reduce(
      state: missedState,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    )
    (missedState, _) = try MatchReducer.reduce(
      state: missedState, event: .turnTimedOut(turnIndex: 1))

    let missedP1 = try #require(WireProjector.matchFinished(state: missedState, seat: .playerOne))
    let missedP2 = try #require(WireProjector.matchFinished(state: missedState, seat: .playerTwo))
    #expect(missedP1.outcome == .youWon)
    #expect(missedP1.reason == .forfeitMissedTurns)
    #expect(missedP1.forfeitedBy == .opponent)
    #expect(missedP2.outcome == .opponentWon)
    #expect(missedP2.reason == .forfeitMissedTurns)
    #expect(missedP2.forfeitedBy == .you)

    // 5. .doubleForfeit (both miss 2 turns in a row -> draw)
    var doubleState = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.liberal),
      rules: onlineRules,
      schedule: schedule
    )
    (doubleState, _) = try MatchReducer.reduce(
      state: doubleState, event: .turnTimedOut(turnIndex: 0))
    (doubleState, _) = try MatchReducer.reduce(
      state: doubleState, event: .turnTimedOut(turnIndex: 1))

    let doubleP1 = try #require(WireProjector.matchFinished(state: doubleState, seat: .playerOne))
    let doubleP2 = try #require(WireProjector.matchFinished(state: doubleState, seat: .playerTwo))
    #expect(doubleP1.outcome == .draw)
    #expect(doubleP1.reason == .doubleForfeit)
    #expect(doubleP1.forfeitedBy == nil)
    #expect(doubleP2.outcome == .draw)
    #expect(doubleP2.reason == .doubleForfeit)
    #expect(doubleP2.forfeitedBy == nil)
  }

  @Test("JoinQueueValidator validates complete 7-category bases, party qualification, and looks")
  func joinQueueValidation() {
    let fullBases: [TopicCategory: Ideology] = [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
      .landAndIndustry: .liberal,
      .healthAndWelfare: .moderate,
    ]
    let fullProfile = CategoryBaseProfile(bases: fullBases)
    let defaultParty = PoliticalPartyCatalog.bestMatch(for: fullProfile)

    // Valid (omitted stageLook defaults to standardBroadsheet, omitted partyId resolves bestMatch)
    let validResult = JoinQueueValidator.validate(JoinQueue(bases: fullBases, look: .boarMagnate))
    #expect(
      validResult
        == .valid(fullProfile, .boarMagnate, .standardBroadsheet, defaultParty)
    )

    // Explicit qualified partyId succeeds
    let maverickResult = JoinQueueValidator.validate(
      JoinQueue(
        bases: fullBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.grandMaverickCoalitionID
      ))
    #expect(
      maverickResult
        == .valid(
          fullProfile,
          .boarMagnate,
          .standardBroadsheet,
          PoliticalPartyCatalog.grandMaverickCoalition
        )
    )

    // Explicit unqualified partyId is rejected (anti-cheat: never silently downgraded)
    let unqualifiedResult = JoinQueueValidator.validate(
      JoinQueue(
        bases: fullBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.breadAndBarricadesID
      ))
    #expect(unqualifiedResult == .invalidParty)

    // Unknown partyId is rejected
    let unknownPartyResult = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: .boarMagnate, partyId: "shadow_cabal"))
    #expect(unknownPartyResult == .invalidParty)

    // Known Pass stage IDs are preserved intact so server ownership checks catch unowned gear
    let passStageResult = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: .boarMagnate, stageLook: .midnightGrandOpera))
    #expect(
      passStageResult
        == .valid(fullProfile, .boarMagnate, .midnightGrandOpera, defaultParty)
    )

    // Unknown future stage IDs fall back to free defaults rather than blocking online play
    let futureStage = StageLook(
      themeId: "future_neon_hall",
      podiumId: StageCatalog.grandOperaPodiumId,
      lightingId: "future_strobe"
    )
    let sanitizedResult = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: .boarMagnate, stageLook: futureStage))
    #expect(
      sanitizedResult
        == .valid(
          fullProfile,
          .boarMagnate,
          StageLook(
            themeId: StageCatalog.standardBroadsheetId,
            podiumId: StageCatalog.grandOperaPodiumId,
            lightingId: StageCatalog.parlorDaylightId
          ),
          defaultParty
        )
    )

    // Incomplete bases (6 of 7)
    var sixBases = fullBases
    sixBases.removeValue(forKey: .healthAndWelfare)
    let incompleteResult = JoinQueueValidator.validate(
      JoinQueue(bases: sixBases, look: .boarMagnate))
    #expect(incompleteResult == .incompleteBases)

    // Unknown look parts, unknown emotes, and out-of-gamut colors (never sanitized)
    var badLook = CandidateLook.boarMagnate
    badLook.head = "kraken"
    badLook.silkColor = "neon_chartreuse"
    badLook.dance = "moonwalk"
    badLook.setTintRGB(0x00FF00, for: .outfit)
    let invalidLookResult = JoinQueueValidator.validate(JoinQueue(bases: fullBases, look: badLook))
    #expect(
      invalidLookResult
        == .invalidLook(unknownParts: [
          "head": "kraken",
          "silkColor": "neon_chartreuse",
          "dance": "moonwalk",
          "outfit.color": "#00FF00",
        ])
    )
  }

  @Test("WireProjector prunes party bases to scheduled categories and forwards turn party bases")
  func v5PartyProjectionPrunesSittingOutCategories() throws {
    var rng = SeededRandomNumberGenerator(seed: 1926)
    let p1Profile = CategoryBaseProfile.uniform(.liberal)
    let p2Profile = CategoryBaseProfile.uniform(.conservative)
    let p1Party = PoliticalPartyCatalog.civicLanternLeague
    let p2Party = PoliticalPartyCatalog.brassLedgerUnion

    let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
    let scheduled = WireProjector.scheduledCategories(in: schedule)
    #expect(scheduled.count == 5)
    let sittingOut = Set(TopicCategory.allCases).subtracting(scheduled)
    #expect(sittingOut.count == 2)

    let state = MatchState(
      p1Bases: p1Profile,
      p2Bases: p2Profile,
      rules: .v5Online,
      schedule: schedule,
      p1PartyId: p1Party.id,
      p2PartyId: p2Party.id,
      p1PartyBases: p1Party.platformProfile(for: p1Profile),
      p2PartyBases: p2Party.platformProfile(for: p2Profile)
    )

    let p1Setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    #expect(p1Setup.yourPartyId == p1Party.id)
    #expect(p1Setup.opponentPartyId == p2Party.id)
    #expect(Set(try #require(p1Setup.yourPartyBases).keys) == scheduled)
    #expect(Set(try #require(p1Setup.opponentPartyBases).keys) == scheduled)
    for excluded in sittingOut {
      #expect(p1Setup.yourBases[excluded] == nil)
      #expect(p1Setup.opponentBases[excluded] == nil)
      #expect(p1Setup.yourPartyBases?[excluded] == nil)
      #expect(p1Setup.opponentPartyBases?[excluded] == nil)
    }

    let (s1, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: state.currentP1Base)
    )
    let (_, resolution) = try MatchReducer.reduce(
      state: s1,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: state.currentP2Base)
    )
    let resolved = try #require(resolution)
    let p1Turn = WireProjector.turnResult(resolved, for: .playerOne)
    let p2Turn = WireProjector.turnResult(resolved, for: .playerTwo)
    #expect(p1Turn.yourPartyBase == resolved.p1PartyBase)
    #expect(p1Turn.opponentPartyBase == resolved.p2PartyBase)
    #expect(p2Turn.yourPartyBase == resolved.p2PartyBase)
    #expect(p2Turn.opponentPartyBase == resolved.p1PartyBase)
  }

  @Test("WireProjector.stage projects each viewer's own 5-slot stage & UI plus opponent's podium")
  func stageProjectionAndForwardCompatibility() throws {
    let p1Stage = StageLook.midnightGrandOpera
    let p2Stage = StageLook.standardBroadsheet

    let p1Sees = WireProjector.stage(p1Stage: p1Stage, p2Stage: p2Stage, viewer: .playerOne)
    let p2Sees = WireProjector.stage(p1Stage: p1Stage, p2Stage: p2Stage, viewer: .playerTwo)

    // P1 sees 100% Midnight Grand Opera + Velvet Chrome + Gilded Pinwheel + their Opera podium + P2's Broadsheet podium
    #expect(p1Sees.host == .you)
    #expect(p1Sees.activeThemeId == StageCatalog.midnightGrandOperaId)
    #expect(p1Sees.activeLightingId == StageCatalog.gildedFootlightsId)
    #expect(p1Sees.activeChromeId == StageCatalog.velvetPlaybillChromeId)
    #expect(p1Sees.activePinwheelId == StageCatalog.gildedOperaPinwheelId)
    #expect(p1Sees.yourPodiumId == StageCatalog.grandOperaPodiumId)
    #expect(p1Sees.opponentPodiumId == StageCatalog.broadsheetLecternId)

    // P2 sees 100% their own Standard Broadsheet + Fine Cotton + Classic Pinwheel + P1's Opera podium
    #expect(p2Sees.host == .you)
    #expect(p2Sees.activeThemeId == StageCatalog.standardBroadsheetId)
    #expect(p2Sees.activeLightingId == StageCatalog.parlorDaylightId)
    #expect(p2Sees.activeChromeId == StageCatalog.fineCottonChromeId)
    #expect(p2Sees.activePinwheelId == StageCatalog.classicVellumPinwheelId)
    #expect(p2Sees.yourPodiumId == StageCatalog.broadsheetLecternId)
    #expect(p2Sees.opponentPodiumId == StageCatalog.grandOperaPodiumId)

    // Unknown future WireStageHost decodes cleanly instead of breaking MatchFound/MatchSnapshot
    let rawJSON = """
      {"host":"neutralArena","activeThemeId":"midnight_grand_opera","activeLightingId":"gilded_footlights","yourPodiumId":"broadsheet_lectern","opponentPodiumId":"grand_opera_podium"}
      """
    let decoded = try JSONDecoder().decode(WireMatchStage.self, from: Data(rawJSON.utf8))
    #expect(decoded.host == .unknown("neutralArena"))
    #expect(decoded.activeThemeId == StageCatalog.midnightGrandOperaId)

    // Round-trip encoding preserves known host values
    let encoded = try JSONEncoder().encode(p1Sees)
    let roundTripped = try JSONDecoder().decode(WireMatchStage.self, from: encoded)
    #expect(roundTripped == p1Sees)
  }
}
