#if DEBUG
  import Foundation
  import GameWire
  import Vapor

  enum DebugTestSignIn {
    private struct RequestBody: Decodable {
      let handle: String
      let withConsent: Bool?
    }

    static func register(
      on app: Application,
      store: any MatchStore,
      getEnv: (String) -> String? = { Environment.get($0) }
    ) {
      guard app.environment != .production, getEnv("SURREALPOLITIK_TEST_SIGNIN") == "1" else {
        return
      }

      app.post("v1", "auth", "test-signin-local") { request async throws -> Response in
        let body: RequestBody
        do {
          body = try AuthRoutes.decodeWireBody(RequestBody.self, from: request)
        } catch {
          return try AuthRoutes.errorResponse(
            .badRequest, code: .invalidUsername, message: "Invalid test sign-in payload.")
        }

        do {
          try UsernamePolicy.validate(body.handle)
        } catch {
          return try AuthRoutes.errorResponse(
            .badRequest, code: .invalidUsername, message: "Invalid test handle.")
        }

        let rawToken = AppleSignInService<ContinuousClock>.generateOpaqueToken()
        let tokenHash = SessionTokenHasher.hash(rawToken)
        let result = try await store.createDebugTestSession(
          handle: body.handle,
          withConsent: body.withConsent ?? true,
          sessionTokenHash: tokenHash,
          sessionLifetimeDays: AppleSignInService<ContinuousClock>.sessionLifetimeDays)
        guard let profile = try await store.loadAccountProfile(userId: result.userId) else {
          return try AuthRoutes.errorResponse(
            .notFound, code: .accountNotFound, message: "Account not found.")
        }
        return try AuthRoutes.wireResponse(
          .ok,
          AuthSessionResponse(
            sessionToken: rawToken, expiresAt: result.expiresAt, account: profile))
      }
    }
  }
#endif
