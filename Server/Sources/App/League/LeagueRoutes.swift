import Foundation
import GameWire
import Vapor

enum LeagueRoutes {
  static func register<C: Clock>(
    on app: Application,
    sessions: BearerSessionAuthenticator,
    cache: LeagueCache<C>
  ) where C.Duration == Duration {
    let protected = app.grouped("v1").grouped(
      AccountSuspendedErrorMiddleware(), sessions, AuthenticatedUserGuardMiddleware())

    protected.get("leaderboard") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      do {
        let board = try await cache.leaderboard(for: user.userId)
        return try AuthRoutes.wireResponse(.ok, board)
      } catch LeagueReportError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.get("hall-of-fame") { _ async throws -> Response in
      let hall = try await cache.hallOfFame(seasonId: nil)
      return try AuthRoutes.wireResponse(.ok, hall)
    }

    protected.get("seasons", ":seasonId", "hall-of-fame") { request async throws -> Response in
      guard let seasonId = request.parameters.get("seasonId"),
        SeasonIdValidator.isValid(seasonId)
      else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      }
      do {
        let hall = try await cache.hallOfFame(seasonId: seasonId)
        return try AuthRoutes.wireResponse(.ok, hall)
      } catch LeagueReportError.invalidSeasonId {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      } catch LeagueReportError.seasonNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .seasonNotFound, message: "Season not found.")
      }
    }

    protected.get("reports", "meta") { request async throws -> Response in
      let seasonId = request.query[String.self, at: "season"]
      if let seasonId, !SeasonIdValidator.isValid(seasonId) {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      }
      do {
        let reports = try await cache.metaReports(seasonId: seasonId)
        return try AuthRoutes.wireResponse(.ok, reports)
      } catch LeagueReportError.invalidSeasonId {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      }
    }
  }
}
