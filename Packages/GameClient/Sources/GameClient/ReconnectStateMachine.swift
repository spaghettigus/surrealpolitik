import Foundation
internal import GameWire

public enum DesiredConnection: Equatable, Hashable, Sendable {
  case none
  case queue
  case match
  case rematchWindow
}

public enum ReconnectState: Equatable, Hashable, Sendable {
  case idle
  case connecting(attempt: Int)
  case live
  case waiting(until: Duration, attempt: Int)
  case suspended
  case stopped(ClientStopReason)

  public var linkState: ClientLinkState {
    switch self {
    case .idle: .idle
    case .connecting(let attempt): attempt <= 1 ? .connecting : .reconnecting
    case .live: .live
    case .waiting: .reconnecting
    case .suspended: .suspended
    case .stopped(let reason): .stopped(reason: reason)
    }
  }
}

public enum ReconnectEvent: Equatable, Hashable, Sendable {
  case requestQueue
  case requestMatch
  case transportConnected
  case sessionConfirmed
  case helloReceived(hasActiveMatch: Bool)
  case matchFound
  case queueLeft(requested: Bool)
  case matchFinished
  case matchFinishedWithRematchWindow
  case rematchUnavailable
  case closed(code: UInt16?, now: Duration, jitterUnit: Double = 1.0)
  case networkDrop(now: Duration, jitterUnit: Double = 1.0)
  case backoffElapsed
  case reconnectBudgetElapsed
  case appBackgrounded
  case appForegrounded
  case accountChecked(activeMatchId: UUID?)
  case accountCheckFailed(now: Duration, jitterUnit: Double = 1.0)
  case accountUnauthorized
  case resultFetchFailed
  case serverNotInMatch
  case tokenStorageFailed
  case userLeft
}

public enum ReconnectEffect: Equatable, Hashable, Sendable {
  case openSocket
  case closeSocket(sendLeaveQueue: Bool)
  case scheduleReconnect(delay: Duration)
  case cancelReconnectTimer
  case startBudgetTimer(duration: Duration)
  case cancelBudgetTimer
  case sendJoinQueue
  case sendDeclineAndCloseSocket(nonBlocking: Bool)
  case fetchAccount
  case wipeToken
  case emitLinkState(ClientLinkState)
}

/// Pure synchronous state machine governing WebSocket lifecycle, close-code handling,
/// backoff with full jitter, background suspension, and the idle zero-socket invariant.
public struct ReconnectStateMachine: Equatable, Sendable {
  public static let maxImmediateRoomMoves: Int = 3
  public static let baseBackoffSeconds: Double = 0.5
  public static let maxBackoffSeconds: Double = 8.0
  public static let matchReconnectBudget: Duration = .seconds(60)

  public private(set) var state: ReconnectState = .idle
  public private(set) var desired: DesiredConnection = .none
  public private(set) var openSocketCount: Int = 0
  public private(set) var consecutiveRoomMoves: Int = 0
  public private(set) var backoffAttempt: Int = 0
  public private(set) var hasDoneImmediateDropRetry: Bool = false
  public private(set) var disconnectedSince: Duration?

  public init() {}

