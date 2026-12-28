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
  private let connections = ConnectionTracker()
  private let startsBackgroundWork: Bool
  private let draining = Atomic(false)

  init(
    store: any MatchStore, clock: C, config: ConnectionConfig,
    notifications: PostgresConnection.Configuration?, startsBackgroundWork: Bool, logger: Logger
  ) {
    self.store = store
    self.clock = clock
    self.config = config
    self.startsBackgroundWork = startsBackgroundWork
    self.logger = logger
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

  // MARK: - Connections

  /// Runs a freshly upgraded socket. Must be called on its event loop, before any frame arrives.
  func accept(_ socket: WebSocket, user: AuthenticatedUser) {
    // One window's worth of messages: a client that fills this is over its rate limit anyway.
    let (incoming, continuation) = AsyncStream.makeStream(
      of: String.self, bufferingPolicy: .bufferingOldest(config.rateLimit))
    let channel = WebSocketOutboundChannel(socket: socket, incoming: continuation, logger: logger)
    let pongs = PongFlag()
    // Synchronous callbacks only: Vapor's async ones start a task per frame and lose their order.
    socket.onText { _, text in
      if case .dropped = continuation.yield(text) { channel.shut(code: .protocolError) }
    }
    socket.onBinary { _, _ in channel.shut(code: .protocolError) }
    socket.onPong { _, _ in pongs.mark() }
    socket.onClose.whenComplete { _ in continuation.finish() }

    let handler = ClientConnectionHandler(
      user: user, transport: channel,
      heartbeat: Heartbeat(ping: { channel.ping() }, pongs: pongs), store: store,
      matchmaker: matchmaker, registry: registry, clock: clock, config: config, logger: logger)
    if !connections.start(channel, { await handler.run(incoming: incoming) }) {
      channel.shut(code: .serverDraining)
    }
  }

  // MARK: - Lifecycle

  public func didBootAsync(_ application: Application) async throws {
    guard startsBackgroundWork else { return }
    // Listen before taking anything over, so no notice about our own rooms is missed.
    await listener?.start()
    await matchmaker.start()
    await orphanSweep.start()
  }

  /// Runs before Vapor stops the HTTP server and the database pool, which draining still needs.
  public func shutdownAsync(_ application: Application) async {
    draining.store(true, ordering: .releasing)
    await matchmaker.drain()
    await orphanSweep.stop()
    await registry.drain()
    await listener?.stop()
    await connections.closeAll(code: .serverDraining)
  }
}
