import Foundation
import NIOCore
import Vapor

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

/// Proxy trust settings for extracting the client IP key from HTTP requests.
public struct ClientIPConfig: Sendable, Equatable {
  /// Number of trusted reverse proxies appending to `X-Forwarded-For` (1 on direct Cloud Run,
  /// 2 behind Google External Application Load Balancer + Cloud Run).
  public let trustedProxyHops: Int
  /// When enabled (behind an ALB configured to set `X-Surreal-Client-IP` from `{client_ip}`),
  /// prefer that load-balancer-injected header.
  public let trustLoadBalancerClientIPHeader: Bool

  public init(
    trustedProxyHops: Int = 1,
    trustLoadBalancerClientIPHeader: Bool = false
  ) {
    self.trustedProxyHops = max(1, trustedProxyHops)
    self.trustLoadBalancerClientIPHeader = trustLoadBalancerClientIPHeader
  }

  public static func fromEnvironment(
    get: (String) -> String? = { Environment.get($0) }
  ) -> ClientIPConfig {
    let hops =
      get("SURREALPOLITIK_TRUSTED_PROXY_HOPS")
      .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
      ?? 1
    let rawTrustHeader = get("SURREALPOLITIK_TRUST_LB_CLIENT_IP_HEADER")?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    let trustHeader = rawTrustHeader == "1" || rawTrustHeader == "true" || rawTrustHeader == "yes"
    return ClientIPConfig(
      trustedProxyHops: max(1, hops),
      trustLoadBalancerClientIPHeader: trustHeader
    )
  }
}

/// Per-key fixed-window rate limiter with IPv6 `/64` bucketing and oldest-bucket eviction.
///
/// Never uses a shared global admission cap so noisy clients or attackers cannot lock out
/// unrelated legitimate players.
public actor AuthRateLimiter<C: Clock> where C.Duration == Duration {
  public static var defaultLimit: Int { 30 }
  public static var defaultWindow: Duration { .seconds(60) }
  public static var defaultMaxBuckets: Int { 2_048 }
  public static var defaultPruneInterval: Duration { .seconds(5) }

  private struct Bucket {
    var windowStart: C.Instant
    var lastSeenAt: C.Instant
    var count: Int
  }

  private let limit: Int
  private let window: Duration
  private let maxBuckets: Int
  private let pruneInterval: Duration
  private let clock: C
  private var buckets: [String: Bucket] = [:]
  private var lastPrunedAt: C.Instant?

  public init(
    limit: Int = defaultLimit,
    window: Duration = defaultWindow,
    maxBuckets: Int = defaultMaxBuckets,
    pruneInterval: Duration = defaultPruneInterval,
    clock: C
  ) {
    self.limit = limit
    self.window = window
    self.maxBuckets = max(1, maxBuckets)
    self.pruneInterval = pruneInterval
    self.clock = clock
  }

  public func allow(key: String) -> Bool {
    let now = clock.now
    guard limit > 0 else { return false }

    if var bucket = buckets[key], bucket.windowStart.duration(to: now) < window {
      guard bucket.count < limit else { return false }
      bucket.count += 1
      bucket.lastSeenAt = now
      buckets[key] = bucket
      return true
    }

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
      // Evict the oldest bucket(s) instead of rejecting new legitimate clients.
      while buckets.count >= maxBuckets {
        guard
          let oldest = buckets.min(by: { lhs, rhs in
            if lhs.value.lastSeenAt != rhs.value.lastSeenAt {
              return lhs.value.lastSeenAt < rhs.value.lastSeenAt
            }
            return lhs.key < rhs.key
          })
        else { break }
        buckets.removeValue(forKey: oldest.key)
      }
    }

    buckets[key] = Bucket(windowStart: now, lastSeenAt: now, count: 1)
    return true
  }

  public static func clientKey(
    for request: Request,
    ipConfig: ClientIPConfig = .fromEnvironment()
  ) -> String {
    if ipConfig.trustLoadBalancerClientIPHeader,
      let rawLB = request.headers.first(name: "X-Surreal-Client-IP")?
        .trimmingCharacters(in: .whitespacesAndNewlines),
      let normalized = normalizeBucketAddress(rawLB)
    {
      return normalized
    }
    let forwardedValues = request.headers["X-Forwarded-For"]
      .flatMap { $0.split(separator: ",") }
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    if !forwardedValues.isEmpty {
      let targetIndex = max(0, forwardedValues.count - ipConfig.trustedProxyHops)
      if let normalized = normalizeBucketAddress(forwardedValues[targetIndex]) {
        return normalized
      }
    }
    if let remote = request.remoteAddress?.ipAddress,
      let normalized = normalizeBucketAddress(remote)
    {
      return normalized
    }
    return "unknown"
  }

  /// Normalizes IPv4 to canonical text and IPv6 to its `/64` prefix (`xxxx:xxxx:xxxx:xxxx::/64`)
  /// so rotating host bits inside one IPv6 `/64` allocation cannot multiply rate-limit budgets.
  public static func normalizeBucketAddress(_ candidate: String) -> String? {
    guard !candidate.isEmpty,
      candidate.utf8.count <= 45,
      !candidate.utf8.contains(UInt8(ascii: "%"))
    else {
      return nil
    }

    var ipv4 = in_addr()
    if candidate.withCString({ inet_pton(AF_INET, $0, &ipv4) }) == 1 {
      guard let address = try? SocketAddress(ipAddress: candidate, port: 0) else { return nil }
      return address.ipAddress
    }

    var ipv6 = in6_addr()
    if candidate.withCString({ inet_pton(AF_INET6, $0, &ipv6) }) == 1 {
      var bytes = withUnsafeBytes(of: &ipv6) { Array($0) }
      guard bytes.count == 16 else { return nil }
      // Check for IPv4-mapped IPv6 (::ffff:a.b.c.d) and normalize to canonical IPv4.
      if bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
        return "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
      }
      // Zero the lower 64 interface-identifier bits to bucket by /64 prefix.
      for idx in 8..<16 {
        bytes[idx] = 0
      }
      let h0 = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
      let h1 = (UInt16(bytes[2]) << 8) | UInt16(bytes[3])
      let h2 = (UInt16(bytes[4]) << 8) | UInt16(bytes[5])
      let h3 = (UInt16(bytes[6]) << 8) | UInt16(bytes[7])
      return String(format: "%x:%x:%x:%x::/64", h0, h1, h2, h3)
    }

    return nil
  }
}

