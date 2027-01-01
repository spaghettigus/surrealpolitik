import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import NIOCore
import NIOPosix
import NIOWebSocket
import Synchronization
import Testing
import VaporTesting

@testable import App

/// A bare TCP client that speaks just enough WebSocket to misbehave: it answers no close frame and
/// no ping, and can stop reading.
private final class RawClient: Sendable {
  private final class Collector: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    let received: ByteLog

    init(received: ByteLog) { self.received = received }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
      received.append(Array(unwrapInboundIn(data).readableBytesView))
    }

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
      context.close(promise: nil)
    }
  }

  private let channel: any Channel
  private let received: ByteLog

  private init(channel: any Channel, received: ByteLog) {
    self.channel = channel
    self.received = received
  }

  /// Upgrades and waits for `hello`.
  static func connect(port: Int, token: String) async throws -> RawClient {
    let received = ByteLog()
    let channel = try await ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
      .channelOption(.socketOption(.so_rcvbuf), value: 8_192)
      .channelInitializer { channel in
        channel.eventLoop.makeCompletedFuture {
          try channel.pipeline.syncOperations.addHandler(Collector(received: received))
        }
      }
      .connect(host: "127.0.0.1", port: port).get()
    let request = """
      GET /v1/ws HTTP/1.1\r
      Host: 127.0.0.1\r
      Connection: Upgrade\r
      Upgrade: websocket\r
      Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r
      Sec-WebSocket-Version: 13\r
      Authorization: Bearer \(token)\r
      \r

      """
    let client = RawClient(channel: channel, received: received)
    try await channel.writeAndFlush(ByteBuffer(string: request))
    try await client.waitFor(Array(#""type":"hello""#.utf8))
    return client
  }

  static func frame(_ opcode: UInt8, _ payload: [UInt8] = []) -> [UInt8] {
    let length: [UInt8] =
      payload.count <= 125
      ? [0x80 | UInt8(payload.count)]
      : [0x80 | 126, UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)]
    // Clients must mask; a mask of zeros leaves the payload as it is.
    return [0x80 | opcode] + length + [0, 0, 0, 0] + payload
  }

  static let ping = frame(0x9, Array(repeating: 1, count: 125))
  static let pong = frame(0xA)

  func send(_ bytes: [UInt8]) async throws {
    try await channel.writeAndFlush(ByteBuffer(bytes: bytes))
  }

  func send(_ message: ClientMessage, seq: Int) async throws {
    let data = try JSONEncoder().encode(WireEnvelope(seq: seq, message: message))
    try await send(Self.frame(0x1, Array(data)))
  }

  func stopReading() async throws {
    try await channel.setOption(.autoRead, value: false).get()
  }

  func waitFor(_ bytes: [UInt8]) async throws {
    try await eventually { received.contains(bytes) }
  }

  func hasCloseFrame(_ code: WireCloseCode) -> Bool {
    received.contains([0x88, 2, UInt8(code.rawValue >> 8), UInt8(code.rawValue & 0xFF)])
  }

  func waitForCloseFrame(_ code: WireCloseCode) async throws {
    try await eventually { hasCloseFrame(code) }
  }

  var isConnected: Bool { channel.isActive }
  func waitForDisconnect() async throws { try await channel.closeFuture.get() }
  func disconnect() { channel.close(promise: nil) }
}

/// Shares received bytes between a channel handler and the test.
private final class ByteLog: Sendable {
  private let bytes = Mutex<[UInt8]>([])

  func append(_ new: [UInt8]) { bytes.withLock { $0 += new } }
  func contains(_ part: [UInt8]) -> Bool { bytes.withLock { $0.firstRange(of: part) != nil } }
}

/// The real HTTP server and runtime over the in-memory store.
private struct MemoryServer: Sendable {
  let app: Application
  let runtime: ServerRuntime<TestClock>
  let store: InMemoryMatchStore
  let clock: TestClock
  let port: Int

  func addPlayer() async -> (user: UUID, token: String) {
    let (user, token) = (UUID(), UUID().uuidString)
    await store.addUser(user, rating: 1_200)
    await store.addSession(token: token, userId: user, expiresAt: .distantFuture)
    return (user, token)
  }

  func connect(_ token: String) async throws -> RawClient {
    try await RawClient.connect(port: port, token: token)
  }
}

