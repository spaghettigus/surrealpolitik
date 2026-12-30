import Foundation
import GameCore
import GameWire
import Testing
import os

@testable import GameClient

@Suite("GameClient Actor")
struct GameClientTests {
  @Test(
    "Sequence deduplication drops <= lastSeq and gap detection sends requestSnapshot",
    .timeLimit(.minutes(1))
  )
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
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false)))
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

  @Test("A queue status carries the server's hold reason to the client", .timeLimit(.minutes(1)))
  func queueHoldReason() async throws {
    let env = try await TestEnvironment.make()
    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn = try await env.transport.waitForConnection(index: 0)
    try conn.emitServer(
      WireEnvelope(
        matchId: nil, seq: 1,
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false))))
    let holds: [WireQueueHoldReason?] = [nil, .seasonRollingOver, .unknown, nil]
    for (index, hold) in holds.enumerated() {
      try conn.emitServer(
        WireEnvelope(
          matchId: nil, seq: index + 2,
          message: .queueStatus(
            QueueStatus(waitedMs: index * 1_000, ratingBracket: 100, hold: hold))))
    }

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .searching(let progress) = $0 { return progress.waitSeconds == 3 }
        return false
      })
    let reported = events.compactMap { event -> ClientQueueProgress? in
      if case .searching(let progress) = event { return progress }
      return nil
    }
    #expect(reported.map(\.hold) == [nil, .seasonRollingOver, .other, nil])

    await env.client.close()
  }

  @Test(
    "Unacknowledged pick is re-sent once on reconnect snapshot if turn is still open",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "Unacknowledged pick emits unacknowledgedPickMissed when turn advanced without our move",
    .timeLimit(.minutes(1))
  )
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

  @Test("Pong timeout tears down dead socket and triggers reconnect", .timeLimit(.minutes(1)))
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

  @Test(
    "Offline connect-then-fail escalates through backoff and stops at 60s budget",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "Three consecutive hello + 4001 closes retry immediately x3 then enter backoff",
    .timeLimit(.minutes(1))
  )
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
          message: .hello(
            Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: true))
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
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: true))
      )
    )
    conn3.emitClosed(code: 4001, reason: "roomMoved")

    await env.clock.waitUntilSleeper(withDuration: .milliseconds(500))
    #expect(await env.transport.connectionCount == 4)

    await env.clock.advance(by: .milliseconds(500))
    _ = try await env.transport.waitForConnection(index: 4)

    await env.client.close()
  }

  @Test(
    "Backgrounding while openSocket awaits loadToken never opens a live socket",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "Deallocating GameClient cancels loops, closes socket, and finishes events stream",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "quitMatch while disconnected emits quitFailed and does not silently go idle",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "Idle player foregrounding multiple times does not replay old lastMatch",
    .timeLimit(.minutes(1))
  )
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

    // Foreground twice while idle on Home and await full processing of each check before closing.
    await env.client.handleAppForeground()
    await httpCounter.waitForRequestCount(1)
    await env.client.waitForPendingAccountFetch()
    await env.client.handleAppForeground()
    await httpCounter.waitForRequestCount(2)
    await env.client.waitForPendingAccountFetch()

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

  @Test(
    "Transient foreground account check failure recovers from suspended to reconnecting",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "Token storage error stops with tokenStorageFailed as final link state without wiping token",
    .timeLimit(.minutes(1))
  )
  func tokenStorageErrorStopsWithoutWipingToken() async throws {
    let throwingStore = ThrowingTokenStore()
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport()
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: StubHTTPTransport(profile: nil),
      tokenStore: throwingStore
    )
    var client: GameClient? = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: throwingStore,
      clock: clock
    )
    let stream = try #require(client?.events)

    await client?.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    #expect(await throwingStore.clearCount == 0)
    #expect(await client?.openSocketCount == 0)

    // Release client so stream finishes and we inspect EVERY emitted link state, including the final one.
    client = nil
    var linkStates: [ClientLinkState] = []
    for await event in stream {
      if case .linkChanged(let state) = event {
        linkStates.append(state)
      }
    }
    #expect(linkStates == [.connecting, .stopped(reason: .tokenStorageFailed)])
    #expect(linkStates.last == .stopped(reason: .tokenStorageFailed))
  }

  @Test(
    "leaveQueue after matchFound is a safe no-op and keeps the match socket live",
    .timeLimit(.minutes(1))
  )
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

  @Test(
    "hello(hasActiveMatch: false) while desired == .match fetches lastMatch and closes socket",
    .timeLimit(.minutes(1))
  )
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
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false))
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

  @Test("Close 4004 unauthorized wipes token store and stops client", .timeLimit(.minutes(1)))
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

  @Test(
    "Re-backgrounding before foreground account check returns with activeMatchId opens zero sockets",
    .timeLimit(.minutes(1))
  )
  func backgroundDuringForegroundAccountCheckWithActiveMatchOpensZeroSockets() async throws {
    let matchId = UUID()
    let profile = AccountProfile(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      activeMatchId: matchId,
      lastMatch: nil
    )
    let body = try WireJSON.makeEncoder().encode(profile)
    let gatedHTTP = GatedHTTPTransport(
      result: .success(HTTPResponse(statusCode: 200, body: body))
    )
    let env = try await TestEnvironment.make(httpTransport: gatedHTTP)
    let matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let progress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn0 = try await env.transport.waitForConnection(index: 0)
    try conn0.emitServer(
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

    // Foreground triggers GET /v1/account; app re-backgrounds before HTTP responds.
    await env.client.handleAppForeground()
    await gatedHTTP.waitUntilRequestStarted()
    await env.client.handleAppBackground()

    // Now the stale HTTP response arrives with activeMatchId != nil.
    await gatedHTTP.release()
    await env.client.waitForPendingAccountFetch()
    await Task.yield()

    #expect(await env.transport.connectionCount == 1)
    #expect(await env.client.openSocketCount == 0)
    #expect(await env.client.currentLinkState == .suspended)

    await env.client.close()
  }

  @Test(
    "Re-backgrounding before foreground account check fails transiently stays suspended with zero sockets",
    .timeLimit(.minutes(1))
  )
  func backgroundDuringForegroundAccountCheckFailureStaysSuspended() async throws {
    let matchId = UUID()
    let gatedHTTP = GatedHTTPTransport(result: .failure(URLError(.timedOut)))
    let env = try await TestEnvironment.make(httpTransport: gatedHTTP)
    let matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let progress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn0 = try await env.transport.waitForConnection(index: 0)
    try conn0.emitServer(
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
    await env.client.handleAppForeground()
    await gatedHTTP.waitUntilRequestStarted()
    await env.client.handleAppBackground()

    await gatedHTTP.release()
    await env.client.waitForPendingAccountFetch()
    await Task.yield()

    #expect(await env.transport.connectionCount == 1)
    #expect(await env.client.openSocketCount == 0)
    #expect(await env.client.currentLinkState == .suspended)

    await env.client.close()
  }

  @Test(
    "Foreground GET /v1/account 401 tears down an active live WebSocket connection",
    .timeLimit(.minutes(1))
  )
  func foregroundAccount401TearsDownLiveSocket() async throws {
    let unauthorizedHTTP = StatusHTTPTransport(statusCode: 401, body: Data())
    let env = try await TestEnvironment.make(httpTransport: unauthorizedHTTP)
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
    #expect(await env.client.currentLinkState == .live)

    // Foreground account check returns 401 while socket is still live -> must tear down socket.
    await env.client.handleAppForeground()
    await env.client.waitForPendingAccountFetch()

    #expect(conn.wasClosed)
    #expect(await env.client.openSocketCount == 0)
    #expect(await env.client.currentLinkState == .stopped(reason: .unauthorized))
  }

  @Test(
    "Foreground GET /v1/account 401 does not clobber a newer token saved mid-request",
    .timeLimit(.minutes(1))
  )
  func foregroundAccount401PreservesNewerToken() async throws {
    let gatedHTTP = GatedHTTPTransport(
      result: .success(HTTPResponse(statusCode: 401, body: Data())))
    let env = try await TestEnvironment.make(httpTransport: gatedHTTP)

    await env.client.handleAppForeground()
    await gatedHTTP.waitUntilRequestStarted()

    // User signs in with a fresh token while the old GET /v1/account request is still in flight.
    await env.tokenStore.saveToken("newer-session-token")
    await gatedHTTP.release()
    await env.client.waitForPendingAccountFetch()

    #expect(await env.tokenStore.loadToken() == "newer-session-token")
    #expect(await env.client.currentLinkState == .stopped(reason: .unauthorized))
  }

  @Test(
    "Failed GET /v1/account after hello(hasActiveMatch: false) emits resultFetchFailed",
    .timeLimit(.minutes(1))
  )
  func failedResultFetchAfterHelloNoActiveMatchEmitsError() async throws {
    let failingHTTP = FailingHTTPTransport()
    let env = try await TestEnvironment.make(httpTransport: failingHTTP)

    await env.client.reconnectToActiveMatch()
    let conn = try await env.transport.waitForConnection(index: 0)

    try conn.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 1,
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false))
      )
    )

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.stopped(reason: .resultFetchFailed)) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.stopped(reason: .resultFetchFailed))))
    #expect(await env.client.openSocketCount == 0)
  }

  @Test(
    "Failed GET /v1/account during a healthy live match never ends the match",
    .timeLimit(.minutes(1))
  )
  func failedForegroundAccountCheckDuringLiveMatchKeepsSocketLive() async throws {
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
    #expect(await env.client.currentLinkState == .live)

    // Foreground account check fails transiently while match is live -> must keep match live!
    await env.client.handleAppForeground()
    await env.client.waitForPendingAccountFetch()

    #expect(!conn.wasClosed)
    #expect(await env.client.openSocketCount == 1)
    #expect(await env.client.currentLinkState == .live)
  }

  @Test(
    "Failing send from an older connection generation never tears down a newer live connection",
    .timeLimit(.minutes(1))
  )
  func staleGenerationSendErrorDoesNotTearDownNewerConnection() async throws {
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
    let conn0 = try await env.transport.waitForConnection(index: 0)
    try conn0.emitServer(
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

    // Arm the send gate on conn0 so submitMove suspends inside send(text:).
    conn0.armNextSendGate()
    let pick = try #require(matchState.availableOptions(for: .playerOne).first)
    let sendTask = Task {
      await env.client.submitMove(turnIndex: 0, ideology: pick)
    }
    await conn0.waitUntilGatedSendStarted()

    // conn0 drops and conn1 reconnects and becomes .live.
    conn0.emitFailed("old connection dropped")
    let conn1 = try await env.transport.waitForConnection(index: 1)
    try conn1.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchSnapshot(MatchSnapshot(setup: setup, progress: progress, history: []))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .synced = $0 { return true }
        return false
      })
    #expect(await env.client.currentLinkState == .live)

    // Release conn0's stale send with a failure -> must NOT tear down conn1.
    conn0.releaseGatedSend(error: WebSocketTransportError.sendFailed("stale socket error"))
    await sendTask.value

    #expect(!conn1.wasClosed)
    #expect(await env.client.openSocketCount == 1)
    #expect(await env.client.currentLinkState == .live)

    await env.client.close()
  }

  @Test(
    "Server notInMatch error after hello(hasActiveMatch: true) transitions cleanly out of connecting",
    .timeLimit(.minutes(1))
  )
  func serverNotInMatchAfterHelloTransitionsOutOfConnecting() async throws {
    let matchId = UUID()
    let lastMatch = LastMatchSummary(
      matchId: matchId,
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

    let env = try await TestEnvironment.make(accountProfile: profile)
    await env.client.reconnectToActiveMatch()
    let conn = try await env.transport.waitForConnection(index: 0)

    try conn.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 1,
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: true))
      )
    )
    try conn.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 2,
        message: .error(WireError(code: .notInMatch))
      )
    )

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .finished = $0 { return true }
        return false
      })
    #expect(events.contains(.serverError(ClientServerError(code: .notInMatch))))
    #expect(conn.wasClosed)
    #expect(await env.client.openSocketCount == 0)
    #expect(await env.client.currentLinkState == .idle)
  }

  @Test(
    "Foregrounding right as matchFinished arrives over the socket never emits .finished twice",
    .timeLimit(.minutes(1))
  )
  func foregroundRacingWithMatchFinishedEmitsFinishedOnce() async throws {
    let matchId = UUID()
    let lastMatch = LastMatchSummary(
      matchId: matchId,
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
    let body = try WireJSON.makeEncoder().encode(profile)
    let gatedHTTP = GatedHTTPTransport(
      result: .success(HTTPResponse(statusCode: 200, body: body))
    )
    let env = try await TestEnvironment.make(httpTransport: gatedHTTP)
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

    // Foreground starts GET /v1/account right as matchFinished arrives over the socket.
    await env.client.handleAppForeground()
    await gatedHTTP.waitUntilRequestStarted()

    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 2,
        message: .matchFinished(
          MatchFinished(
            outcome: .youWon,
            reason: .completed,
            forfeitedBy: nil,
            yourTotalHalfPoints: 10,
            opponentTotalHalfPoints: 6
          )
        )
      )
    )
    let firstBatch = await collectEvents(
      from: env.client.events,
      until: {
        if case .finished = $0 { return true }
        return false
      })

    // Now the in-flight GET /v1/account returns with lastMatch == matchId.
    await gatedHTTP.release()
    await env.client.waitForPendingAccountFetch()

    // Drain any buffered events deterministically by closing via a fresh 4004 sentinel.
    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn2 = try await env.transport.waitForConnection(index: 1)
    conn2.emitClosed(code: 4004, reason: "done")
    let secondBatch = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.stopped(reason: .unauthorized)) = $0 { return true }
        return false
      })

    let allFinished = (firstBatch + secondBatch).filter {
      if case .finished = $0 { return true }
      return false
    }
    #expect(allFinished.count == 1)
  }

  @Test(
    "C1: quitMatch keeps socket open until matchFinished arrives and then closes cleanly",
    .timeLimit(.minutes(1))
  )
  func quitMatchKeepsSocketOpenForMatchFinished() async throws {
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

    await env.client.quitMatch()

    // Socket must remain open so server's matchFinished can be read.
    #expect(!conn.wasClosed)
    #expect(await env.client.openSocketCount == 1)

    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 2,
        message: .matchFinished(
          MatchFinished(
            outcome: .opponentWon,
            reason: .forfeitQuit,
            forfeitedBy: .you,
            yourTotalHalfPoints: 0,
            opponentTotalHalfPoints: 4
          )
        )
      )
    )

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.idle) = $0 { return true }
        return false
      })
    #expect(
      events.contains(
        .finished(
          ClientMatchFinished(
            outcome: .opponentWon,
            reason: .forfeitQuit,
            forfeitedBy: .you,
            yourTotalHalfPoints: 0,
            opponentTotalHalfPoints: 4
          )
        )
      )
    )
    #expect(await env.client.openSocketCount == 0)
  }

  @Test(
    "matchFinished maps yourRating onto ClientMatchFinished and leaves it nil when absent",
    .timeLimit(.minutes(1))
  )
  func matchFinishedMapsYourRating() async throws {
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

    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 2,
        message: .matchFinished(
          MatchFinished(
            outcome: .youWon,
            reason: .completed,
            forfeitedBy: nil,
            yourTotalHalfPoints: 12,
            opponentTotalHalfPoints: 8,
            yourRating: WireRatingChange(before: 1200, after: 1216)
          )
        )
      )
    )

    let eventsWithRating = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.idle) = $0 { return true }
        return false
      })
    let ratingChange = ClientRatingChange(before: 1200, after: 1216)
    #expect(ratingChange.delta == 16)
    #expect(
      eventsWithRating.contains(
        .finished(
          ClientMatchFinished(
            outcome: .youWon,
            reason: .completed,
            forfeitedBy: nil,
            yourTotalHalfPoints: 12,
            opponentTotalHalfPoints: 8,
            yourRating: ratingChange
          )
        )
      )
    )

    // Second match without yourRating leaves it nil.
    let matchId2 = UUID()
    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn2 = try await env.transport.waitForConnection(index: 1)
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId2,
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

    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId2,
        seq: 2,
        message: .matchFinished(
          MatchFinished(
            outcome: .draw,
            reason: .doubleForfeit,
            forfeitedBy: nil,
            yourTotalHalfPoints: 0,
            opponentTotalHalfPoints: 0,
            yourRating: nil
          )
        )
      )
    )

    let eventsWithoutRating = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.idle) = $0 { return true }
        return false
      })
    #expect(
      eventsWithoutRating.contains(
        .finished(
          ClientMatchFinished(
            outcome: .draw,
            reason: .doubleForfeit,
            forfeitedBy: nil,
            yourTotalHalfPoints: 0,
            opponentTotalHalfPoints: 0,
            yourRating: nil
          )
        )
      )
    )
  }

  @Test(
    "C1: quitMatch falls back cleanly to idle if socket drops before matchFinished arrives",
    .timeLimit(.minutes(1))
  )
  func quitMatchFallbackOnSocketDropReturnsIdle() async throws {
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

    await env.client.quitMatch()
    conn.emitFailed("connection dropped before matchFinished")

    let events = await collectEvents(
      from: env.client.events,
      until: {
        if case .linkChanged(.idle) = $0 { return true }
        return false
      })
    #expect(events.contains(.linkChanged(.idle)))
    #expect(await env.client.openSocketCount == 0)
  }

  @Test(
    "H4: matchSnapshot yields .synced BEFORE .unacknowledgedPickMissed",
    .timeLimit(.minutes(1))
  )
  func syncedYieldedBeforeUnacknowledgedPickMissed() async throws {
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

    let pick = try #require(matchState.availableOptions(for: .playerOne).first)
    await env.client.submitMove(turnIndex: 0, ideology: pick)
    conn1.emitFailed("offline")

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
    let syncedIndex = events.firstIndex {
      if case .synced = $0 { return true }
      return false
    }
    let missedIndex = events.firstIndex {
      if case .unacknowledgedPickMissed(0) = $0 { return true }
      return false
    }
    let unwrappedSynced = try #require(syncedIndex)
    let unwrappedMissed = try #require(missedIndex)
    #expect(unwrappedSynced < unwrappedMissed)

    await env.client.close()
  }

  @Test(
    "N1: Backgrounding after quitMatch clears quit flag so a later network drop reconnects normally",
    .timeLimit(.minutes(1))
  )
  func backgroundAfterQuitClearsQuitFlagForFutureReconnect() async throws {
    let matchId = UUID()
    let profile = AccountProfile(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      activeMatchId: matchId,
      lastMatch: nil
    )
    let env = try await TestEnvironment.make(accountProfile: profile)
    let matchState = makeSampleMatchState()
    let setup = WireProjector.setup(
      state: matchState,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let progress = WireProjector.progress(state: matchState, seat: .playerOne)

    await env.client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
    let conn0 = try await env.transport.waitForConnection(index: 0)
    try conn0.emitServer(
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

    // Quit sent, then app backgrounds before server processes it.
    await env.client.quitMatch()
    await env.client.handleAppBackground()
    await env.client.handleAppForeground()

    // Server still has match live and sends matchSnapshot on conn1.
    let conn1 = try await env.transport.waitForConnection(index: 1)
    try conn1.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 1,
        message: .matchSnapshot(MatchSnapshot(setup: setup, progress: progress, history: []))
      )
    )
    _ = await collectEvents(
      from: env.client.events,
      until: {
        if case .synced = $0 { return true }
        return false
      })

    // A subsequent network drop MUST reconnect (conn2), not terminate as .idle.
    conn1.emitFailed("transient drop")
    let conn2 = try await env.transport.waitForConnection(index: 2)
    #expect(!conn2.wasClosed)
    #expect(await env.client.currentLinkState != .idle)

    await env.client.close()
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

  @Test(
    "joinQueue forwards partyId over the socket and 3-arg overload sends nil partyId",
    .timeLimit(.minutes(1))
  )
  func joinQueueSendsPartyIdOverSocket() async throws {
    let env = try await TestEnvironment.make()
    await env.client.joinQueue(
      bases: .uniform(.liberal),
      look: .boarMagnate,
      stageLook: .standardBroadsheet,
      partyId: PoliticalPartyCatalog.civicLanternLeagueID
    )
    let conn1 = try await env.transport.waitForConnection(index: 0)
    try conn1.emitServer(
      WireEnvelope(
        matchId: nil, seq: 1,
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false)))
    )
    try conn1.emitServer(
      WireEnvelope(
        matchId: nil, seq: 2,
        message: .queueStatus(QueueStatus(waitedMs: 1_000, ratingBracket: 100)))
    )
    _ = await collectEvents(
      from: env.client.events,
      until: { event in
        if case .searching = event { return true }
        return false
      })
    let sent1 = await conn1.decodedClientMessages()
    let join1 = sent1.compactMap { msg -> JoinQueue? in
      if case .joinQueue(let j) = msg { return j }
      return nil
    }.first
    #expect(join1?.partyId == PoliticalPartyCatalog.civicLanternLeagueID)
    await env.client.close()

    // 3-argument overload (OnlineMatchClient witness) sends partyId == nil
    let env2 = try await TestEnvironment.make()
    await env2.client.joinQueue(
      bases: .uniform(.moderate),
      look: .boarMagnate,
      stageLook: nil
    )
    let conn2 = try await env2.transport.waitForConnection(index: 0)
    try conn2.emitServer(
      WireEnvelope(
        matchId: nil, seq: 1,
        message: .hello(
          Hello(supportedProtocolVersions: [GameWire.protocolVersion], hasActiveMatch: false)))
    )
    try conn2.emitServer(
      WireEnvelope(
        matchId: nil, seq: 2,
        message: .queueStatus(QueueStatus(waitedMs: 1_000, ratingBracket: 100)))
    )
    _ = await collectEvents(
      from: env2.client.events,
      until: { event in
        if case .searching = event { return true }
        return false
      })
    let sent2 = await conn2.decodedClientMessages()
    let join2 = sent2.compactMap { msg -> JoinQueue? in
      if case .joinQueue(let j) = msg { return j }
      return nil
    }.first
    #expect(join2 != nil)
    #expect(join2?.partyId == nil)
    await env2.client.close()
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
    gateSendOnFirstConnection: Bool = false,
    httpTransport: (any HTTPTransport)? = nil
  ) async throws -> TestEnvironment {
    let tokenStore = InMemoryTokenStore(initialToken: "test-bearer-token")
    let clock = FakeClientClock()
    let transport = FakeWebSocketTransport(
      hangPingOnFirstConnection: hangPingOnFirstConnection,
      gateSendOnFirstConnection: gateSendOnFirstConnection
    )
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

private struct StatusHTTPTransport: HTTPTransport {
  let statusCode: Int
  let body: Data

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try Task.checkCancellation()
    return HTTPResponse(statusCode: statusCode, body: body)
  }
}

