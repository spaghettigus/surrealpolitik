import Foundation
import GameCore
import Testing

@Suite("RuleSet v4, Middle-Choice Auto-Pick, Fast-Forward, Absent-at-End & Fresh Rematch Draws")
struct RuleSetV4AndAutoPickTests {
  @Test("v4 presets have expected values while standardOffline/standardOnline remain legacy v3")
  func presetsAndLegacyCompatibility() {
    #expect(RuleSet.currentVersion == 5)

    #expect(RuleSet.standardOffline == RuleSet.legacyV3Offline)
    #expect(RuleSet.standardOnline == RuleSet.legacyV3Online)
    #expect(RuleSet.legacyV3Offline.version == 3)
    #expect(RuleSet.legacyV3Offline.standardTurns == 9)
    #expect(RuleSet.legacyV3Offline.targetHalfPoints == nil)
    #expect(RuleSet.legacyV3Offline.autoPickOnTimeout == false)
    #expect(RuleSet.legacyV3Offline.fastForwardAutoPickThreshold == nil)

    #expect(RuleSet.legacyV3Online.version == 3)
    #expect(RuleSet.legacyV3Online.turnTimeLimitMilliseconds == 15_000)
    #expect(RuleSet.legacyV3Online.forfeitAfterConsecutiveMisses == 2)
    #expect(RuleSet.legacyV3Online.autoPickOnTimeout == false)

    for preset in [
      RuleSet.v4Offline, RuleSet.v4Online, RuleSet.v4PracticeTimed, RuleSet.v4PracticeAccessible,
    ] {
      #expect(preset.version == 4)
      #expect(preset.categoriesPerMatch == 5)
      #expect(preset.questionsPerCategory == 3)
      #expect(preset.standardTurns == 15)
      #expect(preset.forfeitAfterConsecutiveMisses == nil)
      #expect(preset.targetHalfPoints == 24)
      #expect(preset.autoPickOnTimeout == true)
      #expect(preset.fastForwardAutoPickThreshold == 2)
    }

    #expect(RuleSet.v4Offline.turnTimeLimitMilliseconds == nil)
    #expect(RuleSet.v4Online.turnTimeLimitMilliseconds == 20_000)
    #expect(RuleSet.v4PracticeTimed.turnTimeLimitMilliseconds == 20_000)
    #expect(RuleSet.v4PracticeAccessible.turnTimeLimitMilliseconds == 45_000)
  }

  @Test(
    "Legacy v3 JSON for all 5 core types decodes cleanly and replays legacy v3 miss/forfeit rules")
  func legacyV3JsonDecodesAndReplaysCleanly() throws {
    let legacyRuleSetJSON = """
      {
        "version": 3,
        "categoriesPerMatch": 3,
        "questionsPerCategory": 3,
        "standardTurns": 9,
        "maxSuddenDeathTurns": 3,
        "baseWinHalfPoints": 4,
        "adjacentWinHalfPoints": 2,
        "farWinHalfPoints": 1,
        "missedTurnOpponentHalfPoints": 2,
        "samePickHalfPoints": 0,
        "turnTimeLimitMilliseconds": 15000,
        "enforceDialWindow": true,
        "forfeitAfterConsecutiveMisses": 2
      }
      """
    let decodedRules = try JSONDecoder().decode(
      RuleSet.self, from: Data(legacyRuleSetJSON.utf8))
    #expect(decodedRules == RuleSet.legacyV3Online)
    #expect(decodedRules.targetHalfPoints == nil)
    #expect(decodedRules.autoPickOnTimeout == false)
    #expect(decodedRules.fastForwardAutoPickThreshold == nil)

    // 2. TurnResolution without p1IsAutoPick/p2IsAutoPick
    let legacyResolutionJSON = """
      {
        "turnIndex": 0,
        "isSuddenDeath": false,
        "category": "monetarySurrealism",
        "p1Base": 0,
        "p2Base": 1,
        "p1Move": 0,
        "p2Move": 1,
        "p1AnchorAfter": 0,
        "p2AnchorAfter": 1,
        "p1DeltaHalfPoints": 4,
        "p2DeltaHalfPoints": 0,
        "p1TotalHalfPoints": 4,
        "p2TotalHalfPoints": 0
      }
      """
    let decodedRes = try JSONDecoder().decode(
      TurnResolution.self, from: Data(legacyResolutionJSON.utf8))
    #expect(decodedRes.p1IsAutoPick == false)
    #expect(decodedRes.p2IsAutoPick == false)

    // 3. VisibleTurnResolution without yourMoveWasAutoPick/opponentMoveWasAutoPick
    let legacyVisibleResJSON = """
      {
        "turnIndex": 0,
        "isSuddenDeath": false,
        "category": "monetarySurrealism",
        "yourBase": 0,
        "opponentBase": 1,
        "yourMove": 0,
        "opponentMove": 1,
        "yourAnchorAfter": 0,
        "opponentAnchorAfter": 1,
        "yourDeltaHalfPoints": 4,
        "opponentDeltaHalfPoints": 0,
        "yourTotalHalfPoints": 4,
        "opponentTotalHalfPoints": 0,
        "winner": "you"
      }
      """
    let decodedVisRes = try JSONDecoder().decode(
      VisibleTurnResolution.self, from: Data(legacyVisibleResJSON.utf8))
    #expect(decodedVisRes.yourMoveWasAutoPick == false)
    #expect(decodedVisRes.opponentMoveWasAutoPick == false)

    // 4. MatchState stripped of all v4 keys decodes and replays legacy v3 miss+forfeit rules
    let freshV3 = MatchState(p1Base: .radical, p2Base: .liberal, rules: decodedRules)
    let rawStateObj = try #require(
      JSONSerialization.jsonObject(with: JSONEncoder().encode(freshV3)) as? [String: Any])
    var legacyStateDict = rawStateObj
    legacyStateDict.removeValue(forKey: "p1ConsecutiveAutoPicks")
    legacyStateDict.removeValue(forKey: "p2ConsecutiveAutoPicks")
    legacyStateDict.removeValue(forKey: "p1ReturnedFromAbsence")
    legacyStateDict.removeValue(forKey: "p2ReturnedFromAbsence")
    let legacyStateData = try JSONSerialization.data(withJSONObject: legacyStateDict)
    var decodedState = try JSONDecoder().decode(MatchState.self, from: legacyStateData)
    #expect(decodedState.p1ConsecutiveAutoPicks == 0)
    #expect(decodedState.p1ReturnedFromAbsence == false)

