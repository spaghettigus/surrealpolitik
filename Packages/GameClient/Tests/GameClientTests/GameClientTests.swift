import Foundation
import GameCore
import GameWire
import Testing
import os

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

  @Test("Offline connect-then-fail escalates through backoff and stops at 60s budget")
  func offlineConnectFailuresEscalateAndStopAt60sBudget() async throws {
    let env = try await TestEnvironment.make()
    await env.client.reconnectToActiveMatch()

    // Attempt 1 connects, then fails before any session progress -> immediate retry + starts 60s budget.
    let conn0 = try await env.transport.waitForConnection(index: 0)
    conn0.emitFailed("503 service unavailable")

    // Attempt 2 connects immediately, then fails -> schedules 500ms backoff (no counter reset!).
    let conn1 = try await env.transport.waitForConnection(index: 1)
    conn1.emitFailed("503 service unavailable")

    // Wait for backoff timer sleep, advance 500ms -> attempt 3 opens.
    await env.clock.waitUntilSleeper(withDuration: .milliseconds(500))
    await env.clock.advance(by: .milliseconds(500))
    let conn2 = try await env.transport.waitForConnection(index: 2)
    conn2.emitFailed("503 service unavailable")

    // Next backoff must be 1000ms (proving backoff escalated and did NOT reset on connect).
    await env.clock.waitUntilSleeper(withDuration: .milliseconds(1_000))

    // Advancing past the 60s budget timer stops the client even while waiting in backoff.
    await env.clock.advance(by: .seconds(60))

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.stopped(reason: .reconnectBudgetExhausted)) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.stopped(reason: .reconnectBudgetExhausted))))
    #expect(await env.client.openSocketCount == 0)
  }

  @Test("Three consecutive hello + 4001 closes retry immediately x3 then enter backoff")
  func threeHelloPlus4001ClosesThenBackoff() async throws {
    let env = try await TestEnvironment.make()
    await env.client.reconnectToActiveMatch()

    // 3 consecutive hello(hasActiveMatch: true) + 4001 closes -> immediate retries (conn 1, 2, 3).
    for index in 0..<3 {
      let conn = try await env.transport.waitForConnection(index: index)
      try conn.emitServer(
        WireEnvelope(
          matchId: nil,
          seq: 1,
          message: .hello(Hello(supportedProtocolVersions: [1], hasActiveMatch: true))
        )
      )
      conn.emitClosed(code: 4001, reason: "roomMoved")
    }

    // 4th connection also gets hello + 4001 -> must NOT open conn 4 immediately; must schedule 500ms backoff!
    let conn3 = try await env.transport.waitForConnection(index: 3)
    try conn3.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 1,
        message: .hello(Hello(supportedProtocolVersions: [1], hasActiveMatch: true))
      )
    )
    conn3.emitClosed(code: 4001, reason: "roomMoved")

    await env.clock.waitUntilSleeper(withDuration: .milliseconds(500))
    #expect(await env.transport.connectionCount == 4)

    await env.clock.advance(by: .milliseconds(500))
    _ = try await env.transport.waitForConnection(index: 4)

    await env.client.close()
  }

  @Test("Backgrounding while openSocket awaits loadToken never opens a live socket")
  func backgroundDuringLoadTokenNeverOpensSocket() async throws {
    let gatedStore = GatedTokenStore(token: "valid-token")
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport()
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: StubHTTPTransport(profile: nil),
      tokenStore: gatedStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: gatedStore,
      clock: clock
    )

    let connectTask = Task {
      await client.reconnectToActiveMatch()
    }
    await gatedStore.waitUntilLoadStarted()

    // App backgrounds while openSocket is suspended inside loadToken().
    await client.handleAppBackground()
    await gatedStore.releaseLoad()
    await connectTask.value

    #expect(await transport.connectionCount == 0)
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .suspended)

    await client.close()
  }

  @Test("Deallocating GameClient cancels loops, closes socket, and finishes events stream")
  func deinitCleansUpTasksSocketAndStream() async throws {
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "test-token")
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: StubHTTPTransport(profile: nil),
      tokenStore: tokenStore
    )

    var client: GameClient? = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: tokenStore,
      clock: clock
    )
    let stream = try #require(client?.events)
    await client?.reconnectToActiveMatch()
    let conn = try await transport.waitForConnection(index: 0)

    // Release the client without calling close().
    client = nil

    // Stream must finish cleanly and the underlying connection must close.
    for await _ in stream {}
    await conn.waitUntilClosed()
    #expect(conn.wasClosed)
  }

  @Test("quitMatch while disconnected emits quitFailed and does not silently go idle")
  func quitMatchWhileDisconnectedEmitsQuitFailed() async throws {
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
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .started = $0 { return true }
        return false
      })

    // Background suspends the match (socket is now nil).
    await env.client.handleAppBackground()
    await env.client.quitMatch()

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .quitFailed = $0 { return true }
        return false
      })
    #expect(
      events.contains {
        if case .quitFailed(let msg) = $0 {
          return msg.contains("Couldn't send forfeit while offline")
        }
        return false
      })
    #expect(await env.client.currentLinkState == .suspended)

    await env.client.close()
  }

  @Test("Idle player foregrounding multiple times does not replay old lastMatch")
  func idleForegroundDoesNotReplayOldLastMatch() async throws {
    let lastMatch = LastMatchSummary(
      matchId: UUID(),
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      opponentUsername: "Babbage",
      opponentLook: .vultureSenator,
      yourTotalHalfPoints: 10,
      opponentTotalHalfPoints: 6,
      finishedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
    let profile = AccountProfile(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1220,
      lifetimeBestElo: 1220,
      consentVersion: 1,
      activeMatchId: nil,
      lastMatch: lastMatch
    )

    let httpCounter = CountingStubHTTPTransport(profile: profile)
    let env = try await TestEnvironment.make(httpTransport: httpCounter)

    // Foreground twice while idle on Home.
    await env.client.handleAppForeground()
    await httpCounter.waitForRequestCount(1)
    await env.client.handleAppForeground()
    await httpCounter.waitForRequestCount(2)

    // Close client so events stream finishes, then verify zero .finished events were emitted.
    await env.client.close()
    let client = env.client
    #expect(await client.currentLinkState == .idle)
    // Emit a fresh joinQueue + 4004 to terminate our event scan deterministically.
    await client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn = try await env.transport.waitForConnection(index: 0)
    conn.emitClosed(code: 4004, reason: "done")
    let events = await collectEvents(
      from: client.events,
      until: {
        if case .linkChanged(.stopped(reason: .unauthorized)) = $0 { return true }
        return false
      })
    let finishedCount = events.filter {
      if case .finished = $0 { return true }
      return false
    }.count
    #expect(finishedCount == 0)
  }

  @Test("Transient foreground account check failure recovers from suspended to reconnecting")
  func transientForegroundFailureRecoversFromSuspended() async throws {
    let failingHTTP = FailingHTTPTransport()
    let env = try await TestEnvironment.make(httpTransport: failingHTTP)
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
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .started = $0 { return true }
        return false
      })

    await env.client.handleAppBackground()
    #expect(await env.client.currentLinkState == .suspended)

    // Foreground check fails transiently -> must transition to .reconnecting (not stay stuck in .suspended).
    await env.client.handleAppForeground()
    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.reconnecting) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.reconnecting)))

    await env.client.close()
  }

  @Test("Token storage error stops with tokenStorageFailed without wiping token")
  func tokenStorageErrorStopsWithoutWipingToken() async throws {
    let throwingStore = ThrowingTokenStore()
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport()
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: StubHTTPTransport(profile: nil),
      tokenStore: throwingStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: throwingStore,
      clock: clock
    )

    await client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let events = await collectEvents(
      from: client.events,
      until: {
        if case .linkChanged(.stopped(reason: .tokenStorageFailed)) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.stopped(reason: .tokenStorageFailed))))
    #expect(await throwingStore.clearCount == 0)
    #expect(await client.openSocketCount == 0)
  }

  @Test("leaveQueue after matchFound is a safe no-op and keeps the match socket live")
  func leaveQueueAfterMatchFoundIsNoOp() async throws {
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
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .started = $0 { return true }
        return false
      })

    // User taps cancel just as matchFound landed -> must NOT close the live match socket.
    await env.client.leaveQueue()
    #expect(await env.client.openSocketCount == 1)
    #expect(await env.client.currentLinkState == .live)
    #expect(!conn.wasClosed)

    await env.client.close()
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
    hangPingOnFirstConnection: Bool = false,
    httpTransport: (any HTTPTransport)? = nil
  ) async throws -> TestEnvironment {
    let tokenStore = InMemoryTokenStore(initialToken: "test-bearer-token")
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport(hangPingOnFirstConnection: hangPingOnFirstConnection)
    let resolvedHTTP = httpTransport ?? StubHTTPTransport(profile: accountProfile)
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: resolvedHTTP,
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
    try Task.checkCancellation()
    if let profile, request.url?.path == "/v1/account" {
      return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))
    }
    return HTTPResponse(statusCode: 204, body: Data())
  }
}

