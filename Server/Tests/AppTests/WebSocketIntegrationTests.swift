import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import NIOHTTP1
import NIOWebSocket
import Testing
import VaporTesting

@testable import App

/// A client over a real socket.
private final class SocketClient: Sendable {
  private let received: FakeOutboundChannel
  private let socket: WebSocket

  private init(received: FakeOutboundChannel, socket: WebSocket) {
    self.received = received
    self.socket = socket
  }

  static func connect(port: Int, token: String?) async throws -> SocketClient {
    var headers = HTTPHeaders()
    if let token { headers.bearerAuthorization = BearerAuthorization(token: token) }
    let received = FakeOutboundChannel()
    let (messages, continuation) = AsyncStream.makeStream(of: String.self)
    let opened = MultiThreadedEventLoopGroup.singleton.any().makePromise(of: WebSocket.self)
    let connected: EventLoopFuture<Void> = WebSocket.connect(
      to: "ws://127.0.0.1:\(port)/v1/ws", headers: headers,
      on: MultiThreadedEventLoopGroup.singleton
    ) { (socket: WebSocket) -> Void in
      socket.onText { _, text in continuation.yield(text) }
      socket.onClose.whenComplete { _ in continuation.finish() }
      opened.succeed(socket)
    }
    connected.cascadeFailure(to: opened)
    let socket = try await opened.futureResult.get()
    Task {
      for await text in messages {
        do {
          await received.send(
            try JSONDecoder().decode(
              WireEnvelope<ServerMessage>.self, from: Data(text.utf8)))
        } catch {
          Issue.record(error)
        }
      }
      if let code = socket.closeCode,
        let wireCode = WireCloseCode(rawValue: UInt16(webSocketErrorCode: code))
      {
        await received.close(code: wireCode)
      }
    }
    return SocketClient(received: received, socket: socket)
  }

  func send(_ message: ClientMessage, seq: Int) async throws {
    let data = try JSONEncoder().encode(
      WireEnvelope(matchId: await received.matchId, seq: seq, message: message))
    try await send(String(decoding: data, as: UTF8.self))
  }

  func send(_ text: String) async throws {
    try await socket.send(text)
  }

  /// One text message split over several frames, each within the frame limit.
  func sendFragments(count: Int, bytes: Int) {
    // No write promises: the server may close the socket before the last frame is out.
    for index in 0..<count {
      socket.send(
        raw: Data(repeating: 32, count: bytes), opcode: index == 0 ? .text : .continuation,
        fin: index == count - 1, promise: nil)
    }
  }

  /// One text message carried by the first frame and finished by `continuations` empty ones.
  func sendPadded(_ text: String, continuations: Int) {
    socket.send(raw: Data(text.utf8), opcode: .text, fin: false, promise: nil)
    for index in 1...continuations {
      socket.send(raw: Data(), opcode: .continuation, fin: index == continuations, promise: nil)
    }
  }

  /// The exact code the server closed with, known to `WireCloseCode` or not.
  func waitForSocketClose() async throws -> WebSocketErrorCode? {
    try await socket.onClose.get()
    return socket.closeCode
  }

  func count(_ type: String) async -> Int { await received.count(type) }

  func next() async throws -> ServerMessage { try await received.next() }
  func next(_ type: String) async throws -> ServerMessage { try await received.next(type) }
  func waitForClose() async throws -> WireCloseCode { try await received.waitForClose() }
}

private struct RunningServer: Sendable {
  let app: Application
  let runtime: ServerRuntime<ContinuousClock>
  let sql: any SQLDatabase
  let port: Int

  /// Adds a player with a live session and returns the token.
  func addPlayer() async throws -> String {
    let (user, token) = (UUID(), UUID().uuidString)
    let username = "W\(user.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
    try await sql.raw(
      """
      INSERT INTO users (id, username, bases_consent_version, bases_consent_at, created_at, updated_at)
      VALUES (\(bind: user), \(bind: username), \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
      """
    ).run()
    try await sql.raw(
      """
      INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
      VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)), now(),
              now() + interval '1 hour')
      """
    ).run()
    return token
  }

