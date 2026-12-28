import Foundation
import GameCore
import Testing

@Suite("TopicSchedule and Multi-Category Prompts")
struct TopicScheduleAndPromptsTests {
  @Test("Every TopicCategory has display/short names and >= 6 distinct prompts (>= 30 total)")
  func promptCatalogCoverage() {
    #expect(DebatePrompts.all.count >= 30)
    #expect(Set(DebatePrompts.all.map(\.id)).count == DebatePrompts.all.count)

    for category in TopicCategory.allCases {
      #expect(category.id == category.rawValue)
      #expect(!category.displayName.isEmpty)
      #expect(!category.shortName.isEmpty)
      let categoryPrompts = DebatePrompts.prompts(for: category)
      #expect(categoryPrompts.count >= 6)
      #expect(categoryPrompts.allSatisfy { $0.category == category })
    }
  }

  @Test("drawSchedule produces deterministic 3x3=9 schedule with lookahead and sudden death")
  func deterministicScheduleAndLookahead() throws {
    var rngA = SeededRandomNumberGenerator(seed: 2026)
    var rngB = SeededRandomNumberGenerator(seed: 2026)
    let scheduleA = DebatePrompts.drawSchedule(
      categoriesCount: 3,
      questionsPerCategory: 3,
      suddenDeathTurns: 3,
      using: &rngA
    )
    let scheduleB = DebatePrompts.drawSchedule(
      categoriesCount: 3,
      questionsPerCategory: 3,
      suddenDeathTurns: 3,
      using: &rngB
    )
    #expect(scheduleA == scheduleB)
    #expect(scheduleA.blocks.count == 3)
    #expect(scheduleA.standardTurnCount == 9)
    #expect(scheduleA.allStandardPrompts.count == 9)
    #expect(scheduleA.suddenDeathPrompts.count == 3)

    // Distinct categories across the 3 blocks; sudden death stays on the final scheduled category
    let blockCategories = scheduleA.blocks.map(\.category)
    #expect(Set(blockCategories).count == 3)
    #expect(scheduleA.suddenDeathCategory == blockCategories.last)

    // Distinct prompts across all 9 standard + 3 sudden-death turns (12 unique IDs total)
    #expect(Set(scheduleA.allStandardPrompts.map(\.id)).count == 9)
    #expect(Set(scheduleA.suddenDeathPrompts.map(\.id)).count == 3)
    let all12 = scheduleA.allStandardPrompts + scheduleA.suddenDeathPrompts
    #expect(Set(all12.map(\.id)).count == 12)

    // Turn positions, categories, and remaining-turn countdowns
    for turn in 0..<9 {
      let pos = try #require(scheduleA.questionPosition(forTurn: turn))
      #expect(pos.blockIndex == turn / 3)
      #expect(pos.questionIndex == turn % 3)
      #expect(pos.questionsInBlock == 3)
      #expect(scheduleA.category(forTurn: turn) == blockCategories[turn / 3])
      #expect(scheduleA.prompt(forTurn: turn) == scheduleA.allStandardPrompts[turn])
      #expect(scheduleA.turnsRemainingInCurrentCategory(atTurn: turn) == 3 - (turn % 3))
    }

    // Upcoming category lookahead
    let up0 = try #require(scheduleA.upcomingCategory(afterTurn: 0))
    #expect(up0.category == blockCategories[1])
    #expect(up0.turnsUntilStart == 3)

    let up2 = try #require(scheduleA.upcomingCategory(afterTurn: 2))
    #expect(up2.category == blockCategories[1])
    #expect(up2.turnsUntilStart == 1)

    let up5 = try #require(scheduleA.upcomingCategory(afterTurn: 5))
    #expect(up5.category == blockCategories[2])
    #expect(up5.turnsUntilStart == 1)

    // Final block and sudden death have no upcoming category
    #expect(scheduleA.upcomingCategory(afterTurn: 6) == nil)
    #expect(scheduleA.upcomingCategory(afterTurn: 8) == nil)
    #expect(scheduleA.upcomingCategory(afterTurn: 9) == nil)

    // Sudden death turns
    #expect(scheduleA.questionPosition(forTurn: 9) == nil)
    #expect(scheduleA.category(forTurn: 9) == scheduleA.suddenDeathCategory)
    #expect(scheduleA.prompt(forTurn: 9) == scheduleA.suddenDeathPrompts[0])
    #expect(scheduleA.turnsRemainingInCurrentCategory(atTurn: 9) == 1)
    #expect(scheduleA.prompt(forTurn: 12) == nil)
  }

