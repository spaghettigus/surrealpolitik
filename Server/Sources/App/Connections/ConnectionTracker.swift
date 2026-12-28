import Foundation
import GameWire
import Synchronization

/// The live connection of every signed-in user, at most one each, and every connection's task, so
/// that shutdown can close and await them all.
final class ConnectionTracker: Sendable {
  private struct Entry {
    let connectionId: UUID
    let channel: any OutboundChannel
  }

  private struct State {
    var isClosed = false
    var live: [UUID: Entry] = [:]
    /// Keyed by connection: a replaced connection stays here until its handler has finished.
    var tasks: [UUID: Task<Void, Never>] = [:]
  }

  private let state = Mutex(State())

  /// Runs `body` as a tracked task, in place of the user's previous connection, which is closed
  /// before `body` starts. `false` once shutdown has begun.
  func start(
    userId: UUID, channel: any OutboundChannel, _ body: @escaping @Sendable () async -> Void
  ) -> Bool {
    let connectionId = channel.id
    return state.withLock { state in
      guard !state.isClosed else { return false }
      let previous = state.live.updateValue(
        Entry(connectionId: connectionId, channel: channel), forKey: userId)
      state.tasks[connectionId] = Task {
        await previous?.channel.close(code: .sessionReplaced)
        await body()
        self.remove(userId: userId, connectionId: connectionId)
      }
      return true
    }
  }

  /// Leaves a newer connection of the same user in place.
  func remove(userId: UUID, connectionId: UUID) {
    state.withLock { state in
      state.tasks[connectionId] = nil
      if state.live[userId]?.connectionId == connectionId { state.live[userId] = nil }
    }
  }

  func connectionId(of userId: UUID) -> UUID? {
    state.withLock { $0.live[userId]?.connectionId }
  }

  var liveCount: Int { state.withLock { $0.live.count } }

  /// For a user who signed out, was deleted or lost their session.
  func closeUser(_ userId: UUID, code: WireCloseCode) async {
    await state.withLock { $0.live[userId]?.channel }?.close(code: code)
  }

  // MARK: - Shutdown

  /// Refuses new connections from here on, and closes the live ones except those of `users`.
  func closeAll(code: WireCloseCode, except users: Set<UUID> = []) async {
    let channels = state.withLock { state in
      state.isClosed = true
      return state.live.filter { !users.contains($0.key) }.map(\.value.channel)
    }
    for channel in channels { await channel.close(code: code) }
  }

  func waitUntilFinished() async {
    for task in state.withLock({ Array($0.tasks.values) }) { await task.value }
  }
}
