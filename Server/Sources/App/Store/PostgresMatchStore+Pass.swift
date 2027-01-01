import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import SQLKit

extension PostgresMatchStore {
  // MARK: - Content Pass Library

  public func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
    let db = try sql()
    return try await loadUserPassLibrary(userId: userId, on: db)
  }

  func loadUserPassLibrary(userId: UUID, on sql: any SQLDatabase) async throws
    -> UserPassLibrary
  {
    let exists =
      try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId)").first() != nil
    guard exists else { throw MatchStoreError.accountNotFound }

    let activeRow = try await sql.raw(
      "SELECT active_season_id FROM user_active_pass WHERE user_id = \(bind: userId)"
    ).first()
    let selectedActive = try activeRow?.decode(column: "active_season_id", as: String.self)

    let passRows = try await sql.raw(
      """
      SELECT
        up.season_id,
        CASE
          WHEN \(bind: allowSandboxReceipts) = true THEN up.owns_pass
          ELSE up.owns_pass AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          )
        END AS owns_pass,
        CASE
          WHEN \(bind: allowSandboxReceipts) = true THEN up.owns_completion
          ELSE up.owns_pass AND up.owns_completion AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'pass'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          ) AND (
            NOT EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'completion'
                AND pt.status = 'active'
            )
            OR EXISTS (
              SELECT 1 FROM purchase_transactions pt
              WHERE pt.user_id = up.user_id
                AND pt.season_id = up.season_id
                AND pt.purchase_kind = 'completion'
                AND pt.status = 'active'
                AND pt.environment = 'Production'
            )
          )
        END AS owns_completion,
        up.earned_points,
        up.purchased_at,
        up.completed_at
      FROM user_passes up
      WHERE up.user_id = \(bind: userId)
      ORDER BY up.season_id ASC
      """
    ).all()

    struct RawPassRow {
      let ownsPass: Bool
      let ownsCompletion: Bool
      let earnedPoints: Int
      let purchasedAt: Date?
      let completedAt: Date?
    }
    var passMap: [String: RawPassRow] = [:]
    for row in passRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      passMap[sid] = RawPassRow(
        ownsPass: try row.decode(column: "owns_pass", as: Bool.self),
        ownsCompletion: try row.decode(column: "owns_completion", as: Bool.self),
        earnedPoints: try row.decode(column: "earned_points", as: Int.self),
        purchasedAt: try row.decode(column: "purchased_at", as: Date?.self),
        completedAt: try row.decode(column: "completed_at", as: Date?.self)
      )
    }

    let claimRows = try await sql.raw(
      """
      SELECT season_id, track, level, claimed_via_pass
      FROM pass_claimed_rewards
      WHERE user_id = \(bind: userId)
      """
    ).all()
    var freeClaims: [String: Set<Int>] = [:]
    var paidClaims: [String: Set<Int>] = [:]
    for row in claimRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      let track = try row.decode(column: "track", as: String.self)
      let level = try row.decode(column: "level", as: Int.self)
      let claimedViaPass = try row.decode(column: "claimed_via_pass", as: Bool.self)
      let ownsSeasonPass = passMap[sid]?.ownsPass ?? false
      if track == PassTrackKind.free.rawValue {
        // Free rewards claimed in-season (`claimed_via_pass == false`) persist forever; Free
        // rewards reopened post-season via a Paid Pass require live `owns_pass == true` so
        // refunding the Pass revokes them cleanly (and refund reversal restores them!).
        if !claimedViaPass || ownsSeasonPass {
          freeClaims[sid, default: []].insert(level)
        }
      } else if track == PassTrackKind.paid.rawValue {
        paidClaims[sid, default: []].insert(level)
      }
    }

    let dailyClaimedToday =
      try await sql.raw(
        """
        SELECT 1
        FROM pass_daily_bonus_dates
        WHERE user_id = \(bind: userId)
          AND bonus_date = (now() AT TIME ZONE 'UTC')::date
        LIMIT 1
        """
      ).first() != nil

    let offerRows = try await sql.raw(
      """
      SELECT
        season_id,
        CASE
          WHEN offer_state = 'special_reoffer'
            AND (now() < special_starts_at OR now() >= special_ends_at)
          THEN 'vault_closed'
          ELSE offer_state
        END AS effective_state,
        CASE
          WHEN offer_state = 'special_reoffer'
            AND now() >= special_starts_at AND now() < special_ends_at
          THEN special_ends_at
          ELSE NULL
        END AS effective_ends_at
      FROM pass_season_offers
      """
    ).all()
    var offerStates: [String: (PassSeasonOfferState, Date?)] = [:]
    for row in offerRows {
      let sid = try row.decode(column: "season_id", as: String.self)
      let rawState = try row.decode(column: "effective_state", as: String.self)
      let endsAt = try row.decode(column: "effective_ends_at", as: Date?.self)
      offerStates[sid] = (PassSeasonOfferState(rawValue: rawState) ?? .active, endsAt)
    }

    let masteryRows = try await sql.raw(
      """
      SELECT item_key, debates_count
      FROM user_item_mastery
      WHERE user_id = \(bind: userId)
      """
    ).all()
    var mastery: [String: Int] = [:]
    for row in masteryRows {
      let key = try row.decode(column: "item_key", as: String.self)
      let count = try row.decode(column: "debates_count", as: Int.self)
      if count > 0 {
        mastery[key] = count
      }
    }

    let allSeasonIds = Set(passMap.keys)
      .union(freeClaims.keys)
      .union(paidClaims.keys)
      .union(offerStates.keys)
      .sorted()

    let records: [UserPassRecord] = allSeasonIds.map { sid in
      let raw = passMap[sid]
      let offer = offerStates[sid] ?? (.active, nil)
      return UserPassRecord(
        seasonId: sid,
        ownsPass: raw?.ownsPass ?? false,
        ownsCompletion: raw?.ownsCompletion ?? false,
        earnedPoints: raw?.earnedPoints ?? 0,
        purchasedAt: raw?.purchasedAt,
        completedAt: raw?.completedAt,
        claimedFreeLevels: freeClaims[sid] ?? [],
        claimedPaidLevels: paidClaims[sid] ?? [],
        offerState: offer.0,
        specialOfferEndsAt: offer.1,
        dailyBonusClaimedToday: dailyClaimedToday
      )
    }
    return UserPassLibrary(
      selectedActivePassId: selectedActive, passes: records, itemMastery: mastery)
  }

  public func claimPassRewards(
    userId: UUID,
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws -> UserPassLibrary {
    guard let season = PassCatalog.season(id: seasonId) else {
      throw MatchStoreError.invalidPassSeason
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      let currentLib = try await loadUserPassLibrary(userId: userId, on: sql)
      let entitlement =
        currentLib.entitlementsBySeason[seasonId] ?? PassEntitlement(seasonId: seasonId)

      if claimAll {
        let claimable = PassProgressEngine.claimableRewards(for: entitlement, in: season)
        for pair in claimable {
          let viaPass = pair.track == .paid || entitlement.offerState != .active
          try await sql.raw(
            """
            INSERT INTO pass_claimed_rewards (user_id, season_id, track, level, claimed_via_pass, claimed_at)
            VALUES (\(bind: userId), \(bind: seasonId), \(bind: pair.track.rawValue), \(bind: Int16(pair.level)), \(bind: viaPass), now())
            ON CONFLICT (user_id, season_id, track, level) DO UPDATE
              SET claimed_via_pass = (pass_claimed_rewards.claimed_via_pass AND EXCLUDED.claimed_via_pass)
            """
          ).run()
        }
        return try await loadUserPassLibrary(userId: userId, on: sql)
      }

      guard let track, let level, level >= 1, level <= season.maxLevel else {
        throw MatchStoreError.passClaimNotEligible
      }
      if track == .paid && !entitlement.ownsPass {
        throw MatchStoreError.passNotOwned
      }
      // Idempotent retry when this exact (track, level) is already claimed & still owned.
      if (track == .free && entitlement.claimedFreeLevels.contains(level))
        || (track == .paid && entitlement.ownsPass && entitlement.claimedPaidLevels.contains(level))
        || (entitlement.ownsPass && entitlement.ownsCompletion)
      {
        return currentLib
      }
      guard
        PassProgressEngine.canClaim(
          track: track, level: level, entitlement: entitlement, in: season)
      else {
        throw MatchStoreError.passClaimNotEligible
      }

      let viaPass = track == .paid || entitlement.offerState != .active
      try await sql.raw(
        """
        INSERT INTO pass_claimed_rewards (user_id, season_id, track, level, claimed_via_pass, claimed_at)
        VALUES (\(bind: userId), \(bind: seasonId), \(bind: track.rawValue), \(bind: Int16(level)), \(bind: viaPass), now())
        ON CONFLICT (user_id, season_id, track, level) DO UPDATE
          SET claimed_via_pass = (pass_claimed_rewards.claimed_via_pass AND EXCLUDED.claimed_via_pass)
        """
      ).run()

      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  public func setPassSeasonOffer(
    seasonId: String,
    offerState: PassSeasonOfferState,
    specialStartsAt: Date?,
    specialEndsAt: Date?
  ) async throws {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    if offerState == .specialReoffer {
      guard let start = specialStartsAt, let end = specialEndsAt, end > start else {
        throw MatchStoreError.invalidPassSeason
      }
    }
    try await sql().raw(
      """
      INSERT INTO pass_season_offers (season_id, offer_state, special_starts_at, special_ends_at, updated_at)
      VALUES (\(bind: seasonId), \(bind: offerState.rawValue), \(bind: specialStartsAt), \(bind: specialEndsAt), now())
      ON CONFLICT (season_id) DO UPDATE
      SET offer_state = EXCLUDED.offer_state,
          special_starts_at = EXCLUDED.special_starts_at,
          special_ends_at = EXCLUDED.special_ends_at,
          updated_at = now()
      """
    ).run()
  }

  public func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR SHARE").first()
        != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      if seasonId != PassCatalog.activeSeasonId {
        let ownsPass = try await hasEffectivePassOwnership(
          userId: userId, seasonId: seasonId, on: sql)
        if !ownsPass {
          if PassCatalog.season(id: seasonId) != nil {
            throw MatchStoreError.passNotOwned
          }
          throw MatchStoreError.invalidPassSeason
        }
      }

      try await sql.raw(
        """
        INSERT INTO user_active_pass (user_id, active_season_id, updated_at)
        VALUES (\(bind: userId), \(bind: seasonId), now())
        ON CONFLICT (user_id) DO UPDATE
        SET active_season_id = EXCLUDED.active_season_id,
            updated_at = now()
        """
      ).run()

      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  public func grantPassEntitlement(
    userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    guard !ownsCompletion || ownsPass else {
      throw MatchStoreError.passNotOwned
    }
    return try await transaction { sql in
      let exists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard exists else { throw MatchStoreError.accountNotFound }

      let seasonDef = PassCatalog.season(id: seasonId)
      if ownsPass {
        let existingPass = try await sql.raw(
          """
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass' AND status = 'active'
          LIMIT 1
          """
        ).first()
        if existingPass == nil {
          let grantId = "grant:\(UUID().uuidString.lowercased()):pass"
          let productId = seasonDef?.passProductId ?? "grant.pass.\(seasonId)"
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: grantId), \(bind: grantId), \(bind: userId), \(bind: productId),
              \(bind: seasonId), 'pass', 'Production', 'active', \(bind: userId),
              now(), NULL, now(), now()
            )
            """
          ).run()
        }
      }
      if ownsCompletion {
        let existingComp = try await sql.raw(
          """
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
            AND purchase_kind = 'completion' AND status = 'active'
          LIMIT 1
          """
        ).first()
        if existingComp == nil {
          let grantId = "grant:\(UUID().uuidString.lowercased()):completion"
          let productId = seasonDef?.completionProductId ?? "grant.completion.\(seasonId)"
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: grantId), \(bind: grantId), \(bind: userId), \(bind: productId),
              \(bind: seasonId), 'completion', 'Production', 'active', \(bind: userId),
              now(), NULL, now(), now()
            )
            """
          ).run()
        }
      }

      try await recomputeUserPassFromTransactions(userId: userId, seasonId: seasonId, on: sql)
      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  private struct CanonicalLockOwnerChangedRetry: Error {}

  public func recordVerifiedPurchase(
    userId: UUID,
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UserPassLibrary {
    guard seasonId.count >= 3, seasonId.count <= 32 else {
      throw MatchStoreError.invalidPassSeason
    }
    // Commit revocation BEFORE throwing so a revoked receipt sent during Restore/Verify is persisted.
    if let revokedAt = transaction.revocationDate {
      _ = try await applyPurchaseRevocation(
        transaction: transaction,
        seasonId: seasonId,
        kind: kind,
        revokedAt: revokedAt
      )
      throw MatchStoreError.purchaseRevoked
    }
    return try await transactionWithResult { sql in
      // Canonical lock order: users -> purchase_transactions -> user_passes
      let userExists =
        try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: userId) FOR NO KEY UPDATE")
        .first() != nil
      guard userExists else { throw MatchStoreError.accountNotFound }

      // Enforce appAccountToken binding when the originating account still exists (prevents
      // wrong-account claim on shared devices while still allowing restore after account deletion).
      if let token = transaction.appAccountToken, token != userId {
        let tokenOwnerExists =
          try await sql.raw("SELECT 1 FROM users WHERE id = \(bind: token)").first() != nil
        if tokenOwnerExists {
          throw MatchStoreError.purchaseBoundToAnotherAccount
        }
      }
      // Never write back a deleted account's UUID when rebinding on restore.
      let safeAccountToken: UUID? = (transaction.appAccountToken == userId) ? userId : nil

      // Atomic insert-if-absent followed by FOR UPDATE closes the concurrent first-claim race.
      // If a later check throws (e.g. passNotOwned), Postgres rolls back the entire transaction.
      try await sql.raw(
        """
        INSERT INTO purchase_transactions (
          original_transaction_id, transaction_id, user_id, product_id, season_id,
          purchase_kind, environment, status, app_account_token, purchased_at,
          revoked_at, signed_at, updated_at
        )
        VALUES (
          \(bind: transaction.originalTransactionId), \(bind: transaction.transactionId),
          \(bind: userId), \(bind: transaction.productId), \(bind: seasonId),
          \(bind: kind.rawValue), \(bind: transaction.environment.rawValue),
          'active', \(bind: safeAccountToken), \(bind: transaction.purchaseDate),
          NULL, \(bind: transaction.signedDate), now()
        )
        ON CONFLICT (original_transaction_id) DO NOTHING
        """
      ).run()

      let lockedRow = try await one(
        sql.raw(
          """
          SELECT user_id, status, signed_at
          FROM purchase_transactions
          WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
          FOR UPDATE
          """
        ))

      let existingOwner = try lockedRow.decode(column: "user_id", as: UUID?.self)
      let existingStatus = try lockedRow.decode(column: "status", as: String.self)
      let existingSignedAt = try lockedRow.decode(column: "signed_at", as: Date.self)

      if let existingOwner, existingOwner != userId {
        throw MatchStoreError.purchaseBoundToAnotherAccount
      }
      if existingStatus == "revoked" && transaction.signedDate <= existingSignedAt {
        throw MatchStoreError.purchaseRevoked
      }

      if kind == .completion {
        let ownsPass = try await hasEffectivePassOwnership(
          userId: userId, seasonId: seasonId, forUpdate: true, on: sql)
        guard ownsPass else {
          throw MatchStoreError.passNotOwned
        }
      }

      try await sql.raw(
        """
        UPDATE purchase_transactions
        SET transaction_id = CASE
              WHEN \(bind: transaction.signedDate) >= signed_at THEN \(bind: transaction.transactionId)
              ELSE transaction_id
            END,
            user_id = \(bind: userId),
            status = 'active',
            app_account_token = COALESCE(\(bind: safeAccountToken), app_account_token),
            revoked_at = NULL,
            signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
            updated_at = now()
        WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
          AND (user_id IS NULL OR user_id = \(bind: userId))
        """
      ).run()

      try await recomputeUserPassFromTransactions(userId: userId, seasonId: seasonId, on: sql)
      return try await loadUserPassLibrary(userId: userId, on: sql)
    }
  }

  @discardableResult
  public func applyPurchaseRevocation(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind,
    revokedAt: Date
  ) async throws -> UUID? {
    for _ in 0..<4 {
      do {
        return try await transactionWithResult { sql in
          // Peek user_id so we lock `users` BEFORE `purchase_transactions` (canonical lock order).
          let peek = try await sql.raw(
            """
            SELECT user_id
            FROM purchase_transactions
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).first()
          let peekUserId = try peek?.decode(column: "user_id", as: UUID?.self)
          if let peekUserId {
            _ = try await sql.raw(
              "SELECT 1 FROM users WHERE id = \(bind: peekUserId) FOR NO KEY UPDATE"
            ).first()
          }

          // Persist unknown transactions as revoked (`user_id = NULL`) so pre-refund receipts
          // submitted later can never grant entitlements.
          try await sql.raw(
            """
            INSERT INTO purchase_transactions (
              original_transaction_id, transaction_id, user_id, product_id, season_id,
              purchase_kind, environment, status, app_account_token, purchased_at,
              revoked_at, signed_at, updated_at
            )
            VALUES (
              \(bind: transaction.originalTransactionId), \(bind: transaction.transactionId),
              NULL, \(bind: transaction.productId), \(bind: seasonId),
              \(bind: kind.rawValue), \(bind: transaction.environment.rawValue),
              'revoked', NULL, \(bind: transaction.purchaseDate),
              \(bind: revokedAt), \(bind: transaction.signedDate), now()
            )
            ON CONFLICT (original_transaction_id) DO NOTHING
            """
          ).run()

          let locked = try await one(
            sql.raw(
              """
              SELECT user_id, season_id, signed_at
              FROM purchase_transactions
              WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
              FOR UPDATE
              """
            ))

          let ownerId = try locked.decode(column: "user_id", as: UUID?.self)
          let storedSeasonId = try locked.decode(column: "season_id", as: String.self)
          let existingSignedAt = try locked.decode(column: "signed_at", as: Date.self)

          // If ownership changed between peek and lock, abort & retry with the real owner locked first.
          if let ownerId, ownerId != peekUserId {
            throw CanonicalLockOwnerChangedRetry()
          }

          // Ignore stale out-of-order notifications older than recorded state.
          guard transaction.signedDate >= existingSignedAt else {
            return ownerId
          }

          try await sql.raw(
            """
            UPDATE purchase_transactions
            SET transaction_id = \(bind: transaction.transactionId),
                status = 'revoked',
                revoked_at = \(bind: revokedAt),
                signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
                updated_at = now()
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).run()

          if let ownerId {
            try await recomputeUserPassFromTransactions(
              userId: ownerId, seasonId: storedSeasonId, on: sql)
          }
          return ownerId
        }
      } catch is CanonicalLockOwnerChangedRetry {
        continue
      }
    }
    throw CanonicalLockOwnerChangedRetry()
  }

  @discardableResult
  public func applyPurchaseReversal(
    transaction: VerifiedAppStoreTransaction,
    seasonId: String,
    kind: PurchaseKind
  ) async throws -> UUID? {
    for _ in 0..<4 {
      do {
        return try await transactionWithResult { sql in
          let peek = try await sql.raw(
            """
            SELECT user_id
            FROM purchase_transactions
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).first()
          guard let peek else { return nil }
          let peekUserId = try peek.decode(column: "user_id", as: UUID?.self)
          if let peekUserId {
            _ = try await sql.raw(
              "SELECT 1 FROM users WHERE id = \(bind: peekUserId) FOR NO KEY UPDATE"
            ).first()
          }

          guard
            let locked = try await sql.raw(
              """
              SELECT user_id, season_id, signed_at
              FROM purchase_transactions
              WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
              FOR UPDATE
              """
            ).first()
          else {
            return nil
          }

          let ownerId = try locked.decode(column: "user_id", as: UUID?.self)
          let storedSeasonId = try locked.decode(column: "season_id", as: String.self)
          let existingSignedAt = try locked.decode(column: "signed_at", as: Date.self)

          if let ownerId, ownerId != peekUserId {
            throw CanonicalLockOwnerChangedRetry()
          }

          // Only apply REFUND_REVERSED when signed at or after the recorded state.
          guard transaction.signedDate >= existingSignedAt else {
            return ownerId
          }

          try await sql.raw(
            """
            UPDATE purchase_transactions
            SET transaction_id = \(bind: transaction.transactionId),
                status = 'active',
                revoked_at = NULL,
                signed_at = GREATEST(signed_at, \(bind: transaction.signedDate)),
                updated_at = now()
            WHERE original_transaction_id = \(bind: transaction.originalTransactionId)
            """
          ).run()

          if let ownerId {
            try await recomputeUserPassFromTransactions(
              userId: ownerId, seasonId: storedSeasonId, on: sql)
          }
          return ownerId
        }
      } catch is CanonicalLockOwnerChangedRetry {
        continue
      }
    }
    throw CanonicalLockOwnerChangedRetry()
  }

  private func transactionWithResult<T: Sendable>(
    _ body: @escaping @Sendable (any SQLDatabase) async throws -> T
  ) async throws -> T {
    try await transaction(body)
  }

  /// Checks whether a user effectively owns the given season's Pass, enforcing `allowSandboxReceipts`
  /// so disabling Sandbox IAP post-review prevents Sandbox-only `purchase_transactions` rows from
  /// granting 2x Pass EXP, switching to vault seasons, or unlocking Pass Completion.
  func hasEffectivePassOwnership(
    userId: UUID,
    seasonId: String,
    forUpdate: Bool = false,
    on sql: any SQLDatabase
  ) async throws -> Bool {
    let row: (any SQLRow)?
    if forUpdate {
      row = try await sql.raw(
        """
        SELECT owns_pass FROM user_passes
        WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
        FOR UPDATE
        """
      ).first()
    } else {
      row = try await sql.raw(
        """
        SELECT owns_pass FROM user_passes
        WHERE user_id = \(bind: userId) AND season_id = \(bind: seasonId)
        """
      ).first()
    }
    guard try row?.decode(column: "owns_pass", as: Bool.self) == true else {
      return false
    }
    if allowSandboxReceipts {
      return true
    }
    let txRow = try await sql.raw(
      """
      SELECT
        EXISTS (
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId)
            AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass'
            AND status = 'active'
        ) AS has_any_active,
        EXISTS (
          SELECT 1 FROM purchase_transactions
          WHERE user_id = \(bind: userId)
            AND season_id = \(bind: seasonId)
            AND purchase_kind = 'pass'
            AND status = 'active'
            AND environment = 'Production'
        ) AS has_prod_active
      """
    ).first()
    let hasAnyActive = try txRow?.decode(column: "has_any_active", as: Bool.self) ?? false
    let hasProdActive = try txRow?.decode(column: "has_prod_active", as: Bool.self) ?? false
    return !hasAnyActive || hasProdActive
  }

  /// Recomputes `user_passes` flags purely from active `purchase_transactions` while preserving
  /// `earned_points` intact (revoking a $9.99 Completion drops the player cleanly back to their
  /// earned level without losing earned points!).
  private func recomputeUserPassFromTransactions(
    userId: UUID, seasonId: String, on sql: any SQLDatabase
  ) async throws {
    let summary = try await one(
      sql.raw(
        """
        SELECT
          COALESCE(BOOL_OR(purchase_kind = 'pass' AND status = 'active'), false) AS has_pass,
          COALESCE(BOOL_OR(purchase_kind = 'completion' AND status = 'active'), false) AS has_completion,
          MIN(purchased_at) FILTER (WHERE purchase_kind = 'pass' AND status = 'active') AS pass_purchased_at,
          MIN(purchased_at) FILTER (WHERE purchase_kind = 'completion' AND status = 'active') AS completion_purchased_at
        FROM purchase_transactions
        WHERE user_id = \(bind: userId)
          AND season_id = \(bind: seasonId)
          AND (\(bind: allowSandboxReceipts) = true OR environment = 'Production')
        """))

    let hasPass = try summary.decode(column: "has_pass", as: Bool.self)
    let rawCompletion = try summary.decode(column: "has_completion", as: Bool.self)
    let hasCompletion = hasPass && rawCompletion
    let passPurchasedAt = try summary.decode(column: "pass_purchased_at", as: Date?.self)
    let completionPurchasedAt = try summary.decode(
      column: "completion_purchased_at", as: Date?.self)

    try await sql.raw(
      """
      INSERT INTO user_passes (
        user_id, season_id, owns_pass, owns_completion, earned_points,
        purchased_at, completed_at, updated_at
      )
      VALUES (
        \(bind: userId), \(bind: seasonId), \(bind: hasPass), \(bind: hasCompletion), 0,
        \(bind: hasPass ? passPurchasedAt : nil),
        \(bind: hasCompletion ? completionPurchasedAt : nil),
        now()
      )
      ON CONFLICT (user_id, season_id) DO UPDATE
      SET owns_pass = EXCLUDED.owns_pass,
          owns_completion = EXCLUDED.owns_completion,
          purchased_at = CASE
            WHEN EXCLUDED.owns_pass THEN COALESCE(user_passes.purchased_at, EXCLUDED.purchased_at, now())
            ELSE NULL
          END,
          completed_at = CASE
            WHEN EXCLUDED.owns_completion THEN COALESCE(user_passes.completed_at, EXCLUDED.completed_at, now())
            ELSE NULL
          END,
          updated_at = now()
      """
    ).run()
  }

}
