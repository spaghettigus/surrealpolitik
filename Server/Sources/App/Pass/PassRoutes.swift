import Foundation
import GameCore
import GameWire
import Vapor

public struct PassFeatureConfig: Sendable {
  /// Server-side launch kill switch for StoreKit 2 purchases (default `false` for v1.0 until Election Day 1).
  public let purchasesEnabled: Bool

  public init(purchasesEnabled: Bool = false) {
    self.purchasesEnabled = purchasesEnabled
  }

  public static func fromEnvironment() -> PassFeatureConfig {
    let raw = Environment.get("SURREALPOLITIK_PURCHASES_ENABLED")?.trimmingCharacters(
      in: .whitespacesAndNewlines
    ).lowercased()
    let enabled = raw == "1" || raw == "true" || raw == "yes"
    return PassFeatureConfig(purchasesEnabled: enabled)
  }

  public static func allowSandboxFromEnvironment() -> Bool {
    if let rawSandbox = Environment.get("SURREALPOLITIK_ALLOW_SANDBOX_IAP")?.trimmingCharacters(
      in: .whitespacesAndNewlines
    ).lowercased() {
      return rawSandbox == "1" || rawSandbox == "true" || rawSandbox == "yes"
    }
    return true
  }

  /// Builds the production Apple JWS verifier from environment variables.
  /// - Fails closed in `--env production` when `purchasesEnabled == true` and root CAs are missing.
  /// - `SURREALPOLITIK_ALLOW_SANDBOX_IAP` defaults to `true` (required for Apple App Review, which
  ///   tests production builds against the Sandbox environment); set to `false` to block Sandbox
  ///   receipts when desired. Production logs a warning whenever a Sandbox transaction is granted.
  public static func makeAppStoreVerifier(
    for environment: Environment,
    purchasesEnabled: Bool
  ) throws -> any AppStoreJWSVerifying {
    let bundleId =
      Environment.get("SURREALPOLITIK_APPLE_BUNDLE_ID") ?? "com.surrealdente.surrealpolitik"
    let allowSandbox = allowSandboxFromEnvironment()

    if let rawPEMs = Environment.get("SURREALPOLITIK_APPLE_ROOT_CA_PEMS") {
      let pems = X5CAppStoreJWSVerifier.splitPEMCertificates(rawPEMs)
      guard !pems.isEmpty else {
        throw AppStoreVerificationError.verifierNotConfigured
      }
      return try X5CAppStoreJWSVerifier(
        rootCertificatePEMs: pems,
        expectedBundleId: bundleId,
        allowXcodeEnvironment: environment != .production,
        allowSandboxEnvironment: allowSandbox
      )
    }
    if environment == .production && purchasesEnabled {
      throw AppStoreVerificationError.verifierNotConfigured
    }
    return UnconfiguredAppStoreJWSVerifier()
  }
}

private struct AppStoreNotificationEnvelope: Decodable {
  let signedPayload: String
}

enum PassRoutes {
  static func register<C: Clock>(
    on app: Application,
    sessions: BearerSessionAuthenticator,
    store: any MatchStore,
    config: PassFeatureConfig,
    appStoreVerifier: any AppStoreJWSVerifying,
    webhookInvalidGuard: WebhookInvalidGuard<C>,
    ipConfig: ClientIPConfig = .fromEnvironment()
  ) where C.Duration == Duration {
    let protected = app.grouped("v1").grouped(
      AccountSuspendedErrorMiddleware(), sessions, AuthenticatedUserGuardMiddleware())

    protected.get("passes") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      do {
        let library = try await store.loadUserPassLibrary(userId: user.userId)
        return try AuthRoutes.wireResponse(
          .ok,
          Self.response(from: library, purchasesEnabled: config.purchasesEnabled)
        )
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.put("passes", "active") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: SetActivePassRequest
      do {
        body = try AuthRoutes.decodeWireBody(SetActivePassRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPassSeason, message: "Invalid pass selection payload.")
      }

      do {
        let library = try await store.setActivePass(userId: user.userId, seasonId: body.seasonId)
        return try AuthRoutes.wireResponse(
          .ok,
          Self.response(from: library, purchasesEnabled: config.purchasesEnabled)
        )
      } catch MatchStoreError.invalidPassSeason {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPassSeason, message: "Unknown Content Pass season.")
      } catch MatchStoreError.passNotOwned {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .passNotOwned,
          message: "You can only switch to a past Content Pass you own.")
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.on(.POST, "passes", ":seasonId", "claim", body: .collect(maxSize: "8kb")) {
      request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard let seasonId = request.parameters.get("seasonId"), !seasonId.isEmpty else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPassSeason, message: "Missing Content Pass season.")
      }
      let body: ClaimPassRewardsRequest
      do {
        body = try AuthRoutes.decodeWireBody(ClaimPassRewardsRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .passClaimNotEligible, message: "Invalid pass claim payload.")
      }