private actor CountingStubHTTPTransport: HTTPTransport {
  private let profile: AccountProfile
  private var count: Int = 0
  private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []

  init(profile: AccountProfile) {
    self.profile = profile
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try Task.checkCancellation()
    count += 1
    var remaining: [(Int, CheckedContinuation<Void, Never>)] = []
    for (target, cont) in waiters {
      if count >= target {
        cont.resume()
      } else {
        remaining.append((target, cont))
      }
    }
    waiters = remaining
    return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(profile))
  }

  func waitForRequestCount(_ target: Int) async {
    if count >= target { return }
    await withCheckedContinuation { cont in
      waiters.append((target, cont))
    }
  }
}

private struct FailingHTTPTransport: HTTPTransport {
  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try Task.checkCancellation()
    throw URLError(.timedOut)
  }
}

private actor GatedTokenStore: TokenStoring {
  private let token: String
  private var loadStarted = false
  private var loadStartedWaiter: CheckedContinuation<Void, Never>?
  private var releaseWaiter: CheckedContinuation<Void, Never>?
  private var released = false

  init(token: String) {
    self.token = token
  }

  func loadToken() async throws -> String? {
    loadStarted = true
    loadStartedWaiter?.resume()
    loadStartedWaiter = nil
    if !released {
      await withCheckedContinuation { cont in
        releaseWaiter = cont
      }
    }
    return token
  }

  func saveToken(_ token: String) async throws {}
  func clearToken() async throws {}

  func waitUntilLoadStarted() async {
    if loadStarted { return }
    await withCheckedContinuation { cont in
      loadStartedWaiter = cont
    }
  }

  func releaseLoad() {
    released = true
    releaseWaiter?.resume()
    releaseWaiter = nil
  }
}