private func withMemoryServer(
  _ limits: ConnectionConfig = ConnectionConfig(),
  _ body: @Sendable (MemoryServer) async throws -> Void
) async throws {
  var config = limits
  // Real time: NIO schedules the hard close on the event loop.
  config.closeGracePeriod = .milliseconds(200)
  config.serverShutdownSeconds = 1
  try await withApp { [config] app in
    let (store, clock) = (InMemoryMatchStore(), TestClock())
    let runtime = try configure(
      app, store: store, clock: clock, config: config, startsBackgroundWork: false)
    try await app.server.start(address: .hostname("127.0.0.1", port: 0))
    do {
      let port = try #require(app.http.server.shared.localAddress?.port)
      try await body(
        MemoryServer(app: app, runtime: runtime, store: store, clock: clock, port: port))
    } catch {
      await app.server.shutdown()
      throw error
    }
    await app.server.shutdown()
  }
}

@Suite("Socket limits", .timeLimit(.minutes(1)))
struct SocketLimitTests {
  @Test("A user's second socket closes the first with 4003 and only one stays live")
  func oneSocketPerUser() async throws {
    try await withMemoryServer { server in
      let (user, token) = await server.addPlayer()
      let first = try await server.connect(token)
      let firstId = server.runtime.connections.connectionId(of: user)
      #expect(firstId != nil)
      let second = try await server.connect(token)
      try await first.waitForCloseFrame(.sessionReplaced)
      try await first.waitForDisconnect()

      // The first socket's own goodbye must not have removed the second.
      let secondId = try #require(server.runtime.connections.connectionId(of: user))
      #expect(secondId != firstId)
      #expect(server.runtime.connections.liveCount == 1)
      #expect(second.isConnected)

      let other = try await server.connect(await server.addPlayer().token)
      #expect(server.runtime.connections.liveCount == 2)
      second.disconnect()
      other.disconnect()
      try await eventually { server.runtime.connections.liveCount == 0 }
    }
  }

  @Test("Closing a user reaches their socket and nobody else's")
  func closeUser() async throws {
    try await withMemoryServer { server in
      let (user, token) = await server.addPlayer()
      let (client, bystander) = (
        try await server.connect(token), try await server.connect(await server.addPlayer().token)
      )
      await server.runtime.connections.closeUser(user, code: .unauthorized)
      try await client.waitForCloseFrame(.unauthorized)
      try await client.waitForDisconnect()
      try await eventually { server.runtime.connections.liveCount == 1 }
      #expect(bystander.isConnected)
      bystander.disconnect()
    }
  }

  @Test("A peer that ignores the close frame is cut off, however lively it is")
  func ignoredClose() async throws {
    try await withMemoryServer { server in
      let (user, token) = await server.addPlayer()
      let client = try await server.connect(token)
      let pongs = Task {
        while client.isConnected {
          do { try await client.send(RawClient.pong + RawClient.ping) } catch { return }
          try await Task.sleep(for: .milliseconds(10))
        }
      }
      await server.runtime.connections.closeUser(user, code: .unauthorized)
      try await client.waitForDisconnect()
      pongs.cancel()
    }
  }

  @Test("A peer that ignores the answer to an oversize frame is cut off too")
  func ignoredProtocolError() async throws {
    var limits = ConnectionConfig()
    limits.maxFrameSize = 1_024
    try await withMemoryServer(limits) { server in
      let client = try await server.connect(await server.addPlayer().token)
      try await client.send(RawClient.frame(0x1, Array(repeating: 32, count: 1_025)))
      try await client.waitForCloseFrame(.protocolError)
      try await client.waitForDisconnect()
    }
  }

  @Test(
    "A continuation of nothing and a message inside another close with 4005",
    arguments: [[RawClient.frame(0x0)], [[0x01, 0x80, 0, 0, 0, 0], RawClient.frame(0x1)]])
  func brokenFragments(_ frames: [[UInt8]]) async throws {
    try await withMemoryServer { server in
      let client = try await server.connect(await server.addPlayer().token)
      try await client.send(Array(frames.joined()))
      try await client.waitForCloseFrame(.protocolError)
      try await client.waitForDisconnect()
    }
  }

  @Test("A client that stops reading is dropped instead of being buffered for without limit")
  func slowReader() async throws {
    var limits = ConnectionConfig()
    limits.maxPendingOutboundBytes = 65_536
    try await withMemoryServer(limits) { server in
      let client = try await server.connect(await server.addPlayer().token)
      try await client.stopReading()
      // Every ping makes the server write a pong. The kernel's buffers absorb the first few
      // megabytes at most, so the cap on rounds is only for a server without a limit.
      let pings = Array(repeatElement(RawClient.ping, count: 1_000).joined())
      var rounds = 0
      while server.runtime.connections.liveCount > 0, rounds < 400 {
        rounds += 1
        do { try await client.send(pings) } catch { break }
      }
      try await eventually { server.runtime.connections.liveCount == 0 }
      #expect(server.runtime.connections.liveCount == 0)
      client.disconnect()
    }
  }
}