private actor GatedHTTPTransport: HTTPTransport {
  private let result: Result<HTTPResponse, any Error>
  private var started = false
  private var released = false
  private var startWaiter: CheckedContinuation<Void, Never>?
  private var releaseWaiter: CheckedContinuation<Void, Never>?

  init(result: Result<HTTPResponse, any Error>) {
    self.result = result
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    started = true
    startWaiter?.resume()
    startWaiter = nil
    if !released {
      await withCheckedContinuation { cont in
        releaseWaiter = cont
      }
    }
    return try result.get()
  }

  func waitUntilRequestStarted() async {
    if started { return }
    await withCheckedContinuation { cont in
      startWaiter = cont
    }
  }

  func release() {
    released = true
    releaseWaiter?.resume()
    releaseWaiter = nil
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
  private let gateSendOnFirstConnection: Bool

  init(
    hangPingOnFirstConnection: Bool = false,
    gateSendOnFirstConnection: Bool = false
  ) {
    self.hangPingOnFirstConnection = hangPingOnFirstConnection
    self.gateSendOnFirstConnection = gateSendOnFirstConnection
  }

  var connectionCount: Int {
    connections.count
  }

  func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection {
    let index = connections.count
    let shouldHangPing = hangPingOnFirstConnection && index == 0
    let shouldGateSend = gateSendOnFirstConnection && index == 0
    let conn = FakeWebSocketConnection(hangPing: shouldHangPing, gateSend: shouldGateSend)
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
    var gatedSendArmed: Bool = false
    var gatedSendStarted: Bool = false
    var gatedSendStartWaiter: CheckedContinuation<Void, Never>?
    var gatedSendContinuation: CheckedContinuation<Void, any Error>?
    var gatedSendResult: Result<Void, any Error>?
  }

  let inbound: AsyncStream<WebSocketInboundEvent>
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation
  private let recorder = SentTextRecorder()
  private let hangPing: Bool
  private let state: OSAllocatedUnfairLock<State>

  init(hangPing: Bool = false, gateSend: Bool = false) {
    let (stream, continuation) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
    self.inbound = stream
    self.continuation = continuation
    self.hangPing = hangPing
    var initial = State()
    initial.gatedSendArmed = gateSend
    self.state = OSAllocatedUnfairLock(initialState: initial)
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

  func armNextSendGate() {
    state.withLock { s in
      s.gatedSendArmed = true
      s.gatedSendStarted = false
      s.gatedSendResult = nil
    }
  }

  func waitUntilGatedSendStarted() async {
    await withCheckedContinuation { cont in
      let alreadyStarted = state.withLock { s -> Bool in
        if s.gatedSendStarted { return true }
        s.gatedSendStartWaiter = cont
        return false
      }
      if alreadyStarted {
        cont.resume()
      }
    }
  }

  func releaseGatedSend(error: (any Error)? = nil) {
    let result: Result<Void, any Error> = error.map { .failure($0) } ?? .success(())
    let cont = state.withLock { s -> CheckedContinuation<Void, any Error>? in
      s.gatedSendResult = result
      let c = s.gatedSendContinuation
      s.gatedSendContinuation = nil
      return c
    }
    cont?.resume(with: result)
  }

  func send(text: String) async throws {
    let shouldGate: Bool = state.withLock { s in
      guard s.gatedSendArmed else { return false }
      s.gatedSendArmed = false
      return true
    }
    if shouldGate {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
        let (waiter, immediateResult) = state.withLock {
          s -> (CheckedContinuation<Void, Never>?, Result<Void, any Error>?) in
          s.gatedSendStarted = true
          let w = s.gatedSendStartWaiter
          s.gatedSendStartWaiter = nil
          if let res = s.gatedSendResult {
            return (w, res)
          }
          s.gatedSendContinuation = cont
          return (w, nil)
        }
        waiter?.resume()
        if let immediateResult {
          cont.resume(with: immediateResult)
        }
      }
    }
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