private actor ThrowingTokenStore: TokenStoring {
  struct StorageError: Error {}
  private(set) var clearCount = 0

  func loadToken() async throws -> String? {
    throw StorageError()
  }

  func saveToken(_ token: String) async throws {
    throw StorageError()
  }

  func clearToken() async throws {
    clearCount += 1
  }
}

private final class FakeClientClock: ClientClock, Sendable {
  private struct Sleeper: Sendable {
    let id: UUID
    let duration: Duration
    let wakeAt: ContinuousClock.Instant
    let continuation: CheckedContinuation<Void, any Error>
  }

  private struct ClockState: Sendable {
    var current: ContinuousClock.Instant = ContinuousClock.now
    var sleepers: [Sleeper] = []
    var totalSleepCalls: Int = 0
    var countWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    var durationWaiters: [(Duration, CheckedContinuation<Void, Never>)] = []
  }

  private let state = OSAllocatedUnfairLock(initialState: ClockState())

  var now: ContinuousClock.Instant {
    state.withLock { $0.current }
  }

  func sleep(for duration: Duration) async throws {
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let toWake: ([CheckedContinuation<Void, Never>], Bool, Bool) = state.withLock { s in
          s.totalSleepCalls += 1
          var readyWaiters: [CheckedContinuation<Void, Never>] = []
          var remainingCount: [(Int, CheckedContinuation<Void, Never>)] = []
          for (target, waiter) in s.countWaiters {
            if s.totalSleepCalls >= target {
              readyWaiters.append(waiter)
            } else {
              remainingCount.append((target, waiter))
            }
          }
          s.countWaiters = remainingCount

          var remainingDuration: [(Duration, CheckedContinuation<Void, Never>)] = []
          for (targetDuration, waiter) in s.durationWaiters {
            if targetDuration == duration {
              readyWaiters.append(waiter)
            } else {
              remainingDuration.append((targetDuration, waiter))
            }
          }
          s.durationWaiters = remainingDuration

          if Task.isCancelled {
            return (readyWaiters, false, true)
          }
          let wakeAt = s.current.advanced(by: duration)
          if wakeAt <= s.current {
            return (readyWaiters, true, false)
          }
          s.sleepers.append(
            Sleeper(id: id, duration: duration, wakeAt: wakeAt, continuation: continuation)
          )
          return (readyWaiters, false, false)
        }
        for waiter in toWake.0 {
          waiter.resume()
        }
        if toWake.2 {
          continuation.resume(throwing: CancellationError())
        } else if toWake.1 {
          continuation.resume()
        }
      }
    } onCancel: {
      let cancelled = state.withLock { s -> CheckedContinuation<Void, any Error>? in
        guard let idx = s.sleepers.firstIndex(where: { $0.id == id }) else { return nil }
        return s.sleepers.remove(at: idx).continuation
      }
      cancelled?.resume(throwing: CancellationError())
    }
  }

  func waitUntilSleepRegistered(count: Int) async {
    await withCheckedContinuation { continuation in
      let alreadyMet = state.withLock { s -> Bool in
        if s.totalSleepCalls >= count {
          return true
        }
        s.countWaiters.append((count, continuation))
        return false
      }
      if alreadyMet {
        continuation.resume()
      }
    }
  }

  func waitUntilSleeper(withDuration duration: Duration) async {
    await withCheckedContinuation { continuation in
      let alreadyPresent = state.withLock { s -> Bool in
        if s.sleepers.contains(where: { $0.duration == duration }) {
          return true
        }
        s.durationWaiters.append((duration, continuation))
        return false
      }
      if alreadyPresent {
        continuation.resume()
      }
    }
  }

  func advance(by duration: Duration) async {
    let ready: [CheckedContinuation<Void, any Error>] = state.withLock { s in
      s.current = s.current.advanced(by: duration)
      var fired: [CheckedContinuation<Void, any Error>] = []
      var remaining: [Sleeper] = []
      for sleeper in s.sleepers {
        if sleeper.wakeAt <= s.current {
          fired.append(sleeper.continuation)
        } else {
          remaining.append(sleeper)
        }
      }
      s.sleepers = remaining
      return fired
    }
    for continuation in ready {
      continuation.resume()
    }
  }
}

