import Foundation
import GameCore
import GameWire
import Testing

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
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  @Test("No ClientMessage payload contains userId, rating, or seed")
  func clientMessagesContainNoIdentityOrSeedFields() throws {
    let forbidden = ["userId", "rating", "seed"]
    let join = JoinQueue(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .reactionary,
      ],
      look: .boarMagnate
    )
    let submit = SubmitMove(turnIndex: 0, ideology: .radical)

    let mirroredPayloads: [Mirror] = [Mirror(reflecting: join), Mirror(reflecting: submit)]
    for mirror in mirroredPayloads {
      let labels = mirror.children.compactMap(\.label)
      for key in forbidden {
        #expect(!labels.contains(key))
      }
    }

    let messages: [ClientMessage] = [
      .joinQueue(join),
      .leaveQueue,
      .submitMove(submit),
      .quitMatch,
      .requestSnapshot,
    ]
    for (index, message) in messages.enumerated() {
      let json = try Self.sortedJSON(WireEnvelope(seq: index + 1, message: message))
      for key in forbidden {
        #expect(!json.contains("\"\(key)\""))
      }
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

  @Test("WireProjector.turnResult projects resolution symmetrically for both seats")
  func turnResultProjection() throws {
    let schedule = Self.makeSampleSchedule()
    let baseState = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.liberal),
      rules: .standardOnline,
      schedule: schedule
    )
    let (afterP1, _) = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    )
    let (_, resolution) = try MatchReducer.reduce(
      state: afterP1,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .liberal)
    )
    let resolved = try #require(resolution)

    let p1Result = WireProjector.turnResult(resolved, for: .playerOne)
    let p2Result = WireProjector.turnResult(resolved, for: .playerTwo)

    #expect(p1Result.turnIndex == 0)
    #expect(p1Result.promptId == "m1")
    #expect(p1Result.yourMove == .radical)
    #expect(p1Result.opponentMove == .liberal)
    #expect(p1Result.winner == .you)
    #expect(p1Result.yourDeltaHalfPoints == 4)
    #expect(p1Result.opponentDeltaHalfPoints == 0)

    #expect(p2Result.promptId == "m1")
    #expect(p2Result.yourMove == .liberal)
    #expect(p2Result.opponentMove == .radical)
    #expect(p2Result.winner == .opponent)
    #expect(p2Result.yourDeltaHalfPoints == 0)
    #expect(p2Result.opponentDeltaHalfPoints == 4)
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

  @Test("JoinQueueValidator validates complete bases and rejects incomplete bases or unknown looks")
  func joinQueueValidation() {
    let fullBases: [TopicCategory: Ideology] = [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
    ]

    // Valid
    let validResult = JoinQueueValidator.validate(JoinQueue(bases: fullBases, look: .boarMagnate))
    #expect(validResult == .valid(CategoryBaseProfile(bases: fullBases), .boarMagnate))

    // Incomplete bases (4 of 5)
    var fourBases = fullBases
    fourBases.removeValue(forKey: .celestialCustoms)
    let incompleteResult = JoinQueueValidator.validate(
      JoinQueue(bases: fourBases, look: .boarMagnate))
    #expect(incompleteResult == .incompleteBases)

    // Unknown look parts (never sanitized)
    var badLook = CandidateLook.boarMagnate
    badLook.face = "kraken"
    badLook.accessoryColor = "neon_chartreuse"
    let invalidLookResult = JoinQueueValidator.validate(JoinQueue(bases: fullBases, look: badLook))
    #expect(
      invalidLookResult
        == .invalidLook(unknownParts: [
          "face": "kraken",
          "accessoryColor": "neon_chartreuse",
        ])
    )
  }
}
