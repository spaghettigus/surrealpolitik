import Foundation
import GameCore
import GameWire
import Testing

@testable import GameClient

@Suite("GameClient Actor")
struct GameClientTests {
  @Test("Sequence deduplication drops <= lastSeq and gap detection sends requestSnapshot")
  func sequenceDedupAndGapDetection() async throws {
    let env = try await TestEnvironment.make()
    let matchId = UUID()
    let matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let progress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn = try await env.transport.waitForConnection(index: 0)

    // seq 1: hello
    try conn.emitServer(
      WireEnvelope(
        matchId: nil, seq: 1,
        message: .hello(Hello(supportedProtocolVersions: [1], hasActiveMatch: false)))
    )
    // seq 2: matchFound
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 2, message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    // Duplicate seq 2 -> must be dropped (should not emit a second .started).
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 2, message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    // Gap: seq 5 (skipped 3 and 4) -> must send requestSnapshot.
    try conn.emitServer(
      WireEnvelope(matchId: matchId, seq: 5, message: .opponentLocked(TurnRef(turnIndex: 0)))
    )

    let events = await collectEvents(
      from: env.client.events,
      until: { event in
        if case .opponentLocked(0) = event { return true }
        return false
      })

    let startedCount = events.filter {
      if case .started = $0 { return true }
      return false
    }.count
    #expect(startedCount == 1)

    let sentMessages = await conn.decodedClientMessages()
    #expect(
      sentMessages.contains {
        if case .requestSnapshot = $0 { return true }
        return false
      })

