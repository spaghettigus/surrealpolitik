import Foundation
import GameCore

/// Rules both stores apply before writing, so the in-memory fake cannot drift from Postgres.
enum MatchValidation {
  struct OpeningPlan {
    let turn: NextTurnInput
    let p1Bases: CategoryBaseProfile
    let p2Bases: CategoryBaseProfile
  }

  static func plan(_ input: NewMatchInput) throws -> OpeningPlan {
    guard let limitMs = input.rules.turnTimeLimitMilliseconds, limitMs > 0 else {
      throw MatchStoreError.invalidRules("an online match needs a positive turn time limit")
    }
    let p1Bases = try pruned(input.playerOne.bases, to: input.schedule)
    let p2Bases = try pruned(input.playerTwo.bases, to: input.schedule)
    let state = MatchState(
      p1Bases: p1Bases, p2Bases: p2Bases, rules: input.rules, schedule: input.schedule)
    guard
      let turn = NextTurnInput(
        state: state, revealMs: input.introMs, graceMs: input.graceMs, turnTimeLimitMs: limitMs)
    else {
      throw MatchStoreError.invalidRules("the match has no first turn")
    }
    return OpeningPlan(turn: turn, p1Bases: p1Bases, p2Bases: p2Bases)
  }

  /// Keeps only the scheduled categories; the others are never stored.
  private static func pruned(
    _ profile: CategoryBaseProfile, to schedule: TopicSchedule
  ) throws -> CategoryBaseProfile {
    var bases: [TopicCategory: Ideology] = [:]
    for category in schedule.blocks.map(\.category) + [schedule.suddenDeathCategory] {
      guard let base = profile.bases[category] else {
        throw MatchStoreError.invalidRules("no base for scheduled category \(category.rawValue)")
      }
      bases[category] = base
    }
    return CategoryBaseProfile(bases: bases)
  }

  static func checkContinuation(_ write: TurnResolutionWrite) throws {
    if case .nextTurn(let next) = write.continuation,
      next.turnIndex != write.resolution.turnIndex + 1
    {
      throw MatchStoreError.turnStateConflict(
        "turn \(next.turnIndex) cannot follow turn \(write.resolution.turnIndex)")
    }
  }
}