  func connect(_ token: String?) async throws -> SocketClient {
    try await SocketClient.connect(port: port, token: token)
  }
}

/// Runs the real server, on its own port, against an empty test database.
private func withServer(_ body: @Sendable (RunningServer) async throws -> Void) async throws {
  let settings = try DatabaseSettings.fromEnvironment(
    for: .testing, defaultName: "surrealpolitik_test")
  try #require(settings.name.hasSuffix("_test"), "refusing to wipe \(settings.name)")
  try await withApp { app in
    let runtime = try configure(app, database: settings)
    try await migrateTestSchema(app)
    let sql = try #require(app.db(.psql) as? any SQLDatabase)
    try await sql.raw("TRUNCATE users, seasons, matches CASCADE").run()
    try await app.asyncBoot()
    app.http.server.configuration.shutdownTimeout = .seconds(1)
    try await app.server.start(address: .hostname("127.0.0.1", port: 0))
    do {
      let port = try #require(app.http.server.shared.localAddress?.port)
      try await body(RunningServer(app: app, runtime: runtime, sql: sql, port: port))
    } catch {
      await app.server.shutdown()
      throw error
    }
    await app.server.shutdown()
  }
}

extension PostgresSuite {
  @Suite("WebSocket server", .timeLimit(.minutes(1)))
  struct WebSocketIntegrationTests {
    @Test("A missing, unknown or revoked token is refused with 401 before any upgrade")
    func unauthorized() async throws {
      try await withServer { server in
        let revoked = try await server.addPlayer()
        try await server.sql.raw("UPDATE user_sessions SET revoked_at = now()").run()
        for token in [nil, "unknown", revoked] {
          do {
            _ = try await server.connect(token)
            Issue.record("the socket upgraded with token \(token ?? "none")")
          } catch WebSocketClient.Error.invalidResponseStatus(let head) {
            #expect(head.status == .unauthorized)
          }
        }
        let valid = try await server.connect(try await server.addPlayer())
        #expect(try await valid.next().type == "hello")
      }
    }

