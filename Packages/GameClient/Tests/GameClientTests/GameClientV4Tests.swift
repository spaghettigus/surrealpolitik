import Foundation
import GameCore
import GameWire
import Testing
import os

@testable import GameClient

private struct V4MockHTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

private final class V4MockWSConnection: WebSocketConnection, @unchecked Sendable {
  let inbound: AsyncStream<WebSocketInboundEvent>
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation
  private let sentEnvelopesLock = OSAllocatedUnfairLock<[WireEnvelope<ClientMessage>]>(
    initialState: []
  )
  private let closeCountLock = OSAllocatedUnfairLock<Int>(initialState: 0)
  private let sendHookLock = OSAllocatedUnfairLock<
    (@Sendable (WireEnvelope<ClientMessage>) async throws -> Void)?
  >(initialState: nil)

  init(
    sendHook: (@Sendable (WireEnvelope<ClientMessage>) async throws -> Void)? = nil
  ) {
    let (stream, cont) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
    self.inbound = stream
    self.continuation = cont
    sendHookLock.withLock { $0 = sendHook }
  }

  func setSendHook(
    _ hook: (@Sendable (WireEnvelope<ClientMessage>) async throws -> Void)?
  ) {
    sendHookLock.withLock { $0 = hook }
  }

  func send(text: String) async throws {
    let envelope = try WireJSON.makeDecoder().decode(
      WireEnvelope<ClientMessage>.self,
      from: Data(text.utf8)
    )
    if let hook = sendHookLock.withLock({ $0 }) {
      try await hook(envelope)
    }
    sentEnvelopesLock.withLock { $0.append(envelope) }
  }

  func sendPing() async throws {}

  func close(code: UInt16?, reason: String?) async {
    closeCountLock.withLock { $0 += 1 }
    continuation.finish()
  }

  func emitServer(_ envelope: WireEnvelope<ServerMessage>) throws {
    let data = try WireJSON.makeEncoder().encode(envelope)
    let text = String(decoding: data, as: UTF8.self)
    continuation.yield(.text(text, receivedAt: ContinuousClock.now))
  }

  func emitNetworkDrop() {
    continuation.yield(.failed("networkDrop"))
    continuation.finish()
  }

  var sentEnvelopes: [WireEnvelope<ClientMessage>] {
    sentEnvelopesLock.withLock { $0 }
  }

  var closeCount: Int {
    closeCountLock.withLock { $0 }
  }
}

private final class V4MockWSTransport: WebSocketTransport, @unchecked Sendable {
  private let connectionsLock = OSAllocatedUnfairLock<[V4MockWSConnection]>(initialState: [])

  func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection {
    let conn = V4MockWSConnection()
    connectionsLock.withLock { $0.append(conn) }
    return conn
  }

  var connections: [V4MockWSConnection] {
    connectionsLock.withLock { $0 }
  }
}

