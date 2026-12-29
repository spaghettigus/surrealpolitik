import Foundation
import Logging

public enum SeasonRolloverError: Error, Equatable, CustomStringConvertible {
  /// The job ran out of time with matches of the ended season still unfinished.
  case matchesStillRunning(seasonId: String, remaining: Int)

  public var description: String {
    switch self {
    case .matchesStillRunning(let seasonId, let remaining):
      "\(seasonId) still has \(remaining) match(es) in progress; run the rollover again"
    }
  }
}

/// Closes ended seasons, from the serving instance or from the `season-rollover` job.
public struct SeasonRolloverService: Sendable {
  private let store: any MatchStore
  private let logger: Logger
  private let onLeagueDataChanged: (@Sendable () async -> Void)?

  public init(
    store: any MatchStore, logger: Logger,
    onLeagueDataChanged: (@Sendable () async -> Void)? = nil
  ) {
    self.store = store
    self.logger = logger
    self.onLeagueDataChanged = onLeagueDataChanged
  }

  /// Closes every ended season that is ready, oldest first. Never returns `.completed`: the answer
  /// is what stopped it, nothing left or a season still being played.
  public func attempt(minimumMatches: Int = 5) async throws -> SeasonRolloverOutcome {
    while true {
      let outcome = try await store.runSeasonRollover(minimumMatches: minimumMatches)
      guard case .completed(let seasonId, let rankedCount) = outcome else { return outcome }
      logger.notice("Closed season \(seasonId) with \(rankedCount) ranked player(s)")
      await onLeagueDataChanged?()
    }
  }

  /// The one-off job: finishes matches nobody is running, then closes the season, waiting for the
  /// ones still being played. Throws once `maxDuration` has passed, so the job is retried.
  public func runJob<C: Clock>(
    clock: C, config: ConnectionConfig, minimumMatches: Int = 5,
    retryInterval: Duration = .seconds(5), maxDuration: Duration = .seconds(18 * 60)
  ) async throws where C.Duration == Duration {
    // Rooms of its own, to play out abandoned matches while no serving instance has CPU.
    let registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let sweep = OrphanSweep(
      store: store, registry: registry, clock: clock, config: config, logger: logger)
    let deadline = clock.now.advanced(by: maxDuration)
    do {
      while true {
        await sweep.sweepOnce()
        guard
          case .waitingOnMatches(let seasonId, let remaining) = try await attempt(
            minimumMatches: minimumMatches)
        else { break }
        guard clock.now < deadline else {
          throw SeasonRolloverError.matchesStillRunning(seasonId: seasonId, remaining: remaining)
        }
        try await clock.sleep(for: retryInterval)
      }
    } catch {
      await registry.drain()
      throw error
    }
    await registry.drain()
  }
}
