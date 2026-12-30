import Foundation
import GameCore
import GameWire
import Synchronization
import Testing

@testable import App

/// One connection driven through its text stream, without a socket.
private struct Connection {
  let channel: FakeOutboundChannel
  let input: AsyncStream<String>.Continuation
  let pongs = PongTracker()
  let pings = PingCounter()
  let task: Task<Void, Never>

  init(_ engine: Engine, user: UUID) {
    let (incoming, input) = AsyncStream.makeStream(of: String.self)
    self.input = input
    channel = FakeOutboundChannel(onClose: { input.finish() })
    let handler = ClientConnectionHandler(
      user: AuthenticatedUser(userId: user),
      transport: channel, heartbeat: Heartbeat(ping: { [pings] in pings.add() }, pongs: pongs),
      store: engine.flaky, matchmaker: engine.matchmaker, registry: engine.registry,
      clock: engine.clock, config: engine.config, logger: engine.logger)
    task = Task { await handler.run(incoming: incoming) }
  }

  func send(
    _ message: ClientMessage, seq: Int, matchId: UUID? = nil,
    version: Int = GameWire.protocolVersion
  ) throws {
    let data = try JSONEncoder().encode(
      WireEnvelope(protocolVersion: version, matchId: matchId, seq: seq, message: message))
    input.yield(String(decoding: data, as: UTF8.self))
  }

  func disconnect() async {
    input.finish()
    await task.value
  }
}

/// Takes longer over some messages than others, so an unqueued sender would be overtaken.
private struct UnevenTransport: OutboundChannel {
  let recorder: FakeOutboundChannel
  var id: UUID { recorder.id }

  func send(_ envelope: WireEnvelope<ServerMessage>) async {
    for _ in 0..<(envelope.seq % 3 * 10) { await Task.yield() }
    await recorder.send(envelope)
  }

  func close(code: WireCloseCode) async { await recorder.close(code: code) }
}

private final class PingCounter: Sendable {
  private let value = Atomic(0)
  var count: Int { value.load(ordering: .relaxed) }
  func add() { value.add(1, ordering: .relaxed) }
}