@Suite("GameClient v4 Protocol, Rematch Window, Stats & Moderation")
struct GameClientV4Tests {
  private static func makeV4SetupAndProgress(
    series: WireRematchSeries? = nil,
    opponentIsComputer: Bool? = nil,
    opponentDifficulty: WireComputerDifficulty? = nil
  ) -> (WireMatchSetup, WireMatchProgress) {
    let prompt = DebatePrompt(
      id: "m1",
      category: .monetarySurrealism,
      headline: "H1",
      detail: "D1"
    )
    let schedule = TopicSchedule(
      blocks: [TopicBlock(category: .monetarySurrealism, prompts: [prompt])],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: [prompt]
    )
    let state = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.conservative),
      rules: .v4Online,
      schedule: schedule
    )
    let setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      opponentIsComputer: opponentIsComputer,
      opponentComputerDifficulty: opponentDifficulty,
      series: series,
      opponentStageLook: .midnightGrandOpera
    )
    let progress = WireProjector.progress(state: state, seat: .playerOne)
    return (setup, progress)
  }

  private static func collectUntil(
    _ stream: AsyncStream<ClientMatchEvent>,
    predicate: @Sendable (ClientMatchEvent) -> Bool
  ) async -> [ClientMatchEvent] {
    var collected: [ClientMatchEvent] = []
    for await event in stream {
      collected.append(event)
      if predicate(event) {
        return collected
      }
    }
    return collected
  }

  @Test("30s computer offer reception and acceptComputerMatch send", .timeLimit(.minutes(1)))
  func computerOfferAndAccept() async throws {
    let transport = V4MockWSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let httpClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { _ in HTTPResponse(statusCode: 200, body: Data()) },
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: httpClient,
      tokenStore: tokenStore
    )

    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn = try #require(transport.connections.first)

    let offer = WireComputerOffer(
      options: [
        WireComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
        WireComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
      ],
      isCapped: false,
      seasonNetGain: 3,
      seasonCap: 30
    )
    try conn.emitServer(
      WireEnvelope(
        matchId: nil,
        seq: 1,
        message: .queueStatus(
          QueueStatus(waitedMs: 30_000, ratingBracket: 250, computerOffer: offer)
        )
      )
    )

    let events = await Self.collectUntil(client.events) {
      if case .searching(let progress) = $0 { return progress.computerOffer != nil }
      return false
    }
    let offerEvent = events.compactMap { event -> ClientComputerOffer? in
      if case .searching(let progress) = event { return progress.computerOffer }
      return nil
    }.first
    #expect(offerEvent?.options.count == 2)
    #expect(offerEvent?.seasonNetGain == 3)

    await client.acceptComputerMatch(difficulty: .hard)
    #expect(
      conn.sentEnvelopes.contains { envelope in
        if case .acceptComputerMatch(let payload) = envelope.message {
          return payload.difficulty == .hard
        }
        return false
      }
    )

    await client.close()
  }

  @Test(
    "Rematch window keeps socket open and starts Game 2 on the SAME socket", .timeLimit(.minutes(1))
  )
  func rematchWindowReusesSameSocket() async throws {
    let transport = V4MockWSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let httpClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { _ in HTTPResponse(statusCode: 200, body: Data()) },
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: httpClient,
      tokenStore: tokenStore
    )

    let game1Id = UUID()
    let game2Id = UUID()
    let series1 = WireRematchSeries(
      seriesId: "ser-100",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 0,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    let (setup1, progress1) = Self.makeV4SetupAndProgress(series: series1)

    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn = try #require(transport.connections.first)
    try conn.emitServer(
      WireEnvelope(
        matchId: game1Id,
        seq: 1,
        message: .matchFound(MatchFound(setup: setup1, progress: progress1))
      )
    )
    try conn.emitServer(
      WireEnvelope(
        matchId: game1Id,
        seq: 2,
        message: .matchFinished(
          MatchFinished(
            outcome: .youWon,
            reason: .completed,
            forfeitedBy: nil,
            yourTotalHalfPoints: 24,
            opponentTotalHalfPoints: 16,
            series: WireRematchSeries(
              seriesId: "ser-100",
              stage: .opening,
              gameNumber: 1,
              stakesMultiplier: 1,
              yourWins: 1,
              opponentWins: 0,
              draws: 0,
              nextAvailableStage: .doubleDown
            ),
            rematchWindowMs: 15_000,
            opponentIsComputer: false
          )
        )
      )
    )

    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }

    // Socket MUST stay open in rematchWindow
    #expect(await client.openSocketCount == 1)
    #expect(conn.closeCount == 0)

    await client.offerRematch()
    try conn.emitServer(
      WireEnvelope(
        matchId: game1Id,
        seq: 3,
        message: .rematchOffer(
          RematchOffer(
            seriesId: "ser-100",
            nextStage: .doubleDown,
            stakesMultiplier: 2,
            offeredByOpponent: true,
            expiresInMs: 14_000
          )
        )
      )
    )
    _ = await Self.collectUntil(client.events) {
      if case .rematchOffer = $0 { return true }
      return false
    }

    await client.acceptRematch()

    // Verify offerRematch and acceptRematch carried game1Id as matchId
    #expect(
      conn.sentEnvelopes.contains {
        $0.matchId == game1Id && $0.message == .offerRematch
      }
    )
    #expect(
      conn.sentEnvelopes.contains {
        $0.matchId == game1Id && $0.message == .acceptRematch
      }
    )

    let series2 = WireRematchSeries(
      seriesId: "ser-100",
      stage: .doubleDown,
      gameNumber: 2,
      stakesMultiplier: 2,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: nil
    )
    let (setup2, progress2) = Self.makeV4SetupAndProgress(series: series2)
    try conn.emitServer(
      WireEnvelope(
        matchId: game2Id,
        seq: 4,
        message: .matchFound(MatchFound(setup: setup2, progress: progress2))
      )
    )

    let startedGame2 = await Self.collectUntil(client.events) {
      if case .started = $0 { return true }
      return false
    }
    let board2 = startedGame2.compactMap { event -> ClientMatchBoard? in
      if case .started(let b) = event { return b }
      return nil
    }.first
    #expect(board2?.series?.stage == .doubleDown)
    #expect(board2?.series?.stakesMultiplier == 2)
    // Still the exact same single WebSocket connection!
    #expect(transport.connections.count == 1)

    await client.close()
  }

  @Test(
    "declineRematch, rematchUnavailable, background, and drop close socket immediately",
    .timeLimit(.minutes(1)))
  func rematchWindowZeroSocketCloses() async throws {
    let transport = V4MockWSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let httpClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { _ in HTTPResponse(statusCode: 200, body: Data()) },
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: httpClient,
      tokenStore: tokenStore
    )

    let matchId = UUID()
    let (setup, progress) = Self.makeV4SetupAndProgress()
    let finishedWithWindow = MatchFinished(
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      series: WireRematchSeries(
        seriesId: "ser-200",
        stage: .opening,
        gameNumber: 1,
        stakesMultiplier: 1,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: .doubleDown
      ),
      rematchWindowMs: 15_000,
      opponentIsComputer: false
    )

    // Case 1: declineRematch sends declineRematch and closes to 0 sockets
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn1 = try #require(transport.connections.last)
    try conn1.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 1, message: .matchFound(MatchFound(setup: setup, progress: progress))
      )
    )
    try conn1.emitServer(
      WireEnvelope(matchId: matchId, seq: 2, message: .matchFinished(finishedWithWindow))
    )
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    await client.declineRematch()
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .idle)
    #expect(conn1.sentEnvelopes.contains { $0.matchId == matchId && $0.message == .declineRematch })

    // Case 2: rematchUnavailable stamped with matchId closes to 0 sockets AND does not
    // re-populate awaitingResultForMatchId (so a failing foreground fetchAccount stays .idle!)
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn2 = try #require(transport.connections.last)
    let matchId2 = UUID()
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId2, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress)))
    )
    try conn2.emitServer(
      WireEnvelope(matchId: matchId2, seq: 2, message: .matchFinished(finishedWithWindow))
    )
    try conn2.emitServer(
      WireEnvelope(
        matchId: matchId2, seq: 3,
        message: .rematchUnavailable(RematchUnavailable(reason: .expired)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .rematchUnavailable(.expired) = $0 { return true }
      return false
    }
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .idle)
    await client.handleAppForeground()
    await client.waitForPendingAccountFetch()
    #expect(await client.currentLinkState == .idle)

    // Case 3: appBackgrounded sends declineRematch non-blockingly and closes immediately to idle
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn3 = try #require(transport.connections.last)
    let matchId3 = UUID()
    try conn3.emitServer(
      WireEnvelope(
        matchId: matchId3, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress)))
    )
    try conn3.emitServer(
      WireEnvelope(matchId: matchId3, seq: 2, message: .matchFinished(finishedWithWindow))
    )
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    await client.handleAppBackground()
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .idle)
    // Wait briefly for detached non-blocking decline+close task to finish on mock connection
    for _ in 0..<20 where conn3.closeCount == 0 {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(
      conn3.sentEnvelopes.contains { $0.matchId == matchId3 && $0.message == .declineRematch })

    // Case 4: networkDrop during rematchWindow closes immediately with no retry
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn4 = try #require(transport.connections.last)
    let matchId4 = UUID()
    try conn4.emitServer(
      WireEnvelope(
        matchId: matchId4, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress)))
    )
    try conn4.emitServer(
      WireEnvelope(matchId: matchId4, seq: 2, message: .matchFinished(finishedWithWindow))
    )
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    conn4.emitNetworkDrop()
    _ = await Self.collectUntil(client.events) {
      if case .linkChanged(.idle) = $0 { return true }
      return false
    }
    #expect(await client.openSocketCount == 0)
    #expect(transport.connections.count == 4)

    await client.close()
  }

  @Test(
    "v4 auto-pick assembly and reconcilePendingPick treats auto-pick as unacknowledged miss",
    .timeLimit(.minutes(1)))
  func v4AutoPickAssemblyAndPendingPickReconcile() async throws {
    let transport = V4MockWSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let httpClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { _ in HTTPResponse(statusCode: 200, body: Data()) },
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: httpClient,
      tokenStore: tokenStore
    )

    let matchId = UUID()
    let (setup, progress0) = Self.makeV4SetupAndProgress(
      opponentIsComputer: true,
      opponentDifficulty: .medium
    )
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn = try #require(transport.connections.first)
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId, seq: 1,
        message: .matchFound(MatchFound(setup: setup, progress: progress0)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .started = $0 { return true }
      return false
    }

    // Submit pick for turn 0 (unacknowledged)
    await client.submitMove(turnIndex: 0, ideology: .liberal)

    // Snapshot arrives at turn 1 where turn 0 was auto-picked for us
    let autoPickedTurn0 = WireTurnResult(
      turnIndex: 0,
      isSuddenDeath: false,
      category: .monetarySurrealism,
      promptId: "m1",
      yourBase: .radical,
      opponentBase: .conservative,
      yourMove: .radical,
      opponentMove: .conservative,
      yourAnchorAfter: .radical,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 4,
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 4,
      winner: .opponent,
      yourMoveWasAutoPick: true,
      opponentMoveWasAutoPick: false
    )
    let progress1 = WireMatchProgress(
      phase: .awaitingMoves(turnIndex: 1, isSuddenDeath: false),
      currentCategory: .monetarySurrealism,
      currentPromptId: "m1",
      yourAnchor: .radical,
      opponentAnchor: .conservative,
      yourOptions: [.reactionary, .radical, .liberal],
      opponentOptions: [.moderate, .conservative, .reactionary],
      yourTotalHalfPoints: 0,
      opponentTotalHalfPoints: 4,
      yourPendingMove: nil,
      opponentHasLocked: false,
      yourConsecutiveMisses: 0,
      opponentConsecutiveMisses: 0,
      timer: nil,
      yourConsecutiveAutoPicks: 2,
      opponentConsecutiveAutoPicks: 0,
      yourFastForwardActive: true,
      opponentFastForwardActive: false
    )
    try conn.emitServer(
      WireEnvelope(
        matchId: matchId,
        seq: 2,
        message: .matchSnapshot(
          MatchSnapshot(setup: setup, progress: progress1, history: [autoPickedTurn0])
        )
      )
    )

    let events = await Self.collectUntil(client.events) {
      if case .unacknowledgedPickMissed(turnIndex: 0) = $0 { return true }
      return false
    }
    let syncedBoard = events.compactMap { event -> ClientMatchBoard? in
      if case .synced(let b) = event { return b }
      return nil
    }.first
    #expect(syncedBoard?.opponentIsComputer == true)
    #expect(syncedBoard?.opponentComputerDifficulty == .medium)
    #expect(syncedBoard?.opponentStageLook == .midnightGrandOpera)
    #expect(syncedBoard?.visibleState.targetHalfPoints == 24)
    #expect(syncedBoard?.visibleState.myConsecutiveAutoPicks == 2)
    #expect(syncedBoard?.visibleState.myFastForwardActive == true)
    #expect(syncedBoard?.visibleState.history.first?.yourMoveWasAutoPick == true)

    await client.close()
  }

  @Test("AccountHTTPClient v4 stats, player profile, and moderation endpoints")
  func accountHTTPV4Endpoints() async throws {
    let targetUserId = UUID()
    let expectedReportId = UUID()
    let tokenStore = InMemoryTokenStore(initialToken: "v4-token")
    let fixedDate = Date(timeIntervalSince1970: 1_775_001_600)

    let transport = V4MockHTTPTransport { request in
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer v4-token")
      switch (request.httpMethod, request.url?.path) {
      case ("GET", "/v1/stats/me"):
        let wire = WireYourStatsResponse(
          summary: PlayerStatsAggregator.buildSummary(from: []),
          ratingHistory: [
            WireRatingHistoryPoint(
              recordedAt: fixedDate,
              rating: 1215,
              delta: 15,
              stakesMultiplier: 1
            )
          ],
          seasonComputerNetGain: 9,
          seasonComputerNetGainCap: 30,
          stageLook: .standardBroadsheet
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      case ("GET", "/v1/players/\(targetUserId.uuidString)/profile"):
        let wire = WirePlayerProfileResponse(
          userId: targetUserId,
          username: "Ada",
          currentSeasonElo: 1340,
          lifetimeBestElo: 1410,
          look: .boarMagnate,
          stageLook: .midnightGrandOpera,
          badges: [],
          reportCard: WirePlayerReportCard(
            from: PlayerStatsAggregator.buildSummary(from: []).reportCard),
          isBlocked: true
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      case ("POST", "/v1/moderation/report"):
        let decoded = try WireJSON.makeDecoder().decode(
          ReportPlayerRequest.self,
          from: try #require(request.httpBody)
        )
        #expect(decoded.reportedUserId == targetUserId)
        #expect(decoded.reason == .cheating)
        #expect(decoded.details == "Suspicious timing")
        let wire = ReportPlayerResponse(reportId: expectedReportId, status: "received")
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      case ("POST", "/v1/moderation/blocks"):
        let decoded = try WireJSON.makeDecoder().decode(
          BlockPlayerRequest.self,
          from: try #require(request.httpBody)
        )
        #expect(decoded.blockedUserId == targetUserId)
        return HTTPResponse(statusCode: 204, body: Data())

      case ("DELETE", "/v1/moderation/blocks/\(targetUserId.uuidString)"):
        return HTTPResponse(statusCode: 204, body: Data())

      case ("GET", "/v1/moderation/blocks"):
        let wire = BlockedPlayersResponse(
          blockedUserIds: [targetUserId],
          blockedPlayers: [
            WireBlockedPlayer(userId: targetUserId, username: "Ada", blockedAt: fixedDate)
          ]
        )
        return HTTPResponse(statusCode: 200, body: try WireJSON.makeEncoder().encode(wire))

      default:
        Issue.record("Unexpected request: \(request.httpMethod ?? "") \(request.url?.path ?? "")")
        return HTTPResponse(statusCode: 404, body: Data())
      }
    }

    let client = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: transport,
      tokenStore: tokenStore
    )

    let stats = try await client.fetchYourStats()
    #expect(stats.seasonComputerNetGain == 9)
    #expect(stats.ratingHistory.first?.rating == 1215)

    let profile = try await client.fetchPlayerProfile(userId: targetUserId)
    #expect(profile.username == "Ada")
    #expect(profile.isBlocked == true)
    #expect(profile.stageLook == .midnightGrandOpera)

    let reportId = try await client.reportPlayer(
      userId: targetUserId,
      reason: .cheating,
      details: "Suspicious timing"
    )
    #expect(reportId == expectedReportId)

    try await client.blockPlayer(userId: targetUserId)
    try await client.unblockPlayer(userId: targetUserId)
    let blocked = try await client.fetchBlockedPlayers()
    #expect(blocked == [targetUserId])

    let blockedProfiles = try await client.fetchBlockedPlayerProfiles()
    #expect(blockedProfiles.count == 1)
    #expect(blockedProfiles.first?.userId == targetUserId)
    #expect(blockedProfiles.first?.username == "Ada")
  }

  @Test(
    "Audit regressions: unknown rematch stage, slow decline race, joinQueue from window, error/timer expiry, finished snapshot, and 401/error HTTP mapping",
    .timeLimit(.minutes(1))
  )
  func auditRegressionSuite() async throws {
    let transport = V4MockWSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let httpClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { _ in
        HTTPResponse(statusCode: 500, body: Data())
      },
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: httpClient,
      tokenStore: tokenStore
    )
    let oppId = UUID()
    let (rawSetup, progress) = Self.makeV4SetupAndProgress()
    let setupWithOppId = WireMatchSetup(
      rules: rawSetup.rules,
      schedule: rawSetup.schedule,
      yourLook: rawSetup.yourLook,
      opponentLook: rawSetup.opponentLook,
      yourBases: rawSetup.yourBases,
      opponentBases: rawSetup.opponentBases,
      yourUsername: rawSetup.yourUsername,
      opponentUsername: rawSetup.opponentUsername,
      opponentUserId: oppId,
      stage: rawSetup.stage
    )

    // 1. Unknown nextAvailableStage closes immediately (0 sockets) & opponentUserId propagates
    let unknownFinish = MatchFinished(
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      series: WireRematchSeries(
        seriesId: "ser-unk",
        stage: .opening,
        gameNumber: 1,
        stakesMultiplier: 1,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: .unknown("quadrupleDown")
      ),
      rematchWindowMs: 15_000,
      opponentIsComputer: false
    )
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn1 = try #require(transport.connections.last)
    let m1 = UUID()
    try conn1.emitServer(
      WireEnvelope(
        matchId: m1, seq: 1,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .started(let b) = $0 {
        #expect(b.opponentUserId == oppId)
        return true
      }
      return false
    }
    try conn1.emitServer(WireEnvelope(matchId: m1, seq: 2, message: .matchFinished(unknownFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .linkChanged(.idle) = $0 { return true }
      return false
    }
    #expect(await client.openSocketCount == 0)

    // 2. Slow/throwing declineRematch raced with joinQueue never clobbers new socket or wipes token
    let validFinish = MatchFinished(
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      series: WireRematchSeries(
        seriesId: "ser-race",
        stage: .opening,
        gameNumber: 1,
        stakesMultiplier: 1,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: .doubleDown
      ),
      rematchWindowMs: 30_000,
      opponentIsComputer: false
    )
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn2 = try #require(transport.connections.last)
    let m2 = UUID()
    try conn2.emitServer(
      WireEnvelope(
        matchId: m2, seq: 1,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    try conn2.emitServer(WireEnvelope(matchId: m2, seq: 2, message: .matchFinished(validFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    // Make conn2.send(.declineRematch) suspend briefly then throw .unauthorized!
    conn2.setSendHook { env in
      if env.message == .declineRematch {
        try await Task.sleep(for: .milliseconds(30))
        throw WebSocketTransportError.unauthorized
      }
    }
    async let declining: Void = client.declineRematch()
    try await Task.sleep(for: .milliseconds(5))
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    _ = await declining
    // New queue socket must stay open, link state must NOT revert to .idle, and token must NOT be wiped!
    #expect(await client.openSocketCount == 1)
    #expect(await client.currentLinkState == .connecting)
    #expect(await tokenStore.loadToken() == "tok")
    let conn3 = try #require(transport.connections.last)
    #expect(conn3 !== conn2)
    #expect(conn3.closeCount == 0)
    // Drain emitted link events and verify the LAST link state emitted is .connecting (never stale .idle!)
    var lastLinkDuringRace: ClientLinkState?
    try conn3.emitServer(
      WireEnvelope(
        matchId: nil, seq: 1,
        message: .queueStatus(QueueStatus(waitedMs: 1_000, ratingBracket: 100)))
    )
    let raceEvents = await Self.collectUntil(client.events) {
      if case .searching = $0 { return true }
      return false
    }
    for e in raceEvents {
      if case .linkChanged(let state) = e {
        lastLinkDuringRace = state
      }
    }
    #expect(lastLinkDuringRace == .live)

    // 3. joinQueue from .rematchWindow sends declineRematch with old matchId before joinQueue,
    //    AND opponentPresence(false) from Game 1 resets to opponentConnected == true on next matchFound!
    let m3 = UUID()
    try conn3.emitServer(
      WireEnvelope(
        matchId: m3, seq: 2,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    try conn3.emitServer(
      WireEnvelope(matchId: m3, seq: 3, message: .opponentPresence(Presence(isConnected: false)))
    )
    try conn3.emitServer(WireEnvelope(matchId: m3, seq: 4, message: .matchFinished(validFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    // Sending a rematchOffer stamped with m3 followed by declineRematch + failing foreground fetchAccount
    // must NOT leave awaitingResultForMatchId set (verifies isActiveMatchMessage returns false for rematchOffer).
    try conn3.emitServer(
      WireEnvelope(
        matchId: m3, seq: 5,
        message: .rematchOffer(
          RematchOffer(
            seriesId: "ser-race", nextStage: .doubleDown, stakesMultiplier: 2,
            offeredByOpponent: true, expiresInMs: 15_000)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .rematchOffer = $0 { return true }
      return false
    }

    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let declineIdx = conn3.sentEnvelopes.firstIndex {
      $0.matchId == m3 && $0.message == .declineRematch
    }
    let rejoinIdx = conn3.sentEnvelopes.lastIndex {
      if case .joinQueue = $0.message { return true }
      return false
    }
    #expect(declineIdx != nil)
    #expect(rejoinIdx != nil)
    if let d = declineIdx, let r = rejoinIdx {
      #expect(d < r)
    }

    // 4. Finished matchSnapshot during rematchWindow preserves window, does not repopulate awaitingResultForMatchId,
    //    opponentConnected resets to true on new matchFound, and error(.rematchUnavailable) closes it!
    let m4 = UUID()
    try conn3.emitServer(
      WireEnvelope(
        matchId: m4, seq: 6,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .started(let b) = $0 {
        #expect(b.opponentConnected == true)
        return true
      }
      return false
    }
    try conn3.emitServer(WireEnvelope(matchId: m4, seq: 7, message: .matchFinished(validFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    let finishedProgress = WireMatchProgress(
      phase: .finished(outcome: .youWon, reason: .completed),
      currentCategory: .monetarySurrealism,
      currentPromptId: nil,
      yourAnchor: .radical,
      opponentAnchor: .conservative,
      yourOptions: [.reactionary, .radical, .liberal],
      opponentOptions: [.moderate, .conservative, .reactionary],
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      yourPendingMove: nil,
      opponentHasLocked: false,
      yourConsecutiveMisses: 0,
      opponentConsecutiveMisses: 0,
      timer: nil
    )
    try conn3.emitServer(
      WireEnvelope(
        matchId: m4, seq: 8,
        message: .matchSnapshot(
          MatchSnapshot(setup: setupWithOppId, progress: finishedProgress, history: [])))
    )
    _ = await Self.collectUntil(client.events) {
      if case .synced = $0 { return true }
      return false
    }
    // Window must STILL be open so offerRematch sends cleanly with m4!
    await client.offerRematch()
    #expect(conn3.sentEnvelopes.contains { $0.matchId == m4 && $0.message == .offerRematch })

    // Server replies error(.rematchUnavailable) -> closes window immediately to 0 sockets!
    try conn3.emitServer(
      WireEnvelope(
        matchId: m4, seq: 9,
        message: .error(WireError(code: .rematchUnavailable)))
    )
    _ = await Self.collectUntil(client.events) {
      if case .rematchUnavailable = $0 { return true }
      return false
    }
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .idle)
    // Failing foreground fetchAccount after finished snapshot + window close MUST stay .idle (not .resultFetchFailed)
    await client.handleAppForeground()
    await client.waitForPendingAccountFetch()
    #expect(await client.currentLinkState == .idle)

    // 4b. joinQueue() from .rematchWindow raced with handleAppBackground() opens ZERO sockets!
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn4b = try #require(transport.connections.last)
    let m4b = UUID()
    try conn4b.emitServer(
      WireEnvelope(
        matchId: m4b, seq: 1,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    try conn4b.emitServer(WireEnvelope(matchId: m4b, seq: 2, message: .matchFinished(validFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .finished = $0 { return true }
      return false
    }
    conn4b.setSendHook { env in
      if env.message == .declineRematch {
        try await Task.sleep(for: .milliseconds(30))
      }
    }
    async let rejoining: Void = client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    try await Task.sleep(for: .milliseconds(5))
    await client.handleAppBackground()
    _ = await rejoining
    #expect(await client.openSocketCount == 0)
    #expect(await client.currentLinkState == .idle)

    // 5. Client-side rematchWindowMs expiry closes socket if server never sends rematchUnavailable
    let shortWindowFinish = MatchFinished(
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      series: WireRematchSeries(
        seriesId: "ser-exp",
        stage: .opening,
        gameNumber: 1,
        stakesMultiplier: 1,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: .doubleDown
      ),
      rematchWindowMs: 20,
      opponentIsComputer: false
    )
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let conn5 = try #require(transport.connections.last)
    let m5 = UUID()
    try conn5.emitServer(
      WireEnvelope(
        matchId: m5, seq: 1,
        message: .matchFound(MatchFound(setup: setupWithOppId, progress: progress)))
    )
    try conn5.emitServer(
      WireEnvelope(matchId: m5, seq: 2, message: .matchFinished(shortWindowFinish)))
    _ = await Self.collectUntil(client.events) {
      if case .rematchUnavailable(.expired) = $0 { return true }
      return false
    }
    #expect(await client.openSocketCount == 0)

    await client.close()

    // 6. HTTP 401 token wipe & structured error mapping on v4 endpoints
    let wipeStore = InMemoryTokenStore(initialToken: "secret-tok")
    let errorHTTP = AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: V4MockHTTPTransport { req in
        if req.url?.path == "/v1/stats/me" {
          return HTTPResponse(statusCode: 401, body: Data())
        }
        let errBody = try WireJSON.makeEncoder().encode(
          HTTPErrorResponse(code: .userBlocked, message: "Blocked"))
        return HTTPResponse(statusCode: 403, body: errBody)
      },
      tokenStore: wipeStore
    )
    do {
      _ = try await errorHTTP.fetchYourStats()
      Issue.record("Expected 401 unauthorized")
    } catch {
      if case .unexpectedStatus(let status, _) = error {
        #expect(status == 401)
      } else if case .server(let status, _, _, _) = error {
        #expect(status == 401)
      } else {
        Issue.record("Unexpected error: \(error)")
      }
      #expect(await wipeStore.loadToken() == nil)
    }

    await wipeStore.saveToken("fresh-tok")
    do {
      _ = try await errorHTTP.fetchPlayerProfile(userId: UUID())
      Issue.record("Expected .server(.userBlocked)")
    } catch {
      if case .server(let status, let code, _, _) = error {
        #expect(status == 403)
        #expect(code == .userBlocked)
      } else {
        Issue.record("Unexpected error: \(error)")
      }
    }
  }
}
