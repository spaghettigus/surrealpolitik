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
}

enum PassRoutes {
  static func register(
    on app: Application,
    sessions: BearerSessionAuthenticator,
    store: any MatchStore,
    config: PassFeatureConfig
  ) {
    let protected = app.grouped("v1").grouped(sessions, AuthenticatedUserGuardMiddleware())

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
          completedAt: record.completedAt
        )
      }
    )
  }
}