private actor FakeWebSocketTransport: WebSocketTransport {
  private var connections: [FakeWebSocketConnection] = []
  private var waiters: [(Int, CheckedContinuation<FakeWebSocketConnection, any Error>)] = []
  private let hangPingOnFirstConnection: Bool

  init(hangPingOnFirstConnection: Bool = false) {
    self.hangPingOnFirstConnection = hangPingOnFirstConnection
  }

  var connectionCount: Int {
    connections.count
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
  private struct State: Sendable {
    var closed: Bool = false
    var pingContinuation: CheckedContinuation<Void, any Error>?
    var closeWaiters: [CheckedContinuation<Void, Never>] = []
  }

  let inbound: AsyncStream<WebSocketInboundEvent>
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation
  private let recorder = SentTextRecorder()
  private let hangPing: Bool
  private let state = OSAllocatedUnfairLock(initialState: State())

  init(hangPing: Bool = false) {
    let (stream, continuation) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
    self.inbound = stream
    self.continuation = continuation
    self.hangPing = hangPing
  }

  var wasClosed: Bool {
    state.withLock { $0.closed }
  }

  func waitUntilClosed() async {
    await withCheckedContinuation { cont in
      let alreadyClosed = state.withLock { s -> Bool in
        if s.closed { return true }
        s.closeWaiters.append(cont)
        return false
      }
      if alreadyClosed {
        cont.resume()
      }
    }
  }

  func send(text: String) async throws {
    await recorder.append(text)
  }

  func sendPing() async throws {
    if hangPing {
      // Deliberately ignores task cancellation (mimicking a blackholed socket);
      // only unblocks when close() is called on the dead connection.
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
        let alreadyClosed = state.withLock { s -> Bool in
          if s.closed { return true }
          s.pingContinuation = cont
          return false
        }
        if alreadyClosed {
          cont.resume(throwing: WebSocketTransportError.connectionClosed)
        }
      }
    }
  }

  func close(code: UInt16?, reason: String?) async {
    let (pingCont, waiters) = state.withLock {
      s -> (CheckedContinuation<Void, any Error>?, [CheckedContinuation<Void, Never>]) in
      s.closed = true
      let p = s.pingContinuation
      s.pingContinuation = nil
      let w = s.closeWaiters
      s.closeWaiters.removeAll()
      return (p, w)
    }
    pingCont?.resume(throwing: WebSocketTransportError.connectionClosed)
    for waiter in waiters {
      waiter.resume()
    }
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
