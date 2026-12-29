import Foundation
import NIOCore
import Vapor

/// Per-client-IP fixed-window rate limiter for public auth endpoints.
public actor AuthRateLimiter<C: Clock> where C.Duration == Duration {
  public static var defaultLimit: Int { 30 }
  public static var defaultWindow: Duration { .seconds(60) }
  public static var defaultMaxBuckets: Int { 1_024 }
  public static var defaultMaxGlobalRequestsPerWindow: Int { 300 }
  public static var defaultPruneInterval: Duration { .seconds(5) }

  private struct Bucket {
    var windowStart: C.Instant
    var count: Int
  }

  private let limit: Int
  private let window: Duration
  private let maxBuckets: Int
  private let maxGlobalRequestsPerWindow: Int
  private let pruneInterval: Duration
  private let clock: C
  private var buckets: [String: Bucket] = [:]
  private var globalBucket: Bucket?
  private var lastPrunedAt: C.Instant?

  public init(
    limit: Int = defaultLimit,
    window: Duration = defaultWindow,
    maxBuckets: Int = defaultMaxBuckets,
    maxGlobalRequestsPerWindow: Int = defaultMaxGlobalRequestsPerWindow,
    pruneInterval: Duration = defaultPruneInterval,
    clock: C
  ) {
    self.limit = limit
    self.window = window
    self.maxBuckets = maxBuckets
    self.maxGlobalRequestsPerWindow = maxGlobalRequestsPerWindow
    self.pruneInterval = pruneInterval
    self.clock = clock
  }

  public func allow(key: String) -> Bool {
    let now = clock.now
    guard limit > 0, maxGlobalRequestsPerWindow > 0 else { return false }

    let activeGlobalCount: Int
    if let globalBucket, globalBucket.windowStart.duration(to: now) < window {
      guard globalBucket.count < maxGlobalRequestsPerWindow else { return false }
      activeGlobalCount = globalBucket.count
    } else {
      activeGlobalCount = 0
    }

    if var bucket = buckets[key], bucket.windowStart.duration(to: now) < window {
      guard bucket.count < limit else { return false }
      bucket.count += 1
      buckets[key] = bucket
    } else {
      if buckets[key] == nil, buckets.count >= maxBuckets {
        let shouldPrune: Bool
        if let lastPrunedAt {
          shouldPrune = lastPrunedAt.duration(to: now) >= pruneInterval
        } else {
          shouldPrune = true
        }
        if shouldPrune {
          lastPrunedAt = now
          buckets = buckets.filter { $0.value.windowStart.duration(to: now) < window }
        }
        guard buckets.count < maxBuckets else { return false }
      }
      buckets[key] = Bucket(windowStart: now, count: 1)
    }

    if activeGlobalCount == 0 {
      globalBucket = Bucket(windowStart: now, count: 1)
    } else if var global = globalBucket {
      global.count += 1
      globalBucket = global
    }
    return true
  }

  public static func clientKey(for request: Request) -> String {
    if let rawHeader = request.headers["X-Forwarded-For"].last,
      let candidate = rawHeader.split(separator: ",").last?
        .trimmingCharacters(in: .whitespacesAndNewlines),
      let normalized = parseValidIPAddress(candidate)
    {
      return normalized
    }
    return request.remoteAddress?.ipAddress ?? "unknown"
  }

  private static func parseValidIPAddress(_ candidate: String) -> String? {
    guard !candidate.isEmpty,
      candidate.utf8.count <= 45,
      !candidate.utf8.contains(UInt8(ascii: "%"))
    else {
      return nil
    }
    guard let address = try? SocketAddress(ipAddress: candidate, port: 0) else {
      return nil
    }
    return address.ipAddress
  }
}
