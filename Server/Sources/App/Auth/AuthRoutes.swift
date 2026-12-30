import Foundation
import GameWire
import Vapor

enum AuthRoutes {
  private struct AppleNotificationEnvelope: Decodable {
    let payload: String
  }

  static func register<C: Clock>(
    on app: Application,
    runtime: ServerRuntime<C>,
    sessions: BearerSessionAuthenticator,
    appleSignIn: AppleSignInService<C>,
    accountDeletion: AccountDeletionService<C>,
    rateLimiter: AuthRateLimiter<C>,
    notificationRateLimiter: AuthRateLimiter<C>
  ) where C.Duration == Duration {
    let v1 = app.grouped("v1")

    // MARK: - Public Auth Routes

    v1.post("auth", "apple", "challenge") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request)
      guard await rateLimiter.allow(key: clientKey) else {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many sign-in attempts. Try again shortly.")
      }
      let challenge = try await appleSignIn.issueChallenge()
      return try wireResponse(.ok, challenge)
    }

    v1.post("auth", "apple") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request)
      guard await rateLimiter.allow(key: clientKey) else {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many sign-in attempts. Try again shortly.")
      }
      let body: AppleSignInRequest
      do {
        body = try decodeWireBody(AppleSignInRequest.self, from: request)
      } catch {
        return try errorResponse(
          .badRequest, code: .invalidToken, message: "Malformed sign-in payload.")
      }

      do {
        let session = try await appleSignIn.signIn(request: body)
        return try wireResponse(.ok, session)
      } catch AppleSignInError.expiredNonce {
        return try errorResponse(
          .unauthorized, code: .expiredNonce, message: "Sign-in challenge expired or already used.")
      } catch AppleSignInError.invalidToken, AppleSignInError.tokenExchangeFailed,
        AppleSignInError.missingRefreshToken
      {
        return try errorResponse(
          .unauthorized, code: .invalidToken, message: "Could not verify Apple credentials.")
      } catch AppleSignInError.jwksUnavailable, AppleSignInError.upstreamUnavailable {
        return try errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "Sign in with Apple is temporarily unavailable.")
      }
    }

    v1.post("apple", "notifications") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request)
      guard await notificationRateLimiter.allow(key: clientKey) else {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many notification requests.")
      }
      let envelope: AppleNotificationEnvelope
      do {
        envelope = try decodeWireBody(AppleNotificationEnvelope.self, from: request)
      } catch {
        return try errorResponse(
          .unauthorized, code: .invalidToken, message: "Malformed Apple notification payload.")
      }

      let verified: VerifiedAppleServerNotification
      do {
        verified = try await appleSignIn.verifyServerNotification(envelope.payload)
      } catch AppleSignInError.jwksUnavailable {
        return try errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "Apple key verification is temporarily unavailable.")
      } catch {
        return try errorResponse(
          .unauthorized, code: .invalidToken, message: "Invalid Apple notification signature.")
      }

      let event = verified.event
      guard let userId = try await runtime.store.findUserId(byAppleSub: event.sub) else {
        return Response(status: .ok)
      }

      switch event.type {
      case "consent-revoked":
        let cutoff = event.eventDate ?? verified.issuedAt
        let revokedCount = try await runtime.store.revokeAllSessions(
          for: userId, createdBefore: cutoff)
        if revokedCount > 0 {
          await runtime.connections.closeUser(userId, code: .unauthorized)
        }
      case "account-deleted":
        // Revoke sessions and close any live socket first so the user cannot re-join the queue
        // while eviction, forfeit, and deletion execute.
        _ = try await runtime.store.revokeAllSessions(for: userId, createdBefore: nil)
        await runtime.connections.closeUser(userId, code: .unauthorized)
        do {
          _ = try await accountDeletion.deleteAccount(
            userId: userId, enqueueRevocation: false, retryOnActiveMatch: true)
        } catch MatchStoreError.activeMatchInProgress {
          // Return 503 so Apple retries the S2S notification instead of dropping it on 4xx.
          return try errorResponse(
            .serviceUnavailable, code: .activeMatchInProgress,
            message: "Account deletion could not complete right now; retry shortly.")
        } catch RoomRegistryError.draining {
          return try errorResponse(
            .serviceUnavailable, code: .internalError,
            message: "Server is restarting; retry shortly.")
        }
      default:
        break
      }

      return Response(status: .ok)
    }

    // MARK: - Authenticated Auth & Account Routes

    let protected = v1.grouped(sessions, AuthenticatedUserGuardMiddleware())

    protected.post("auth", "signout") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      if let token = request.headers.bearerAuthorization?.token {
        try await runtime.store.revokeSession(bearerToken: token)
      }
      await runtime.connections.closeUser(user.userId, code: .unauthorized)
      return Response(status: .noContent)
    }

    protected.get("account") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard let profile = try await runtime.store.loadAccountProfile(userId: user.userId) else {
        return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
      }
      return try wireResponse(.ok, profile)
    }

    protected.put("account", "username") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: UpdateUsernameRequest
      do {
        body = try decodeWireBody(UpdateUsernameRequest.self, from: request)
      } catch {
        return try errorResponse(
          .badRequest, code: .invalidUsername, message: "Invalid username payload.")
      }

      do {
        try UsernamePolicy.validate(body.username)
      } catch UsernameValidationError.reserved {
        return try errorResponse(
          .badRequest, code: .reservedUsername, message: "That stage name is reserved.")
      } catch UsernameValidationError.profane {
        return try errorResponse(
          .badRequest, code: .inappropriateUsername, message: "That stage name is not allowed.")
      } catch UsernameValidationError.tooManyConsecutiveDigits {
        return try errorResponse(
          .badRequest, code: .invalidUsername,
          message: "Stage names cannot contain 7 or more digits in a row.")
      } catch {
        return try errorResponse(
          .badRequest, code: .invalidUsername,
          message: "Choose a stage name with 3-16 letters, numbers, or underscores.")
      }

      do {
        let profile = try await runtime.store.updateUsername(
          userId: user.userId, username: body.username)
        await runtime.onLeagueDataChanged?()
        return try wireResponse(.ok, profile)
      } catch MatchStoreError.usernameTaken {
        return try errorResponse(
          .conflict, code: .usernameTaken, message: "That stage name is already taken.")
      } catch MatchStoreError.usernameCooldown(let retryAfter) {
        return try errorResponse(
          .tooManyRequests, code: .usernameCooldown, retryAfter: retryAfter,
          message: "You can change your stage name once every 30 days.")
      } catch MatchStoreError.accountNotFound {
        return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.put("account", "consent") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: UpdateConsentRequest
      do {
        body = try decodeWireBody(UpdateConsentRequest.self, from: request)
      } catch {
        return try errorResponse(
          .badRequest, code: .invalidConsentVersion, message: "Invalid consent payload.")
      }

      do {
        let profile = try await runtime.store.updateConsent(
          userId: user.userId, version: body.version)
        return try wireResponse(.ok, profile)
      } catch MatchStoreError.invalidConsentVersion {
        return try errorResponse(
          .badRequest, code: .invalidConsentVersion, message: "Unsupported consent version.")
      } catch MatchStoreError.accountNotFound {
        return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.delete("account", "consent") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      do {
        let profile = try await runtime.store.withdrawConsent(userId: user.userId)
        await runtime.rematchCoordinator.cancelUser(user.userId, reason: .opponentLeft)
        await runtime.matchmaker.evictUser(user.userId)
        await runtime.onLeagueDataChanged?()
        return try wireResponse(.ok, profile)
      } catch MatchStoreError.accountNotFound {
        return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    protected.delete("account") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      do {
        let result = try await accountDeletion.deleteAccount(
          userId: user.userId, enqueueRevocation: true)
        switch result {
        case .deleted:
          return Response(status: .noContent)
        case .notFound:
          return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
        }
      } catch MatchStoreError.activeMatchInProgress {
        return try errorResponse(
          .conflict, code: .activeMatchInProgress,
          message: "An active debate prevented account deletion. Please try again.")
      } catch RoomRegistryError.draining {
        return try errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "Server is restarting. Please try again in a moment.")
      }
    }
  }

  static func decodeWireBody<T: Decodable>(_ type: T.Type, from request: Request) throws -> T {
    guard let buffer = request.body.data else {
      throw Abort(.badRequest)
    }
    return try WireJSON.makeDecoder().decode(T.self, from: Data(buffer: buffer))
  }

  static func wireResponse<T: Encodable>(_ status: HTTPResponseStatus, _ value: T) throws
    -> Response
  {
    let data = try WireJSON.makeEncoder().encode(value)
    var headers = HTTPHeaders()
    headers.contentType = .json
    return Response(status: status, headers: headers, body: .init(data: data))
  }

  static func errorResponse(
    _ status: HTTPResponseStatus,
    code: HTTPErrorCode,
    retryAfter: Date? = nil,
    message: String? = nil
  ) throws -> Response {
    try wireResponse(
      status, HTTPErrorResponse(code: code, retryAfter: retryAfter, message: message))
  }
}

struct AuthenticatedUserGuardMiddleware: AsyncMiddleware {
  func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
    guard request.auth.has(AuthenticatedUser.self) else {
      return try AuthRoutes.errorResponse(
        .unauthorized, code: .unauthorized, message: "Authentication required.")
    }
    return try await next.respond(to: request)
  }
}
