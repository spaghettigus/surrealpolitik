import Foundation
import GameWire
import PostgresNIO
import Synchronization
import Vapor

/// Owns every long-lived piece of the online server and starts and stops them in order.
public final class ServerRuntime<C: Clock>: LifecycleHandler where C.Duration == Duration {
  /// Identifies this process as a room owner in Postgres.
  public let instanceId = UUID()
  let store: any MatchStore
  let registry: RoomRegistry<C>
  let matchmaker: MatchmakerActor<C>
  let config: ConnectionConfig
  private let clock: C
  private let logger: Logger
  private let orphanSweep: OrphanSweep<C>
  private let listener: RoomNotificationListener<C>?
  let revocationOutbox: AppleRevocationOutbox<C>?
  let connections = ConnectionTracker()
  private let startsBackgroundWork: Bool
  private let draining = Atomic(false)

  init(
    store: any MatchStore, clock: C, config: ConnectionConfig,
    notifications: PostgresConnection.Configuration?, startsBackgroundWork: Bool, logger: Logger,
    revocationOutbox: AppleRevocationOutbox<C>? = nil
  ) {
    self.store = store
    self.clock = clock
    self.config = config
    self.startsBackgroundWork = startsBackgroundWork
    self.logger = logger
    self.revocationOutbox = revocationOutbox
    registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: instanceId, logger: logger)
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
      matchmaker: matchmaker, registry: registry, clock: clock, config: config, logger: logger)
    let isAccepted = connections.start(userId: user.userId, channel: handler.channel) {
      await handler.run(incoming: incoming)
    }
    if !isAccepted { channel.shut(code: .serverDraining) }
    return channel.shut
  }

  // MARK: - Lifecycle

  public func didBootAsync(_ application: Application) async throws {
    guard startsBackgroundWork else { return }
    // Listen before taking anything over, so no notice about our own rooms is missed.
    await listener?.start()
    await matchmaker.start()
    await orphanSweep.start()
    await revocationOutbox?.start()
  }

  /// Runs before Vapor stops the HTTP server and the database pool, which draining still needs.
  ///
  /// Everything shares one deadline, because Cloud Run kills the process 10 seconds after `SIGTERM`
  /// and a killed server closes no sockets. A drain that overruns is left behind, not cancelled:
  /// a write it is waiting for may still commit.
  public func shutdownAsync(_ application: Application) async {
    draining.store(true, ordering: .releasing)
    let busy = await matchmaker.waitingUsers.union(registry.seatedUsers)
    await connections.closeAll(code: .serverDraining, except: busy)

    let (finished, signal) = AsyncStream.makeStream(of: Bool.self)
    Task {
      await drain()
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

  /// Side by side, so that whichever is stuck does not use up the others' time.
  private func drain() async {
    await withTaskGroup { [matchmaker, orphanSweep, listener, registry, revocationOutbox] group in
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