  public mutating func reduce(event: ReconnectEvent) -> [ReconnectEffect] {
    var effects: [ReconnectEffect] = []

    switch event {
    case .requestQueue:
      desired = .queue
      resetRetryCounters(into: &effects)
      switch state {
      case .live:
        effects.append(.sendJoinQueue)
      case .connecting:
        break
      case .idle, .waiting, .suspended, .stopped:
        if case .waiting = state {
          effects.append(.cancelReconnectTimer)
        }
        openSocketIfNeeded(attempt: 1, linkState: .connecting, into: &effects)
      }

    case .requestMatch:
      desired = .match
      resetRetryCounters(into: &effects)
      switch state {
      case .live, .connecting:
        break
      case .idle, .waiting, .suspended, .stopped:
        if case .waiting = state {
          effects.append(.cancelReconnectTimer)
        }
        openSocketIfNeeded(attempt: 1, linkState: .connecting, into: &effects)
      }

    case .transportConnected:
      guard desired != .none else {
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
        break
      }
      // Do NOT reset retry/4001 counters or emit .live here: a transport return can still fail
      // before upgrade or receive hello + 4001. Only send joinQueue when queued.
      if desired == .queue {
        effects.append(.sendJoinQueue)
      }

    case .sessionConfirmed:
      guard desired != .none else {
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
        break
      }
      resetRetryCounters(into: &effects)
      transition(to: .live, into: &effects)

    case .helloReceived(let hasActiveMatch):
      if desired == .match && !hasActiveMatch {
        desired = .none
        resetRetryCounters(into: &effects)
        effects.append(.cancelReconnectTimer)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
        effects.append(.fetchAccount)
      }

    case .matchFound:
      if desired == .queue || desired == .rematchWindow {
        desired = .match
      }

    case .queueLeft(let requested):
      if requested && desired == .queue {
        desired = .none
        resetRetryCounters(into: &effects)
        effects.append(.cancelReconnectTimer)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
      }

    case .matchFinished:
      desired = .none
      resetRetryCounters(into: &effects)
      effects.append(.cancelReconnectTimer)
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
      transition(to: .idle, into: &effects)

    case .matchFinishedWithRematchWindow:
      guard desired == .match else {
        desired = .none
        resetRetryCounters(into: &effects)
        effects.append(.cancelReconnectTimer)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
        break
      }
      desired = .rematchWindow
      resetRetryCounters(into: &effects)
      effects.append(.cancelReconnectTimer)

    case .rematchUnavailable:
      if desired == .rematchWindow {
        desired = .none
        resetRetryCounters(into: &effects)
        effects.append(.cancelReconnectTimer)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
      }

    case .closed(let code, let now, let jitterUnit):
      openSocketCount = 0
      // Ignore stale non-terminal disconnects while suspended in the background.
      if state == .suspended, !Self.isTerminalCloseCode(code) {
        break
      }
      handleDisconnect(closeCode: code, now: now, jitterUnit: jitterUnit, into: &effects)

    case .networkDrop(let now, let jitterUnit):
      openSocketCount = 0
      // Ignore stale transport drops while suspended in the background.
      if state == .suspended {
        break
      }
      handleDisconnect(closeCode: nil, now: now, jitterUnit: jitterUnit, into: &effects)

    case .backoffElapsed:
      guard case .waiting(_, let attempt) = state else { break }
      guard desired != .none else {
        transition(to: .idle, into: &effects)
        break
      }
      openSocketIfNeeded(attempt: attempt, linkState: .reconnecting, into: &effects)

    case .reconnectBudgetElapsed:
      guard desired == .match, disconnectedSince != nil else { break }
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
      stop(reason: .reconnectBudgetExhausted, wipeToken: false, into: &effects)

    case .appBackgrounded:
      effects.append(.cancelReconnectTimer)
      switch desired {
      case .queue:
        desired = .none
        resetRetryCounters(into: &effects)
        closeSocketIfOpen(sendLeaveQueue: true, into: &effects)
        transition(to: .idle, into: &effects)
      case .match:
        resetRetryCounters(into: &effects)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .suspended, into: &effects)
      case .rematchWindow:
        desired = .none
        resetRetryCounters(into: &effects)
        transition(to: .idle, into: &effects)
        if openSocketCount > 0 {
          openSocketCount = 0
          effects.append(.sendDeclineAndCloseSocket(nonBlocking: true))
        }
      case .none:
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        if case .waiting = state {
          transition(to: .idle, into: &effects)
        }
      }

    case .appForegrounded:
      effects.append(.fetchAccount)

    case .accountChecked(let activeMatchId):
      if activeMatchId != nil {
        desired = .match
        resetRetryCounters(into: &effects)
        switch state {
        case .live, .connecting:
          break
        case .idle, .waiting, .suspended, .stopped:
          if case .waiting = state {
            effects.append(.cancelReconnectTimer)
          }
          openSocketIfNeeded(attempt: 1, linkState: .connecting, into: &effects)
        }
      } else if state == .suspended {
        desired = .none
        resetRetryCounters(into: &effects)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
      }

    case .accountCheckFailed(let now, let jitterUnit):
      guard state == .suspended, desired == .match else { break }
      if checkMatchBudgetExceeded(now: now, into: &effects) { break }
      scheduleBackoff(now: now, jitterUnit: jitterUnit, into: &effects)

    case .accountUnauthorized:
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
      stop(reason: .unauthorized, wipeToken: false, into: &effects)

    case .resultFetchFailed:
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
      stop(reason: .resultFetchFailed, wipeToken: false, into: &effects)

    case .serverNotInMatch:
      if desired == .match, case .connecting = state {
        desired = .none
        resetRetryCounters(into: &effects)
        effects.append(.cancelReconnectTimer)
        closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
        transition(to: .idle, into: &effects)
        effects.append(.fetchAccount)
      }

    case .tokenStorageFailed:
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
      stop(reason: .tokenStorageFailed, wipeToken: false, into: &effects)

    case .userLeft:
      let shouldLeaveQueue = desired == .queue
      let shouldDeclineRematch = desired == .rematchWindow
      desired = .none
      resetRetryCounters(into: &effects)
      effects.append(.cancelReconnectTimer)
      if shouldDeclineRematch {
        transition(to: .idle, into: &effects)
        if openSocketCount > 0 {
          openSocketCount = 0
          effects.append(.sendDeclineAndCloseSocket(nonBlocking: false))
        }
      } else {
        closeSocketIfOpen(sendLeaveQueue: shouldLeaveQueue, into: &effects)
        transition(to: .idle, into: &effects)
      }
    }

