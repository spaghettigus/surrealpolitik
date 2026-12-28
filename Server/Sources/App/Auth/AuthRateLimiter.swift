import Foundation
import Vapor

/// Per-client-IP fixed-window rate limiter for public auth endpoints.
public actor AuthRateLimiter<C: Clock> where C.Duration == Duration {
  public static var defaultLimit: Int { 30 }
  public static var defaultWindow: Duration { .seconds(60) }

  private struct Bucket {
    var windowStart: C.Instant
    var count: Int
  }

  private let limit: Int
  private let window: Duration
  private let clock: C
  private var buckets: [String: Bucket] = [:]

  public init(
    limit: Int = defaultLimit,
    window: Duration = defaultWindow,
    clock: C
  ) {
    self.limit = limit
    self.window = window
    self.clock = clock
  }

  public func allow(key: String) -> Bool {
    let now = clock.now
    // Opportunistically prune stale entries if the table grows large.
    if buckets.count > 1_024 {
      buckets = buckets.filter { $0.value.windowStart.duration(to: now) < window }
    }
    if var bucket = buckets[key], bucket.windowStart.duration(to: now) < window {
      guard bucket.count < limit else { return false }
      bucket.count += 1
      buckets[key] = bucket
      return true
    }
    guard limit > 0 else { return false }
    buckets[key] = Bucket(windowStart: now, count: 1)
    return true
  }

  public static func clientKey(for request: Request) -> String {
    if let forwarded = request.headers.first(name: "X-Forwarded-For")?
      .split(separator: ",").first?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !forwarded.isEmpty
    {
      return forwarded
    }
    return request.remoteAddress?.ipAddress ?? "unknown"
  }
}
