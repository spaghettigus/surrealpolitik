import Foundation

public enum MatchStoreError: Error, Equatable, Sendable {
  /// The `room_epoch` fence matched no row: another owner holds the match, or it has finished.
  case fencedOut
  case userAlreadyInActiveMatch(userId: UUID)
  case matchNotFound
  case matchNotInProgress
  case invalidRules(String)
  case turnStateConflict(String)
  case replayMismatch(turnIndex: Int, detail: String)
  case invalidStoredData(String)
  /// Written by a newer server than this one. The match is healthy; that server must run it.
  case unsupportedRulesVersion(Int)
  /// The match could not be rebuilt, so the store ended it without a result.
  case matchVoided
}

/// Durable match storage. No database types cross this boundary.
public protocol MatchStore: Sendable {
  /// W0: season, match, both seats and the open turn 0, in one transaction.
  func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord
  /// W1: the first pick of a turn, committed before it is acknowledged.
  func recordFirstPick(_ write: FirstPickWrite) async throws
  /// W2: resolves the open turn, then opens the next turn or finishes the match.
  func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt
  /// W3: deletes the open turn and finishes the match against the quitter.
  func recordQuitForfeit(_ write: QuitForfeitWrite) async throws
  /// Bumps the room epoch, rebuilds the match and restarts the open turn's timer.
  ///
  /// A match this server should understand but cannot rebuild is ended as voided, which frees its
  /// players, and `matchVoided` is thrown. So a change to the shape of stored `rules` or `schedule`
  /// must raise `RuleSet.currentVersion`: an older server still running then throws
  /// `unsupportedRulesVersion` and leaves the match alone instead of voiding it.
  func takeoverMatch(
    matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
  ) async throws -> TakeoverResult

  func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle
  func findActiveMatch(for userId: UUID) async throws -> UUID?
  /// In-progress matches whose open turn is past its deadline by more than `slackSeconds`.
  func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID]
  func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser?
  func loadUserRating(userId: UUID) async throws -> Int?
}
