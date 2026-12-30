import Foundation
import GameCore
internal import GameWire

/// Stateful online match and queue actor owning at most one live WebSocket connection.
///
/// Enforces:
/// - Single sequential receive loop per live connection (zero task-per-message).
/// - Arrival-time anchoring via `ContinuousClock.Instant` captured in the transport loop.
/// - Client-initiated ping/pong liveness timer on an injected `ClientClock`.
/// - Per-connection sequence deduplication and gap-triggered `requestSnapshot`.
/// - Unacknowledged pick replay or miss notification across reconnect snapshots.
/// - Idle zero-socket invariant driven by `ReconnectStateMachine`.
public actor GameClient {
  private struct QueuedIntent: Sendable {
    let bases: CategoryBaseProfile
    let look: CandidateLook
    let stageLook: StageLook?
    let partyId: String?
  }

  private struct PendingPick: Sendable {
    let turnIndex: Int
    let ideology: Ideology
    let clientSeq: Int
    var retriedAfterSnapshot: Bool
  }

  public nonisolated let events: AsyncStream<ClientMatchEvent>

  private let websocketURL: URL
  private let wsTransport: any WebSocketTransport
  private let accountClient: AccountHTTPClient
  private let tokenStore: any TokenStoring
  private let clock: any ClientClock
  private let pingInterval: Duration
  private let pongTimeout: Duration
  private let jitterProvider: @Sendable () -> Double
  private let continuation: AsyncStream<ClientMatchEvent>.Continuation
  private let startedAt: ContinuousClock.Instant

  private var machine = ReconnectStateMachine()
  private var assembler = WireStateAssembler()
  private var queuedIntent: QueuedIntent?
  private var activeMatchId: UUID?
  private var rematchMatchId: UUID?
  private var awaitingResultForMatchId: UUID?
  private var awaitingUnknownMatchResult: Bool = false
  private var lastEmittedFinishedMatchId: UUID?
  private var pendingPick: PendingPick?
  private var isQuittingMatch: Bool = false

  private var connection: (any WebSocketConnection)?
  private var connectionID: UInt64 = 0
  private var accountFetchGeneration: UInt64 = 0
  private var receiveLoopTask: Task<Void, Never>?
  private var livenessTask: Task<Void, Never>?
  private var reconnectTimerTask: Task<Void, Never>?
  private var budgetTimerTask: Task<Void, Never>?
  private var accountFetchTask: Task<Void, Never>?
  private var quitTimeoutTask: Task<Void, Never>?
  private var rematchWindowTimerTask: Task<Void, Never>?

  private var nextClientSeq: Int = 1
  private var lastServerSeq: Int = 0

  public init(
    websocketURL: URL,
    wsTransport: any WebSocketTransport = URLSessionWebSocketTransport(),
    accountClient: AccountHTTPClient,
    tokenStore: any TokenStoring,
    clock: any ClientClock = SystemClientClock(),
    pingInterval: Duration = .seconds(10),
    pongTimeout: Duration = .seconds(5),
    jitterProvider: @escaping @Sendable () -> Double = { Double.random(in: 0...1) }
  ) {
    let (stream, continuation) = AsyncStream.makeStream(of: ClientMatchEvent.self)
    self.events = stream
    self.continuation = continuation
    self.websocketURL = websocketURL
    self.wsTransport = wsTransport
    self.accountClient = accountClient
    self.tokenStore = tokenStore
    self.clock = clock
    self.pingInterval = pingInterval
    self.pongTimeout = pongTimeout
    self.jitterProvider = jitterProvider
    self.startedAt = clock.now
  }

  deinit {
    receiveLoopTask?.cancel()
    livenessTask?.cancel()
    reconnectTimerTask?.cancel()
    budgetTimerTask?.cancel()
    accountFetchTask?.cancel()
    quitTimeoutTask?.cancel()
    rematchWindowTimerTask?.cancel()
    continuation.finish()
    if let existing = connection {
      Task {
        await existing.close(code: 1000, reason: "clientDeallocated")
      }
    }
  }

  public var currentLinkState: ClientLinkState {
    machine.state.linkState
  }

  public var currentBoard: ClientMatchBoard? {
    assembler.board
  }

  public var openSocketCount: Int {
    machine.openSocketCount
  }

  internal func waitForPendingAccountFetch() async {
    await accountFetchTask?.value
  }

  // MARK: - Public Commands

  public func joinQueue(
    bases: CategoryBaseProfile,
    look: CandidateLook,
    stageLook: StageLook? = nil
  ) async {
    await joinQueue(bases: bases, look: look, stageLook: stageLook, partyId: nil)
  }

  public func joinQueue(
    bases: CategoryBaseProfile,
    look: CandidateLook,
    stageLook: StageLook? = nil,
    partyId: String?
  ) async {
    let previousRematchMatchId: UUID? =
      machine.desired == .rematchWindow ? rematchMatchId : nil
    let shouldDeclineLiveRematch = machine.desired == .rematchWindow && connection != nil
    let declineText: String? =
      if shouldDeclineLiveRematch {
        encodeEnvelopeText(.declineRematch, matchIdOverride: previousRematchMatchId)
      } else {
        nil
      }
    let existingConnection = shouldDeclineLiveRematch ? connection : nil

    // Mutate state and reduce `.requestQueue` synchronously BEFORE any await (concurrency.md §2).
    queuedIntent = QueuedIntent(bases: bases, look: look, stageLook: stageLook, partyId: partyId)
    pendingPick = nil
    isQuittingMatch = false
    quitTimeoutTask?.cancel()
    quitTimeoutTask = nil
    rematchWindowTimerTask?.cancel()
    rematchWindowTimerTask = nil
    activeMatchId = nil
    rematchMatchId = nil
    awaitingResultForMatchId = nil
    awaitingUnknownMatchResult = false
    assembler.reset()

    let queueGen = connectionID
    let effects = machine.reduce(event: .requestQueue)

    if let existingConnection, let declineText {
      do {
        try await existingConnection.send(text: declineText)
      } catch {
        // Best-effort decline before re-queuing on the live socket.
      }
      guard machine.desired == .queue, connectionID == queueGen else {
        return
      }
    }

    await execute(effects)
  }

  public func leaveQueue() async {
    guard machine.desired == .queue else { return }
    queuedIntent = nil
    let effects = machine.reduce(event: .userLeft)
    await execute(effects)
  }

  public func acceptComputerMatch(difficulty: ComputerMatchDifficulty) async {
    guard machine.desired == .queue else { return }
    let payload = AcceptComputerMatch(difficulty: WireComputerDifficulty(core: difficulty))
    _ = await sendEnvelope(.acceptComputerMatch(payload))
  }

  public func offerRematch() async {
    guard machine.desired == .rematchWindow else { return }
    _ = await sendEnvelope(.offerRematch, matchIdOverride: rematchMatchId)
  }

  public func acceptRematch() async {
    guard machine.desired == .rematchWindow else { return }
    _ = await sendEnvelope(.acceptRematch, matchIdOverride: rematchMatchId)
  }

  public func declineRematch() async {
    guard machine.desired == .rematchWindow else { return }
    rematchWindowTimerTask?.cancel()
    rematchWindowTimerTask = nil
    let effects = machine.reduce(event: .userLeft)
    await execute(effects)
    rematchMatchId = nil
  }

  public func submitMove(turnIndex: Int, ideology: Ideology) async {
    let seq = allocateClientSeq()
    pendingPick = PendingPick(
      turnIndex: turnIndex,
      ideology: ideology,
      clientSeq: seq,
      retriedAfterSnapshot: false
    )
    let message = ClientMessage.submitMove(SubmitMove(turnIndex: turnIndex, ideology: ideology))
    _ = await sendEnvelope(message, seq: seq)
  }

  public func quitMatch() async {
    guard connection != nil else {
      continuation.yield(
        .quitFailed(message: "Couldn't send forfeit while offline. Reconnect to leave.")
      )
      return
    }
    let sent = await sendEnvelope(.quitMatch)
    guard sent else {
      continuation.yield(
        .quitFailed(message: "Couldn't send forfeit while offline. Reconnect to leave.")
      )
      return
    }
    isQuittingMatch = true
    queuedIntent = nil
    pendingPick = nil
    scheduleQuitFallbackTimer()
  }

  private func scheduleQuitFallbackTimer() {
    quitTimeoutTask?.cancel()
    let clock = self.clock
    quitTimeoutTask = Task { [weak self] in
      do {
        try await clock.sleep(for: .seconds(5))
      } catch {
        return
      }
      guard !Task.isCancelled, let self else { return }
      await self.handleQuitFallbackTimeout()
    }
  }

  private func handleQuitFallbackTimeout() async {
    guard isQuittingMatch else { return }
    isQuittingMatch = false
    quitTimeoutTask = nil
    activeMatchId = nil
    awaitingResultForMatchId = nil
    awaitingUnknownMatchResult = false
    let effects = machine.reduce(event: .userLeft)
    await execute(effects)
  }

  public func reconnectToActiveMatch() async {
    if activeMatchId == nil {
      awaitingUnknownMatchResult = true
    } else {
      awaitingResultForMatchId = activeMatchId
      awaitingUnknownMatchResult = false
    }
    let effects = machine.reduce(event: .requestMatch)
    await execute(effects)
  }

  public func handleAppBackground() async {
    // Invalidate any in-flight openSocket() or account fetch awaiting I/O.
    connectionID &+= 1
    accountFetchGeneration &+= 1
    accountFetchTask?.cancel()
    accountFetchTask = nil
    isQuittingMatch = false
    quitTimeoutTask?.cancel()
    quitTimeoutTask = nil
    rematchWindowTimerTask?.cancel()
    rematchWindowTimerTask = nil
    let effects = machine.reduce(event: .appBackgrounded)
    await execute(effects)
    rematchMatchId = nil
  }

  public func handleAppForeground() async {
    let effects = machine.reduce(event: .appForegrounded)
    await execute(effects)
  }

  public func close() async {
    connectionID &+= 1
    accountFetchGeneration &+= 1
    accountFetchTask?.cancel()
    accountFetchTask = nil
    budgetTimerTask?.cancel()
    budgetTimerTask = nil
    quitTimeoutTask?.cancel()
    quitTimeoutTask = nil
    rematchWindowTimerTask?.cancel()
    rematchWindowTimerTask = nil
    isQuittingMatch = false
    queuedIntent = nil
    pendingPick = nil
    activeMatchId = nil
    awaitingResultForMatchId = nil
    awaitingUnknownMatchResult = false
    let effects = machine.reduce(event: .userLeft)
    await execute(effects)
    rematchMatchId = nil
  }

  // MARK: - Effect Execution

  private func execute(_ effects: [ReconnectEffect]) async {
    for effect in effects {
      switch effect {
      case .openSocket:
        await openSocket()

      case .closeSocket(let sendLeaveQueue):
        if sendLeaveQueue, connection != nil {
          _ = await sendEnvelope(.leaveQueue)
        }
        await tearDownSocket(closeCode: 1000, reason: "clientClosed")

      case .scheduleReconnect(let delay):
        scheduleReconnectTimer(delay: delay)

      case .cancelReconnectTimer:
        reconnectTimerTask?.cancel()
        reconnectTimerTask = nil

      case .startBudgetTimer(let duration):
        startBudgetTimer(duration: duration)

      case .cancelBudgetTimer:
        budgetTimerTask?.cancel()
        budgetTimerTask = nil

      case .sendJoinQueue:
        if let intent = queuedIntent {
          let payload = JoinQueue(
            bases: intent.bases.bases,
            look: intent.look,
            stageLook: intent.stageLook,
            partyId: intent.partyId
          )
          _ = await sendEnvelope(.joinQueue(payload))
        }

      case .sendDeclineAndCloseSocket(let nonBlocking):
        // Synchronously detach the socket and clear rematch state BEFORE any await so a
        // concurrent `joinQueue()` can never have its new socket closed by a slow decline,
        // and send errors never trigger reconnect/4004 handling on an already-closing socket.
        connectionID &+= 1
        receiveLoopTask?.cancel()
        receiveLoopTask = nil
        livenessTask?.cancel()
        livenessTask = nil
        rematchWindowTimerTask?.cancel()
        rematchWindowTimerTask = nil
        let closing = connection
        connection = nil
        let declineMatchId = rematchMatchId
        rematchMatchId = nil
        let declineText = encodeEnvelopeText(.declineRematch, matchIdOverride: declineMatchId)
        if let closing {
          if nonBlocking {
            Task {
              if let declineText {
                do { try await closing.send(text: declineText) } catch {}
              }
              await closing.close(code: 1000, reason: "rematchDeclined")
            }
          } else {
            if let declineText {
              do { try await closing.send(text: declineText) } catch {}
            }
            await closing.close(code: 1000, reason: "rematchDeclined")
          }
        }

      case .fetchAccount:
        startAccountCheck()

      case .wipeToken:
        do {
          try await tokenStore.clearToken()
        } catch {
          // Client is already transitioning to stopped(.unauthorized); ignore storage error here.
        }

      case .emitLinkState(let linkState):
        if linkState == machine.state.linkState {
          continuation.yield(.linkChanged(linkState))
        }
      }
    }
  }

  private func openSocket() async {
    // Advance generation and detach any prior connection synchronously BEFORE the first await.
    connectionID &+= 1
    let currentID = connectionID
    receiveLoopTask?.cancel()
    receiveLoopTask = nil
    livenessTask?.cancel()
    livenessTask = nil
    let previousConnection = connection
    connection = nil

    if let previousConnection {
      await previousConnection.close(code: nil, reason: nil)
    }

    guard currentID == connectionID, machine.desired != .none, machine.state != .suspended else {
      return
    }

    let loadedToken: String?
    do {
      loadedToken = try await tokenStore.loadToken()
    } catch {
      guard currentID == connectionID else { return }
      let effects = machine.reduce(event: .tokenStorageFailed)
      await execute(effects)
      return
    }

    guard currentID == connectionID, machine.desired != .none, machine.state != .suspended else {
      return
    }

    guard let token = loadedToken, !token.isEmpty else {
      let effects = machine.reduce(
        event: .closed(code: WireCloseCode.unauthorized.rawValue, now: elapsedSinceStart())
      )
      await execute(effects)
      return
    }

    do {
      let conn = try await wsTransport.connect(url: websocketURL, bearerToken: token)
      // Verify we were not cancelled, suspended, or replaced while awaiting connect.
      guard currentID == connectionID, machine.desired != .none, machine.state != .suspended else {
        await conn.close(code: 1000, reason: "staleConnect")
        return
      }
      self.connection = conn
      self.lastServerSeq = 0
      self.nextClientSeq = 1

      startReceiveLoop(connection: conn, id: currentID)
      startLivenessLoop(connection: conn, id: currentID)

      // Notify transport connected without resetting retry counters or emitting .live.
      let effects = machine.reduce(event: .transportConnected)
      await execute(effects)
    } catch {
      guard currentID == connectionID, machine.state != .suspended else { return }
      let effects = machine.reduce(
        event: .networkDrop(now: elapsedSinceStart(), jitterUnit: jitterProvider())
      )
      await execute(effects)
    }
  }

  private func tearDownSocket(closeCode: UInt16?, reason: String?) async {
    connectionID &+= 1
    receiveLoopTask?.cancel()
    receiveLoopTask = nil
    livenessTask?.cancel()
    livenessTask = nil
    if let existing = connection {
      connection = nil
      await existing.close(code: closeCode, reason: reason)
    }
  }

  private func scheduleReconnectTimer(delay: Duration) {
    reconnectTimerTask?.cancel()
    let clock = self.clock
    reconnectTimerTask = Task { [weak self] in
      do {
        try await clock.sleep(for: delay)
      } catch {
        return
      }
      guard !Task.isCancelled, let self else { return }
      await self.handleBackoffElapsed()
    }
  }

  private func handleBackoffElapsed() async {
    reconnectTimerTask = nil
    let effects = machine.reduce(event: .backoffElapsed)
    await execute(effects)
  }

  private func startBudgetTimer(duration: Duration) {
    budgetTimerTask?.cancel()
    let clock = self.clock
    budgetTimerTask = Task { [weak self] in
      do {
        try await clock.sleep(for: duration)
      } catch {
        return
      }
      guard !Task.isCancelled, let self else { return }
      await self.handleReconnectBudgetElapsed()
    }
  }

  private func handleReconnectBudgetElapsed() async {
    budgetTimerTask = nil
    let effects = machine.reduce(event: .reconnectBudgetElapsed)
    await execute(effects)
  }

  private func startAccountCheck() {
    accountFetchGeneration &+= 1
    let generation = accountFetchGeneration
    accountFetchTask?.cancel()
    accountFetchTask = Task { [weak self] in
      guard let self else { return }
      await self.performAccountCheck(generation: generation)
    }
  }

  private func performAccountCheck(generation: UInt64) async {
    do {
      let account = try await accountClient.fetchAccount()
      guard generation == accountFetchGeneration, !Task.isCancelled else { return }
      if let activeId = account.activeMatchId {
        activeMatchId = activeId
        awaitingResultForMatchId = activeId
        awaitingUnknownMatchResult = false
      } else {
        if let lastMatch = account.lastMatch,
          lastMatch.matchId != lastEmittedFinishedMatchId,
          (awaitingResultForMatchId != nil && awaitingResultForMatchId == lastMatch.matchId)
            || awaitingUnknownMatchResult
        {
          lastEmittedFinishedMatchId = lastMatch.matchId
          awaitingResultForMatchId = nil
          awaitingUnknownMatchResult = false
          let finished = ClientMatchFinished(
            outcome: lastMatch.outcome,
            reason: lastMatch.reason,
            forfeitedBy: lastMatch.forfeitedBy,
            yourTotalHalfPoints: lastMatch.yourTotalHalfPoints,
            opponentTotalHalfPoints: lastMatch.opponentTotalHalfPoints
          )
          continuation.yield(.finished(finished))
        }
        activeMatchId = nil
        awaitingResultForMatchId = nil
        awaitingUnknownMatchResult = false
        pendingPick = nil
      }
      let effects = machine.reduce(event: .accountChecked(activeMatchId: account.activeMatchId))
      await execute(effects)
    } catch ClientHTTPError.server(statusCode: 401, _, _, _), ClientHTTPError.missingSessionToken {
      guard generation == accountFetchGeneration, !Task.isCancelled else { return }
      // AccountHTTPClient already wiped the stored token only if it matched the request token.
      // Tear down any live socket and stop without unconditionally clobbering a newer token.
      let effects = machine.reduce(event: .accountUnauthorized)
      await execute(effects)
    } catch ClientHTTPError.tokenStorageFailed {
      guard generation == accountFetchGeneration, !Task.isCancelled else { return }
      let effects = machine.reduce(event: .tokenStorageFailed)
      await execute(effects)
    } catch {
      guard generation == accountFetchGeneration, !Task.isCancelled else { return }
      // Recover from transient foreground check failure when suspended in a match.
      if machine.state == .suspended && machine.desired == .match {
        let effects = machine.reduce(
          event: .accountCheckFailed(now: elapsedSinceStart(), jitterUnit: jitterProvider())
        )
        await execute(effects)
      } else if machine.state == .idle && machine.desired == .none
        && (awaitingResultForMatchId != nil || awaitingUnknownMatchResult)
      {
        activeMatchId = nil
        awaitingResultForMatchId = nil
        awaitingUnknownMatchResult = false
        pendingPick = nil
        let effects = machine.reduce(event: .resultFetchFailed)
        await execute(effects)
      }
    }
  }

  // MARK: - Receive Loop & Liveness

  private func startReceiveLoop(connection: any WebSocketConnection, id: UInt64) {
    receiveLoopTask?.cancel()
    receiveLoopTask = Task { [weak self] in
      for await frame in connection.inbound {
        guard !Task.isCancelled, let self else { break }
        await self.handleInboundFrame(frame, connectionID: id)
      }
    }
  }

  private func startLivenessLoop(connection: any WebSocketConnection, id: UInt64) {
    livenessTask?.cancel()
    let clock = self.clock
    let interval = self.pingInterval
    let timeout = self.pongTimeout
    livenessTask = Task { [weak self] in
      while !Task.isCancelled {
        do {
          try await clock.sleep(for: interval)
        } catch {
          return
        }
        guard !Task.isCancelled, self != nil else { return }
        let alive = await Self.pingWithTimeout(
          connection: connection,
          clock: clock,
          timeout: timeout
        )
        if !alive {
          guard !Task.isCancelled, let self else { return }
          await self.handleLivenessTimeout(connectionID: id)
          return
        }
      }
    }
  }

  private static func pingWithTimeout(
    connection: any WebSocketConnection,
    clock: any ClientClock,
    timeout: Duration
  ) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
      group.addTask {
        do {
          try await connection.sendPing()
          return true
        } catch {
          return false
        }
      }
      group.addTask {
        do {
          try await clock.sleep(for: timeout)
          // Close the dead socket directly so a blocked sendPing cannot hang the task group.
          await connection.close(code: nil, reason: "pongTimeout")
          return false
        } catch {
          return false
        }
      }
      let first = await group.next() ?? false
      group.cancelAll()
      return first
    }
  }

  private func handleLivenessTimeout(connectionID id: UInt64) async {
    guard id == self.connectionID else { return }
    isQuittingMatch = false
    quitTimeoutTask?.cancel()
    quitTimeoutTask = nil
    await tearDownSocket(closeCode: nil, reason: nil)
    let effects = machine.reduce(
      event: .networkDrop(now: elapsedSinceStart(), jitterUnit: jitterProvider())
    )
    await execute(effects)
  }

  // MARK: - Inbound Message Handling

  private func handleInboundFrame(_ frame: WebSocketInboundEvent, connectionID id: UInt64) async {
    guard id == self.connectionID else { return }

    switch frame {
    case .text(let text, let receivedAt):
      await decodeAndHandle(data: Data(text.utf8), receivedAt: receivedAt)

    case .data(let data, let receivedAt):
      await decodeAndHandle(data: data, receivedAt: receivedAt)

    case .closed(let code, _):
      await tearDownSocket(closeCode: nil, reason: nil)
      if isQuittingMatch {
        isQuittingMatch = false
        quitTimeoutTask?.cancel()
        quitTimeoutTask = nil
        activeMatchId = nil
        rematchMatchId = nil
        awaitingResultForMatchId = nil
        awaitingUnknownMatchResult = false
        let effects = machine.reduce(event: .userLeft)
        await execute(effects)
        return
      }
      let effects = machine.reduce(
        event: .closed(code: code, now: elapsedSinceStart(), jitterUnit: jitterProvider())
      )
      if machine.desired != .rematchWindow {
        rematchMatchId = nil
      }
      await execute(effects)

    case .failed:
      await tearDownSocket(closeCode: nil, reason: nil)
      if isQuittingMatch {
        isQuittingMatch = false
        quitTimeoutTask?.cancel()
        quitTimeoutTask = nil
        activeMatchId = nil
        rematchMatchId = nil
        awaitingResultForMatchId = nil
        awaitingUnknownMatchResult = false
        let effects = machine.reduce(event: .userLeft)
        await execute(effects)
        return
      }
      let effects = machine.reduce(
        event: .networkDrop(now: elapsedSinceStart(), jitterUnit: jitterProvider())
      )
      if machine.desired != .rematchWindow {
        rematchMatchId = nil
      }
      await execute(effects)
    }
  }

  private func decodeAndHandle(data: Data, receivedAt: ContinuousClock.Instant) async {
    let envelope: WireEnvelope<ServerMessage>
    do {
      envelope = try WireJSON.makeDecoder().decode(WireEnvelope<ServerMessage>.self, from: data)
    } catch {
      await tearDownSocket(closeCode: WireCloseCode.protocolError.rawValue, reason: "decodeError")
      let effects = machine.reduce(
        event: .closed(code: WireCloseCode.protocolError.rawValue, now: elapsedSinceStart())
      )
      await execute(effects)
      return
    }

    // Sequence dedup & gap detection (per-connection monotonic sequence starting at 1).
    if envelope.seq > 0 {
      if envelope.seq <= lastServerSeq {
        return
      }
      let expectedSeq = lastServerSeq + 1
      lastServerSeq = envelope.seq
      if envelope.seq > expectedSeq {
        _ = await sendEnvelope(.requestSnapshot)
      }
    }

    if let matchId = envelope.matchId, Self.isActiveMatchMessage(envelope.message) {
      activeMatchId = matchId
      awaitingResultForMatchId = matchId
      awaitingUnknownMatchResult = false
    }

    await handleServerMessage(envelope.message, receivedAt: receivedAt)
  }

  private static func isActiveMatchMessage(_ message: ServerMessage) -> Bool {
    switch message {
    case .matchSnapshot(let snapshot):
      if case .finished = snapshot.progress.phase {
        return false
      }
      return true
    case .matchFound, .moveAccepted, .moveRejected,
      .opponentLocked, .opponentPresence, .turnResolved, .matchFinished:
      return true
    case .hello, .queueStatus, .queueLeft, .rematchOffer, .rematchUnavailable, .error, .unknown:
      return false
    }
  }

  private func handleServerMessage(
    _ message: ServerMessage,
    receivedAt: ContinuousClock.Instant
  ) async {
    switch message {
    case .hello(let hello):
      let effects = machine.reduce(event: .helloReceived(hasActiveMatch: hello.hasActiveMatch))
      await execute(effects)

    case .queueStatus(let status):
      let confirmEffects = machine.reduce(event: .sessionConfirmed)
      await execute(confirmEffects)
      let progress = ClientQueueProgress(
        waitSeconds: status.waitedMs / 1_000,
        waitedMs: status.waitedMs,
        ratingWindow: status.ratingBracket,
        queueSize: nil,
        hold: status.hold.map(ClientQueueHoldReason.init(wire:)),
        computerOffer: status.computerOffer.map(ClientComputerOffer.init(wire:))
      )
      continuation.yield(.searching(progress))

    case .queueLeft(let left):
      let effects = machine.reduce(event: .queueLeft(requested: left.reason == .requested))
      await execute(effects)

    case .matchFound(let found):
      queuedIntent = nil
      pendingPick = nil
      rematchMatchId = nil
      rematchWindowTimerTask?.cancel()
      rematchWindowTimerTask = nil
      _ = machine.reduce(event: .matchFound)
      let confirmEffects = machine.reduce(event: .sessionConfirmed)
      await execute(confirmEffects)
      let board = assembler.assemble(
        setup: found.setup,
        progress: found.progress,
        history: [],
        receivedAt: receivedAt
      )
      continuation.yield(.started(board))

    case .matchSnapshot(let snapshot):
      queuedIntent = nil
      let isFinishedSnapshot: Bool
      if case .finished = snapshot.progress.phase {
        isFinishedSnapshot = true
      } else {
        isFinishedSnapshot = false
      }
      if !isFinishedSnapshot {
        rematchMatchId = nil
        rematchWindowTimerTask?.cancel()
        rematchWindowTimerTask = nil
        _ = machine.reduce(event: .matchFound)
      }
      let confirmEffects = machine.reduce(event: .sessionConfirmed)
      await execute(confirmEffects)
      let board = assembler.assemble(
        setup: snapshot.setup,
        progress: snapshot.progress,
        history: snapshot.history,
        receivedAt: receivedAt
      )
      let missedTurnIndex = await reconcilePendingPick(against: snapshot)
      continuation.yield(.synced(board))
      if let missedTurnIndex {
        continuation.yield(.unacknowledgedPickMissed(turnIndex: missedTurnIndex))
      }

    case .moveAccepted(let ack):
      if let pending = pendingPick, pending.turnIndex == ack.turnIndex {
        _ = assembler.applyMoveAccepted(ideology: pending.ideology)
        pendingPick = nil
      }
      continuation.yield(.moveLocked(turnIndex: ack.turnIndex))

    case .moveRejected(let rejection):
      if pendingPick?.turnIndex == rejection.turnIndex {
        pendingPick = nil
      }
      continuation.yield(
        .rejected(
          ClientMoveRejection(
            turnIndex: rejection.turnIndex,
            reason: ClientMoveRejectionReason(wire: rejection.reason),
            allowed: rejection.allowed
          )
        )
      )

    case .opponentLocked(let ref):
      _ = assembler.applyOpponentLocked()
      continuation.yield(.opponentLocked(turnIndex: ref.turnIndex))

    case .opponentPresence(let presence):
      _ = assembler.applyOpponentPresence(isConnected: presence.isConnected)
      continuation.yield(.opponentPresence(isConnected: presence.isConnected))

    case .turnResolved(let resolved):
      if pendingPick?.turnIndex == resolved.result.turnIndex {
        pendingPick = nil
      }
      if let (turnResolution, board) = assembler.apply(
        turnResolved: resolved,
        receivedAt: receivedAt
      ) {
        continuation.yield(.resolved(turnResolution, board))
      }

    case .matchFinished(let finished):
      let finishedMatchId = activeMatchId
      isQuittingMatch = false
      quitTimeoutTask?.cancel()
      quitTimeoutTask = nil
      pendingPick = nil
      activeMatchId = nil
      awaitingResultForMatchId = nil
      awaitingUnknownMatchResult = false
      _ = assembler.apply(matchFinished: finished)
      let alreadyEmitted = finishedMatchId != nil && finishedMatchId == lastEmittedFinishedMatchId
      if let finishedMatchId {
        lastEmittedFinishedMatchId = finishedMatchId
      }
      if !alreadyEmitted {
        continuation.yield(
          .finished(
            ClientMatchFinished(
              outcome: ClientMatchOutcome(wire: finished.outcome),
              reason: ClientMatchEndReason(wire: finished.reason),
              forfeitedBy: finished.forfeitedBy.map(ClientForfeitSide.init(wire:)),
              yourTotalHalfPoints: finished.yourTotalHalfPoints,
              opponentTotalHalfPoints: finished.opponentTotalHalfPoints,
              yourRating: finished.yourRating.map(ClientRatingChange.init(wire:)),
              series: finished.series.map(ClientRematchSeries.init(wire:)),
              rematchWindowMs: finished.rematchWindowMs,
              opponentIsComputer: finished.opponentIsComputer ?? false,
              electionResult: finished.electionResult.map(ClientMatchElectionResult.init(wire:))
            )
          )
        )
      }
      if let windowMs = finished.rematchWindowMs, windowMs > 0,
        finished.series?.nextAvailableStage?.coreStage != nil
      {
        rematchMatchId = finishedMatchId
        let effects = machine.reduce(event: .matchFinishedWithRematchWindow)
        await execute(effects)
        if machine.desired == .rematchWindow {
          scheduleRematchWindowTimer(duration: .milliseconds(windowMs) + .seconds(2))
        }
      } else {
        rematchMatchId = nil
        rematchWindowTimerTask?.cancel()
        rematchWindowTimerTask = nil
        let effects = machine.reduce(event: .matchFinished)
        await execute(effects)
      }

    case .rematchOffer(let offer):
      continuation.yield(.rematchOffer(ClientRematchOffer(wire: offer)))

    case .rematchUnavailable(let unavailable):
      rematchMatchId = nil
      activeMatchId = nil
      awaitingResultForMatchId = nil
      rematchWindowTimerTask?.cancel()
      rematchWindowTimerTask = nil
      continuation.yield(
        .rematchUnavailable(ClientRematchUnavailableReason(wire: unavailable.reason))
      )
      let effects = machine.reduce(event: .rematchUnavailable)
      await execute(effects)

    case .error(let wireError):
      continuation.yield(
        .serverError(
          ClientServerError(
            code: ClientServerErrorCode(wire: wireError.code),
            unknownParts: wireError.unknownParts,
            retryAfterSeconds: wireError.retryAfterSeconds
          )
        )
      )
      if machine.desired == .rematchWindow,
        wireError.code == .rematchUnavailable || wireError.code == .notInMatch
      {
        rematchMatchId = nil
        rematchWindowTimerTask?.cancel()
        rematchWindowTimerTask = nil
        continuation.yield(.rematchUnavailable(.expired))
        let effects = machine.reduce(event: .rematchUnavailable)
        await execute(effects)
      } else if wireError.code == .notInMatch {
        let effects = machine.reduce(event: .serverNotInMatch)
        await execute(effects)
      }

    case .unknown:
      // Forward-compatible: ignore unknown server message types.
      break
    }
  }

  private func reconcilePendingPick(against snapshot: MatchSnapshot) async -> Int? {
    guard var pending = pendingPick else { return nil }

    switch snapshot.progress.phase {
    case .awaitingMoves(let currentTurn, _):
      if currentTurn == pending.turnIndex {
        if snapshot.progress.yourPendingMove != nil {
          // Server already received and stored our pick.
          pendingPick = nil
        } else if !pending.retriedAfterSnapshot {
          pending.retriedAfterSnapshot = true
          pendingPick = pending
          let seq = allocateClientSeq()
          _ = await sendEnvelope(
            .submitMove(SubmitMove(turnIndex: pending.turnIndex, ideology: pending.ideology)),
            seq: seq
          )
        }
        return nil
      } else if currentTurn > pending.turnIndex {
        let recorded = snapshot.history.first(where: { $0.turnIndex == pending.turnIndex })
        pendingPick = nil
        let wasMissed = recorded?.yourMove == nil || recorded?.yourMoveWasAutoPick == true
        return wasMissed ? pending.turnIndex : nil
      }
      return nil

    case .finished:
      let recorded = snapshot.history.first(where: { $0.turnIndex == pending.turnIndex })
      pendingPick = nil
      let wasMissed = recorded?.yourMove == nil || recorded?.yourMoveWasAutoPick == true
      return wasMissed ? pending.turnIndex : nil

    case .unknown:
      return nil
    }
  }

  // MARK: - Outbound Sending

  private func allocateClientSeq() -> Int {
    let seq = nextClientSeq
    nextClientSeq += 1
    return seq
  }

  @discardableResult
  private func sendEnvelope(
    _ message: ClientMessage,
    matchIdOverride: UUID? = nil,
    seq: Int? = nil
  ) async -> Bool {
    let sendID = self.connectionID
    guard let connection else { return false }
    let envelope = WireEnvelope(
      matchId: matchIdOverride ?? activeMatchId,
      seq: seq ?? allocateClientSeq(),
      message: message
    )
    do {
      let data = try WireJSON.makeEncoder().encode(envelope)
      guard let text = String(data: data, encoding: .utf8) else { return false }
      try await connection.send(text: text)
      return true
    } catch WebSocketTransportError.unauthorized {
      guard sendID == self.connectionID else { return false }
      isQuittingMatch = false
      quitTimeoutTask?.cancel()
      quitTimeoutTask = nil
      await tearDownSocket(closeCode: nil, reason: nil)
      let effects = machine.reduce(
        event: .closed(code: WireCloseCode.unauthorized.rawValue, now: elapsedSinceStart())
      )
      await execute(effects)
      return false
    } catch {
      // Only tear down if this failure belongs to the currently active connection generation.
      guard sendID == self.connectionID else { return false }
      isQuittingMatch = false
      quitTimeoutTask?.cancel()
      quitTimeoutTask = nil
      await tearDownSocket(closeCode: nil, reason: nil)
      let effects = machine.reduce(
        event: .networkDrop(now: elapsedSinceStart(), jitterUnit: jitterProvider())
      )
      await execute(effects)
      return false
    }
  }

  private func scheduleRematchWindowTimer(duration: Duration) {
    rematchWindowTimerTask?.cancel()
    let clock = self.clock
    rematchWindowTimerTask = Task { [weak self] in
      do {
        try await clock.sleep(for: duration)
      } catch {
        return
      }
      guard !Task.isCancelled, let self else { return }
      await self.handleRematchWindowExpired()
    }
  }

  private func handleRematchWindowExpired() async {
    guard machine.desired == .rematchWindow else { return }
    rematchMatchId = nil
    rematchWindowTimerTask = nil
    continuation.yield(.rematchUnavailable(.expired))
    let effects = machine.reduce(event: .rematchUnavailable)
    await execute(effects)
  }

  private func encodeEnvelopeText(
    _ message: ClientMessage,
    matchIdOverride: UUID? = nil,
    seq: Int? = nil
  ) -> String? {
    let envelope = WireEnvelope(
      matchId: matchIdOverride ?? activeMatchId,
      seq: seq ?? allocateClientSeq(),
      message: message
    )
    do {
      let data = try WireJSON.makeEncoder().encode(envelope)
      return String(data: data, encoding: .utf8)
    } catch {
      return nil
    }
  }

  private func elapsedSinceStart() -> Duration {
    startedAt.duration(to: clock.now)
  }
}
