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

/// Everything that arrives on the room channel.
enum ServerNotification: Equatable {
  case roomTakeover(RoomNotice)
  /// A server booted and claimed this generation, sent as `deploy|generation`.
  case deployGeneration(Int64)

  init?(payload: String) {
    let parts = payload.split(separator: "|", omittingEmptySubsequences: false)
    if parts.count == 2, parts[0] == "deploy" {
      guard let generation = Int64(parts[1]) else { return nil }
      self = .deployGeneration(generation)
    } else {
      guard let notice = RoomNotice(payload: payload) else { return nil }
      self = .roomTakeover(notice)
    }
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

/// Hears takeovers and deploys by other servers on its own connection, outside the Fluent pool.
///
/// Notices sent while the connection is down are lost, so each new subscription first compares every
/// local room with Postgres and then calls `onReconnect`. Until then the epoch fence still refuses a
/// superseded room's writes.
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

  /// `onDeployGeneration` hears every deploy announcement. `onReconnect` runs after each
  /// subscription, the first included. Neither may await `stop`, which waits for them to return.
  public func start(
    onDeployGeneration: (@Sendable (Int64) async -> Void)? = nil,
    onReconnect: (@Sendable () async -> Void)? = nil
  ) {
    guard loop == nil else { return }
    loop = Task {
      var backoff = ListenerBackoff()
      while !Task.isCancelled {
        do {
          try await listen(onDeployGeneration: onDeployGeneration, onReconnect: onReconnect)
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

  private nonisolated func listen(
    onDeployGeneration: (@Sendable (Int64) async -> Void)?,
    onReconnect: (@Sendable () async -> Void)?
  ) async throws {
    let connection = try await PostgresConnection.connect(
      configuration: configuration, id: 1, logger: logger)
    do {
      try await connection.listen(on: PostgresMatchStore.notificationChannel) { notifications in
        listening.store(true, ordering: .releasing)
        await registry.reconcile()
        await onReconnect?()
        for try await notification in notifications {
          switch ServerNotification(payload: notification.payload) {
          case .roomTakeover(let notice):
            await registry.handleRoomNotification(
              matchId: notice.matchId, epoch: notice.epoch, ownerInstance: notice.owner)
          case .deployGeneration(let generation):
            await onDeployGeneration?(generation)
          case nil:
            logger.error("Ignored a malformed room notice: \(notification.payload)")
          }
        }
      }
    } catch {
      try await connection.close()
      throw error
    }
    try await connection.close()
  }
}
