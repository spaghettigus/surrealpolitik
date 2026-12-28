/// A fixed-window message counter for one connection.
public struct RateLimiter<Instant: InstantProtocol>: Sendable where Instant.Duration == Duration {
  private let limit: Int
  private let window: Duration
  private var windowStart: Instant
  private var count = 0

  public init(limit: Int, window: Duration, startingAt now: Instant) {
    self.limit = limit
    self.window = window
    windowStart = now
  }

  /// Counts one message; `false` once the window's limit is spent.
  public mutating func allow(at now: Instant) -> Bool {
    if windowStart.duration(to: now) >= window {
      windowStart = now
      count = 0
    }
    count += 1
    return count <= limit
  }
}