    // Replay legacy v3: P1 submits, P2 misses twice -> +2/+2 legacy miss score & forfeitMissedTurns
    decodedState = try MatchReducer.reduce(
      state: decodedState, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    let (afterMiss1, miss1Res) = try MatchReducer.reduce(
      state: decodedState, event: .turnTimedOut(turnIndex: 0))
    #expect(miss1Res?.p2Move == nil)
    #expect(miss1Res?.p1DeltaHalfPoints == 2)
    #expect(afterMiss1.isFinished == false)

    let afterP1T1 = try MatchReducer.reduce(
      state: afterMiss1, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    ).state
    let (afterMiss2, _) = try MatchReducer.reduce(
      state: afterP1T1, event: .turnTimedOut(turnIndex: 1))
    #expect(afterMiss2.phase == .finished(.winner(.playerOne)))
    #expect(afterMiss2.endReason == .forfeitMissedTurns)
    #expect(afterMiss2.forfeitedBy == .playerTwo)

    // 5. PlayerVisibleMatchState stripped of all v4 keys decodes cleanly
    let rawVisObj = try #require(
      JSONSerialization.jsonObject(
        with: JSONEncoder().encode(freshV3.visibleState(for: .playerOne)))
        as? [String: Any])
    var legacyVisDict = rawVisObj
    legacyVisDict.removeValue(forKey: "myConsecutiveAutoPicks")
    legacyVisDict.removeValue(forKey: "opponentConsecutiveAutoPicks")
    legacyVisDict.removeValue(forKey: "myFastForwardActive")
    legacyVisDict.removeValue(forKey: "opponentFastForwardActive")
    legacyVisDict.removeValue(forKey: "targetHalfPoints")
    let decodedVisState = try JSONDecoder().decode(
      PlayerVisibleMatchState.self,
      from: JSONSerialization.data(withJSONObject: legacyVisDict))
    #expect(decodedVisState.myConsecutiveAutoPicks == 0)
    #expect(decodedVisState.opponentFastForwardActive == false)
    #expect(decodedVisState.targetHalfPoints == nil)
  }

  @Test("targetHalfPoints ends match immediately on knockout victory")
  func earlyVictoryAtTargetHalfPoints() throws {
    let rules = RuleSet(
      version: 4,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      enforceDialWindow: false,
      targetHalfPoints: 8,  // First to 4.0 pts
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2
    )
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)

    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .liberal)
    ).state
    #expect(!state.isFinished)
    #expect(state.p1HalfPoints == 4)

    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .liberal)
    ).state
    #expect(state.phase == .finished(.winner(.playerOne)))
    #expect(state.endReason == .completed)
    #expect(state.history.count == 2)
  }

  @Test(
    "Auto-pick fast-forward resolves without stalling rival, playerReturned restores timer even when rival picks first, and replay stays commutative"
  )
  func autoPickFastForwardAndReturningPlayerFlow() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: .v4Online)

    // Turn 0: P1 submits, P2 times out -> P2 auto-picks middle choice (liberal)
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    #expect(MatchReducer.shouldFastForwardResolve(state: state) == false)
    let (s1, r1) = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 0))
    state = s1
    #expect(r1?.p2Move == .liberal)
    #expect(r1?.p1IsAutoPick == false)
    #expect(r1?.p2IsAutoPick == true)
    #expect(r1?.visible(for: .playerOne).opponentMoveWasAutoPick == true)
    #expect(r1?.visible(for: .playerTwo).yourMoveWasAutoPick == true)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 1)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)

    // Turn 1: P1 submits, P2 times out a 2nd time -> fast-forward activates for P2
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 1)).state
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 2)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == true)
    #expect(state.visibleState(for: .playerOne).opponentFastForwardActive == true)
    #expect(state.visibleState(for: .playerTwo).myFastForwardActive == true)

    // Turn 2: P2 is still absent -> P1 submits -> shouldFastForwardResolve == true -> room triggers immediate timeout
    let (s2Pending, r2Pending) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 2, ideology: .radical))
    #expect(r2Pending == nil)
    #expect(MatchReducer.shouldFastForwardResolve(state: s2Pending) == true)
    let (s3, r3) = try MatchReducer.reduce(state: s2Pending, event: .turnTimedOut(turnIndex: 2))
    state = s3
    #expect(r3?.p2Move == .liberal)
    #expect(r3?.p2IsAutoPick == true)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 3)
    #expect(state.currentTurnIndex == 3)

    // Turn 3 (CRITICAL): P2 reconnects (.playerReturned) and P1 submits FIRST in 1s!
    // Fast-forward MUST be waived so P2 is NOT locked out with staleTurn when picking at 3s.
    state = try MatchReducer.reduce(
      state: state, event: .playerReturned(seat: .playerTwo, turnIndex: 3)
    ).state
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)
    // Absence count remains 3 until P2 actually casts a real ballot!
    #expect(state.isAbsentForEndRule(for: .playerTwo) == true)

    let (s3P1First, r3P1First) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 3, ideology: .radical))
    #expect(r3P1First == nil)
    #expect(MatchReducer.shouldFastForwardResolve(state: s3P1First) == false)

    // P2 submits at 3s -> resolves normally with BOTH real moves and clears P2's absence count!
    let (s4, r4) = try MatchReducer.reduce(
      state: s3P1First, event: .submitMove(seat: .playerTwo, turnIndex: 3, ideology: .moderate))
    state = s4
    #expect(r4?.p1Move == .radical)
    #expect(r4?.p2Move == .moderate)
    #expect(r4?.p2IsAutoPick == false)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 0)
    #expect(state.isAbsentForEndRule(for: .playerTwo) == false)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)
  }

  @Test(
    "playerReturned followed by another timeout resumes fast-forward and preserves absent-at-end status"
  )
  func playerReturnedThenStillTimesOut() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: .v4Online)
    for t in 0..<2 {
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .radical)
      ).state
      state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: t)).state
    }
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == true)

    state = try MatchReducer.reduce(
      state: state, event: .playerReturned(seat: .playerTwo, turnIndex: 2)
    ).state
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)

    // P1 submits, P2 STILL times out -> fast-forward resumes on Turn 3
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 2, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 2)).state
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 3)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == true)
    #expect(state.isAbsentForEndRule(for: .playerTwo) == true)
  }

  @Test(
    "Absent-at-end forfeits even when ahead on points; single-turn lag on final turn does NOT forfeit"
  )
  func absentAtEndVsSingleLag() throws {
    let rules = RuleSet(
      version: 4,
      categoriesPerMatch: 1,
      questionsPerCategory: 4,
      standardTurns: 4,
      enforceDialWindow: false,
      targetHalfPoints: 24,
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2
    )

    // Case A: P1 builds an 8-0 lead, then goes absent for final 2 turns -> P1 forfeits!
    var absentState = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
    for t in 0..<2 {
      absentState = try MatchReducer.reduce(
        state: absentState, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .radical)
      ).state
      absentState = try MatchReducer.reduce(
        state: absentState, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .liberal)
      ).state
    }
    for t in 2..<4 {
      absentState = try MatchReducer.reduce(
        state: absentState, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .liberal)
      ).state
      absentState = try MatchReducer.reduce(
        state: absentState, event: .turnTimedOut(turnIndex: t)
      ).state
    }
    #expect(absentState.p1HalfPoints > absentState.p2HalfPoints)
    #expect(absentState.phase == .finished(.winner(.playerTwo)))
    #expect(absentState.endReason == .forfeitMissedTurns)
    #expect(absentState.forfeitedBy == .playerOne)

    // Case B: P1 only lags on the final turn (1 consecutive auto-pick < 2) -> P1 wins normally!
    var singleLagState = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
    for t in 0..<3 {
      singleLagState = try MatchReducer.reduce(
        state: singleLagState,
        event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .radical)
      ).state
      singleLagState = try MatchReducer.reduce(
        state: singleLagState,
        event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .liberal)
      ).state
    }
    singleLagState = try MatchReducer.reduce(
      state: singleLagState, event: .submitMove(seat: .playerTwo, turnIndex: 3, ideology: .liberal)
    ).state
    singleLagState = try MatchReducer.reduce(
      state: singleLagState, event: .turnTimedOut(turnIndex: 3)
    ).state
    #expect(singleLagState.consecutiveAutoPicks(for: .playerOne) == 1)
    #expect(singleLagState.phase == .finished(.winner(.playerOne)))
    #expect(singleLagState.endReason == .completed)
    #expect(singleLagState.forfeitedBy == nil)
  }

  @Test("Both players absent triggers immediate doubleForfeit draw")
  func bothAbsentDoubleForfeit() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: .v4Online)
    state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 0)).state
    #expect(!state.isFinished)
    state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 1)).state
    #expect(state.phase == .finished(.draw))
    #expect(state.endReason == .doubleForfeit)
    #expect(state.forfeitedBy == nil)
  }

  @Test("Best-of-3 15-turn series draws 45 100% unique prompts using excludedPromptIds")
  func fullBestOf3Draws45UniquePrompts() {
    var rng = SeededRandomNumberGenerator(seed: 2026)
    var seenIds: Set<String> = []

    for game in 1...3 {
      let state = MatchState.start(
        p1Base: .radical,
        p2Base: .moderate,
        rules: .v4Online,
        using: &rng,
        excludedPromptIds: seenIds
      )
      let gamePromptIds = state.schedule.allStandardPrompts.map(\.id)
      #expect(gamePromptIds.count == 15, "Game \(game) should draw 15 standard prompts")
      for id in gamePromptIds {
        #expect(!seenIds.contains(id), "Duplicate prompt \(id) drawn in Game \(game)")
        seenIds.insert(id)
      }
    }

    #expect(seenIds.count == 45)
  }

  @Test(
    "Partial excludedPromptIds exhaustion (1-2 unseen left after Sudden Death) never repeats prompts within a match"
  )
  func partialExclusionNeverRepeatsIntraMatch() throws {
    var rng = SeededRandomNumberGenerator(seed: 9001)
    let categoryPrompts = DebatePrompts.prompts(for: .monetarySurrealism)
    #expect(categoryPrompts.count == 9)

    // Exclude 8 of 9 prompts in monetarySurrealism (leaving exactly 1 unseen, simulating Game 1 + 2 SD turns + Game 2)
    let unseenPrompt = try #require(categoryPrompts.last)
    let excluded = Set(categoryPrompts.dropLast().map(\.id))

    let schedule = DebatePrompts.drawSchedule(
      categoriesCount: 5,
      questionsPerCategory: 3,
      totalStandardTurns: 15,
      suddenDeathTurns: 3,
      using: &rng,
      excludedPromptIds: excluded,
      preferredCategories: [.monetarySurrealism]
    )

    // All 15 standard prompts + 3 sudden death prompts = 18 distinct prompts within the match!
    let all18 = schedule.allStandardPrompts + schedule.suddenDeathPrompts
    #expect(all18.count == 18)
    #expect(Set(all18.map(\.id)).count == 18)

    // And the 1 remaining unseen prompt in monetarySurrealism MUST be included in that block!
    let monetaryBlock = try #require(schedule.blocks.first { $0.category == .monetarySurrealism })
    #expect(monetaryBlock.prompts.count == 3)
    #expect(Set(monetaryBlock.prompts.map(\.id)).count == 3)
    #expect(monetaryBlock.prompts.contains(where: { $0.id == unseenPrompt.id }))
  }
}
