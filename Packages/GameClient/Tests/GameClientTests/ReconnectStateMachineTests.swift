import Foundation
import Testing

@testable import GameClient

@Suite("ReconnectStateMachine")
struct ReconnectStateMachineTests {
  @Test("Close 4001 roomMoved after hello reconnects immediately 3 times then enters backoff")
  func close4001RoomMovedBehavior() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .transportConnected)
    _ = sm.reduce(event: .sessionConfirmed)
    #expect(sm.state == .live)
    #expect(sm.openSocketCount == 1)

    // First 3 room moves (even after transportConnected + hello) reconnect immediately.
    for move in 1...3 {
      let effects = sm.reduce(
        event: .closed(code: 4001, now: .seconds(move), jitterUnit: 1.0)
      )
      #expect(effects.contains(.openSocket))
      #expect(effects.contains(.emitLinkState(.reconnecting)))
      #expect(sm.openSocketCount == 1)
      #expect(sm.consecutiveRoomMoves == move)
      // Simulate real server handshake before the next 4001: transport connects + hello arrives.
      _ = sm.reduce(event: .transportConnected)
      _ = sm.reduce(event: .helloReceived(hasActiveMatch: true))
      #expect(sm.consecutiveRoomMoves == move)
    }

    // 4th consecutive room move enters full-jitter backoff (0.5s cap at attempt 1).
    let fourthEffects = sm.reduce(
      event: .closed(code: 4001, now: .seconds(4), jitterUnit: 1.0)
    )
    #expect(!fourthEffects.contains(.openSocket))
    #expect(fourthEffects.contains(.scheduleReconnect(delay: .milliseconds(500))))
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .waiting(until: .milliseconds(4_500), attempt: 2))
  }

  @Test("Offline/503 connect-then-drop escalates backoff without resetting on transportConnected")
  func offlineConnectFailuresEscalateBackoff() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .transportConnected)
    #expect(sm.state == .connecting(attempt: 1))

    // First drop at t=1s -> immediate retry + starts 60s budget timer.
    let drop1 = sm.reduce(event: .networkDrop(now: .seconds(1), jitterUnit: 1.0))
    #expect(drop1.contains(.openSocket))
    #expect(drop1.contains(.startBudgetTimer(duration: .seconds(60))))

    // Transport connects (before HTTP 503 fails receive) -> must NOT reset counters.
    _ = sm.reduce(event: .transportConnected)
    #expect(sm.hasDoneImmediateDropRetry == true)

    // Second drop -> backoff 500ms.
    let drop2 = sm.reduce(event: .networkDrop(now: .seconds(2), jitterUnit: 1.0))
    #expect(drop2.contains(.scheduleReconnect(delay: .milliseconds(500))))

    // Third drop after backoff -> backoff 1000ms.
    _ = sm.reduce(event: .backoffElapsed)
    _ = sm.reduce(event: .transportConnected)
    let drop3 = sm.reduce(event: .networkDrop(now: .seconds(3), jitterUnit: 1.0))
    #expect(drop3.contains(.scheduleReconnect(delay: .milliseconds(1_000))))

    // Explicit 60s budget timer firing stops reconnect even while waiting.
    let budget = sm.reduce(event: .reconnectBudgetElapsed)
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .stopped(.reconnectBudgetExhausted))
    #expect(budget.contains(.emitLinkState(.stopped(reason: .reconnectBudgetExhausted))))
  }

  @Test("Close 4002 serverDraining uses full-jitter backoff and re-sends joinQueue when queued")
  func close4002ServerDraining() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestQueue)
    let connected = sm.reduce(event: .transportConnected)
    #expect(connected.contains(.sendJoinQueue))
    _ = sm.reduce(event: .sessionConfirmed)

    let firstDrain = sm.reduce(event: .closed(code: 4002, now: .seconds(10), jitterUnit: 1.0))
    #expect(firstDrain.contains(.scheduleReconnect(delay: .milliseconds(500))))
    #expect(sm.openSocketCount == 0)

    let elapsed = sm.reduce(event: .backoffElapsed)
    #expect(elapsed.contains(.openSocket))
    #expect(sm.openSocketCount == 1)

    // Reconnected while desired == .queue -> must re-send joinQueue.
    let reconnected = sm.reduce(event: .transportConnected)
    #expect(reconnected.contains(.sendJoinQueue))
    let confirmed = sm.reduce(event: .sessionConfirmed)
    #expect(confirmed.contains(.emitLinkState(.live)))
    #expect(sm.state == .live)
  }

  @Test("Backoff ladder doubles from 0.5s to 8s cap with full jitter")
  func backoffLadderAndCap() {
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 1, jitterUnit: 1.0) == .milliseconds(500))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 2, jitterUnit: 1.0) == .milliseconds(1_000))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 3, jitterUnit: 1.0) == .milliseconds(2_000))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 4, jitterUnit: 1.0) == .milliseconds(4_000))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 5, jitterUnit: 1.0) == .milliseconds(8_000))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 8, jitterUnit: 1.0) == .milliseconds(8_000))
    #expect(
      ReconnectStateMachine.fullJitterDelay(attempt: 4, jitterUnit: 0.5) == .milliseconds(2_000))
    #expect(ReconnectStateMachine.fullJitterDelay(attempt: 4, jitterUnit: 0.0) == .zero)
  }

  @Test("Close 4003 sessionReplaced stops immediately with desired == .none")
  func close4003SessionReplaced() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)

    let effects = sm.reduce(event: .closed(code: 4003, now: .seconds(1)))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .stopped(.sessionReplaced))
    #expect(effects.contains(.emitLinkState(.stopped(reason: .sessionReplaced))))
    #expect(!effects.contains(.wipeToken))
  }

  @Test("Close 4004 unauthorized stops immediately and wipes token")
  func close4004Unauthorized() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)

    let effects = sm.reduce(event: .closed(code: 4004, now: .seconds(1)))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .stopped(.unauthorized))
    #expect(effects.contains(.wipeToken))
    #expect(effects.contains(.emitLinkState(.stopped(reason: .unauthorized))))
  }

  @Test("Close 4005 protocolError stops immediately with no automatic retry")
  func close4005ProtocolError() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestQueue)
    _ = sm.reduce(event: .sessionConfirmed)

    let effects = sm.reduce(event: .closed(code: 4005, now: .seconds(1)))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .stopped(.protocolError))
    #expect(effects.contains(.emitLinkState(.stopped(reason: .protocolError))))
  }

  @Test("Network drop retries immediately once, then backs off, and stops after 60s in a match")
  func networkDropAndMatchBudget() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)

    // First drop at t=10s -> immediate retry.
    let drop1 = sm.reduce(event: .networkDrop(now: .seconds(10), jitterUnit: 1.0))
    #expect(drop1.contains(.openSocket))
    #expect(sm.openSocketCount == 1)

    // Second drop at t=11s -> backoff (0.5s).
    let drop2 = sm.reduce(event: .networkDrop(now: .seconds(11), jitterUnit: 1.0))
    #expect(drop2.contains(.scheduleReconnect(delay: .milliseconds(500))))
    #expect(sm.openSocketCount == 0)

    // Drop after 60s elapsed (t=71s, elapsed=61s > 60s) -> budget exhausted.
    _ = sm.reduce(event: .backoffElapsed)
    let dropBudget = sm.reduce(event: .networkDrop(now: .seconds(71), jitterUnit: 1.0))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .stopped(.reconnectBudgetExhausted))
    #expect(dropBudget.contains(.emitLinkState(.stopped(reason: .reconnectBudgetExhausted))))
  }

  @Test("Background while queued sends leaveQueue and closes; while in match suspends cleanly")
  func appBackgroundAndForeground() {
    // Case 1: Queued -> background leaves queue and goes idle.
    var queued = ReconnectStateMachine()
    _ = queued.reduce(event: .requestQueue)
    _ = queued.reduce(event: .sessionConfirmed)

    let bgQueue = queued.reduce(event: .appBackgrounded)
    #expect(queued.desired == .none)
    #expect(queued.openSocketCount == 0)
    #expect(queued.state == .idle)
    #expect(bgQueue.contains(.closeSocket(sendLeaveQueue: true)))

    // Case 2: In match -> background suspends without leaving, ignores stale drops,
    // foreground fetches account and reconnects (or backs off if account check fails).
    var inMatch = ReconnectStateMachine()
    _ = inMatch.reduce(event: .requestMatch)
    _ = inMatch.reduce(event: .sessionConfirmed)

    let bgMatch = inMatch.reduce(event: .appBackgrounded)
    #expect(inMatch.desired == .match)
    #expect(inMatch.openSocketCount == 0)
    #expect(inMatch.state == .suspended)
    #expect(bgMatch.contains(.closeSocket(sendLeaveQueue: false)))

    // Stale transport drop while suspended must be ignored (no reconnect in background).
    let staleDrop = inMatch.reduce(event: .networkDrop(now: .seconds(5), jitterUnit: 1.0))
    #expect(staleDrop.isEmpty)
    #expect(inMatch.state == .suspended)
    #expect(inMatch.openSocketCount == 0)

    let fg = inMatch.reduce(event: .appForegrounded)
    #expect(fg == [.fetchAccount])

    let failedCheck = inMatch.reduce(event: .accountCheckFailed(now: .seconds(6), jitterUnit: 1.0))
    #expect(failedCheck.contains(.scheduleReconnect(delay: .milliseconds(500))))
    #expect(failedCheck.contains(.emitLinkState(.reconnecting)))

    let active = inMatch.reduce(event: .accountChecked(activeMatchId: UUID()))
    #expect(active.contains(.openSocket))
    #expect(inMatch.openSocketCount == 1)
    #expect(inMatch.desired == .match)
  }

  @Test("emitLinkState(.connecting/.reconnecting) always precedes .openSocket")
  func emitLinkStatePrecedesOpenSocket() {
    var sm = ReconnectStateMachine()
    let connectEffects = sm.reduce(event: .requestQueue)
    let emitIdx = connectEffects.firstIndex(of: .emitLinkState(.connecting))
    let openIdx = connectEffects.firstIndex(of: .openSocket)
    #expect(emitIdx != nil)
    #expect(openIdx != nil)
    if let emitIdx, let openIdx {
      #expect(emitIdx < openIdx)
    }

    _ = sm.reduce(event: .sessionConfirmed)
    let dropEffects = sm.reduce(event: .networkDrop(now: .seconds(1), jitterUnit: 1.0))
    let reconnectEmitIdx = dropEffects.firstIndex(of: .emitLinkState(.reconnecting))
    let reconnectOpenIdx = dropEffects.firstIndex(of: .openSocket)
    #expect(reconnectEmitIdx != nil)
    #expect(reconnectOpenIdx != nil)
    if let reconnectEmitIdx, let reconnectOpenIdx {
      #expect(reconnectEmitIdx < reconnectOpenIdx)
    }
  }

  @Test("hello(hasActiveMatch: false) while desired == .match closes socket and fetches account")
  func helloWithoutActiveMatchFetchesLastMatch() {
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .transportConnected)

    let effects = sm.reduce(event: .helloReceived(hasActiveMatch: false))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .idle)
    #expect(effects.contains(.closeSocket(sendLeaveQueue: false)))
    #expect(effects.contains(.fetchAccount))
  }

  @Test(
    "Rematch window keeps socket open, transitions to matchFound, and closes cleanly on leave/background/drop"
  )
  func rematchWindowLifecycle() {
    // 1. matchFinishedWithRematchWindow -> matchFound on SAME live socket
    var sm = ReconnectStateMachine()
    _ = sm.reduce(event: .requestQueue)
    _ = sm.reduce(event: .transportConnected)
    _ = sm.reduce(event: .matchFound)
    _ = sm.reduce(event: .sessionConfirmed)
    #expect(sm.openSocketCount == 1)

    let windowEffects = sm.reduce(event: .matchFinishedWithRematchWindow)
    #expect(sm.desired == .rematchWindow)
    #expect(sm.openSocketCount == 1)
    #expect(sm.state == .live)
    #expect(!windowEffects.contains(.closeSocket(sendLeaveQueue: false)))

    let rematchFoundEffects = sm.reduce(event: .matchFound)
    #expect(sm.desired == .match)
    #expect(sm.openSocketCount == 1)
    #expect(!rematchFoundEffects.contains(.openSocket))

    // 2. rematchUnavailable closes socket immediately
    _ = sm.reduce(event: .matchFinishedWithRematchWindow)
    let unavailableEffects = sm.reduce(event: .rematchUnavailable)
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .idle)
    #expect(unavailableEffects.contains(.closeSocket(sendLeaveQueue: false)))

    // 3. userLeft in rematchWindow emits atomic sendDeclineAndCloseSocket(nonBlocking: false)
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)
    _ = sm.reduce(event: .matchFinishedWithRematchWindow)
    let leaveEffects = sm.reduce(event: .userLeft)
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .idle)
    let leaveIdleIdx = leaveEffects.firstIndex(of: .emitLinkState(.idle))
    let leaveDeclineIdx = leaveEffects.firstIndex(
      of: .sendDeclineAndCloseSocket(nonBlocking: false))
    #expect(leaveIdleIdx != nil && leaveDeclineIdx != nil)
    if let i = leaveIdleIdx, let d = leaveDeclineIdx {
      #expect(i < d)
    }

    // 4. appBackgrounded in rematchWindow does NOT suspend; emits .idle BEFORE non-blocking decline+close
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)
    _ = sm.reduce(event: .matchFinishedWithRematchWindow)
    let bgEffects = sm.reduce(event: .appBackgrounded)
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .idle)
    let bgIdleIdx = bgEffects.firstIndex(of: .emitLinkState(.idle))
    let bgDeclineIdx = bgEffects.firstIndex(of: .sendDeclineAndCloseSocket(nonBlocking: true))
    #expect(bgIdleIdx != nil && bgDeclineIdx != nil)
    if let i = bgIdleIdx, let d = bgDeclineIdx {
      #expect(i < d)
    }

    // 5. networkDrop or 4001/4002 in rematchWindow does NOT retry-loop
    _ = sm.reduce(event: .requestMatch)
    _ = sm.reduce(event: .sessionConfirmed)
    _ = sm.reduce(event: .matchFinishedWithRematchWindow)
    let dropEffects = sm.reduce(event: .networkDrop(now: .seconds(5), jitterUnit: 0.5))
    #expect(sm.desired == .none)
    #expect(sm.openSocketCount == 0)
    #expect(sm.state == .idle)
    #expect(!dropEffects.contains(.openSocket))

    // 6. matchFinishedWithRematchWindow when desired != .match closes cleanly instead of entering window
    var idleSM = ReconnectStateMachine()
    _ = idleSM.reduce(event: .requestQueue)
    _ = idleSM.reduce(event: .sessionConfirmed)
    let unexpectedWindow = idleSM.reduce(event: .matchFinishedWithRematchWindow)
    #expect(idleSM.desired == .none)
    #expect(idleSM.openSocketCount == 0)
    #expect(unexpectedWindow.contains(.closeSocket(sendLeaveQueue: false)))
  }

  @Test("Idle zero-socket invariant holds across 600 randomized event sequences")
  func randomizedZeroSocketInvariant() {
    var rng = SeededTestRNG(seed: 0x5EED_65_01)

    for _ in 0..<600 {
      var sm = ReconnectStateMachine()
      var nowMs: Int64 = 0
      var observedOpenSockets = 0

      for _ in 0..<40 {
        nowMs += Int64(rng.next() % 5_000)
        let now = Duration.milliseconds(nowMs)
        let jitter = Double(rng.next() % 1_000) / 1_000.0
        let event = randomEvent(using: &rng, now: now, jitter: jitter)

        // Transport-level drops/closes tear down the existing socket BEFORE effects execute.
        switch event {
        case .closed, .networkDrop:
          observedOpenSockets = 0
        default:
          break
        }

        let effects = sm.reduce(event: event)
        for effect in effects {
          switch effect {
          case .openSocket:
            observedOpenSockets += 1
          case .closeSocket, .sendDeclineAndCloseSocket:
            observedOpenSockets = max(0, observedOpenSockets - 1)
          default:
            break
          }
        }

        // Core invariants after EVERY single event:
        #expect(sm.openSocketCount <= 1)
        #expect(sm.openSocketCount >= 0)
        #expect(observedOpenSockets <= 1)
        #expect(observedOpenSockets == sm.openSocketCount)
        if sm.desired == .none {
          #expect(sm.openSocketCount == 0)
          #expect(observedOpenSockets == 0)
        }
      }
    }
  }

  private func randomEvent(
    using rng: inout SeededTestRNG,
    now: Duration,
    jitter: Double
  ) -> ReconnectEvent {
    switch rng.next() % 23 {
    case 0: return .requestQueue
    case 1: return .requestMatch
    case 2: return .transportConnected
    case 3: return .sessionConfirmed
    case 4: return .helloReceived(hasActiveMatch: true)
    case 5: return .helloReceived(hasActiveMatch: false)
    case 6: return .matchFound
    case 7: return .queueLeft(requested: true)
    case 8: return .queueLeft(requested: false)
    case 9: return .matchFinished
    case 10: return .matchFinishedWithRematchWindow
    case 11: return .rematchUnavailable
    case 12: return .closed(code: 4001, now: now, jitterUnit: jitter)
    case 13: return .closed(code: 4002, now: now, jitterUnit: jitter)
    case 14: return .closed(code: 4003, now: now, jitterUnit: jitter)
    case 15: return .closed(code: 4004, now: now, jitterUnit: jitter)
    case 16: return .closed(code: 4005, now: now, jitterUnit: jitter)
    case 17: return .networkDrop(now: now, jitterUnit: jitter)
    case 18: return .backoffElapsed
    case 19: return .reconnectBudgetElapsed
    case 20: return .appBackgrounded
    case 21: return .accountCheckFailed(now: now, jitterUnit: jitter)
    default:
      switch rng.next() % 8 {
      case 0: return .appForegrounded
      case 1: return .accountChecked(activeMatchId: UUID())
      case 2: return .accountChecked(activeMatchId: nil)
      case 3: return .accountUnauthorized
      case 4: return .resultFetchFailed
      case 5: return .serverNotInMatch
      case 6: return .tokenStorageFailed
      default: return .userLeft
      }
    }
  }
}

private struct SeededTestRNG: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state
  }
}