    @Test("An unknown message type is answered and the socket stays open")
    func unknownMessage() async throws {
      try await withServer { server in
        let client = try await server.connect(try await server.addPlayer())
        #expect(
          try await client.next()
            == .hello(
              Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false)))
        try await client.send(
          #"{"protocolVersion":\#(GameWire.protocolVersion),"seq":1,"type":"taunt","payload":{}}"#)
        #expect(
          try await client.next() == .error(WireError(code: .unknownMessageType, clientSeq: 1)))
        try await client.send(.joinQueue(.valid), seq: 2)
        #expect(try await client.next().type == "queueStatus")
      }
    }

    @Test("Health checks answer 200, and ready answers 503 once draining")
    func health() async throws {
      try await withServer { server in
        for path in ["healthz/live", "healthz/ready"] {
          try await server.app.testing().test(.GET, path) { #expect($0.status == .ok) }
        }
      }
      try await withApp { app in
        try configure(
          app, store: InMemoryMatchStore(), clock: ContinuousClock(),
          checkDatabase: { throw ConnectionDropped() })
        try await app.testing().test(.GET, "healthz/live") { #expect($0.status == .ok) }
        try await app.testing().test(.GET, "healthz/ready") {
          #expect($0.status == .serviceUnavailable)
        }
      }
      try await withApp { app in
        let runtime = try configure(app, store: InMemoryMatchStore(), clock: ContinuousClock())
        await runtime.shutdownAsync(app)
        for path in ["healthz/ready", "v1/ws"] {
          try await app.testing().test(.GET, path) {
            #expect($0.status == .serviceUnavailable)
          }
        }
      }
    }

    @Test("Messages over the size limit close the socket, whole or in fragments")
    func oversized() async throws {
      try await withServer { server in
        let client = try await server.connect(try await server.addPlayer())
        _ = try await client.next()
        client.sendFragments(count: 5, bytes: 4_096)
        #expect(try await client.waitForSocketClose() == .unknown(4005))

        let single = try await server.connect(try await server.addPlayer())
        _ = try await single.next()
        single.sendFragments(count: 1, bytes: server.runtime.config.maxFrameSize + 1)
        #expect(try await single.waitForSocketClose() == .unknown(4005))
      }
    }

    @Test("A message padded with endless empty fragments closes the socket undelivered")
    func tooManyFragments() async throws {
      try await withServer { server in
        let client = try await server.connect(try await server.addPlayer())
        _ = try await client.next()
        func taunt(_ seq: Int) -> String {
          #"{"protocolVersion":\#(GameWire.protocolVersion),"seq":\#(seq),"type":"taunt","payload":{}}"#
        }
        // An ordinary fragmented message still arrives.
        client.sendPadded(taunt(1), continuations: 8)
        #expect(
          try await client.next() == .error(WireError(code: .unknownMessageType, clientSeq: 1)))

        client.sendPadded(taunt(2), continuations: 65)
        #expect(try await client.waitForSocketClose() == .unknown(4005))
        #expect(await client.count("error") == 1)
      }
    }

    @Test("Two clients are paired and play over Postgres, and a takeover elsewhere moves them")
    func matchAndTakeover() async throws {
      try await withServer { server in
        let tokens = [try await server.addPlayer(), try await server.addPlayer()]
        let (a, b) = (try await server.connect(tokens[0]), try await server.connect(tokens[1]))
        try await a.send(.joinQueue(.valid), seq: 1)
        try await b.send(.joinQueue(.validAlternate), seq: 1)
        _ = try await b.next("matchFound")
        _ = try await a.next("matchFound")
        try await a.send(.submitMove(SubmitMove(turnIndex: 0, ideology: .liberal)), seq: 2)
        #expect(
          try await a.next("moveAccepted") == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 2)))
        #expect(try await b.next("opponentLocked") == .opponentLocked(TurnRef(turnIndex: 0)))
        try await b.send(.submitMove(SubmitMove(turnIndex: 0, ideology: .moderate)), seq: 2)
        guard case .turnResolved(let resolved) = try await a.next("turnResolved") else {
          throw UnexpectedMessage()
        }
        #expect(resolved.result.yourMove == .liberal)
        #expect(resolved.result.opponentMove == .moderate)

        // Another server takes the match over; this one hears of it only through LISTEN.
        let app = server.app
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let row = try #require(try await server.sql.raw("SELECT id FROM matches").first())
        _ = try await store.takeoverMatch(
          matchId: row.decode(column: "id", as: UUID.self), newOwnerInstance: UUID(),
          resumeWindowMs: 0)
        #expect(try await a.waitForClose() == .roomMoved)
        #expect(try await b.waitForClose() == .roomMoved)

        let back = try await server.connect(tokens[0])
        guard case .hello(let hello) = try await back.next(),
          case .matchSnapshot(let snapshot) = try await back.next()
        else { throw UnexpectedMessage() }
        #expect(hello.hasActiveMatch)
        #expect(snapshot.history.map(\.yourMove) == [.liberal])
      }
    }

    @Test("A stored look that no longer decodes does not keep its player from connecting")
    func malformedLook() async throws {
      try await withServer { server in
        let token = try await server.addPlayer()
        try await server.sql.raw("UPDATE users SET look = '{\"face\":\"boar\"}'").run()
        let client = try await server.connect(token)
        #expect(try await client.next().type == "hello")
      }
    }

    @Test("Shutting down closes idle and queued sockets with a reconnect-later code")
    func shutdown() async throws {
      try await withServer { server in
        let idle = try await server.connect(try await server.addPlayer())
        let queued = try await server.connect(try await server.addPlayer())
        _ = try await idle.next()
        try await queued.send(.joinQueue(.valid), seq: 1)
        _ = try await queued.next("queueStatus")
        await server.runtime.shutdownAsync(server.app)
        #expect(try await idle.waitForClose() == .serverDraining)
        #expect(
          try await queued.next("queueLeft") == .queueLeft(QueueLeft(reason: .serverDraining)))
        #expect(try await queued.waitForClose() == .serverDraining)
      }
    }
  }
}
