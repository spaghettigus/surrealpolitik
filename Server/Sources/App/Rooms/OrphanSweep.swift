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
    guard loop == nil else { return }
    loop = Task {
      while !Task.isCancelled {
        await sweep()
        do { try await clock.sleep(for: config.orphanSweepInterval) } catch { return }
      }
    }
  }

  public func stop() async {
    loop?.cancel()
    await loop?.value
    loop = nil
  }

  private func sweep() async {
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
