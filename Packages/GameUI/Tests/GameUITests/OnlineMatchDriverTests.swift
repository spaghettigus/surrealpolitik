import Foundation
import GameClient
import GameCore
import GameUI
import Testing

private actor FakeOnlineMatchClient: OnlineMatchClient {
  nonisolated let events: AsyncStream<ClientMatchEvent>
  private let continuation: AsyncStream<ClientMatchEvent>.Continuation

  private(set) var joinedCount = 0
  private(set) var leftQueueCount = 0
  private(set) var quitCount = 0
  private(set) var closedCount = 0
  private(set) var submittedMoves: [(Int, Ideology)] = []

  init() {
    let (stream, continuation) = AsyncStream.makeStream(of: ClientMatchEvent.self)
    self.events = stream
    self.continuation = continuation
  }

  func emit(_ event: ClientMatchEvent) {
    continuation.yield(event)
  }

  func finishStream() {
    continuation.finish()
  }

  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook) async {
    joinedCount += 1
  }

  func leaveQueue() async {
    leftQueueCount += 1
  }

  func submitMove(turnIndex: Int, ideology: Ideology) async {
    submittedMoves.append((turnIndex, ideology))
  }

  func quitMatch() async {
    quitCount += 1
  }

  func reconnectToActiveMatch() async {}
  func handleAppBackground() async {}
  func handleAppForeground() async {}

  func close() async {
    closedCount += 1
  }
}

private func makeSampleClientBoard(
  turnDeadline: ClientTurnDeadline? = nil
) -> ClientMatchBoard {
  var rng = SeededRandomNumberGenerator(seed: 42)
  let state = MatchState.start(
    p1Bases: .defaultSurrealProfile,
    p2Bases: .uniform(.conservative),
    rules: .standardOnline,
    using: &rng
  )
  return ClientMatchBoard(
    visibleState: state.visibleState(for: .playerOne),
    rules: .standardOnline,
    opponentLook: .vultureSenator,
    yourUsername: "GildedBoar",
    opponentUsername: "IronVulture1924",
    deadline: turnDeadline,
    opponentConnected: true,
    opponentHasLocked: false
  )
}

@MainActor
@Suite("OnlineMatchDriver & MatchFlowModel online flow")
struct OnlineMatchDriverTests {
  private func waitUntil(
    timeoutMs: Int = 1_000,
    condition: @MainActor () -> Bool
  ) async {
    let deadline = ContinuousClock.now + .milliseconds(timeoutMs)
    while !condition(), ContinuousClock.now < deadline {
      await Task.yield()
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  @Test("Bridges queue, board, unacknowledged miss, quit failure, and forfeit endings")
  func bridgesEventsToSink() async {
    let client = FakeOnlineMatchClient()
    let driver = OnlineMatchDriver(client: client)
    var received: [MatchUpdate] = []
    driver.attach { received.append($0) }

    driver.begin(
      MatchRequest(
        playerBases: .defaultSurrealProfile,
        playerLook: .boarMagnate,
        opponentStrategy: .strategist,
        rules: .standardOnline
      )
    )

    let now = ContinuousClock.now
    let deadline = ClientTurnDeadline(
      turnIndex: 0,
      opensAt: now,
      closesAt: now + .seconds(15),
      limitMs: 15_000
    )
    let board = makeSampleClientBoard(turnDeadline: deadline)

    await client.emit(.searching(ClientQueueProgress(waitSeconds: 14, ratingWindow: 150)))
    await client.emit(.started(board))
    await client.emit(.unacknowledgedPickMissed(turnIndex: 0))
    await client.emit(.quitFailed(message: "Couldn't send forfeit while offline."))
    await client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .forfeitQuit,
          forfeitedBy: .opponent,
          yourTotalHalfPoints: 4,
          opponentTotalHalfPoints: 2
        )
      )
    )

    await waitUntil { received.count >= 5 }

    #expect(received.count == 5)
    #expect(received[0] == .searching(QueueProgress(waitedMs: 14_000, ratingBracket: 150)))

