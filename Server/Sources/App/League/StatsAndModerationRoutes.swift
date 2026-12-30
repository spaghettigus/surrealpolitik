import Foundation
import GameWire
import Vapor

enum StatsAndModerationRoutes {
  static func register(
    on app: Application,
    sessions: BearerSessionAuthenticator,
    store: any MatchStore
  ) {
    let protected = app.grouped("v1").grouped(sessions, AuthenticatedUserGuardMiddleware())

    protected.get("stats", "me") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      do {
        let stats = try await store.loadYourStats(userId: user.userId)
        return try AuthRoutes.wireResponse(.ok, stats)
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.get("players", ":userId", "profile") { request async throws -> Response in
      let viewer = try request.auth.require(AuthenticatedUser.self)
      guard let rawId = request.parameters.get("userId"), let targetId = UUID(uuidString: rawId)
      else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Invalid player ID.")
      }
      guard
        let profile = try await store.loadPlayerProfile(
          targetUserId: targetId, viewerUserId: viewer.userId)
      else {
        return try AuthRoutes.errorResponse(
          .notFound, code: .playerNotFound, message: "Player not found.")
      }
      return try AuthRoutes.wireResponse(.ok, profile)
    }

    protected.post("moderation", "report") { request async throws -> Response in
      let reporter = try request.auth.require(AuthenticatedUser.self)
      let body: ReportPlayerRequest
      do {
        body = try AuthRoutes.decodeWireBody(ReportPlayerRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Malformed report payload.")
      }
      if case .unknown = body.reason {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Unsupported report reason.")
      }

      do {
        let reportId = try await store.submitPlayerReport(
          reporterId: reporter.userId,
          reportedId: body.reportedUserId,
          reason: body.reason,
          details: body.details)
        return try AuthRoutes.wireResponse(
          .ok, ReportPlayerResponse(reportId: reportId, status: "submitted"))
      } catch MatchStoreError.cannotReportSelf {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .cannotReportSelf, message: "You cannot report yourself.")
      } catch MatchStoreError.playerNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .playerNotFound, message: "Player not found.")
      } catch MatchStoreError.reportAlreadySubmitted {
        return try AuthRoutes.errorResponse(
          .conflict, code: .reportAlreadySubmitted,
          message: "You have already submitted this report.")
      }
    }

    protected.post("moderation", "blocks") { request async throws -> Response in
      let blocker = try request.auth.require(AuthenticatedUser.self)
      let body: BlockPlayerRequest
      do {
        body = try AuthRoutes.decodeWireBody(BlockPlayerRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Malformed block payload.")
      }

      do {
        try await store.blockPlayer(blockerId: blocker.userId, blockedId: body.blockedUserId)
        return Response(status: .noContent)
      } catch MatchStoreError.cannotReportSelf {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .cannotReportSelf, message: "You cannot block yourself.")
      } catch MatchStoreError.playerNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .playerNotFound, message: "Player not found.")
      }
    }

    protected.delete("moderation", "blocks", ":userId") { request async throws -> Response in
      let blocker = try request.auth.require(AuthenticatedUser.self)
      guard let rawId = request.parameters.get("userId"), let blockedId = UUID(uuidString: rawId)
      else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Invalid player ID.")
      }
      try await store.unblockPlayer(blockerId: blocker.userId, blockedId: blockedId)
      return Response(status: .noContent)
    }

    protected.get("moderation", "blocks") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let response = try await store.loadBlockedPlayers(userId: user.userId)
      return try AuthRoutes.wireResponse(.ok, response)
    }
  }
}