    await env.client.close()
  }

  @Test("Unacknowledged pick is re-sent once on reconnect snapshot if turn is still open")
  func unacknowledgedPickReplayedOnce() async throws {
    let env = try await TestEnvironment.make()
    let matchId = UUID()
    let matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let openProgress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn1 = try await env.transport.waitForConnection(index: 0)
    try conn1.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: openProgress)))
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .started = $0 { return true }
        return false
      })

    // Submit move without server ack, then simulate network drop.
    let pick = try #require(matchState.availableOptions(for: .playerOne).first)
    await env.client.submitMove(turnIndex: 0, ideology: pick)
    conn1.emitFailed("socket dropped")

    // Reconnects immediately on first drop.
    let conn2 = try await env.transport.waitForConnection(index: 1)
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchSnapshot(MatchSnapshot(setup: setup, progress: openProgress, history: []))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .synced = $0 { return true }
        return false
      })

    // Verify submitMove was re-sent once on conn2.
    let sentOnConn2 = await conn2.decodedClientMessages()
    let submitCount = sentOnConn2.filter {
      if case .submitMove(let m) = $0, m.turnIndex == 0, m.ideology == pick { return true }
      return false
    }.count
    #expect(submitCount == 1)

    // A second snapshot with still-nil pendingMove must NOT re-send a second time.
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 2,
        message: .matchSnapshot(MatchSnapshot(setup: setup, progress: openProgress, history: []))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .synced = $0 { return true }
        return false
      })
    let sentAfterSecondSnapshot = await conn2.decodedClientMessages()
    let submitCount2 = sentAfterSecondSnapshot.filter {
      if case .submitMove = $0 { return true }
      return false
    }.count
    #expect(submitCount2 == 1)

    await env.client.close()
  }

  @Test("Unacknowledged pick emits unacknowledgedPickMissed when turn advanced without our move")
  func unacknowledgedPickMissedAfterReconnect() async throws {
    let env = try await TestEnvironment.make()
    let matchId = UUID()
    var matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let turn0Progress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn1 = try await env.transport.waitForConnection(index: 0)
    try conn1.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: turn0Progress)))
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .started = $0 { return true }
        return false
      })

    // Submit move without ack, then drop connection.
    let pick = try #require(matchState.availableOptions(for: .playerOne).first)
    await env.client.submitMove(turnIndex: 0, ideology: pick)
    conn1.emitFailed("offline")

    // Advance match on server with turn 0 timed out (playerOne missed).
    let (timedOutState, _) = try MatchReducer.reduce(
      state: matchState, event: .turnTimedOut(turnIndex: 0))
    matchState = timedOutState
    let turn1Progress = WireProjector.progress(state: matchState, seat: .playerOne)
    let history = matchState.history.map { WireProjector.turnResult($0, for: .playerOne) }

    let conn2 = try await env.transport.waitForConnection(index: 1)
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchSnapshot(
          MatchSnapshot(setup: setup, progress: turn1Progress, history: history))
      )
    )

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .unacknowledgedPickMissed(0) = $0 { return true }
        return false
      })
    #expect(events.contains(.unacknowledgedPickMissed(turnIndex: 0)))

    await env.client.close()
  }

  @Test("Pong timeout tears down dead socket and triggers reconnect")
  func pingPongLivenessTimeoutTriggersReconnect() async throws {
    let env = try await TestEnvironment.make(hangPingOnFirstConnection: true)
    await env.client.reconnectToActiveMatch()
    _ = try await env.transport.waitForConnection(index: 0)

    // Advance deterministic clock past 10s ping interval, then past 5s pong timeout.
    await env.clock.waitUntilSleepRegistered(count: 1)
    await env.clock.advance(by: .seconds(10))
    await env.clock.waitUntilSleepRegistered(count: 2)
    await env.clock.advance(by: .seconds(5))

    // Liveness timeout should trigger immediate first reconnect -> connection index 1 opens.
    _ = try await env.transport.waitForConnection(index: 1)
    #expect(await env.client.openSocketCount == 1)

    await env.client.close()
    #expect(await env.client.openSocketCount == 0)
  }

  @Test("hello(hasActiveMatch: false) while desired == .match fetches lastMatch and closes socket")
  func helloNoActiveMatchFetchesLastMatch() async throws {
    let matchId = UUID()
    let lastMatch = LastMatchSummary(
      matchId: matchId,
      outcome: .opponentWon,
      reason: .forfeitMissedTurns,
      forfeitedBy: .you,
      opponentUsername: "Babbage",
      opponentLook: .vultureSenator,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 8,
      finishedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
    let profile = AccountProfile(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1180,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      activeMatchId: nil,
      lastMatch: lastMatch
    )

    let env = try await TestEnvironment.make(accountProfile: profile)
    await env.client.reconnectToActiveMatch()
    let conn = try await env.transport.waitForConnection(index: 0)

    try conn.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 1,
        message: .hello(Hello(supportedProtocolVersions: [1], hasActiveMatch: false))
      )
    )

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .finished = $0 { return true }
        return false
      })
    #expect(
      events.contains(
        .finished(
          ClientMatchFinished(
            outcome: .opponentWon,
            reason: .forfeitMissedTurns,
            forfeitedBy: .you,
            yourTotalHalfPoints: 4,
            opponentTotalHalfPoints: 8
          )
        )
      )
    )
    #expect(await env.client.openSocketCount == 0)
  }

  @Test("Close 4004 unauthorized wipes token store and stops client")
  func close4004WipesTokenAndStops() async throws {
    let env = try await TestEnvironment.make()
    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn = try await env.transport.waitForConnection(index: 0)

    conn.emitClosed(code: 4004, reason: "unauthorized")

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.stopped(reason: .unauthorized)) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.stopped(reason: .unauthorized))))
    #expect(await env.tokenStore.loadToken() == nil)
    #expect(await env.client.openSocketCount == 0)
  }

  // MARK: - Helpers

  private func makeSampleMatchState() -> MatchState {
    var rng = TestRNG(seed: 42)
    return MatchState.start(
      p1Bases: .uniform(.moderate),
      p2Bases: .uniform(.liberal),
      rules: .standardOnline,
      using: &rng
    )
  }

  private func collectEvents(
    from stream: AsyncStream<ClientMatchEvent>,
    until predicate: @escaping @Sendable (ClientMatchEvent) -> Bool
  ) async -> [ClientMatchEvent] {
    var collected: [ClientMatchEvent] = []
    for await event in stream {
      collected.append(event)
      if predicate(event) {
        break
      }
    }
    return collected
  }
}

// MARK: - Deterministic Test Doubles

private struct TestEnvironment {
  let client: GameClient
  let transport: FakeWebSocketTransport
  let clock: FakeClientClock
  let tokenStore: InMemoryTokenStore

  static func make(
    accountProfile: AccountProfile? = nil,
    hangPingOnFirstConnection: Bool = false
  ) async throws -> TestEnvironment {
    let tokenStore = InMemoryTokenStore(initialToken: "test-bearer-token")
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport(hangPingOnFirstConnection: hangPingOnFirstConnection)
    let httpTransport = StubHTTPTransport(profile: accountProfile)
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: httpTransport,
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: tokenStore,
      clock: clock,
      pingInterval: .seconds(10),
      pongTimeout: .seconds(5),
      jitterProvider: { 1.0 }
    )
    return TestEnvironment(
      client: client,
      transport: transport,
      clock: clock,
      tokenStore: tokenStore
    )
  }
}

private struct StubHTTPTransport: HTTPTransport {
  let profile: AccountProfile?

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    if let profile, request.url?.path == "/v1/account" {
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))
    }
    return HTTPResponse(statusCode: 204, body: Data())
  }
}

