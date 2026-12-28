import Foundation
import GameWire
import Logging

/// Orchestrates queue eviction, active-match forfeit, atomic account scrub/deletion,
/// socket teardown, and inline Apple token revocation in strict order.
public struct AccountDeletionService<C: Clock>: Sendable where C.Duration == Duration {
  private let store: any MatchStore
  private let matchmaker: MatchmakerActor<C>
  private let registry: RoomRegistry<C>
  private let connections: ConnectionTracker
  private let revocationOutbox: AppleRevocationOutbox<C>?
  private let logger: Logger

  init(
    store: any MatchStore,
    matchmaker: MatchmakerActor<C>,
    registry: RoomRegistry<C>,
    connections: ConnectionTracker,
    revocationOutbox: AppleRevocationOutbox<C>?,
    logger: Logger
  ) {
    self.store = store
    self.matchmaker = matchmaker
    self.registry = registry
    self.connections = connections
    self.revocationOutbox = revocationOutbox
    self.logger = logger
  }

  @discardableResult
  public func deleteAccount(
    userId: UUID, enqueueRevocation: Bool
  ) async throws -> AccountDeletionResult {
    // 1. Evict user from matchmaking queue so they cannot be paired mid-deletion.
    await matchmaker.evictUser(userId)

    // 2. If user has an active match, load/takeover the room and execute the quit-forfeit path
    //    so the opponent receives matchFinished and Postgres commits the finished match.
    if let matchId = try await store.findActiveMatch(for: userId) {
      do {
        let room = try await registry.roomForReconnect(matchId: matchId)
        if let seat = room.seats.seat(of: userId) {
          await room.forfeitQuitAndWait(seat: seat)
        }
      } catch MatchStoreError.matchNotInProgress, MatchStoreError.matchVoided {
        // The match already ended between lookup and takeover; proceed to the atomic transaction.
      } catch {
        logger.warning(
          "Could not forfeit active match \(matchId) before deleting user \(userId): \(String(reflecting: error))"
        )
      }
    }

    // 3. Run the atomic deletion and scrub transaction.
    let result = try await store.deleteAccount(
      userId: userId, enqueueRevocation: enqueueRevocation)

    // 4. Close any live WebSocket for this user with 4004 (unauthorized).
    await connections.closeUser(userId, code: .unauthorized)

    // 5. Attempt inline Apple /auth/revoke once when a revocation row was enqueued.
    if enqueueRevocation, case .deleted(let revocationEnqueued) = result, revocationEnqueued {
      await revocationOutbox?.processDueRevocations()
    }

    return result
  }
}
