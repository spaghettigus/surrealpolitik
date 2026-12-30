import Foundation
import GameCore
import Testing

@Suite("RuleSet v4, Middle-Choice Auto-Pick, Fast-Forward, Absent-at-End & Fresh Rematch Draws")
struct RuleSetV4AndAutoPickTests {
  @Test("v4 presets have expected values while standardOffline/standardOnline remain legacy v3")
  func presetsAndLegacyCompatibility() {
    #expect(RuleSet.currentVersion == 4)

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

  @Test("Legacy v3 JSON without v4 fields decodes cleanly with v3 defaults")
  func legacyV3JsonDecodesCleanly() throws {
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

    // TurnResolution without p1IsAutoPick/p2IsAutoPick decodes as false/false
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

    // Turn 0: P1 plays radical (base, defeats liberal) -> +4 half-pts
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .liberal)
    ).state
    #expect(!state.isFinished)
    #expect(state.p1HalfPoints == 4)

    // Turn 1: P1 plays radical again -> +4 half-pts -> total 8 == targetHalfPoints!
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
    "Middle-choice auto-pick submits anchor on timeout, triggers fast-forward after 2, and resets on manual return"
  )
  func autoPickFastForwardAndReturn() throws {
    var state = MatchState(p1Base: .radical, p2Base: .liberal, rules: .v4Online)
    // P1 anchor = radical, P2 anchor = liberal. radical defeats liberal (+4 for P1).

    // Turn 0: P1 submits radical, P2 times out -> P2 auto-picks middle choice (liberal)
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    let (s1, r1) = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 0))
    state = s1
    #expect(r1?.p1Move == .radical)
    #expect(r1?.p2Move == .liberal)
    #expect(r1?.p1IsAutoPick == false)
    #expect(r1?.p2IsAutoPick == true)
    #expect(r1?.visible(for: .playerOne).opponentMoveWasAutoPick == true)
    #expect(r1?.visible(for: .playerTwo).yourMoveWasAutoPick == true)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 1)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)

    // Turn 1: P1 submits radical, P2 times out a 2nd time -> fast-forward activates for P2
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .radical)
    ).state
    state = try MatchReducer.reduce(state: state, event: .turnTimedOut(turnIndex: 1)).state
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 2)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == true)
    #expect(state.visibleState(for: .playerOne).opponentFastForwardActive == true)
    #expect(state.visibleState(for: .playerTwo).myFastForwardActive == true)

    // Turn 2: P1 submits radical -> IMMEDIATELY resolves without waiting for timeout!
    let (s3, r3) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 2, ideology: .radical))
    state = s3
    #expect(r3 != nil)
    #expect(r3?.p2Move == .liberal)
    #expect(r3?.p2IsAutoPick == true)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 3)
    #expect(state.currentTurnIndex == 3)

    // Turn 3: Returning absent player (P2) submits FIRST -> must NOT fast-forward active P1!
    let (s4a, r4a) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 3, ideology: .moderate))
    state = s4a
    #expect(r4a == nil)
    #expect(state.currentTurnIndex == 3)

    // Active P1 now submits -> resolves normally and resets P2's consecutiveAutoPicks to 0!
    let (s4b, r4b) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 3, ideology: .radical))
    state = s4b
    #expect(r4b != nil)
    #expect(r4b?.p2IsAutoPick == false)
    #expect(state.consecutiveAutoPicks(for: .playerTwo) == 0)
    #expect(state.isFastForwardAutoPick(for: .playerTwo) == false)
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

    // Case A: P1 builds a huge lead (8-0), then goes absent for final 2 turns -> P1 forfeits!
    var absentState = MatchState(p1Base: .radical, p2Base: .liberal, rules: rules)
    for t in 0..<2 {
      absentState = try MatchReducer.reduce(
        state: absentState, event: .submitMove(seat: .playerOne, turnIndex: t, ideology: .radical)
      ).state
      absentState = try MatchReducer.reduce(
        state: absentState, event: .submitMove(seat: .playerTwo, turnIndex: t, ideology: .liberal)
      ).state
    }
    // Turns 2 & 3: P1 times out (auto-picks radical, still beating liberal!), P2 submits liberal.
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
}
