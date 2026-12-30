import Foundation
import GameWire
import Logging

/// Orchestrates queue eviction, active-match forfeit, atomic account scrub/deletion,
/// socket teardown, and single-row inline Apple token revocation in strict order.
public struct AccountDeletionService<C: Clock>: Sendable where C.Duration == Duration {
  private let store: any MatchStore
  private let matchmaker: MatchmakerActor<C>
  private let registry: RoomRegistry<C>
  private let rematchCoordinator: RematchCoordinatorActor<C>?
  private let connections: ConnectionTracker
  private let revocationOutbox: AppleRevocationOutbox<C>?
  private let logger: Logger
  private let onLeagueDataChanged: (@Sendable () async -> Void)?

  init(
    store: any MatchStore,
    matchmaker: MatchmakerActor<C>,
    registry: RoomRegistry<C>,
    rematchCoordinator: RematchCoordinatorActor<C>? = nil,
    connections: ConnectionTracker,
    revocationOutbox: AppleRevocationOutbox<C>?,
    logger: Logger,
    onLeagueDataChanged: (@Sendable () async -> Void)? = nil
  ) {
    self.store = store
    self.matchmaker = matchmaker
    self.registry = registry
    self.rematchCoordinator = rematchCoordinator
    self.connections = connections
    self.revocationOutbox = revocationOutbox
    self.logger = logger
    self.onLeagueDataChanged = onLeagueDataChanged
  }

  @discardableResult
  public func deleteAccount(
    userId: UUID, enqueueRevocation: Bool, retryOnActiveMatch: Bool = false
  ) async throws -> UserDeletionOutcome {
    let maxAttempts = retryOnActiveMatch ? 2 : 1
    var lastResult: UserDeletionOutcome = .notFound

    for deletionAttempt in 0..<maxAttempts {
      // 1. Evict user from rematch window and matchmaking queue, waiting for in-flight pairings.
      await rematchCoordinator?.cancelUser(userId, reason: .opponentLeft)
      await matchmaker.evictUser(userId, waitForInFlightPairing: true)

      // 2. If user has an active match, load/takeover the room and execute the quit-forfeit path
      //    so the opponent receives matchFinished and Postgres commits the finished match.
      //    Retry once if a local room was fenced out mid-drain before the forfeit committed.
      for attempt in 0..<2 {
        guard let matchId = try await store.findActiveMatch(for: userId) else { break }
        do {
          let room = try await registry.roomForReconnect(matchId: matchId)
          if let seat = room.seats.seat(of: userId) {
            await room.forfeitQuitAndWait(seat: seat)
          }
        } catch MatchStoreError.matchNotInProgress, MatchStoreError.matchVoided {
          // The match already ended between lookup and takeover; proceed to the atomic transaction.
          break
        } catch RoomRegistryError.draining {
          throw RoomRegistryError.draining
        } catch {
          logger.warning(
            "Could not forfeit active match \(matchId) on attempt \(attempt + 1): \(String(reflecting: type(of: error)))"
          )
        }
      }

      // 3. Run the atomic deletion and scrub transaction.
      do {
        lastResult = try await store.deleteAccount(
          userId: userId, enqueueRevocation: enqueueRevocation)
        break
      } catch MatchStoreError.activeMatchInProgress where deletionAttempt + 1 < maxAttempts {
        continue
      }
    }

    if case .deleted = lastResult {
      await onLeagueDataChanged?()
    }

    // 4. Close any live WebSocket for this user with 4004 (unauthorized).
    await connections.closeUser(userId, code: .unauthorized)

    // 5. Attempt inline Apple /auth/revoke once for ONLY the newly enqueued row.
    if enqueueRevocation, case .deleted(let revocationId) = lastResult, let revocationId {
      await revocationOutbox?.processRevocation(id: revocationId)
    }

    return lastResult
  }
}
