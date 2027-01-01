import GameClient
import GameCore

/// Narrow actor-safe surface `OnlineMatchDriver` needs from `GameClient`.
public nonisolated protocol OnlineMatchClient: Sendable {
  nonisolated var events: AsyncStream<ClientMatchEvent> { get }
  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook, stageLook: StageLook?) async
  func joinQueue(
    bases: CategoryBaseProfile,
    look: CandidateLook,
    stageLook: StageLook?,
    partyId: String?
  ) async
  func leaveQueue() async
  func acceptComputerMatch(difficulty: ComputerMatchDifficulty) async
  func offerRematch() async
  func acceptRematch() async
  func declineRematch() async
  func submitMove(turnIndex: Int, ideology: Ideology) async
  func quitMatch() async
  func reconnectToActiveMatch() async
  func handleAppBackground() async
  func handleAppForeground() async
  func close() async
}

extension OnlineMatchClient {
  public func joinQueue(
    bases: CategoryBaseProfile,
    look: CandidateLook,
    stageLook: StageLook?,
    partyId: String?
  ) async {
    await joinQueue(bases: bases, look: look, stageLook: stageLook)
  }
  public func acceptComputerMatch(difficulty: ComputerMatchDifficulty) async {}
  public func offerRematch() async {}
  public func acceptRematch() async {}
  public func declineRematch() async {}
}

extension GameClient: OnlineMatchClient {}

/// Bridges `GameClient`'s `AsyncStream<ClientMatchEvent>` to `MatchFlowModel`'s `@MainActor`
/// sink in a single structured `Task`, cleanly cancelled on `leave()` and teardown.
@MainActor
public final class OnlineMatchDriver: MatchDriving {
  public nonisolated static let matchAbandonedMessage = "This online debate has ended."

  private let makeClient: @MainActor () -> any OnlineMatchClient
  private var activeClient: (any OnlineMatchClient)?
  private var listenerTask: Task<Void, Never>?
  private var sink: (@MainActor (MatchUpdate) -> Void)?

  public var onSessionReplaced: (@MainActor () -> Void)?
  public var onUnauthorized: (@MainActor () -> Void)?

  /// Production initializer creating a fresh `GameClient` per online session so each match
  /// gets a clean `AsyncStream` after `leave()` cancels the listener task.
  public init(makeClient: @escaping @MainActor () -> any OnlineMatchClient) {
    self.makeClient = makeClient
  }

  /// Convenience initializer for tests injecting a single `OnlineMatchClient` instance.
  public init(client: any OnlineMatchClient) {
    self.makeClient = { client }
    self.activeClient = client
  }

  deinit {
    listenerTask?.cancel()
  }

  // MARK: - MatchDriving

