import Foundation
import GameCore
import GameWire
import Vapor

enum ElectionAndChallengeRoutes {
  static func register<C: Clock>(
    on app: Application,
    sessions: BearerSessionAuthenticator,
    runtime: ServerRuntime<C>,
    challengeRateLimiter: AuthRateLimiter<C>,
    challengeLookupRateLimiter: AuthRateLimiter<C>,
    challengeAcceptRateLimiter: AuthRateLimiter<C>,
    onLeagueDataChanged: @escaping @Sendable () async -> Void
  ) where C.Duration == Duration {
    let store = runtime.store
    let protected = app.grouped("v1").grouped(
      AccountSuspendedErrorMiddleware(), sessions, AuthenticatedUserGuardMiddleware())

    // MARK: - GET /v1/elections/standings

    protected.get("elections", "standings") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let seasonId = request.query[String.self, at: "season"]
      if let seasonId, !SeasonIdValidator.isValid(seasonId) {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      }
      do {
        let standings = try await store.loadElectionStandings(
          seasonId: seasonId, viewerUserId: user.userId)
        return try AuthRoutes.wireResponse(.ok, standings)
      } catch LeagueReportError.invalidSeasonId {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .invalidSeasonId,
          message: "Season identifier must match YYYY-QN.")
      } catch LeagueReportError.seasonNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .seasonNotFound, message: "Season not found.")
      }
    }

    // MARK: - PUT /v1/account/party

    protected.on(.PUT, "account", "party", body: .collect(maxSize: "16kb")) {
      request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      let body: SwitchPartyRequest
      do {
        body = try AuthRoutes.decodeWireBody(SwitchPartyRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"),
          message: "Malformed party switch payload.")
      }
      guard TopicCategory.allCases.allSatisfy({ body.bases[$0] != nil }) else {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("incompleteBases"),
          message: "All seven topic bases are required.")
      }
      let profile = CategoryBaseProfile(bases: body.bases)
      do {
        let response = try await store.switchParty(
          userId: user.userId, partyId: body.partyId, bases: profile)
        await onLeagueDataChanged()
        return try AuthRoutes.wireResponse(.ok, response)
      } catch MatchStoreError.invalidParty {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidParty"),
          message: "Your quiz answers do not qualify for that political party.")
      } catch MatchStoreError.consentRequired {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("consentRequired"),
          message: "Current consent is required before choosing a party.")
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      } catch MatchStoreError.activeMatchInProgress {
        return try AuthRoutes.errorResponse(
          .conflict, code: .activeMatchInProgress,
          message: "Finish your active debate before switching political parties.")
      } catch MatchStoreError.basesCooldown(let retryAfter) {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .basesCooldown, retryAfter: retryAfter,
          message: "You can retake your political quiz once every 24 hours.")
      } catch MatchStoreError.partySwitchDenied(let decision) {
        switch decision {
        case .deniedFilingFreeze:
          return try AuthRoutes.errorResponse(
            .conflict, code: .filingFreezeActive,
            message: "Party switching is frozen during the final 14 days of the season.")
        case .deniedFrontrunnerEmbargo:
          return try AuthRoutes.errorResponse(
            .conflict, code: .frontrunnerEmbargo,
            message: "You cannot switch into the leading party after Day 7.")
        case .deniedSameParty, .deniedAlreadyUsedMidSeasonSwitch, .allowedGrace, .allowedMidSeason:
          return try AuthRoutes.errorResponse(
            .conflict, code: .partySwitchDenied,
            message: "Party switch is not permitted right now.")
        }
      }
    }

    // MARK: - POST /v1/challenges

    protected.on(.POST, "challenges", body: .collect(maxSize: "16kb")) {
      request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard await challengeRateLimiter.allow(key: user.userId.uuidString) else {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many friend challenges created. Please wait a minute.")
      }
      let body: CreateFriendChallengeRequest
      do {
        body = try AuthRoutes.decodeWireBody(CreateFriendChallengeRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"),
          message: "Malformed friend challenge payload.")
      }

      let validBases: CategoryBaseProfile
      let validLook: CandidateLook
      let validStageLook: StageLook
      let validParty: PoliticalParty
      switch FriendChallengeRequestValidator.validate(body) {
      case .valid(let bases, let look, let stageLook, let party):
        validBases = bases
        validLook = look.sanitizedToKnownSlots()
        validStageLook = stageLook
        validParty = party
      case .incompleteBases:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("incompleteBases"),
          message: "All seven topic bases are required.")
      case .invalidLook:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidLook"),
          message: "Candidate look contains unsupported parts.")
      case .invalidParty:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidParty"),
          message: "Unknown political party.")
      }

      let passLibrary = try await store.loadUserPassLibrary(userId: user.userId)
      let entitlements = passLibrary.entitlementsBySeason
      let unownedLook = validLook.unownedPartReasons(entitlements: entitlements)
      let unownedStage = validStageLook.unownedStageReasons(entitlements: entitlements)
      let unmasteredInk = ObjectMasteryEngine.unmasteredInkReasons(
        look: validLook, stageLook: validStageLook, mastery: passLibrary.itemMastery)
      if !unownedLook.isEmpty || !unownedStage.isEmpty || !unmasteredInk.isEmpty {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("unownedItem"),
          message: "Candidate look or stage contains an unowned item or unmastered ink.")
      }

      do {
        let created = try await store.createFriendChallenge(
          challengerId: user.userId,
          bases: validBases,
          partyId: validParty.id,
          look: validLook,
          stageLook: validStageLook
        )
        return try AuthRoutes.wireResponse(.ok, created)
      } catch MatchStoreError.accountSuspended {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .accountSuspended,
          message:
            "This account has been suspended. Contact support if you believe this is a mistake.")
      } catch MatchStoreError.usernameRequired {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("usernameRequired"),
          message: "A stage name is required before issuing a challenge.")
      } catch MatchStoreError.consentRequired {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("consentRequired"),
          message: "Current consent is required before issuing a challenge.")
      } catch MatchStoreError.basesCooldown(let retryAfter) {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .basesCooldown, retryAfter: retryAfter,
          message: "You can only update your quiz stances once every 24 hours.")
      } catch MatchStoreError.invalidParty {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidParty"),
          message: "Invalid political party.")
      } catch MatchStoreError.accountNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .accountNotFound, message: "Account not found.")
      }
    }

    // MARK: - GET /v1/challenges/:code

    protected.get("challenges", ":code") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard await challengeLookupRateLimiter.allow(key: user.userId.uuidString) else {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many challenge lookups. Please wait a minute.")
      }
      guard let rawCode = request.parameters.get("code") else {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      }
      do {
        let (statusResponse, etag) = try await store.loadFriendChallengeStatus(
          code: rawCode, viewerUserId: user.userId)
        if let ifNoneMatch = request.headers.first(name: .ifNoneMatch),
          Self.etagMatches(ifNoneMatch, current: etag)
        {
          let response = Response(status: .notModified)
          response.headers.replaceOrAdd(name: .eTag, value: etag)
          return response
        }
        let response = try AuthRoutes.wireResponse(.ok, statusResponse)
        response.headers.replaceOrAdd(name: .eTag, value: etag)
        return response
      } catch MatchStoreError.challengeNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      }
    }

    // MARK: - POST /v1/challenges/:code/accept

    protected.on(.POST, "challenges", ":code", "accept", body: .collect(maxSize: "16kb")) {
      request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard !runtime.isDraining else {
        return try AuthRoutes.errorResponse(
          .serviceUnavailable, code: .unknown("serverDraining"),
          message: "Server is restarting. Please try again in a moment.")
      }
      guard await challengeAcceptRateLimiter.allow(key: user.userId.uuidString) else {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .unknown("rateLimited"),
          message: "Too many challenge attempts. Please wait a minute.")
      }
      guard let rawCode = request.parameters.get("code") else {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      }
      let body: AcceptFriendChallengeRequest
      do {
        body = try AuthRoutes.decodeWireBody(AcceptFriendChallengeRequest.self, from: request)
      } catch {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidPayload"),
          message: "Malformed accept challenge payload.")
      }

      let validBases: CategoryBaseProfile
      let validLook: CandidateLook
      let validStageLook: StageLook
      let validParty: PoliticalParty
      switch FriendChallengeRequestValidator.validate(body) {
      case .valid(let bases, let look, let stageLook, let party):
        validBases = bases
        validLook = look.sanitizedToKnownSlots()
        validStageLook = stageLook
        validParty = party
      case .incompleteBases:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("incompleteBases"),
          message: "All seven topic bases are required.")
      case .invalidLook:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidLook"),
          message: "Candidate look contains unsupported parts.")
      case .invalidParty:
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidParty"),
          message: "Unknown political party.")
      }

      let passLibrary = try await store.loadUserPassLibrary(userId: user.userId)
      let entitlements = passLibrary.entitlementsBySeason
      let unownedLook = validLook.unownedPartReasons(entitlements: entitlements)
      let unownedStage = validStageLook.unownedStageReasons(entitlements: entitlements)
      let unmasteredInk = ObjectMasteryEngine.unmasteredInkReasons(
        look: validLook, stageLook: validStageLook, mastery: passLibrary.itemMastery)
      if !unownedLook.isEmpty || !unownedStage.isEmpty || !unmasteredInk.isEmpty {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("unownedItem"),
          message: "Candidate look or stage contains an unowned item or unmastered ink.")
      }

      let rules = RuleSet.v6Online
      let schedule = MatchmakerSchedule.random(rules: rules, excludedPromptIds: [])
      let hostSeat = MatchmakerStageHost.random()

      do {
        let accepted = try await store.acceptFriendChallenge(
          code: rawCode,
          redeemerId: user.userId,
          bases: validBases,
          partyId: validParty.id,
          look: validLook,
          stageLook: validStageLook,
          ownerInstance: runtime.instanceId,
          rules: rules,
          schedule: schedule,
          stageHostSeat: hostSeat,
          introMs: runtime.config.introMs,
          revealMs: runtime.config.revealMs,
          graceMs: runtime.config.graceMs
        )
        return try AuthRoutes.wireResponse(.ok, accepted)
      } catch MatchStoreError.cannotChallengeSelf {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .cannotChallengeSelf,
          message: "You cannot accept your own challenge.")
      } catch MatchStoreError.challengeNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      } catch MatchStoreError.challengeExpired {
        return try AuthRoutes.errorResponse(
          .gone, code: .challengeExpired, message: "This friend challenge has expired.")
      } catch MatchStoreError.activeMatchInProgress, MatchStoreError.userAlreadyInActiveMatch {
        return try AuthRoutes.errorResponse(
          .conflict, code: .activeMatchInProgress,
          message: "A player is already in an active match.")
      } catch MatchStoreError.accountSuspended {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .accountSuspended,
          message:
            "This account has been suspended. Contact support if you believe this is a mistake.")
      } catch MatchStoreError.usernameRequired {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("usernameRequired"),
          message: "A stage name is required before accepting a challenge.")
      } catch MatchStoreError.consentRequired {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("consentRequired"),
          message: "Current consent is required before accepting a challenge.")
      } catch MatchStoreError.basesCooldown(let retryAfter) {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .basesCooldown, retryAfter: retryAfter,
          message: "You can only update your quiz stances once every 24 hours.")
      } catch MatchStoreError.seasonRollingOver {
        return try AuthRoutes.errorResponse(
          .serviceUnavailable, code: .unknown("seasonRollingOver"),
          message: "The season is rolling over. Try again shortly.")
      } catch MatchStoreError.invalidParty {
        return try AuthRoutes.errorResponse(
          .badRequest, code: .unknown("invalidParty"),
          message: "Invalid political party.")
      } catch MatchStoreError.queueCooldown(let remainingSeconds) {
        return try AuthRoutes.errorResponse(
          .tooManyRequests, code: .unknown("queueCooldown"),
          retryAfter: Date().addingTimeInterval(TimeInterval(remainingSeconds)),
          message: "Queue cooldown is active. Please wait \(remainingSeconds) seconds.")
      } catch MatchStoreError.unownedItem {
        return try AuthRoutes.errorResponse(
          .forbidden, code: .unknown("unownedItem"),
          message: "Candidate look or stage contains an unowned item.")
      }
    }

    // MARK: - DELETE /v1/challenges/:code

    protected.delete("challenges", ":code") { request async throws -> Response in
      let user = try request.auth.require(AuthenticatedUser.self)
      guard let rawCode = request.parameters.get("code") else {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      }
      do {
        try await store.cancelFriendChallenge(code: rawCode, challengerId: user.userId)
        return Response(status: .noContent)
      } catch MatchStoreError.challengeNotFound {
        return try AuthRoutes.errorResponse(
          .notFound, code: .challengeNotFound, message: "Challenge not found.")
      }
    }
  }

  private static func etagMatches(_ header: String, current: String) -> Bool {
    let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed == "*" { return true }
    for part in trimmed.split(separator: ",") {
      let token = part.trimmingCharacters(in: .whitespacesAndNewlines)
      if token == current { return true }
      if token.hasPrefix("W/"), String(token.dropFirst(2)) == current { return true }
    }
    return false
  }
}
