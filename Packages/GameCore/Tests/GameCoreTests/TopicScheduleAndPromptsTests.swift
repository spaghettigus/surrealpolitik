import Foundation
import GameCore
import Testing

@Suite("TopicSchedule and Multi-Category Prompts")
struct TopicScheduleAndPromptsTests {
  @Test("Every TopicCategory has display/short names and >= 5 distinct prompts (>= 25 total)")
  func promptCatalogCoverage() {
    #expect(DebatePrompts.all.count >= 25)
    #expect(Set(DebatePrompts.all.map(\.id)).count == DebatePrompts.all.count)

    for category in TopicCategory.allCases {
      #expect(category.id == category.rawValue)
      #expect(!category.displayName.isEmpty)
      #expect(!category.shortName.isEmpty)
      let categoryPrompts = DebatePrompts.prompts(for: category)
      #expect(categoryPrompts.count >= 5)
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

    // Distinct categories across the 3 blocks
    let blockCategories = scheduleA.blocks.map(\.category)
    #expect(Set(blockCategories).count == 3)
    #expect(!blockCategories.contains(scheduleA.suddenDeathCategory))

    // Distinct prompts across all 9 standard turns
    #expect(Set(scheduleA.allStandardPrompts.map(\.id)).count == 9)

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

  @Test("CategoryBaseProfile and TopicSchedule round-trip through JSON Codable")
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
    let decoder = JSONDecoder()

    let decodedProfile = try decoder.decode(
      CategoryBaseProfile.self,
      from: try encoder.encode(profile)
    )
    #expect(decodedProfile == profile)

    var rng = SeededRandomNumberGenerator(seed: 77)
    let state = MatchState.start(p1Bases: profile, p2Bases: uniform, using: &rng)
    let decodedState = try decoder.decode(MatchState.self, from: try encoder.encode(state))
    #expect(decodedState == state)
  }
}
