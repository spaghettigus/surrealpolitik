import Foundation
import GameCore
import GameWire
import Vapor

enum AuthRoutes {
  private struct AppleNotificationEnvelope: Decodable {
    let payload: String
  }

  private struct UpdateBasesRequest: Decodable {
    let bases: [TopicCategory: Ideology]
  }

  static func register<C: Clock>(
    on app: Application,
    runtime: ServerRuntime<C>,
    sessions: BearerSessionAuthenticator,
    appleSignIn: AppleSignInService<C>,
    accountDeletion: AccountDeletionService<C>,
    challengeRateLimiter: AuthRateLimiter<C>,
    signInRateLimiter: AuthRateLimiter<C>,
    webhookInvalidGuard: WebhookInvalidGuard<C>,
    bearerInvalidTokenGuard: BearerInvalidTokenGuard<C>,
    ipConfig: ClientIPConfig = .fromEnvironment()
  ) where C.Duration == Duration {
    let v1 = app.grouped("v1")

    // MARK: - Public Auth Routes

    v1.post("auth", "apple", "challenge") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request, ipConfig: ipConfig)
      guard await challengeRateLimiter.allow(key: clientKey) else {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many sign-in attempts. Try again shortly.")
      }
      let challenge = try await appleSignIn.issueChallenge()
      return try wireResponse(.ok, challenge)
    }

    v1.post("auth", "apple") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request, ipConfig: ipConfig)
      guard await signInRateLimiter.allow(key: clientKey) else {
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
        let tokenHash = SessionTokenHasher.hash(session.sessionToken)
        await bearerInvalidTokenGuard.recordKnownGoodToken(
          tokenHash: tokenHash,
          userId: session.account.userId
        )
        return try wireResponse(.ok, session)
      } catch AppleSignInError.accountSuspended {
        return try errorResponse(
          .forbidden, code: .accountSuspended,
          message:
            "This account has been suspended. Contact support if you believe this is a mistake."
        )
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

    // Deletion-only path for suspended accounts (App Store Guideline 5.1.1(v)):
    // verifies fresh Sign in with Apple proof, deletes account data while keeping the
    // non-reversible `user_suspensions` ban row intact, and never issues a play session.
    v1.post("auth", "apple", "delete-suspended") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request, ipConfig: ipConfig)
      guard await signInRateLimiter.allow(key: clientKey) else {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many requests. Try again shortly.")
      }
      let body: AppleSignInRequest
      do {
        body = try decodeWireBody(AppleSignInRequest.self, from: request)
      } catch {
        return try errorResponse(
          .badRequest, code: .invalidToken, message: "Malformed deletion payload.")
      }
      let targetUserId: UUID?
      do {
        targetUserId = try await appleSignIn.verifyIdentityForSuspendedDeletion(request: body)
      } catch AppleSignInError.expiredNonce {
        return try errorResponse(
          .unauthorized, code: .expiredNonce,
          message: "Sign-in challenge expired or already used.")
      } catch AppleSignInError.invalidToken {
        return try errorResponse(
          .unauthorized, code: .invalidToken, message: "Could not verify Apple credentials.")
      } catch AppleSignInError.jwksUnavailable, AppleSignInError.upstreamUnavailable {
        return try errorResponse(
          .serviceUnavailable, code: .internalError,
          message: "Sign in with Apple is temporarily unavailable.")
      }
      guard let targetUserId else {
        return Response(status: .noContent)
      }
      await bearerInvalidTokenGuard.invalidateUser(userId: targetUserId)
      do {
        _ = try await accountDeletion.deleteAccount(
          userId: targetUserId, enqueueRevocation: true, retryOnActiveMatch: true)
        return Response(status: .noContent)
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

    // Invalid-attempt-only per-IP ceiling checked BEFORE verification stops forged CPU floods
    // while genuine Apple webhook IPs (0 signature failures) are never starved.
    v1.post("apple", "notifications") { request async throws -> Response in
      let clientKey = AuthRateLimiter<C>.clientKey(for: request, ipConfig: ipConfig)
      if await webhookInvalidGuard.isRateLimited(key: clientKey) {
        return try errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many invalid notification requests.")
      }
      let envelope: AppleNotificationEnvelope
      do {
        envelope = try decodeWireBody(AppleNotificationEnvelope.self, from: request)
      } catch {
        let allowed = await webhookInvalidGuard.recordFailure(key: clientKey)
        if !allowed {
          return try errorResponse(
            .tooManyRequests, code: .unknown("rateLimited"),
            message: "Too many invalid notification requests.")
        }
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
        let allowed = await webhookInvalidGuard.recordFailure(key: clientKey)
        if !allowed {
          return try errorResponse(
            .tooManyRequests, code: .unknown("rateLimited"),
            message: "Too many invalid notification requests.")
        }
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
          await bearerInvalidTokenGuard.invalidateUser(userId: userId)
          await runtime.connections.closeUser(userId, code: .unauthorized)
        }
      case "account-deleted":
        // Revoke sessions and close any live socket first so the user cannot re-join the queue
        // while eviction, forfeit, and deletion execute.
        _ = try await runtime.store.revokeAllSessions(for: userId, createdBefore: nil)
        await bearerInvalidTokenGuard.invalidateUser(userId: userId)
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

    let protected = v1.grouped(
      AccountSuspendedErrorMiddleware(), sessions, AuthenticatedUserGuardMiddleware())

    protected.post("auth", "signout") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      if let token = request.headers.bearerAuthorization?.token {
        try await runtime.store.revokeSession(bearerToken: token)
        await bearerInvalidTokenGuard.invalidateToken(tokenHash: SessionTokenHasher.hash(token))
      }
      await runtime.connections.closeUser(user.userId, code: .unauthorized)
      return Response(status: .noContent)
    }

    protected.post("auth", "sessions", "revoke-all") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      _ = try await runtime.store.revokeAllSessions(for: user.userId, createdBefore: nil)
      await bearerInvalidTokenGuard.invalidateUser(userId: user.userId)
      await runtime.connections.closeUser(user.userId, code: .unauthorized)
      return Response(status: .noContent)
    }

    protected.on(.PUT, "account", "bases", body: .collect(maxSize: "8kb")) {
      request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: UpdateBasesRequest
      do {
        body = try decodeWireBody(UpdateBasesRequest.self, from: request)
      } catch {
        return try errorResponse(
          .badRequest, code: .unknown("invalidPayload"), message: "Invalid bases payload.")
      }
      guard TopicCategory.allCases.allSatisfy({ body.bases[$0] != nil }) else {
        return try errorResponse(
          .badRequest, code: .unknown("incompleteBases"),
          message: "All seven topic bases are required.")
      }
      do {
        let profile = try await runtime.store.updateAccountBases(
          userId: user.userId, bases: CategoryBaseProfile(bases: body.bases))
        return try wireResponse(.ok, profile)
      } catch MatchStoreError.consentRequired {
        return try errorResponse(
          .forbidden, code: .unknown("consentRequired"),
          message: "Current consent is required before saving quiz bases.")
      } catch MatchStoreError.basesCooldown(let retryAfter) {
        return try errorResponse(
          .tooManyRequests, code: .basesCooldown, retryAfter: retryAfter,
          message: "You can retake your political quiz once every 24 hours.")
      } catch MatchStoreError.accountNotFound {
        return try errorResponse(.notFound, code: .accountNotFound, message: "Account not found.")
      }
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
      await bearerInvalidTokenGuard.invalidateUser(userId: user.userId)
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