    // Enforce the idle zero-socket invariant defensively.
    if desired == .none && openSocketCount > 0 {
      closeSocketIfOpen(sendLeaveQueue: false, into: &effects)
    }

    return effects
  }

  // MARK: - Private Helpers

  private mutating func handleDisconnect(
    closeCode: UInt16?,
    now: Duration,
    jitterUnit: Double,
    into effects: inout [ReconnectEffect]
  ) {
    // Terminal server close codes take precedence regardless of desired state.
    if let closeCode, let wireCode = WireCloseCode(rawValue: closeCode) {
      switch wireCode {
      case .sessionReplaced:
        stop(reason: .sessionReplaced, wipeToken: false, into: &effects)
        return
      case .unauthorized:
        stop(reason: .unauthorized, wipeToken: true, into: &effects)
        return
      case .protocolError:
        stop(reason: .protocolError, wipeToken: false, into: &effects)
        return
      case .roomMoved:
        guard desired != .none, desired != .rematchWindow else {
          desired = .none
          resetRetryCounters(into: &effects)
          effects.append(.cancelReconnectTimer)
          transition(to: .idle, into: &effects)
          return
        }
        if checkMatchBudgetExceeded(now: now, into: &effects) { return }
        consecutiveRoomMoves += 1
        if consecutiveRoomMoves <= Self.maxImmediateRoomMoves {
          openSocketIfNeeded(
            attempt: consecutiveRoomMoves + 1,
            linkState: .reconnecting,
            into: &effects
          )
        } else {
          scheduleBackoff(now: now, jitterUnit: jitterUnit, into: &effects)
        }
        return
      case .serverDraining:
        guard desired != .none, desired != .rematchWindow else {
          desired = .none
          resetRetryCounters(into: &effects)
          effects.append(.cancelReconnectTimer)
          transition(to: .idle, into: &effects)
          return
        }
        consecutiveRoomMoves = 0
        if checkMatchBudgetExceeded(now: now, into: &effects) { return }
        scheduleBackoff(now: now, jitterUnit: jitterUnit, into: &effects)
        return
      }
    }

    // Network drop, abnormal close, pong timeout, or unmapped close code.
    guard desired != .none, desired != .rematchWindow else {
      desired = .none
      resetRetryCounters(into: &effects)
      effects.append(.cancelReconnectTimer)
      transition(to: .idle, into: &effects)
      return
    }
    consecutiveRoomMoves = 0
    if checkMatchBudgetExceeded(now: now, into: &effects) { return }

    if !hasDoneImmediateDropRetry {
      hasDoneImmediateDropRetry = true
      openSocketIfNeeded(attempt: 2, linkState: .reconnecting, into: &effects)
    } else {
      scheduleBackoff(now: now, jitterUnit: jitterUnit, into: &effects)
    }
  }

  private mutating func checkMatchBudgetExceeded(
    now: Duration,
    into effects: inout [ReconnectEffect]
  ) -> Bool {
    if disconnectedSince == nil {
      disconnectedSince = now
      if desired == .match {
        effects.append(.startBudgetTimer(duration: Self.matchReconnectBudget))
      }
    }
    guard desired == .match, let start = disconnectedSince else {
      return false
    }
    if now - start > Self.matchReconnectBudget {
      stop(reason: .reconnectBudgetExhausted, wipeToken: false, into: &effects)
      return true
    }
    return false
  }

  private mutating func scheduleBackoff(
    now: Duration,
    jitterUnit: Double,
    into effects: inout [ReconnectEffect]
  ) {
    backoffAttempt += 1
    let delay = Self.fullJitterDelay(attempt: backoffAttempt, jitterUnit: jitterUnit)
    state = .waiting(until: now + delay, attempt: backoffAttempt + 1)
    effects.append(.scheduleReconnect(delay: delay))
    effects.append(.emitLinkState(.reconnecting))
  }

  public static func fullJitterDelay(attempt: Int, jitterUnit: Double) -> Duration {
    let clampedAttempt = max(1, attempt)
    let exponent = min(clampedAttempt - 1, 10)
    let rawCap = baseBackoffSeconds * Double(1 << exponent)
    let cap = min(maxBackoffSeconds, rawCap)
    let clampedUnit = min(1.0, max(0.0, jitterUnit))
    let seconds = cap * clampedUnit
    let milliseconds = Int64((seconds * 1_000.0).rounded())
    return .milliseconds(milliseconds)
  }

  private mutating func stop(
    reason: ClientStopReason,
    wipeToken: Bool,
    into effects: inout [ReconnectEffect]
  ) {
    desired = .none
    resetRetryCounters(into: &effects)
    openSocketCount = 0
    effects.append(.cancelReconnectTimer)
    if wipeToken {
      effects.append(.wipeToken)
    }
    state = .stopped(reason)
    effects.append(.emitLinkState(.stopped(reason: reason)))
  }

  private mutating func openSocketIfNeeded(
    attempt: Int,
    linkState: ClientLinkState,
    into effects: inout [ReconnectEffect]
  ) {
    state = .connecting(attempt: attempt)
    effects.append(.emitLinkState(linkState))
    if openSocketCount == 0 {
      openSocketCount = 1
      effects.append(.openSocket)
    }
  }

  private mutating func closeSocketIfOpen(
    sendLeaveQueue: Bool,
    into effects: inout [ReconnectEffect]
  ) {
    if openSocketCount > 0 {
      openSocketCount = 0
      effects.append(.closeSocket(sendLeaveQueue: sendLeaveQueue))
    }
  }

  private mutating func transition(
    to next: ReconnectState,
    into effects: inout [ReconnectEffect]
  ) {
    if state != next {
      state = next
      effects.append(.emitLinkState(next.linkState))
    }
  }

  private mutating func resetRetryCounters(into effects: inout [ReconnectEffect]) {
    let hadBudget = disconnectedSince != nil
    consecutiveRoomMoves = 0
    backoffAttempt = 0
    hasDoneImmediateDropRetry = false
    disconnectedSince = nil
    if hadBudget {
      effects.append(.cancelBudgetTimer)
    }
  }

  private static func isTerminalCloseCode(_ code: UInt16?) -> Bool {
    guard let code, let wireCode = WireCloseCode(rawValue: code) else { return false }
    switch wireCode {
    case .sessionReplaced, .unauthorized, .protocolError:
      return true
    case .roomMoved, .serverDraining:
      return false
    }
  }
}