@Suite("Session lookups", .timeLimit(.minutes(1)))
struct SessionLookupTests {
  @Test("Lookups over the cap get 503 while the rest wait, and a slot is given back")
  func cap() async throws {
    var config = ConnectionConfig()
    config.maxConcurrentSessionLookups = 2
    let store = FlakyStore(InMemoryMatchStore())
    let gate = WriteGate()
    store.beforeLookup.withLock { $0 = { await gate.pass() } }
    try await withApp { [config] app in
      try configure(
        app, store: store, clock: TestClock(), config: config, startsBackgroundWork: false)
      @Sendable func status(_ token: String = "junk") async throws -> HTTPStatus {
        var status = HTTPStatus.ok
        try await app.testing().test(
          .GET, "v1/ws", headers: ["Authorization": "Bearer \(token)"]
        ) { status = $0.status }
        return status
      }
      let held = [Task { try await status("junk-1") }, Task { try await status("junk-2") }]
      try await gate.waitForArrivals(2)
      #expect(try await status("junk-over-cap") == .serviceUnavailable)
      await gate.open()
      for task in held { #expect(try await task.value == .unauthorized) }
      // Use a fresh invalid token so BearerInvalidTokenGuard's negative cache does not short-circuit the slot-release check.
      #expect(try await status("junk-after-release") == .unauthorized)
      #expect(await gate.arrivals == 3)

      // Too long to be one of ours, so it never reaches the store.
      #expect(try await status(String(repeating: "x", count: 513)) == .unauthorized)
      #expect(await gate.arrivals == 3)
    }
  }
}

@Suite("Shutdown", .timeLimit(.minutes(1)))
struct ShutdownTests {
  @Test("A hung write does not hold shutdown past its deadline, and every socket is closed")
  func hungWrite() async throws {
    try await withMemoryServer { server in
      let (registry, clock) = (server.runtime.registry, server.clock)
      func startMatch() async throws -> (MatchRoomActor<TestClock>, FakeOutboundChannel) {
        let channel = FakeOutboundChannel()
        func player(_ user: UUID) -> NewMatchPlayer {
          NewMatchPlayer(
            userId: user, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)
        }
        let p1 = await server.addPlayer().user
        let p2 = await server.addPlayer().user
        let room = try await registry.createRoom(
          schedule: Fixtures.schedule, playerOne: player(p1), playerTwo: player(p2),
          looks: (.boarMagnate, .octopusDiva), channels: (channel, FakeOutboundChannel()))
        return (room, channel)
      }
      let (stuckRoom, stuck) = try await startMatch()
      let (_, quiet) = try await startMatch()
      let idle = try await server.connect(await server.addPlayer().token)

      let gate = WriteGate()
      await server.store.setBeforeWrite { await gate.pass() }
      await stuckRoom.submitMove(
        seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
      let queued = [
        try await server.connect(await server.addPlayer().token),
        try await server.connect(await server.addPlayer().token),
      ]
      try await queued[0].send(.joinQueue(.valid), seq: 1)
      try await queued[1].send(.joinQueue(.validAlternate), seq: 1)
      // The pick, and the match being written for the two queued players.
      try await gate.waitForArrivals(2)

      let shutdown = Task { await server.runtime.shutdownAsync(server.app) }
      // Whatever is not stuck closes without waiting for the deadline.
      try await idle.waitForCloseFrame(.serverDraining)
      #expect(try await quiet.waitForClose() == .roomMoved)
      try await clock.waitForSleeper(at: .seconds(7))
      #expect(server.runtime.isDraining)
      // Only the idle socket went early: a queued player hears why first, from the matchmaker.
      try await eventually { server.runtime.connections.liveCount == 2 }
      for client in queued { #expect(!client.hasCloseFrame(.serverDraining)) }
      #expect(await stuck.closeCodes.isEmpty)

      clock.advance(by: .seconds(7))
      await shutdown.value
      #expect(await stuck.closeCodes == [.roomMoved])
      #expect(await stuck.count("moveAccepted") == 0)
      for client in queued { try await client.waitForCloseFrame(.serverDraining) }

      await gate.open()
    }
  }

  @Test("Vapor is given two seconds, so the whole shutdown fits in Cloud Run's ten")
  func budget() async throws {
    try await withApp { app in
      let runtime = try configure(app, store: InMemoryMatchStore(), clock: TestClock())
      #expect(app.http.server.configuration.shutdownTimeout == .seconds(2))
      #expect(runtime.config.drainDeadlineSeconds + runtime.config.serverShutdownSeconds < 10)
    }
  }
}

@Suite("Room listener", .timeLimit(.minutes(1)))
struct RoomListenerTests {
  /// On macOS a refused connection is waited on, not reported, so the timeout is kept short.
  private static func unreachable() throws -> PostgresConnection.Configuration {
    var configuration = try DatabaseSettings(
      endpoint: .unixDomainSocket(path: "/nonexistent/.s.PGSQL.5432"), user: "u", password: "p",
      name: "n"
    ).makePostgresConnectionConfiguration()
    configuration.options.connectTimeout = .milliseconds(50)
    return configuration
  }

  @Test("Failed attempts wait 1, 2, 4, 8, then 15 seconds, and success starts over")
  func backoff() async throws {
    var backoff = ListenerBackoff()
    #expect((0..<6).map { _ in backoff.next() } == [1, 2, 4, 8, 15, 15].map { .seconds($0) })
    backoff.reset()
    #expect(backoff.next() == .seconds(1))

    let engine = Engine()
    let listener = RoomNotificationListener(
      configuration: try Self.unreachable(),
      registry: engine.registry, clock: engine.clock, logger: engine.logger)
    await listener.start()
    for offset in [1, 3, 7, 15, 30, 45] {
      try await engine.clock.waitForSleeper(at: .seconds(offset))
      #expect(!listener.isListening)
      engine.clock.advance(by: .seconds(offset) - engine.clock.now.offset)
    }
    await listener.stop()
  }

  @Test("Startup waits for LISTEN and for Postgres; readiness ignores LISTEN")
  func startupCheck() async throws {
    func statuses(
      listener: Bool, database: @escaping @Sendable () async throws -> Void = {}
    ) async throws -> [HTTPStatus] {
      var statuses: [HTTPStatus] = []
      try await withApp { app in
        try configure(
          app, store: InMemoryMatchStore(), clock: TestClock(),
          notifications: listener
            ? try Self.unreachable() : nil,
          startsBackgroundWork: false, checkDatabase: database)
        for path in ["healthz/startup", "healthz/ready"] {
          try await app.testing().test(.GET, path) { statuses.append($0.status) }
        }
      }
      return statuses
    }
    #expect(try await statuses(listener: false) == [.ok, .ok])
    #expect(try await statuses(listener: true) == [.serviceUnavailable, .ok])
    #expect(
      try await statuses(listener: false, database: { throw ConnectionDropped() })
        == [.serviceUnavailable, .serviceUnavailable])
  }
}

extension PostgresSuite {
  @Suite("Database connections", .timeLimit(.minutes(1)))
  struct DatabaseConnectionTests {
    @Test("The listener reports when it is subscribed, and recovers from a lost connection")
    func listening() async throws {
      try await withPostgres { _, sql in
        let settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        let engine = Engine()
        let listener = RoomNotificationListener(
          configuration: try settings.makePostgresConnectionConfiguration(),
          registry: engine.registry, clock: engine.clock, logger: engine.logger)
        #expect(!listener.isListening)
        await listener.start()
        // Each loss waits one second: a subscription that worked resets the backoff.
        for offset in [1, 2] {
          try await eventually { listener.isListening }
          try await sql.raw(
            """
            SELECT pg_terminate_backend(pid) FROM pg_stat_activity
            WHERE datname = current_database() AND query LIKE 'LISTEN%'
            """
          ).run()
          try await engine.clock.waitForSleeper(at: .seconds(offset))
          #expect(!listener.isListening)
          engine.clock.advance(by: .seconds(1))
        }
        try await eventually { listener.isListening }
        await listener.stop()
        #expect(!listener.isListening)
      }
    }

    @Test("The pool takes its size and its timeout from the settings")
    func pool() async throws {
      /// Whether a second operation gets a connection while a first one holds its own.
      func secondConnection(poolSize: Int) async throws -> Bool {
        var settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        settings.poolSizePerEventLoop = poolSize
        settings.poolTimeoutSeconds = 1
        return try await withApp { app in
          try settings.register(on: app)
          let database = try #require(
            app.databases.database(.psql, logger: app.logger, on: app.eventLoopGroup.any()))
          let store = PostgresMatchStore(database: { database })
          return try await database.transaction { _ in
            do {
              try await store.ping()
              return true
            } catch {
              return false
            }
          }
        }
      }
      let start = ContinuousClock.now
      #expect(try await secondConnection(poolSize: 1) == false)
      // The driver's own default is ten seconds.
      #expect(start.duration(to: .now) < .seconds(5))
      #expect(try await secondConnection(poolSize: 2))
    }
  }
}
