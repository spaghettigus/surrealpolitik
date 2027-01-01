import Foundation
import GameWire
import NIOConcurrencyHelpers
import PostgresNIO
import Synchronization
import Vapor

/// Owns every long-lived piece of the online server and starts and stops them in order.
public final class ServerRuntime<C: Clock>: LifecycleHandler where C.Duration == Duration {
  /// Identifies this process as a room owner in Postgres.
  public let instanceId = UUID()
  let store: any MatchStore
  let registry: RoomRegistry<C>
  let rematchCoordinator: RematchCoordinatorActor<C>
  let matchmaker: MatchmakerActor<C>
  let config: ConnectionConfig
  private let clock: C
  private let logger: Logger
  private let orphanSweep: OrphanSweep<C>
  private let listener: RoomNotificationListener<C>?
  let revocationOutbox: AppleRevocationOutbox<C>?
  let connections = ConnectionTracker()
  /// Told after a rating reset or an account deletion commits, so cached league data is dropped.
  let onLeagueDataChanged: (@Sendable () async -> Void)?
  /// Called to evict positive bearer-token caches when a user is suspended or revoked globally.
  let onInvalidateUserTokens: (@Sendable (UUID) async -> Void)?
  /// Optional subject-HMAC helper for backfilling pre-M20 `users.apple_sub_hmac` rows before serving.
  let subjectHMAC: (@Sendable (String) -> Data)?
  private let rollover: SeasonRolloverService
  /// The catch-up attempt made at boot, in case the scheduled job was missed.
  private let bootRollover = NIOLockedValueBox<Task<Void, Never>?>(nil)
  private let startsBackgroundWork: Bool
  private let draining = Atomic(false)
  /// This server's deploy generation; 0 until it has claimed one.
  private let deployGeneration = Atomic<Int64>(0)
  /// Started once, by a newer deploy or by shutdown, whichever comes first.
  private let drainTask = NIOLockedValueBox<Task<Void, Never>?>(nil)

