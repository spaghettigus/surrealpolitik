import Foundation
import GameCore
import Testing

@testable import App

@Suite("MatchRebuilder")
struct MatchRebuilderTests {
  private func played() async throws -> (bundle: PersistedMatchBundle, state: MatchState) {
    let store = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1_200)
    await store.addUser(p2, rating: 1_200)
    var room = try await Room(store: store, input: Fixtures.input(p1, p2))
    try await room.playIntoSuddenDeath()
    return (try await store.loadMatch(matchId: room.matchId), room.state)
  }

  @Test("Replays topics, misses, sudden death and a saved pick into the identical state")
  func identicalState() async throws {
    let (bundle, expected) = try await played()
    let rebuilt = try MatchRebuilder.rebuild(from: bundle)

    #expect(rebuilt == expected)
    // What that state must contain, so equality cannot pass on two empty states.
    #expect(rebuilt.phase == .awaitingMoves(turnIndex: 9, isSuddenDeath: true))
    #expect(rebuilt.history.count == 9)
    #expect(Set(rebuilt.history.map(\.category)) == Set(Fixtures.categories))
    #expect(rebuilt.pendingP2Move == .reactionary)
    #expect(rebuilt.pendingP1Move == nil)
    #expect(rebuilt.p1Anchor == .conservative)
    #expect(rebuilt.p1HalfPoints == 2)
    #expect(rebuilt.p2HalfPoints == 2)
  }

  @Test("Rows are replayed by turn index, whatever order they arrive in")
  func rowOrder() async throws {
    var (bundle, expected) = try await played()
    bundle.turns.reverse()
    #expect(try MatchRebuilder.rebuild(from: bundle) == expected)
  }

  enum Tamper: CaseIterable, Sendable {
    case p1Delta, p2Delta, p1Total, p2Total, p1Anchor, p2Anchor
    case gap, gapBeforeOpenTurn, missingOpenTurn, rowAfterOpenTurn, bothOpenPicks, illegalPick,
      wrongStatus
  }

  @Test("A row that disagrees with the replay is refused at its turn", arguments: Tamper.allCases)
  func tampered(_ tamper: Tamper) async throws {
    var (bundle, _) = try await played()
    var turnIndex = 4
    switch tamper {
    case .p1Delta: bundle.turns[4].result?.p1DeltaHalfPoints += 1
    case .p2Delta: bundle.turns[4].result?.p2DeltaHalfPoints += 1
    case .p1Total: bundle.turns[4].result?.p1TotalHalfPoints += 1
    case .p2Total: bundle.turns[4].result?.p2TotalHalfPoints += 1
    case .p1Anchor: bundle.turns[4].result?.p1AnchorAfter = .radical
    case .p2Anchor: bundle.turns[4].result?.p2AnchorAfter = .radical
    case .gap: bundle.turns.remove(at: 4)
    case .gapBeforeOpenTurn:
      bundle.turns[9].p2Move = nil
      bundle.turns[9].turnIndex = 11
      turnIndex = 9
    case .missingOpenTurn:
      bundle.turns.removeLast()
      turnIndex = 9
    case .rowAfterOpenTurn:
      var extra = bundle.turns[9]
      extra.turnIndex = 10
      bundle.turns.append(extra)
      turnIndex = 10
    case .bothOpenPicks:
      bundle.turns[9].p1Move = .conservative
      turnIndex = 9
    case .illegalPick: bundle.turns[4].p1Move = .radical
    case .wrongStatus:
      bundle.status = .finished
      turnIndex = 9
    }
    let error = #expect(throws: MatchStoreError.self) {
      try MatchRebuilder.rebuild(from: bundle)
    }
    guard case .replayMismatch(let failedTurn, _) = error else {
      Issue.record("expected replayMismatch, got \(String(describing: error))")
      return
    }
    #expect(failedTurn == turnIndex)
  }

  @Test("Rules from a newer build are refused")
  func futureRules() async throws {
    var (bundle, _) = try await played()
    bundle.rules = RuleSet(
      version: RuleSet.currentVersion + 1, turnTimeLimitMilliseconds: 15_000,
      forfeitAfterConsecutiveMisses: 2)
    #expect(
      throws: MatchStoreError.unsupportedRulesVersion(RuleSet.currentVersion + 1)
    ) {
      try MatchRebuilder.rebuild(from: bundle)
    }
  }
}
