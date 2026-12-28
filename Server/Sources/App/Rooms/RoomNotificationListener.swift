import Foundation
import Logging
import PostgresNIO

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
      while !Task.isCancelled {
        do {
          try await listen()
        } catch {
          if Task.isCancelled { return }
          logger.error("Room listener lost its connection: \(String(reflecting: error))")
        }
        do { try await clock.sleep(for: .seconds(1)) } catch { return }
      }
    }
  }

  public func stop() async {
    loop?.cancel()
    await loop?.value
    loop = nil
  }

  private nonisolated func listen() async throws {
    let connection = try await PostgresConnection.connect(
      configuration: configuration, id: 1, logger: logger)
    do {
      try await connection.listen(on: PostgresMatchStore.notificationChannel) { notifications in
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
