import Foundation
import GameCore

/// Rules both stores apply before writing, so the in-memory fake cannot drift from Postgres.
enum MatchValidation {
  struct OpeningPlan {
    let turn: NextTurnInput
    let p1Bases: CategoryBaseProfile
    let p2Bases: CategoryBaseProfile
    let p1PartyBases: CategoryBaseProfile?
    let p2PartyBases: CategoryBaseProfile?
  }

  static func plan(_ input: NewMatchInput) throws -> OpeningPlan {
    guard let limitMs = input.rules.turnTimeLimitMilliseconds, limitMs > 0 else {
      throw MatchStoreError.invalidRules("an online match needs a positive turn time limit")
    }
    let p1Bases = try pruned(input.playerOne.bases, to: input.schedule)
    let p2Bases = try pruned(input.playerTwo.bases, to: input.schedule)
    let p1PartyBases = try input.playerOne.partyBases.map {
      try pruned($0, to: input.schedule, label: "party base")
    }
    let p2PartyBases = try input.playerTwo.partyBases.map {
      try pruned($0, to: input.schedule, label: "party base")
    }
    let state = MatchState(
      p1Bases: p1Bases, p2Bases: p2Bases, rules: input.rules, schedule: input.schedule,
      p1PartyId: input.playerOne.partyId, p2PartyId: input.playerTwo.partyId,
      p1PartyBases: p1PartyBases, p2PartyBases: p2PartyBases)
    guard
      let turn = NextTurnInput(
        state: state, revealMs: input.introMs, graceMs: input.graceMs, turnTimeLimitMs: limitMs)
    else {
      throw MatchStoreError.invalidRules("the match has no first turn")
    }
    return OpeningPlan(
      turn: turn, p1Bases: p1Bases, p2Bases: p2Bases,
      p1PartyBases: p1PartyBases, p2PartyBases: p2PartyBases)
  }

  /// Keeps only the scheduled categories; the others are never stored.
  private static func pruned(
    _ profile: CategoryBaseProfile, to schedule: TopicSchedule, label: String = "base"
  ) throws -> CategoryBaseProfile {
    var bases: [TopicCategory: Ideology] = [:]
    for category in schedule.blocks.map(\.category) + [schedule.suddenDeathCategory] {
      guard let base = profile.bases[category] else {
        throw MatchStoreError.invalidRules(
          "no \(label) for scheduled category \(category.rawValue)")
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