  public func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) {
    self.sink = sink
  }

  public func begin(_ request: MatchRequest) {
    let client = ensureClientAndListener()
    Task {
      await client.joinQueue(
        bases: request.playerBases,
        look: request.playerLook,
        stageLook: request.playerStageLook,
        partyId: request.playerPartyId
      )
    }
  }

  public func submit(turnIndex: Int, ideology: Ideology) {
    guard let client = activeClient else {
      sink?(.rejected(.transportError("Not connected to an online debate.")))
      return
    }
    Task {
      await client.submitMove(turnIndex: turnIndex, ideology: ideology)
    }
  }

  public func leave() {
    listenerTask?.cancel()
    listenerTask = nil
    let clientToClose = activeClient
    activeClient = nil
    if let clientToClose {
      Task {
        await clientToClose.close()
      }
    }
    sink?(.link(.idle))
  }

  // MARK: - Online-Specific Controls

  public func leaveQueue() {
    guard let client = activeClient else {
      sink?(.link(.idle))
      return
    }
    listenerTask?.cancel()
    listenerTask = nil
    activeClient = nil
    Task {
      await client.leaveQueue()
      await client.close()
    }
    sink?(.link(.idle))
  }

  public func quitMatch() {
    guard let client = activeClient else {
      sink?(.rejected(.transportError("Couldn't send forfeit while offline. Reconnect to leave.")))
      return
    }
    Task {
      await client.quitMatch()
    }
  }

  public func acceptComputerMatch(difficulty: ComputerMatchDifficulty) {
    guard let client = activeClient else {
      sink?(.rejected(.transportError("Not connected to matchmaking.")))
      return
    }
    Task {
      await client.acceptComputerMatch(difficulty: difficulty)
    }
  }

  public func offerRematch() {
    guard let client = activeClient else { return }
    Task {
      await client.offerRematch()
    }
  }

  public func acceptRematch() {
    guard let client = activeClient else { return }
    Task {
      await client.acceptRematch()
    }
  }

  public func declineRematch() {
    guard let client = activeClient else { return }
    Task {
      await client.declineRematch()
    }
  }

  public func reconnectToActiveMatch() {
    let client = ensureClientAndListener()
    Task {
      await client.reconnectToActiveMatch()
    }
  }

  public func handleAppBackground() {
    guard let client = activeClient else { return }
    Task {
      await client.handleAppBackground()
    }
  }

  public func handleAppForeground() {
    guard let client = activeClient else { return }
    Task {
      await client.handleAppForeground()
    }
  }

  // MARK: - Event Stream Bridging

  private func ensureClientAndListener() -> any OnlineMatchClient {
    let client: any OnlineMatchClient
    if let existing = activeClient {
      client = existing
    } else {
      client = makeClient()
      activeClient = client
    }

    if listenerTask == nil {
      let stream = client.events
      listenerTask = Task { [weak self] in
        for await event in stream {
          guard !Task.isCancelled else { break }
          self?.handle(event)
        }
      }
    }
    return client
  }

  private func handle(_ event: ClientMatchEvent) {
    switch event {
    case .searching(let progress):
      sink?(
        .searching(
          QueueProgress(
            waitedMs: progress.waitedMs,
            ratingBracket: progress.ratingWindow,
            hold: progress.hold,
            computerOffer: progress.computerOffer
          )
        )
      )

    case .started(let clientBoard):
      sink?(.started(Self.mapBoard(clientBoard)))

    case .synced(let clientBoard):
      sink?(.synced(Self.mapBoard(clientBoard)))

    case .moveLocked(let turnIndex):
      sink?(.moveLocked(turnIndex: turnIndex))

    case .opponentLocked(let turnIndex):
      sink?(.opponentLocked(turnIndex: turnIndex))

    case .opponentPresence(let isConnected):
      sink?(.opponentPresence(isConnected: isConnected))

    case .resolved(let resolution, let clientBoard):
      sink?(.resolved(resolution, Self.mapBoard(clientBoard)))

    case .finished(let finished):
      sink?(.finished(Self.mapEnding(finished)))

    case .rematchOffer(let offer):
      sink?(.rematchOffer(offer))

    case .rematchUnavailable(let reason):
      sink?(.rematchUnavailable(reason))

    case .rejected(let rejection):
      sink?(.rejected(Self.mapRejection(rejection)))

    case .unacknowledgedPickMissed:
      sink?(
        .rejected(
          .transportError("Your pick didn't arrive in time. That turn counted as a miss.")
        )
      )

    case .quitFailed(let message):
      sink?(.rejected(.transportError(message)))

    case .serverError(let error):
      if error.code == .alreadyInMatch {
        sink?(.rejected(.alreadyInMatch))
      } else {
        sink?(.rejected(.transportError(Self.describe(serverError: error))))
      }

    case .linkChanged(let state):
      handleLinkState(state)
    }
  }

  private func handleLinkState(_ state: ClientLinkState) {
    switch state {
    case .idle:
      sink?(.link(.idle))
    case .connecting:
      sink?(.link(.connecting))
    case .live:
      sink?(.link(.live))
    case .reconnecting, .suspended:
      sink?(.link(.reconnecting))
    case .stopped(let reason):
      switch reason {
      case .sessionReplaced:
        sink?(.link(.idle))
        onSessionReplaced?()
      case .unauthorized:
        sink?(.link(.stopped("Your session expired. Sign in again to play online.")))
        onUnauthorized?()
      case .closedByUser:
        sink?(.link(.idle))
      case .protocolError:
        sink?(.link(.stopped("Connection protocol mismatch. Please try again.")))
      case .matchAbandoned:
        sink?(.link(.stopped(Self.matchAbandonedMessage)))
      case .reconnectBudgetExhausted:
        sink?(.link(.stopped("Connection lost for too long. Return to Home or try again.")))
      case .tokenStorageFailed:
        sink?(.link(.stopped("Could not read your saved session on this device.")))
      case .resultFetchFailed:
        sink?(.link(.stopped("Could not fetch the final result. Check your connection.")))
      }
    }
  }

  // MARK: - Mappers

  public nonisolated static func mapBoard(_ board: ClientMatchBoard) -> MatchBoard {
    let deadline = board.deadline.map {
      TurnDeadline(
        turnIndex: $0.turnIndex,
        opensAt: $0.opensAt,
        closesAt: $0.closesAt,
        limitMs: $0.limitMs
      )
    }
    return MatchBoard(
      visibleState: board.visibleState,
      rules: board.rules,
      opponentLook: board.opponentLook,
      opponentName: board.opponentUsername ?? fallbackOpponentName(for: board.opponentLook),
      yourUsername: board.yourUsername,
      opponentUsername: board.opponentUsername,
      deadline: deadline,
      isOnline: true,
      stage: board.stage,
      opponentUserId: board.opponentUserId,
      opponentIsComputer: board.opponentIsComputer,
      opponentComputerDifficulty: board.opponentComputerDifficulty,
      series: board.series?.visibleSeries,
      opponentReportCard: board.opponentReportCard,
      opponentStageLook: board.opponentStageLook,
      electionBanner: board.electionBanner
    )
  }

  public nonisolated static func mapEnding(_ finished: ClientMatchFinished) -> MatchEnding {
    let outcome = finished.outcome.visibleOutcome ?? .draw
    let coreReason = finished.reason.coreReason
    let summary: String?
    switch finished.reason {
    case .completed:
      summary = nil
    case .forfeitQuit:
      if finished.forfeitedBy == .you || outcome == .opponentWon {
        summary = "You forfeited the debate."
      } else {
        summary = "Your rival left the chamber."
      }
    case .forfeitMissedTurns:
      if finished.forfeitedBy == .you || outcome == .opponentWon {
        summary = "Too many missed turns resulted in a forfeit."
      } else {
        summary = "Your rival missed too many turns."
      }
    case .doubleForfeit:
      summary = "Both candidates missed consecutive turns."
    case .unknown:
      summary = "The online debate concluded."
    }

    return MatchEnding(
      outcome: outcome,
      endReason: coreReason,
      yourTotalHalfPoints: finished.yourTotalHalfPoints,
      opponentTotalHalfPoints: finished.opponentTotalHalfPoints,
      summaryMessage: summary,
      yourRating: finished.yourRating,
      series: finished.series?.visibleSeries,
      rematchWindowMs: finished.rematchWindowMs,
      opponentIsComputer: finished.opponentIsComputer,
      electionResult: finished.electionResult
    )
  }

  private nonisolated static func mapRejection(_ rejection: ClientMoveRejection) -> MoveProblem {
    switch rejection.reason {
    case .staleTurn: .staleTurn
    case .alreadySubmitted: .alreadySubmitted
    case .outOfWindow: .outOfWindow
    case .matchFinished: .matchFinished
    case .unknown: .transportError("That move could not be accepted.")
    }
  }

  private nonisolated static func describe(serverError: ClientServerError) -> String {
    switch serverError.code {
    case .usernameRequired:
      return "Claim a stage name before joining an online debate."
    case .consentRequired:
      return "Accept the online debate consent before joining."
    case .alreadyInMatch:
      return "You already have an active online debate."
    case .notInMatch:
      return "No active online debate was found."
    case .serverBusy:
      return "The chamber is busy right now. Try again shortly."
    case .unsupportedProtocol:
      return "Please update Surrealpolitik to play online."
    case .incompleteBases:
      return "Complete your candidate's stances before debating online."
    case .invalidLook:
      return "Your candidate's wardrobe contains an unrecognized part."
    case .invalidParty:
      return "Pick a political party that matches your quiz stances before joining."
    case .unownedItem:
      return
        "Unequip locked Pass items or unmastered custom inks in Wardrobe before debating online."
    case .computerOfferNotReady:
      return "Still searching for a human rival. Computer fallback opens after 30 seconds."
    case .queueCooldown:
      if let seconds = serverError.retryAfterSeconds, seconds > 0 {
        return "Queue cooldown active after repeated leaves. Try again in \(seconds)s."
      }
      return "Queue cooldown active after repeated leaves. Please wait a moment."
    case .rematchUnavailable:
      return "That rematch offer is no longer available."
    case .unknownMessageType, .invalidPayload, .unknown:
      return "Could not complete that request. Try again."
    }
  }

  private nonisolated static func fallbackOpponentName(for look: CandidateLook) -> String {
    switch look.head {
    case "octopus": "Octopus Diva"
    case "elephant": "Elephant Pomp"
    case "boar": "Boar Magnate"
    default: "Vulture Senator"
    }
  }
}
