import Logging

/// Takes over matches that no server is running, at boot and then on an interval.
///
/// Taking a match over restarts its turn timer, so the ordinary miss rules end it if nobody returns.
public actor OrphanSweep<C: Clock> where C.Duration == Duration {
  private let store: any MatchStore
  private let registry: RoomRegistry<C>
  private let clock: C
  private let config: ConnectionConfig
  private let logger: Logger
  private var loop: Task<Void, Never>?
  private var isStopped = false

  public init(
    store: any MatchStore, registry: RoomRegistry<C>, clock: C, config: ConnectionConfig,
    logger: Logger
  ) {
    self.store = store
    self.registry = registry
    self.clock = clock
    self.config = config
    self.logger = logger
  }

  public func start() {
    guard loop == nil, !isStopped else { return }
    loop = Task {
      while !Task.isCancelled {
        await sweepOnce()
        do { try await clock.sleep(for: config.orphanSweepInterval) } catch { return }
      }
    }
  }

  /// For good: a deploy can drain the server while it is still booting, before `start`.
  public func stop() async {
    isStopped = true
    loop?.cancel()
    await loop?.value
    loop = nil
  }

  /// One pass over the matches that are past their deadline, plus scrubbing lapsed friend invites.
  public func sweepOnce() async {
    do {
      _ = try await store.purgeExpiredFriendChallenges()
    } catch {
      logger.error("Expired friend challenge purge failed: \(String(reflecting: error))")
    }
    do {
      let orphans = try await store.findOrphanedMatches(
        slackSeconds: config.orphanSlackSeconds, limit: 50)
      for matchId in orphans where !Task.isCancelled {
        do {
          _ = try await registry.roomForReconnect(matchId: matchId)
        } catch MatchStoreError.matchVoided {
          // Ended, which is what the sweep is for. The store has logged why.
        } catch MatchStoreError.unsupportedRulesVersion(let version) {
          logger.notice("Left orphan \(matchId) to a server that knows rules version \(version)")
        } catch {
          // One unreadable match must not keep the rest from ending.
          logger.error("Could not take over orphan \(matchId): \(String(reflecting: error))")
        }
      }
    } catch {
      logger.error("Orphan sweep failed: \(String(reflecting: error))")
    }
  }
}
