import Foundation
import GameWire

/// Single-flight coalescing cache for leaderboard, Hall of Fame, and meta report responses.
///
/// Simultaneous requests for the same cache key await a single in-flight store task, and
/// `invalidateAll()` bumps the cache generation so any query started before a deletion, username
/// rename, or season rollover never writes stale results back into the cache.
public actor LeagueCache<C: Clock> where C.Duration == Duration {
  public static var defaultLeaderboardTTL: Duration { .seconds(60) }
  public static var defaultArchiveTTL: Duration { .seconds(3_600) }
  public static var defaultMinimumMatches: Int { 5 }
  public static var defaultMinimumPlayers: Int { 10 }

  private struct CachedEntry<Value: Sendable> {
    let value: Value
    let expiresAt: C.Instant
  }

  private let store: any LeagueReportStore
  private let clock: C
  private let leaderboardTTL: Duration
  private let archiveTTL: Duration
  private let minimumMatches: Int
  private let minimumPlayers: Int

  private var generation: UInt64 = 0
  internal private(set) var coalescedHits = 0

  private var cachedLeaderboard: CachedEntry<LeaderboardSnapshot>?
  private var inFlightLeaderboard: Task<LeaderboardSnapshot, any Error>?

  private var cachedHallOfFame: [String: CachedEntry<HallOfFameResponse>] = [:]
  private var inFlightHallOfFame: [String: Task<HallOfFameResponse, any Error>] = [:]

  private var cachedMetaReports: [String: CachedEntry<MetaReportsResponse>] = [:]
  private var inFlightMetaReports: [String: Task<MetaReportsResponse, any Error>] = [:]

  public init(
    store: any LeagueReportStore,
    clock: C,
    leaderboardTTL: Duration = LeagueCache.defaultLeaderboardTTL,
    archiveTTL: Duration = LeagueCache.defaultArchiveTTL,
    minimumMatches: Int = LeagueCache.defaultMinimumMatches,
    minimumPlayers: Int = LeagueCache.defaultMinimumPlayers
  ) {
    self.store = store
    self.clock = clock
    self.leaderboardTTL = leaderboardTTL
    self.archiveTTL = archiveTTL
    self.minimumMatches = minimumMatches
    self.minimumPlayers = minimumPlayers
  }

  /// Drops all cached values and detaches in-flight tasks so subsequent callers fetch fresh data
  /// and pre-invalidation tasks cannot repopulate stale entries.
  public func invalidateAll() {
    generation &+= 1
    cachedLeaderboard = nil
    inFlightLeaderboard = nil
    cachedHallOfFame.removeAll()
    inFlightHallOfFame.removeAll()
    cachedMetaReports.removeAll()
    inFlightMetaReports.removeAll()
  }

  public func leaderboard(for userId: UUID) async throws -> LeaderboardResponse {
    let snapshot = try await leaderboardSnapshot()
    let topEntries = Array(snapshot.ranked.prefix(100).map(\.entry))

    let standing: YourLeaderboardStanding
    if let match = snapshot.ranked.first(where: { $0.userId == userId }) {
      standing = YourLeaderboardStanding(
        rank: match.entry.rank,
        username: match.entry.username,
        currentSeasonElo: match.entry.currentSeasonElo,
        lifetimeBestElo: match.entry.lifetimeBestElo,
        matchesPlayed: match.entry.matchesPlayed,
        minimumMatches: snapshot.minimumMatches
      )
    } else {
      guard
        let fallback = try await store.loadUserStandingFallback(
          userId: userId, seasonId: snapshot.seasonId)
      else {
        throw LeagueReportError.accountNotFound
      }
      standing = YourLeaderboardStanding(
        rank: nil,
        username: fallback.username,
        currentSeasonElo: fallback.currentSeasonElo,
        lifetimeBestElo: fallback.lifetimeBestElo,
        matchesPlayed: fallback.matchesPlayed,
        minimumMatches: snapshot.minimumMatches
      )
    }

    return LeaderboardResponse(
      seasonId: snapshot.seasonId,
      seasonEndsAt: snapshot.seasonEndsAt,
      minimumMatches: snapshot.minimumMatches,
      entries: topEntries,
      yourStanding: standing
    )
  }

  public func hallOfFame(seasonId: String?) async throws -> HallOfFameResponse {
    if let seasonId, !SeasonIdValidator.isValid(seasonId) {
      throw LeagueReportError.invalidSeasonId(seasonId)
    }
    let key = seasonId ?? "latest"
    let now = clock.now
    if let entry = cachedHallOfFame[key], now < entry.expiresAt {
      return entry.value
    }
    if let task = inFlightHallOfFame[key] {
      coalescedHits += 1
      return try await task.value
    }
    let startedGeneration = generation
    let store = self.store
    let task = Task<HallOfFameResponse, any Error> {
      try await store.loadHallOfFame(seasonId: seasonId)
    }
    inFlightHallOfFame[key] = task
    do {
      let result = try await task.value
      if generation == startedGeneration {
        let ttl = (seasonId != nil && result.status == .final) ? archiveTTL : leaderboardTTL
        cachedHallOfFame[key] = CachedEntry(
          value: result, expiresAt: clock.now.advanced(by: ttl))
        inFlightHallOfFame[key] = nil
      }
      return result
    } catch {
      if generation == startedGeneration {
        inFlightHallOfFame[key] = nil
      }
      throw error
    }
  }

  public func metaReports(seasonId: String?) async throws -> MetaReportsResponse {
    if let seasonId, !SeasonIdValidator.isValid(seasonId) {
      throw LeagueReportError.invalidSeasonId(seasonId)
    }
    let key = seasonId ?? "latest"
    let now = clock.now
    if let entry = cachedMetaReports[key], now < entry.expiresAt {
      return entry.value
    }
    if let task = inFlightMetaReports[key] {
      coalescedHits += 1
      return try await task.value
    }
    let startedGeneration = generation
    let store = self.store
    let minPlayers = self.minimumPlayers
    let task = Task<MetaReportsResponse, any Error> {
      try await store.loadMetaReports(seasonId: seasonId, minimumPlayers: minPlayers)
    }
    inFlightMetaReports[key] = task
    do {
      let result = try await task.value
      if generation == startedGeneration {
        let ttl = (seasonId != nil && result.isAvailable) ? archiveTTL : leaderboardTTL
        cachedMetaReports[key] = CachedEntry(
          value: result, expiresAt: clock.now.advanced(by: ttl))
        inFlightMetaReports[key] = nil
      }
      return result
    } catch {
      if generation == startedGeneration {
        inFlightMetaReports[key] = nil
      }
      throw error
    }
  }

  private func leaderboardSnapshot() async throws -> LeaderboardSnapshot {
    let now = clock.now
    if let entry = cachedLeaderboard, now < entry.expiresAt {
      return entry.value
    }
    if let task = inFlightLeaderboard {
      coalescedHits += 1
      return try await task.value
    }
    let startedGeneration = generation
    let store = self.store
    let minMatches = self.minimumMatches
    let task = Task<LeaderboardSnapshot, any Error> {
      try await store.loadLeaderboardSnapshot(minimumMatches: minMatches)
    }
    inFlightLeaderboard = task
    do {
      let result = try await task.value
      if generation == startedGeneration {
        cachedLeaderboard = CachedEntry(
          value: result, expiresAt: clock.now.advanced(by: leaderboardTTL))
        inFlightLeaderboard = nil
      }
      return result
    } catch {
      if generation == startedGeneration {
        inFlightLeaderboard = nil
      }
      throw error
    }
  }
}