/// Per-IP invalid-token rate guard, short negative cache, and known-good token hash set placed
/// ahead of `BearerSessionAuthenticator` database lookups.
///
/// Under a forged-token flood from a shared NAT, unknown tokens are rejected immediately with
/// `429` before touching Postgres, while recently authenticated token hashes (`knownGoodTTL` >
/// block window) are still allowed through to live Postgres validation so real NAT players are
/// never locked out and revoked/expired/suspended tokens fail immediately with zero cache lag.
public actor BearerInvalidTokenGuard<C: Clock> where C.Duration == Duration {
  public static var defaultInvalidLimitPerWindow: Int { 30 }
  public static var defaultWindow: Duration { .seconds(60) }
  public static var defaultNegativeCacheTTL: Duration { .seconds(30) }
  public static var defaultKnownGoodTTL: Duration { .seconds(600) }
  public static var defaultMaxCachedTokens: Int { 2_048 }
  public static var defaultMaxKnownGoodTokens: Int { 4_096 }

  private struct KnownGoodEntry {
    let userId: UUID
    let expiresAt: C.Instant
  }

  private let invalidLimitPerWindow: Int
  private let window: Duration
  private let negativeCacheTTL: Duration
  private let knownGoodTTL: Duration
  private let maxCachedTokens: Int
  private let maxKnownGoodTokens: Int
  private let clock: C
  private var invalidTokenExpiry: [Data: C.Instant] = [:]
  private var knownGoodTokens: [Data: KnownGoodEntry] = [:]
  private var ipInvalidCounts: [String: (windowStart: C.Instant, count: Int)] = [:]

  public init(
    invalidLimitPerWindow: Int = defaultInvalidLimitPerWindow,
    window: Duration = defaultWindow,
    negativeCacheTTL: Duration = defaultNegativeCacheTTL,
    knownGoodTTL: Duration = defaultKnownGoodTTL,
    maxCachedTokens: Int = defaultMaxCachedTokens,
    maxKnownGoodTokens: Int = defaultMaxKnownGoodTokens,
    clock: C
  ) {
    self.invalidLimitPerWindow = max(1, invalidLimitPerWindow)
    self.window = window
    self.negativeCacheTTL = negativeCacheTTL
    self.knownGoodTTL = knownGoodTTL
    self.maxCachedTokens = max(1, maxCachedTokens)
    self.maxKnownGoodTokens = max(1, maxKnownGoodTokens)
    self.clock = clock
  }

  /// Returns `true` if `tokenHash` recently authenticated cleanly against Postgres, allowing it
  /// to bypass a shared-NAT `429` shed and still undergo live Postgres validation (zero staleness).
  public func isKnownGoodToken(tokenHash: Data) -> Bool {
    guard let entry = knownGoodTokens[tokenHash] else { return false }
    if clock.now < entry.expiresAt {
      return true
    }
    knownGoodTokens.removeValue(forKey: tokenHash)
    return false
  }

  public func recordKnownGoodToken(tokenHash: Data, userId: UUID) {
    let now = clock.now
    invalidTokenExpiry.removeValue(forKey: tokenHash)
    if knownGoodTokens.count >= maxKnownGoodTokens {
      knownGoodTokens = knownGoodTokens.filter { $0.value.expiresAt > now }
      if knownGoodTokens.count >= maxKnownGoodTokens,
        let oldest = knownGoodTokens.min(by: { $0.value.expiresAt < $1.value.expiresAt })
      {
        knownGoodTokens.removeValue(forKey: oldest.key)
      }
    }
    knownGoodTokens[tokenHash] = KnownGoodEntry(
      userId: userId, expiresAt: now.advanced(by: knownGoodTTL))
  }

  public func invalidateToken(tokenHash: Data) {
    knownGoodTokens.removeValue(forKey: tokenHash)
  }

  public func invalidateUser(userId: UUID) {
    knownGoodTokens = knownGoodTokens.filter { $0.value.userId != userId }
  }

  /// Returns `true` when `clientKey` has already exhausted its invalid-token budget for this window.
  public func isIPRateLimited(clientKey: String) -> Bool {
    guard let entry = ipInvalidCounts[clientKey] else { return false }
    if entry.windowStart.duration(to: clock.now) >= window {
      ipInvalidCounts.removeValue(forKey: clientKey)
      return false
    }
    return entry.count >= invalidLimitPerWindow
  }

  public func isKnownInvalid(tokenHash: Data) -> Bool {
    guard let expiry = invalidTokenExpiry[tokenHash] else { return false }
    if clock.now < expiry {
      return true
    }
    invalidTokenExpiry.removeValue(forKey: tokenHash)
    return false
  }

  /// Charges the per-IP invalid-token budget and caches the invalid token hash briefly.
  /// Returns `false` when the client IP has exceeded the invalid-token threshold (`429`).
  public func recordInvalidAttempt(clientKey: String, tokenHash: Data) -> Bool {
    let now = clock.now
    knownGoodTokens.removeValue(forKey: tokenHash)
    if invalidTokenExpiry.count >= maxCachedTokens {
      invalidTokenExpiry = invalidTokenExpiry.filter { $0.value > now }
      if invalidTokenExpiry.count >= maxCachedTokens,
        let oldest = invalidTokenExpiry.min(by: { $0.value < $1.value })
      {
        invalidTokenExpiry.removeValue(forKey: oldest.key)
      }
    }
    invalidTokenExpiry[tokenHash] = now.advanced(by: negativeCacheTTL)

    if ipInvalidCounts.count >= 2_048 {
      ipInvalidCounts = ipInvalidCounts.filter { $0.value.windowStart.duration(to: now) < window }
      if ipInvalidCounts.count >= 2_048,
        let oldest = ipInvalidCounts.min(by: { $0.value.windowStart < $1.value.windowStart })
      {
        ipInvalidCounts.removeValue(forKey: oldest.key)
      }
    }
    if var entry = ipInvalidCounts[clientKey], entry.windowStart.duration(to: now) < window {
      entry.count += 1
      ipInvalidCounts[clientKey] = entry
      return entry.count <= invalidLimitPerWindow
    } else {
      ipInvalidCounts[clientKey] = (windowStart: now, count: 1)
      return true
    }
  }

  public func clearCached(tokenHash: Data) {
    invalidTokenExpiry.removeValue(forKey: tokenHash)
  }
}