  @Test("Schedule reconciles standardTurns overrides, partial pools, and empty pools cleanly")
  func scheduleReconciliationAndEdgeCases() throws {
    // 1. standardTurns override < 3x3 (e.g. 5 turns)
    var rng5 = SeededRandomNumberGenerator(seed: 5)
    let rules5 = RuleSet(standardTurns: 5, maxSuddenDeathTurns: 3)
    let state5 = MatchState.start(p1Base: .radical, p2Base: .moderate, rules: rules5, using: &rng5)
    #expect(state5.schedule.standardTurnCount == 5)
    #expect(state5.schedule.suddenDeathPrompts.count == 3)
    for turn in 0..<5 {
      #expect(state5.schedule.prompt(forTurn: turn, isSuddenDeath: false) != nil)
    }
    #expect(state5.schedule.prompt(forTurn: 5, isSuddenDeath: false) == nil)
    #expect(
      state5.schedule.prompt(forTurn: 5, isSuddenDeath: true, standardTurns: 5)
        == state5.schedule.suddenDeathPrompts[0]
    )

    // 2. standardTurns override > 3x3 (e.g. 12 turns)
    var rng12 = SeededRandomNumberGenerator(seed: 12)
    let rules12 = RuleSet(standardTurns: 12, maxSuddenDeathTurns: 3)
    let state12 = MatchState.start(
      p1Base: .radical, p2Base: .moderate, rules: rules12, using: &rng12)
    #expect(state12.schedule.standardTurnCount == 12)
    #expect(state12.schedule.suddenDeathPrompts.count == 3)
    for turn in 0..<12 {
      #expect(state12.schedule.prompt(forTurn: turn, isSuddenDeath: false) != nil)
    }
    #expect(
      state12.schedule.prompt(forTurn: 12, isSuddenDeath: true, standardTurns: 12)
        == state12.schedule.suddenDeathPrompts[0]
    )

    // 3. Partial 2-category pool with default 3x3=9 rules still fills all 9 standard + 3 SD turns
    let twoCategoryPool =
      DebatePrompts.prompts(for: .monetarySurrealism)
      + DebatePrompts.prompts(for: .impossibleTransit)
    var rngPartial = SeededRandomNumberGenerator(seed: 99)
    let statePartial = MatchState.start(
      p1Base: .radical,
      p2Base: .liberal,
      rules: RuleSet(),
      using: &rngPartial,
      promptPool: twoCategoryPool
    )
    #expect(statePartial.schedule.standardTurnCount == 9)
    #expect(statePartial.schedule.suddenDeathPrompts.count == 3)

    // 4. Empty schedule / empty pool stays safe without crashing
    let emptySchedule = TopicSchedule(
      blocks: [],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: []
    )
    #expect(emptySchedule.standardTurnCount == 0)
    #expect(emptySchedule.prompt(forTurn: 0, isSuddenDeath: false) == nil)
    #expect(emptySchedule.prompt(forTurn: 0, isSuddenDeath: true, standardTurns: 0) == nil)
    #expect(emptySchedule.upcomingCategory(afterTurn: 0) == nil)
    #expect(emptySchedule.turnsRemainingInCurrentCategory(atTurn: 0) == 1)
  }

  @Test("CategoryBaseProfile encodes as a JSON object and mid-match MatchState round-trips")
  func codableRoundTrip() throws {
    let profile = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .conservative,
        .publicSpectacle: .liberal,
      ],
      defaultBase: .reactionary
    )
    #expect(profile.base(for: .monetarySurrealism) == .radical)
    #expect(profile.base(for: .parlorBureaucracy) == .reactionary)

    let uniform = CategoryBaseProfile.uniform(.moderate)
    for category in TopicCategory.allCases {
      #expect(uniform.base(for: category) == .moderate)
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let decoder = JSONDecoder()

    let profileData = try encoder.encode(profile)
    let profileJSON = try #require(String(data: profileData, encoding: .utf8))
    // CodingKeyRepresentable ensures dictionary encodes as a JSON object, not an array
    #expect(profileJSON.contains("\"bases\":{"))
    #expect(profileJSON.contains("\"monetarySurrealism\":0"))

    let decodedProfile = try decoder.decode(CategoryBaseProfile.self, from: profileData)
    #expect(decodedProfile == profile)

    // Mid-match MatchState with resolved history, moved anchors, and one pending move
    var rng = SeededRandomNumberGenerator(seed: 77)
    var state = MatchState.start(p1Bases: profile, p2Bases: uniform, using: &rng)
    let p1First = state.p1Anchor.shifted(by: 1)
    let p2First = state.p2Anchor.shifted(by: -1)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: p1First)
    )
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: p2First)
    )
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: state.p1Anchor)
    )
    #expect(state.history.count == 1)
    #expect(state.pendingP1Move == state.p1Anchor)
    #expect(state.pendingP2Move == nil)

    let decodedState = try decoder.decode(MatchState.self, from: try encoder.encode(state))
    #expect(decodedState == state)
  }
}
