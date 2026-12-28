import Foundation
import GameWire
import Synchronization

/// Every open connection's task, so shutdown can close and await them all.
final class ConnectionTracker: Sendable {
  private struct State {
    var isClosed = false
    var connections: [UUID: (channel: any OutboundChannel, task: Task<Void, Never>)] = [:]
  }

  private let state = Mutex(State())

  /// Runs `body` as a tracked task; `false` once shutdown has begun.
  func start(_ channel: any OutboundChannel, _ body: @escaping @Sendable () async -> Void) -> Bool {
    state.withLock { state in
      guard !state.isClosed else { return false }
      state.connections[channel.id] = (
        channel,
        Task {
          await body()
          self.state.withLock { $0.connections[channel.id] = nil }
        }
      )
      return true
    }
  }

  func closeAll(code: WireCloseCode) async {
    let connections = state.withLock { state in
      state.isClosed = true
      return Array(state.connections.values)
    }
    for connection in connections { await connection.channel.close(code: code) }
    for connection in connections { await connection.task.value }
  }
}