  init(
    store: any MatchStore, clock: C, config: ConnectionConfig,
    notifications: PostgresConnection.Configuration?, startsBackgroundWork: Bool, logger: Logger,
    revocationOutbox: AppleRevocationOutbox<C>? = nil,
    onLeagueDataChanged: (@Sendable () async -> Void)? = nil,
    onInvalidateUserTokens: (@Sendable (UUID) async -> Void)? = nil,
    subjectHMAC: (@Sendable (String) -> Data)? = nil
  ) {
    self.store = store
    self.clock = clock
    self.config = config
    self.startsBackgroundWork = startsBackgroundWork
    self.logger = logger
    self.revocationOutbox = revocationOutbox
    self.onLeagueDataChanged = onLeagueDataChanged
    self.onInvalidateUserTokens = onInvalidateUserTokens
    self.subjectHMAC = subjectHMAC
    rollover = SeasonRolloverService(
      store: store, logger: logger, onLeagueDataChanged: onLeagueDataChanged)
    registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: instanceId, logger: logger)
    rematchCoordinator = RematchCoordinatorActor(
      store: store, registry: registry, clock: clock, logger: logger)
    matchmaker = MatchmakerActor(store: store, registry: registry, clock: clock, logger: logger)
    orphanSweep = OrphanSweep(
      store: store, registry: registry, clock: clock, config: config, logger: logger)
    listener = notifications.map { [registry] in
      RoomNotificationListener(
        configuration: $0, registry: registry, clock: clock, logger: logger)
    }
  }

  public var isDraining: Bool { draining.load(ordering: .acquiring) }

  /// Whether takeovers by other servers are heard. `true` when this server has no listener.
  public var isListening: Bool { listener?.isListening ?? true }

  // MARK: - Connections

  /// Runs a freshly upgraded socket. Must be called on its event loop, before any frame arrives.
  /// Returns how to close it when it breaks a limit.
  func accept(_ socket: WebSocket, user: AuthenticatedUser) -> (WireCloseCode) -> Void {
    // One window's worth of messages: a client that fills this is over its rate limit anyway.
    let (incoming, continuation) = AsyncStream.makeStream(
      of: String.self, bufferingPolicy: .bufferingOldest(config.rateLimit))
    let channel = WebSocketOutboundChannel(socket: socket, incoming: continuation, logger: logger)
    let pongs = PongTracker()
    // Synchronous callbacks only: Vapor's async ones start a task per frame and lose their order.
    socket.onText { _, text in
      if case .dropped = continuation.yield(text) { channel.shut(code: .protocolError) }
    }
    socket.onBinary { _, _ in channel.shut(code: .protocolError) }
    socket.onPong { _, _ in pongs.pongReceived() }
    socket.onClose.whenComplete { _ in continuation.finish() }

    let handler = ClientConnectionHandler(
      user: user, transport: channel,
      heartbeat: Heartbeat(ping: { channel.ping() }, pongs: pongs), store: store,
      matchmaker: matchmaker, registry: registry, clock: clock, config: config, logger: logger,
      rematchCoordinator: rematchCoordinator)
    let isAccepted = connections.start(userId: user.userId, channel: handler.channel) {
      await self.registry.setRematchCoordinator(self.rematchCoordinator)
      await handler.run(incoming: incoming)
    }
    if !isAccepted { channel.shut(code: .serverDraining) }
    return channel.shut
  }

  // MARK: - Lifecycle

  public func didBootAsync(_ application: Application) async throws {
    // Never for `migrate`: claiming a generation drains the server that is serving players.
    guard startsBackgroundWork else { return }
    // 1. Verify required schema migrations exist BEFORE touching deploy_generation so a deploy
    //    that forgot `migrate` fails fast without draining the healthy running revision.
    try await store.verifySchemaReady()
    if let subjectHMAC {
      let backfilled = try await store.backfillMissingAppleSubHMACs(computeHMAC: subjectHMAC)
      if backfilled > 0 {
        logger.notice("Backfilled apple_sub_hmac for \(backfilled) pre-M20 user(s)")
      }
    }
    // 2. Establish Postgres `LISTEN` subscription BEFORE claiming a deploy generation so a new
    //    revision that cannot obtain DB/LISTEN connections aborts boot without draining old traffic.
    //    Because `deployGeneration` starts at 0, `handleDeployGeneration` ignores notices until step 3.
    try await listener?.startAndWaitForInitialSubscribe(
      onDeployGeneration: { [weak self] in self?.handleDeployGeneration($0) },
      onReconnect: { [weak self] in await self?.catchUpOnDeploys() },
      onUserSuspended: { [weak self] userId in await self?.handleUserSuspended(userId) },
      onUserSessionsRevoked: { [weak self] userId in
        await self?.onInvalidateUserTokens?(userId)
      })
    // 3. Only after DB schema + LISTEN are proven healthy, claim the next deploy generation.
    let generation = try await store.claimDeployGeneration()
    deployGeneration.store(generation, ordering: .releasing)
    logger.notice("Serving as deploy generation \(generation)")
    // Catch up immediately in case a newer deploy claimed `generation + 1` in the 1ms window.
    await catchUpOnDeploys()
    await registry.setRematchCoordinator(rematchCoordinator)
    await matchmaker.setOnSeasonRollingOver { [weak self] in await self?.rollOverSeasons() }
    await matchmaker.start()
    await orphanSweep.start()
    await revocationOutbox?.start()
    // Not awaited: a season still being played must not keep the server from serving.
    bootRollover.withLockedValue { task in
      task = Task { [weak self] in await self?.rollOverSeasons() }
    }
  }

  // MARK: - Seasons

  /// Returns once the boot's own attempt has finished.
  func waitForBootRollover() async {
    await bootRollover.withLockedValue { $0 }?.value
  }

  /// One attempt. Pairing resumes once no ended season is left to close.
  private func rollOverSeasons() async {
    do {
      if case .waitingOnMatches = try await rollover.attempt() { return }
      await matchmaker.clearSeasonHold()
    } catch {
      logger.error("Season rollover failed: \(String(reflecting: error))")
    }
  }

  /// Runs before Vapor stops the HTTP server and the database pool, which draining still needs.
  ///
  /// Everything shares one deadline, because Cloud Run kills the process 10 seconds after `SIGTERM`
  /// and a killed server closes no sockets. A drain that overruns is left behind, not cancelled:
  /// a write it is waiting for may still commit.
  public func shutdownAsync(_ application: Application) async {
    let drain = startDraining()
    let (finished, signal) = AsyncStream.makeStream(of: Bool.self)
    Task {
      await drain.value
      signal.yield(true)
    }
    let deadline = Task { [clock, config] in
      do { try await clock.sleep(for: .seconds(config.drainDeadlineSeconds)) } catch { return }
      signal.yield(false)
    }
    var results = finished.makeAsyncIterator()
    let isDrained = await results.next() ?? false
    deadline.cancel()
    guard !isDrained else { return }

    logger.error("Shutdown did not finish draining in \(config.drainDeadlineSeconds) s")
    await registry.stopAll()
    // Players whose match was still being written have no room to close their sockets.
    await connections.closeAll(code: .serverDraining)
  }

  // MARK: - Draining

  /// A newer server announced itself: hand everything over to it.
  ///
  /// Only starts the drain. The listener calls this, and the drain waits for the listener to stop.
  func handleDeployGeneration(_ observed: Int64) {
    let mine = deployGeneration.load(ordering: .acquiring)
    guard mine > 0, observed > mine else { return }
    if !isDraining {
      logger.notice("Draining for deploy generation \(observed); this server is \(mine)")
    }
    _ = startDraining()
  }

  /// Catches up on a deploy announced while the listener was not subscribed.
  private func catchUpOnDeploys() async {
    do {
      handleDeployGeneration(try await store.currentDeployGeneration())
    } catch {
      logger.error("Could not read the deploy generation: \(String(reflecting: error))")
    }
  }

  /// Drops cached tokens, cancels matchmaking/rematch, and closes any live sockets for a suspended user.
  func handleUserSuspended(_ userId: UUID) async {
    await onInvalidateUserTokens?(userId)
    await rematchCoordinator.cancelUser(userId, reason: .opponentLeft)
    await matchmaker.evictUser(userId)
    await connections.closeUser(userId, code: .unauthorized)
  }

  /// Refuses new work at once, and returns the one task that hands over the rest.
  private func startDraining() -> Task<Void, Never> {
    drainTask.withLockedValue { task in
      if let task { return task }
      draining.store(true, ordering: .releasing)
      let started = Task { await drain() }
      task = started
      return started
    }
  }

  /// Side by side, so that whichever is stuck does not use up the others' time.
  private func drain() async {
    let busy = await matchmaker.waitingUsers
      .union(registry.seatedUsers)
      .union(rematchCoordinator.waitingUsers)
    await connections.closeAll(code: .serverDraining, except: busy)
    await withTaskGroup {
      [matchmaker, rematchCoordinator, orphanSweep, listener, registry, revocationOutbox] group in
      group.addTask { await self.waitForBootRollover() }
      group.addTask { await rematchCoordinator.drain() }
      group.addTask { await matchmaker.drain() }
      group.addTask { await orphanSweep.stop() }
      group.addTask { await listener?.stop() }
      group.addTask { await registry.drain() }
      group.addTask { await revocationOutbox?.stop() }
    }
    await connections.closeAll(code: .serverDraining)
    await connections.waitUntilFinished()
  }
}
