import Foundation
internal import GameWire

/// Protocol for injecting deterministic time into `GameClient` timers and deadline anchoring.
public protocol ClientClock: Sendable {
  var now: ContinuousClock.Instant { get }
  func sleep(for duration: Duration) async throws
}

/// Production `ClientClock` backed by Swift's `ContinuousClock`.
public struct SystemClientClock: ClientClock {
  private let clock = ContinuousClock()

  public init() {}

  public var now: ContinuousClock.Instant {
    clock.now
  }

  public func sleep(for duration: Duration) async throws {
    try await clock.sleep(for: duration)
  }
}

/// Anchors server-provided relative turn durations (`opensInMs`, `remainingMs`) onto
/// the local monotonic `ContinuousClock` timeline captured at frame arrival.
public enum TurnDeadlineAnchor {
  public static func anchor(
    turnIndex: Int,
    receivedAt: ContinuousClock.Instant,
    opensInMs: Int,
    remainingMs: Int,
    limitMs: Int
  ) -> ClientTurnDeadline {
    let clampedOpensInMs = max(0, opensInMs)
    let clampedRemainingMs = max(0, remainingMs)
    let opensAt = receivedAt.advanced(by: .milliseconds(clampedOpensInMs))
    let closesAt = opensAt.advanced(by: .milliseconds(clampedRemainingMs))
    return ClientTurnDeadline(
      turnIndex: turnIndex,
      opensAt: opensAt,
      closesAt: closesAt,
      limitMs: max(0, limitMs)
    )
  }

  internal static func anchor(
    timer: WireTurnTimer,
    receivedAt: ContinuousClock.Instant
  ) -> ClientTurnDeadline {
    anchor(
      turnIndex: timer.turnIndex,
      receivedAt: receivedAt,
      opensInMs: timer.opensInMs,
      remainingMs: timer.remainingMs,
      limitMs: timer.limitMs
    )
  }

  /// Whether the turn has opened for input at `now`.
  public static func isOpen(
    _ deadline: ClientTurnDeadline,
    at now: ContinuousClock.Instant
  ) -> Bool {
    now >= deadline.opensAt
  }

  /// Whether the local deadline has expired at `now`.
  public static func isExpired(
    _ deadline: ClientTurnDeadline,
    at now: ContinuousClock.Instant
  ) -> Bool {
    now >= deadline.closesAt
  }

  /// Whole remaining seconds (rounded up, clamped to `>= 0`) at `now`.
  public static func remainingWholeSeconds(
    _ deadline: ClientTurnDeadline,
    at now: ContinuousClock.Instant
  ) -> Int {
    let reference = now < deadline.opensAt ? deadline.opensAt : now
    guard reference < deadline.closesAt else { return 0 }
    let remaining = reference.duration(to: deadline.closesAt)
    let (seconds, attoseconds) = remaining.components
    let extra = attoseconds > 0 ? 1 : 0
    return max(0, Int(seconds) + extra)
  }
}