    if case .started(let mappedBoard) = received[1] {
      #expect(mappedBoard.isOnline == true)
      #expect(mappedBoard.yourUsername == "GildedBoar")
      #expect(mappedBoard.opponentUsername == "IronVulture1924")
      #expect(mappedBoard.opponentName == "IronVulture1924")
      #expect(mappedBoard.deadline?.limitMs == 15_000)
    } else {
      Issue.record("Expected .started update")
    }

    #expect(
      received[2]
        == .rejected(
          .transportError("Your pick didn't arrive in time. That turn counted as a miss.")
        )
    )
    #expect(
      received[3] == .rejected(.transportError("Couldn't send forfeit while offline."))
    )

    if case .finished(let ending) = received[4] {
      #expect(ending.outcome == .youWon)
      #expect(ending.endReason == .forfeitQuit)
      #expect(ending.summaryMessage == "Your rival left the chamber.")
    } else {
      Issue.record("Expected .finished update")
    }

    driver.leave()
  }

  @Test("4003 sessionReplaced and 4004 unauthorized invoke dedicated session callbacks")
  func sessionCallbacksFire() async {
    let client = FakeOnlineMatchClient()
    let driver = OnlineMatchDriver(client: client)
    var sessionReplacedCount = 0
    var unauthorizedCount = 0
    driver.onSessionReplaced = { sessionReplacedCount += 1 }
    driver.onUnauthorized = { unauthorizedCount += 1 }
    driver.attach { _ in }

    driver.begin(
      MatchRequest(
        playerBases: .defaultSurrealProfile,
        playerLook: .boarMagnate,
        opponentStrategy: .strategist,
        rules: .standardOnline
      )
    )

    await client.emit(.linkChanged(.stopped(reason: .sessionReplaced)))
    await client.emit(.linkChanged(.stopped(reason: .unauthorized)))

    await waitUntil { sessionReplacedCount == 1 && unauthorizedCount == 1 }
    #expect(sessionReplacedCount == 1)
    #expect(unauthorizedCount == 1)
    driver.leave()
  }

  @Test("MatchFlowModel computes online countdown, forfeit headlines, and VoiceOver announcements")
  func onlineModelCountdownForfeitAndAnnouncements() async {
    let start = ContinuousClock.now
    var fakeNow = start
    let client = FakeOnlineMatchClient()
    let driver = OnlineMatchDriver(client: client)
    let model = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      nowProvider: { fakeNow },
      onlineDriver: driver
    )

    model.startOnlineMatch()
    #expect(model.isSearchingOnline == true)
    #expect(model.isOnlineSession == true)

    let deadline = ClientTurnDeadline(
      turnIndex: 0,
      opensAt: start,
      closesAt: start + .seconds(15),
      limitMs: 15_000
    )
    await client.emit(.started(makeSampleClientBoard(turnDeadline: deadline)))
    await waitUntil { model.screen == .debate }

    #expect(model.isSearchingOnline == false)
    #expect(model.isOnlineMatch == true)
    #expect(model.remainingTurnSeconds() == 15)
    #expect(model.isTurnDeadlineExpired() == false)

    fakeNow = start + .seconds(11)
    #expect(model.remainingTurnSeconds() == 4)

    fakeNow = start + .seconds(16)
    #expect(model.remainingTurnSeconds() == 0)
    #expect(model.isTurnDeadlineExpired() == true)

    let announcementsBefore = model.accessibilityAnnouncementCount
    await client.emit(.opponentLocked(turnIndex: 0))
    await client.emit(.opponentPresence(isConnected: false))
    await client.emit(.linkChanged(.reconnecting))
    await waitUntil { model.accessibilityAnnouncementCount >= announcementsBefore + 3 }
    #expect(model.isOpponentLockedCurrentTurn == true)
    #expect(model.isOpponentConnected == false)
    #expect(model.isReconnectingOnline == true)

    await client.emit(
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
    await waitUntil { model.screen == .result }
    #expect(model.outcomeTitle == "Forfeit Defeat")

    // Double forfeit draw headline
    await client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .draw,
          reason: .doubleForfeit,
          forfeitedBy: nil,
          yourTotalHalfPoints: 0,
          opponentTotalHalfPoints: 0
        )
      )
    )
    await waitUntil { model.outcomeTitle == "Double Forfeit Draw" }
    #expect(model.outcomeTitle == "Double Forfeit Draw")

    driver.leave()
  }
}