      do {
        let library = try await store.claimPassRewards(
          userId: user.userId,
          seasonId: seasonId,
          track: body.track,
          level: body.level,
          claimAll: body.claimAll
        )
        return try AuthRoutes.wireResponse(
          .ok,
          Self.response(from: library, purchasesEnabled: config.purchasesEnabled)
        )
      } catch MatchStoreError.invalidPassSeason {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPassSeason, message: "Unknown Content Pass season.")
      } catch MatchStoreError.passNotOwned {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .passNotOwned,
          message: "Own the Election Pass to claim Paid Track rewards.")
      } catch MatchStoreError.passClaimNotEligible {
        return try AuthRoutes.errorResponse(
          .conflict, code: .passClaimNotEligible,
          message: "This stage reward is not currently eligible to claim.")
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.on(.POST, "purchases", "verify", body: .collect(maxSize: "64kb")) {
      request async throws -> Response in
      guard config.purchasesEnabled else {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .purchasesDisabled,
          message: "Content Pass purchases are not enabled yet.")
      }
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: VerifyPurchaseRequest
      do {
        body = try AuthRoutes.decodeWireBody(VerifyPurchaseRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPurchaseReceipt,
          message: "Missing signed StoreKit transaction.")
      }

      let verified: VerifiedAppStoreTransaction
      do {
        verified = try await appStoreVerifier.verifyTransaction(
          signedTransactionInfo: body.signedTransactionInfo)
      } catch AppStoreVerificationError.verifierNotConfigured {
        request.logger.error("App Store JWS verifier is not configured; returning 503.")
        return try AuthRoutes.errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "App Store verification is temporarily unavailable.")
      } catch {
        request.logger.warning(
          "Rejected StoreKit JWS for \(user.userId): \(String(reflecting: error))")
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPurchaseReceipt,
          message: "Could not verify App Store transaction signature.")
      }

      guard let resolved = AppStoreProductCatalog.resolve(productId: verified.productId) else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidPurchaseReceipt,
          message: "Unrecognized App Store product identifier.")
      }

      if verified.environment == .sandbox && request.application.environment == .production {
        request.logger.warning(
          "Accepting Sandbox IAP receipt in production for user \(user.userId), product \(verified.productId), origTxn \(verified.originalTransactionId)"
        )
      }

      do {
        let library = try await store.recordVerifiedPurchase(
          userId: user.userId,
          transaction: verified,
          seasonId: resolved.seasonId,
          kind: resolved.kind
        )
        return try AuthRoutes.wireResponse(
          .ok,
          Self.response(from: library, purchasesEnabled: config.purchasesEnabled)
        )
      } catch MatchStoreError.passNotOwned {
        return try AuthRoutes.errorResponse(
          .conflict, code: .passNotOwned,
          message: "Purchase the Election Pass before unlocking Pass Completion.")
      } catch MatchStoreError.purchaseBoundToAnotherAccount {
        return try AuthRoutes.errorResponse(
          .conflict, code: .purchaseBoundToAnotherAccount,
          message: "This App Store purchase is already linked to another account.")
      } catch MatchStoreError.purchaseRevoked {
        return try AuthRoutes.errorResponse(
          .conflict, code: .purchaseRevoked,
          message: "This App Store purchase has been refunded or revoked.")
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    // Public App Store Server Notifications V2 webhook (REFUND / REVOKE / REFUND_REVERSED).
    // Check invalid-attempt-only per-IP ceiling BEFORE verification to stop forged x5c CPU floods
    // while genuine Apple webhook IPs (0 signature failures) are never starved.
    app.on(.POST, "v1", "apple", "appstore-notifications", body: .collect(maxSize: "64kb")) {
      request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request, ipConfig: ipConfig)
      if await webhookInvalidGuard.isRateLimited(key: clientKey) {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .internalError, message: "Too many invalid notification requests."
        )
      }

      let envelope: AppStoreNotificationEnvelope
      do {
        envelope = try AuthRoutes.decodeWireBody(AppStoreNotificationEnvelope.self, from: request)
      } catch {
        let allowed = await webhookInvalidGuard.recordFailure(key: clientKey)
        if !allowed {
          return try AuthRoutes.errorResponse(
            .tooManyRequests, code: .internalError,
            message: "Too many invalid notification requests.")
        }
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidToken, message: "Invalid notification payload.")
      }

      let notification: VerifiedAppStoreNotification
      do {
        notification = try await appStoreVerifier.verifyNotification(
          signedPayload: envelope.signedPayload)
      } catch AppStoreVerificationError.verifierNotConfigured {
        request.logger.error("App Store JWS verifier is not configured; returning 503.")
        return try AuthRoutes.errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "App Store verification is temporarily unavailable.")
      } catch {
        request.logger.warning(
          "Rejected App Store Server Notification V2: \(String(reflecting: error))")
        let allowed = await webhookInvalidGuard.recordFailure(key: clientKey)
        if !allowed {
          return try AuthRoutes.errorResponse(
            .tooManyRequests, code: .internalError,
            message: "Too many invalid notification requests.")
        }
        return try AuthRoutes.errorResponse(
          .unauthorized, code: .invalidToken, message: "Invalid App Store notification signature.")
      }

      let isRevocation =
        notification.notificationType == "REFUND" || notification.notificationType == "REVOKE"
      let isReversal = notification.notificationType == "REFUND_REVERSED"

      if isRevocation || isReversal, let signedTxn = notification.signedTransactionInfo {
        let verifiedTxn: VerifiedAppStoreTransaction
        do {
          verifiedTxn = try await appStoreVerifier.verifyTransaction(
            signedTransactionInfo: signedTxn)
        } catch AppStoreVerificationError.verifierNotConfigured {
          request.logger.error("App Store JWS verifier is not configured; returning 503.")
          return try AuthRoutes.errorResponse(
            .serviceUnavailable, code: .internalError,
            message: "App Store verification is temporarily unavailable.")
        } catch {
          request.logger.warning(
            "Rejected inner signedTransactionInfo in \(notification.notificationType): \(String(reflecting: error))"
          )
          return try AuthRoutes.errorResponse(
            .unauthorized, code: .invalidToken,
            message: "Invalid signed transaction inside App Store notification.")
        }

        guard let resolved = AppStoreProductCatalog.resolve(productId: verifiedTxn.productId) else {
          request.logger.info(
            "Ignoring \(notification.notificationType) for unrecognized product \(verifiedTxn.productId)"
          )
          return Response(status: .ok)
        }

        do {
          if isRevocation {
            let revokedAt = verifiedTxn.revocationDate ?? Date()
            _ = try await store.applyPurchaseRevocation(
              transaction: verifiedTxn,
              seasonId: resolved.seasonId,
              kind: resolved.kind,
              revokedAt: revokedAt
            )
          } else {
            _ = try await store.applyPurchaseReversal(
              transaction: verifiedTxn,
              seasonId: resolved.seasonId,
              kind: resolved.kind
            )
          }
        } catch {
          request.logger.error(
            "Store failure applying \(notification.notificationType) for \(verifiedTxn.originalTransactionId): \(String(reflecting: error))"
          )
          return try AuthRoutes.errorResponse(
            .serviceUnavailable, code: .internalError,
            message: "Temporary storage error processing App Store notification.")
        }
      }

      return Response(status: .ok)
    }
  }

  static func response(
    from library: UserPassLibrary,
    purchasesEnabled: Bool,
    activeSeasonId: String = PassCatalog.activeSeasonId
  ) -> PassStatusResponse {
    PassStatusResponse(
      activeSeasonId: activeSeasonId,
      selectedActivePassId: library.effectiveActivePassId(defaultSeasonId: activeSeasonId),
      purchasesEnabled: purchasesEnabled,
      entitlements: library.passes.map { record in
        WirePassEntitlement(
          seasonId: record.seasonId,
          ownsPass: record.ownsPass,
          ownsCompletion: record.ownsCompletion,
          earnedPoints: record.earnedPoints,
          purchasedAt: record.purchasedAt,
          completedAt: record.completedAt,
          claimedFreeLevels: Array(record.claimedFreeLevels).sorted(),
          claimedPaidLevels: Array(record.claimedPaidLevels).sorted(),
          offerState: record.offerState,
          specialOfferEndsAt: record.specialOfferEndsAt,
          dailyBonusClaimedToday: record.dailyBonusClaimedToday
        )
      },
      itemMastery: library.itemMastery
    )
  }
}