@Suite("Client connection", .timeLimit(.minutes(1)))
struct ClientConnectionTests {
  @Test("The first message is hello, and every message is numbered from 1")
  func greeting() async throws {
    let engine = Engine()
    let connection = Connection(engine, user: await engine.addUser())
    let hello = try await connection.channel.nextEnvelope()
    #expect(hello.seq == 1)
    #expect(hello.matchId == nil)
    #expect(
      hello.message
        == .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false))
    )
    try connection.send(.joinQueue(.valid), seq: 1)
    try connection.send(.leaveQueue, seq: 2)
    #expect(try await connection.channel.next("queueLeft").type == "queueLeft")
    #expect(await connection.channel.sent.map(\.seq) == [1, 2, 3])
    await connection.disconnect()
  }

  @Test("Concurrent senders never put sequence numbers out of order")
  func sequencing() async throws {
    let transport = FakeOutboundChannel()
    let channel = SequencedChannel(transport: UnevenTransport(recorder: transport))
    await withTaskGroup { group in
      for index in 0..<200 {
        group.addTask { await channel.send(.opponentLocked(TurnRef(turnIndex: index))) }
      }
    }
    await channel.close(code: .roomMoved)
    await channel.send(.opponentLocked(TurnRef(turnIndex: 999)))
    await channel.close(code: .protocolError)
    #expect(await transport.sent.map(\.seq) == Array(1...200))
    #expect(await transport.closeCodes == [.roomMoved])
  }

  @Test("Reconnecting mid-match sends a snapshot right after hello, and moves reach the room")
  func reconnect() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let connection = Connection(engine, user: match.p2User)
    guard case .hello(let hello) = try await connection.channel.next() else {
      throw UnexpectedMessage()
    }
    #expect(hello.hasActiveMatch)
    let snapshot = try await connection.channel.nextEnvelope()
    #expect(snapshot.message.type == "matchSnapshot")
    #expect(snapshot.seq == 2)
    #expect(snapshot.matchId == match.room.matchId)
    #expect(
      try await connection.channel.next() == .opponentPresence(Presence(isConnected: true)))

    let matchId = match.room.matchId
    try connection.send(
      .submitMove(SubmitMove(turnIndex: 0, ideology: .moderate)), seq: 1, matchId: matchId)
    #expect(
      try await connection.channel.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 1)))
    try connection.send(.requestSnapshot, seq: 2, matchId: matchId)
    #expect(try await connection.channel.next().progress?.yourPendingMove == .moderate)

    await connection.disconnect()
    #expect(
      try await match.p1.next("opponentPresence") == .opponentPresence(Presence(isConnected: true)))
    #expect(
      try await match.p1.next("opponentPresence") == .opponentPresence(Presence(isConnected: false))
    )
  }

  @Test("Match messages from a connection that holds no seat are refused")
  func notInMatch() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let idle = Connection(engine, user: user)
    _ = try await idle.channel.next()
    let move = ClientMessage.submitMove(SubmitMove(turnIndex: 0, ideology: .moderate))
    for (index, message) in [move, .quitMatch, .requestSnapshot].enumerated() {
      try idle.send(message, seq: index + 1)
      #expect(
        try await idle.channel.next()
          == .error(WireError(code: .notInMatch, clientSeq: index + 1)))
    }

    // The same player is then matched on another connection; this one still holds no seat.
    let (playing, opponent) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(user, on: playing)
    await engine.join(await engine.addUser(), on: opponent)
    _ = try await playing.next("matchFound")
    let matchId = try #require(try await engine.store.findActiveMatch(for: user))
    try idle.send(.quitMatch, seq: 4, matchId: matchId)
    #expect(
      try await idle.channel.next() == .error(WireError(code: .notInMatch, clientSeq: 4)))
    #expect(try await engine.store.findActiveMatch(for: user) != nil)
    await idle.disconnect()
  }

  @Test("A match message that names no match, or another one, is refused and changes nothing")
  func wrongMatchId() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let connection = Connection(engine, user: match.p1User)
    _ = try await connection.channel.next("opponentPresence")
    let move = ClientMessage.submitMove(SubmitMove(turnIndex: 0, ideology: .moderate))
    var seq = 0
    for wrong in [nil, UUID()] {
      for message in [move, .quitMatch, .requestSnapshot] {
        seq += 1
        try connection.send(message, seq: seq, matchId: wrong)
        #expect(
          try await connection.channel.next()
            == .error(WireError(code: .notInMatch, clientSeq: seq)))
      }
    }
    let stored = try await engine.store.loadMatch(matchId: match.room.matchId)
    #expect(stored.status == .inProgress)
    #expect(stored.turns.map(\.p1Move) == [nil])

    try connection.send(move, seq: 7, matchId: match.room.matchId)
    #expect(
      try await connection.channel.next() == .moveAccepted(MoveAck(turnIndex: 0, clientSeq: 7)))
    await connection.disconnect()
  }

  @Test("Unknown types and malformed payloads are answered without closing")
  func badMessages() async throws {
    let engine = Engine()
    let connection = Connection(engine, user: await engine.addUser())
    _ = try await connection.channel.next()
    connection.input.yield(
      #"{"protocolVersion":\#(GameWire.protocolVersion),"seq":1,"type":"taunt","payload":{}}"#)
    connection.input.yield("not json")
    connection.input.yield(
      #"{"protocolVersion":\#(GameWire.protocolVersion),"seq":3,"type":"submitMove","payload":{}}"#
    )
    try connection.send(.joinQueue(.valid), seq: 4)
    #expect(
      try await connection.channel.next()
        == .error(WireError(code: .unknownMessageType, clientSeq: 1)))
    #expect(try await connection.channel.next() == .error(WireError(code: .invalidPayload)))
    #expect(
      try await connection.channel.next()
        == .error(WireError(code: .invalidPayload, clientSeq: 3)))
    #expect(try await connection.channel.next().type == "queueStatus")
    #expect(await connection.channel.closeCodes.isEmpty)
    await connection.disconnect()
  }

  @Test("Another protocol version is refused and closed")
  func unsupportedProtocol() async throws {
    let engine = Engine()
    let connection = Connection(engine, user: await engine.addUser())
    _ = try await connection.channel.next()
    try connection.send(.leaveQueue, seq: 1, version: 1)
    #expect(
      try await connection.channel.next()
        == .error(WireError(code: .unsupportedProtocol, clientSeq: 1)))
    #expect(try await connection.channel.waitForClose() == .protocolError)
    await connection.task.value
  }

  @Test("Flooding closes the connection, and a new window forgives")
  func rateLimit() async throws {
    var limiter = RateLimiter(
      limit: 2, window: .seconds(1), startingAt: TestClock.Instant(offset: .zero))
    let allowed = [0, 0, 999, 1_000, 1_000, 1_000].map {
      limiter.allow(at: TestClock.Instant(offset: .milliseconds($0)))
    }
    #expect(allowed == [true, true, false, true, true, false])

    let engine = Engine()
    let connection = Connection(engine, user: await engine.addUser())
    for seq in 1...(engine.config.rateLimit + 5) { try connection.send(.quitMatch, seq: seq) }
    #expect(try await connection.channel.waitForClose() == .protocolError)
    await connection.task.value
    #expect(await connection.channel.count("error") == engine.config.rateLimit)
  }

  @Test("A socket is closed with 4001 once it reaches its longest lifetime, and not before")
  func lifetime() async throws {
    let engine = Engine()
    let lifetime = engine.config.maxSocketLifetime
    #expect(lifetime < .seconds(3_600), "Cloud Run would cut the request off first")
    let connection = Connection(engine, user: await engine.addUser())
    _ = try await connection.channel.next("hello")
    try await engine.clock.waitForSleeper(at: lifetime)
    engine.clock.advance(by: lifetime - .milliseconds(1))
    #expect(engine.clock.deadlines.contains(lifetime))
    #expect(await connection.channel.closeCodes.isEmpty)

    engine.clock.advance(by: .milliseconds(1))
    #expect(try await connection.channel.waitForClose() == .roomMoved)
    await connection.task.value
  }

  @Test("A socket that closes earlier takes its lifetime timer with it")
  func lifetimeCancelled() async throws {
    let engine = Engine()
    let lifetime = engine.config.maxSocketLifetime
    let connection = Connection(engine, user: await engine.addUser())
    _ = try await connection.channel.next("hello")
    try await engine.clock.waitForSleeper(at: lifetime)
    await connection.disconnect()
    #expect(!engine.clock.deadlines.contains(lifetime))
    engine.clock.advance(by: lifetime)
    #expect(await connection.channel.closeCodes.isEmpty)
  }

  @Test("Two missed pongs in a row close the connection and drop its ticket")
  func missedPongs() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let connection = Connection(engine, user: user)
    try connection.send(.joinQueue(.valid), seq: 1)
    _ = try await connection.channel.next("queueStatus")

    // Pings go out at 10, 20 and 30 s; only the second is answered.
    for tick in 1...4 {
      try await engine.clock.waitForSleeper(at: .seconds(10 * tick))
      if tick == 3 { connection.pongs.pongReceived() }
      #expect(await connection.channel.closeCodes.isEmpty)
      engine.clock.advance(by: .seconds(10))
    }
    try await engine.clock.waitForSleeper(at: .seconds(50))
    #expect(connection.pings.count == 4)
    #expect(await connection.channel.closeCodes.isEmpty)
    engine.clock.advance(by: .seconds(10))
    #expect(try await connection.channel.waitForClose() == .roomMoved)
    await connection.task.value

    let other = FakeOutboundChannel()
    await engine.join(await engine.addUser(), on: other)
    await engine.matchmaker.drain()
    #expect(await other.count("matchFound") == 0)
  }

  @Test("Pongs sent before any ping do not count towards later ones")
  func unsolicitedPongs() async throws {
    let engine = Engine()
    let connection = Connection(engine, user: await engine.addUser())
    for _ in 0..<5 { connection.pongs.pongReceived() }
    // Pings at 10 and 20 s go unanswered.
    for deadline in [10, 20, 30] {
      try await engine.clock.waitForSleeper(at: .seconds(deadline))
      #expect(await connection.channel.closeCodes.isEmpty)
      engine.clock.advance(by: .seconds(10))
    }
    #expect(try await connection.channel.waitForClose() == .roomMoved)
    #expect(connection.pings.count == 2)
    await connection.task.value
  }

  @Test("Session revoked between middleware auth and attach closes with 4004 without sending hello")
  func revokedSessionDuringUpgradeClosesWithoutHello() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    await engine.store.addSession(
      token: "toctou-token", userId: user,
      expiresAt: Date(timeIntervalSince1970: 1_800_000_000 + 90 * 86_400))
    let authenticated = try #require(
      try await engine.store.authenticateSession(bearerToken: "toctou-token"))

    // Revoke the session after middleware authentication, before ClientConnectionHandler.attach().
    try await engine.store.revokeSession(bearerToken: "toctou-token")

    let (incoming, input) = AsyncStream.makeStream(of: String.self)
    let channel = FakeOutboundChannel(onClose: { input.finish() })
    let pongs = PongTracker()
    let handler = ClientConnectionHandler(
      user: authenticated,
      transport: channel, heartbeat: Heartbeat(ping: {}, pongs: pongs),
      store: engine.flaky, matchmaker: engine.matchmaker, registry: engine.registry,
      clock: engine.clock, config: engine.config, logger: engine.logger)
    let task = Task { await handler.run(incoming: incoming) }

    #expect(try await channel.waitForClose() == .unauthorized)
    await task.value
    #expect(await channel.sent.isEmpty)
  }
}
