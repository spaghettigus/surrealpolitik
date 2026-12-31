import Foundation
import GameCore

/// Rules both stores apply before writing, so the in-memory fake cannot drift from Postgres.
enum MatchValidation {
  struct OpeningPlan {
    let turn: NextTurnInput
    let p1Bases: CategoryBaseProfile
    let p2Bases: CategoryBaseProfile
    let p1PartyId: String?
    let p2PartyId: String?
    let p1PartyBases: CategoryBaseProfile?
    let p2PartyBases: CategoryBaseProfile?
  }

  static func plan(_ input: NewMatchInput) throws -> OpeningPlan {
    guard let limitMs = input.rules.turnTimeLimitMilliseconds, limitMs > 0 else {
      throw MatchStoreError.invalidRules("an online match needs a positive turn time limit")
    }
    let allowAnyParty = input.matchOrigin == .friendMatch
    let p1Party = try resolveParty(
      for: input.playerOne, rules: input.rules, schedule: input.schedule,
      allowAnyParty: allowAnyParty)
    let p2Party = try resolveParty(
      for: input.playerTwo, rules: input.rules, schedule: input.schedule,
      allowAnyParty: allowAnyParty)
    let p1Bases = try pruned(input.playerOne.bases, to: input.schedule)
    let p2Bases = try pruned(input.playerTwo.bases, to: input.schedule)
    let state = MatchState(
      p1Bases: p1Bases, p2Bases: p2Bases, rules: input.rules, schedule: input.schedule,
      p1PartyId: p1Party.partyId, p2PartyId: p2Party.partyId,
      p1PartyBases: p1Party.partyBases, p2PartyBases: p2Party.partyBases)
    guard
      let turn = NextTurnInput(
        state: state, revealMs: input.introMs, graceMs: input.graceMs, turnTimeLimitMs: limitMs)
    else {
      throw MatchStoreError.invalidRules("the match has no first turn")
    }
    return OpeningPlan(
      turn: turn, p1Bases: p1Bases, p2Bases: p2Bases,
      p1PartyId: p1Party.partyId, p2PartyId: p2Party.partyId,
      p1PartyBases: p1Party.partyBases, p2PartyBases: p2Party.partyBases)
  }

  private static func resolveParty(
    for player: NewMatchPlayer,
    rules: RuleSet,
    schedule: TopicSchedule,
    allowAnyParty: Bool
  ) throws -> (partyId: String?, partyBases: CategoryBaseProfile?) {
    if let explicitPartyBases = player.partyBases {
      return (
        player.partyId,
        try pruned(explicitPartyBases, to: schedule, label: "party base")
      )
    }
    if rules.useDualPartyScoring {
      let party: PoliticalParty
      if allowAnyParty, let requestedId = player.partyId {
        guard let matched = PoliticalPartyCatalog.party(id: requestedId) else {
          throw MatchStoreError.invalidParty
        }
        party = matched
      } else {
        party = PoliticalPartyCatalog.resolve(partyId: player.partyId, for: player.bases)
      }
      let fullPartyBases = party.platformProfile(for: player.bases)
      return (
        party.id,
        try pruned(fullPartyBases, to: schedule, label: "party base")
      )
    }
    return (player.partyId, nil)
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