private actor FakeClientClock: ClientClock {
  private struct Sleeper {
    let wakeAt: ContinuousClock.Instant
    let continuation: CheckedContinuation<Void, any Error>
  }

  private var current: ContinuousClock.Instant = ContinuousClock.now
  private var sleepers: [Sleeper] = []
  private var totalSleepCalls: Int = 0

  nonisolated var now: ContinuousClock.Instant {
    // Only used for elapsed calculations; in tests we read snapshot safely.
    ContinuousClock.now
  }

  func sleep(for duration: Duration) async throws {
    totalSleepCalls += 1
    let wakeAt = current.advanced(by: duration)
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        if wakeAt <= current {
          continuation.resume()
        } else {
          sleepers.append(Sleeper(wakeAt: wakeAt, continuation: continuation))
        }
      }
    } onCancel: {
      Task {
        await self.cancelAllCancelled()
      }
    }
  }

  func waitUntilSleepRegistered(count: Int) async {
    while totalSleepCalls < count {
      await Task.yield()
    }
  }

  func advance(by duration: Duration) {
    current = current.advanced(by: duration)
    var remaining: [Sleeper] = []
    for sleeper in sleepers {
      if sleeper.wakeAt <= current {
        sleeper.continuation.resume()
      } else {
        remaining.append(sleeper)
      }
    }
    sleepers = remaining
  }

  private func cancelAllCancelled() {
    // Allow task cancellation to clean up naturally when test ends.
  }
}

private actor FakeWebSocketTransport: WebSocketTransport {
  private var connections: [FakeWebSocketConnection] = []
  private var waiters: [(Int, CheckedContinuation<FakeWebSocketConnection, any Error>)] = []
  private let hangPingOnFirstConnection: Bool

  init(hangPingOnFirstConnection: Bool = false) {
    self.hangPingOnFirstConnection = hangPingOnFirstConnection
  }

  func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection {
    let index = connections.count
    let shouldHangPing = hangPingOnFirstConnection && index == 0
    let conn = FakeWebSocketConnection(hangPing: shouldHangPing)
    connections.append(conn)
    var remainingWaiters: [(Int, CheckedContinuation<FakeWebSocketConnection, any Error>)] = []
    for (targetIndex, cont) in waiters {
      if targetIndex < connections.count {
        cont.resume(returning: connections[targetIndex])
      } else {
        remainingWaiters.append((targetIndex, cont))
      }
    }
    waiters = remainingWaiters
    return conn
  }

  func waitForConnection(index: Int) async throws -> FakeWebSocketConnection {
    if index < connections.count {
      return connections[index]
    }
    return try await withCheckedThrowingContinuation { continuation in
      waiters.append((index, continuation))
    }
  }
}

private final class FakeWebSocketConnection: WebSocketConnection, Sendable {
  let inbound: AsyncStream<WebSocketInboundEvent>
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation
  private let recorder = SentTextRecorder()
  private let hangPing: Bool

  init(hangPing: Bool = false) {
    let (stream, continuation) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
    self.inbound = stream
    self.continuation = continuation
    self.hangPing = hangPing
  }

  func send(text: String) async throws {
    await recorder.append(text)
  }

  func sendPing() async throws {
    if hangPing {
      // Never returns unless cancelled.
      try await Task.sleep(for: .seconds(3600))
    }
  }

  func close(code: UInt16?, reason: String?) async {
    continuation.finish()
  }

  func emitServer(_ envelope: WireEnvelope<ServerMessage>) throws {
    let data = try WireJSON.makeEncoder().encode(envelope)
    let text = String(decoding: data, as: UTF8.self)
    continuation.yield(.text(text, receivedAt: ContinuousClock.now))
  }

  func emitClosed(code: UInt16?, reason: String?) {
    continuation.yield(.closed(code: code, reason: reason))
    continuation.finish()
  }

  func emitFailed(_ message: String) {
    continuation.yield(.failed(message))
    continuation.finish()
  }

  func decodedClientMessages() async -> [ClientMessage] {
    let texts = await recorder.allTexts()
    let decoder = WireJSON.makeDecoder()
    return texts.compactMap { text in
      try? decoder.decode(WireEnvelope<ClientMessage>.self, from: Data(text.utf8)).message
    }
  }
}

private actor SentTextRecorder {
  private var texts: [String] = []

  func append(_ text: String) {
    texts.append(text)
  }

  func allTexts() -> [String] {
    texts
  }
}

private struct TestRNG: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state
  }
}
