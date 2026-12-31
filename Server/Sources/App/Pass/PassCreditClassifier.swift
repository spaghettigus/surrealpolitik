import Foundation
import GameCore

/// Shared server-side Pass credit classification used identically by `PostgresMatchStore`
/// and `InMemoryMatchStore`. Strictly isolated from Elo rating math.
enum PassCreditClassifier {
  /// Minimum resolved turns required for a remaining player to receive credit after an opponent
  /// forfeits (prevents instant-quit win trading while rewarding genuine matches).
  static let minimumResolvedTurnsForOpponentForfeit = 2

  static func outcome(
    for seat: PlayerSeat,
    matchOutcome: MatchOutcome,
    endReason: MatchEndReason,
    resolvedTurns: Int
  ) -> MatchPassOutcome {
    switch endReason {
    case .completed:
      return .completedHumanMatch
    case .doubleForfeit:
      return .selfForfeitedOrAbandoned
    case .forfeitQuit, .forfeitMissedTurns:
      guard case .winner(let winnerSeat) = matchOutcome else {
        return .selfForfeitedOrAbandoned
      }
      if seat == winnerSeat {
        return resolvedTurns >= minimumResolvedTurnsForOpponentForfeit
          ? .opponentForfeitedAfterOpening
          : .selfForfeitedOrAbandoned
      } else {
        return .selfForfeitedOrAbandoned
      }
    }
  }
}
