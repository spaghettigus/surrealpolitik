import Foundation
import GameCore
import GameWire

public struct MatchRatingChanges: Sendable, Equatable {
  public let playerOne: WireRatingChange
  public let playerTwo: WireRatingChange
  public let p1ElectionResult: WireMatchElectionResult?
  public let p2ElectionResult: WireMatchElectionResult?

  public init(
    playerOne: WireRatingChange,
    playerTwo: WireRatingChange,
    p1ElectionResult: WireMatchElectionResult? = nil,
    p2ElectionResult: WireMatchElectionResult? = nil
  ) {
    self.playerOne = playerOne
    self.playerTwo = playerTwo
    self.p1ElectionResult = p1ElectionResult
    self.p2ElectionResult = p2ElectionResult
  }

  public func rating(for seat: PlayerSeat) -> WireRatingChange {
    switch seat {
    case .playerOne: playerOne
    case .playerTwo: playerTwo
    }
  }

  public func electionResult(for seat: PlayerSeat) -> WireMatchElectionResult? {
    switch seat {
    case .playerOne: p1ElectionResult
    case .playerTwo: p2ElectionResult
    }
  }
}

public enum Elo {
  public static let start = 1_200
  public static let k = 32.0

  /// Player one's rating change; player two's is the negative (before floor clamping).
  public static func change(p1: Int, p2: Int, outcome: MatchOutcome, reason: MatchEndReason) -> Int
  {
    guard reason != .doubleForfeit else { return 0 }
    let score: Double =
      switch outcome {
      case .winner(.playerOne): 1.0
      case .winner(.playerTwo): 0.0
      case .draw: 0.5
      }
    let expected = 1.0 / (1.0 + pow(10.0, Double(p2 - p1) / 400.0))
    return Int((k * (score - expected)).rounded())
  }

  /// The quarterly reset: half the distance from the starting rating, truncated toward zero, as
  /// Postgres divides integers.
  public static func compress(_ rating: Int) -> Int {
    start + (rating - start) / 2
  }

  public static func apply(_ change: Int, to rating: Int) -> Int {
    max(0, rating + change)
  }

  public static func resolve(
    p1Before: Int, p2Before: Int, outcome: MatchOutcome, reason: MatchEndReason
  ) -> MatchRatingChanges {
    let delta = change(p1: p1Before, p2: p2Before, outcome: outcome, reason: reason)
    let p1After = apply(delta, to: p1Before)
    let p2After = apply(-delta, to: p2Before)
    return MatchRatingChanges(
      playerOne: WireRatingChange(before: p1Before, after: p1After),
      playerTwo: WireRatingChange(before: p2Before, after: p2After)
    )
  }
}
