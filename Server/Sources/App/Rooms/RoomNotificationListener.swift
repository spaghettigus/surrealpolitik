import Foundation
import Logging
import PostgresNIO
import Synchronization

/// A takeover notice, sent as `matchId|epoch|owner`.
struct RoomNotice: Equatable {
  let matchId: UUID
  let epoch: Int
  let owner: UUID

  init?(payload: String) {
    let parts = payload.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    guard parts.count == 3, let matchId = UUID(uuidString: parts[0]), let epoch = Int(parts[1]),
      let owner = UUID(uuidString: parts[2])
    else { return nil }
    self.matchId = matchId
    self.epoch = epoch
    self.owner = owner
  }
}

/// Waits 1, 2, 4, 8 and then 15 seconds between attempts, so an outage does not fill the log.
struct ListenerBackoff {
  private var seconds = 1

  mutating func next() -> Duration {
    defer { seconds = min(seconds * 2, 15) }
    return .seconds(seconds)
  }

  mutating func reset() {
    seconds = 1
  }
}

/// Hears takeovers by other servers on its own connection, outside the Fluent pool.
///
/// Notices sent while the connection is down are lost, so each new subscription first compares every
/// local room with Postgres. Until then the epoch fence still refuses a superseded room's writes.
public actor RoomNotificationListener<C: Clock> where C.Duration == Duration {
  private let configuration: PostgresConnection.Configuration
  private let registry: RoomRegistry<C>
  private let clock: C
  private let logger: Logger
  private var loop: Task<Void, Never>?
  private let listening = Atomic(false)

  /// Whether Postgres has confirmed the subscription and the connection still holds.
  public nonisolated var isListening: Bool { listening.load(ordering: .acquiring) }

  public init(
    configuration: PostgresConnection.Configuration, registry: RoomRegistry<C>, clock: C,
    logger: Logger
  ) {
    self.configuration = configuration
    self.registry = registry
    self.clock = clock
    self.logger = logger
  }

  public func start() {
    guard loop == nil else { return }
    loop = Task {
      var backoff = ListenerBackoff()
      while !Task.isCancelled {
        do {
          try await listen()
        } catch {
          if Task.isCancelled { return }
          logger.error("Room listener lost its connection: \(String(reflecting: error))")
        }
        // Still set if this attempt got as far as subscribing.
        if listening.exchange(false, ordering: .acquiringAndReleasing) { backoff.reset() }
        do { try await clock.sleep(for: backoff.next()) } catch { return }
      }
    }
  }

  public func stop() async {
    loop?.cancel()
    await loop?.value
    loop = nil
    listening.store(false, ordering: .releasing)
  }

  private nonisolated func listen() async throws {
    let connection = try await PostgresConnection.connect(
      configuration: configuration, id: 1, logger: logger)
    do {
      try await connection.listen(on: PostgresMatchStore.notificationChannel) { notifications in
        listening.store(true, ordering: .releasing)
        await registry.reconcile()
        for try await notification in notifications {
          guard let notice = RoomNotice(payload: notification.payload) else {
            logger.error("Ignored a malformed room notice: \(notification.payload)")
            continue
          }
          await registry.handleRoomNotification(
            matchId: notice.matchId, epoch: notice.epoch, ownerInstance: notice.owner)
        }
      }
    } catch {
      try await connection.close()
      throw error
    }
    try await connection.close()
  }
}