/// Invalid-attempt-only per-IP guard for Apple Server-to-Server webhooks.
///
/// Genuine signed Apple notifications never increment the counter (so forged traffic from other
/// IPs can never starve Apple), while an abusing IP sending forged chains is blocked BEFORE
/// cryptographic verification once it exceeds `invalidLimitPerWindow`.
public actor WebhookInvalidGuard<C: Clock> where C.Duration == Duration {
  public static var defaultInvalidLimitPerWindow: Int { 120 }
  public static var defaultWindow: Duration { .seconds(60) }

  private let invalidLimitPerWindow: Int
  private let window: Duration
  private let clock: C
  private var counts: [String: (windowStart: C.Instant, count: Int)] = [:]

  public init(
    invalidLimitPerWindow: Int = defaultInvalidLimitPerWindow,
    window: Duration = defaultWindow,
    clock: C
  ) {
    self.invalidLimitPerWindow = max(1, invalidLimitPerWindow)
    self.window = window
    self.clock = clock
  }

  public func isRateLimited(key: String) -> Bool {
    guard let entry = counts[key] else { return false }
    if entry.windowStart.duration(to: clock.now) >= window {
      counts.removeValue(forKey: key)
      return false
    }
    return entry.count >= invalidLimitPerWindow
  }

  /// Records a failed decode or signature check. Returns `false` when the IP has exceeded the cap.
  public func recordFailure(key: String) -> Bool {
    let now = clock.now
    if counts.count >= 2_048 {
      counts = counts.filter { $0.value.windowStart.duration(to: now) < window }
      if counts.count >= 2_048,
        let oldest = counts.min(by: { $0.value.windowStart < $1.value.windowStart })
      {
        counts.removeValue(forKey: oldest.key)
      }
    }
    if var entry = counts[key], entry.windowStart.duration(to: now) < window {
      entry.count += 1
      counts[key] = entry
      return entry.count <= invalidLimitPerWindow
    } else {
      counts[key] = (windowStart: now, count: 1)
      return true
    }
  }
}
