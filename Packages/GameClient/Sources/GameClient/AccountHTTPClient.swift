import Foundation
import GameCore
internal import GameWire

/// HTTP client for authentication, account profile, username, consent, and account deletion.
///
/// Decodes via `WireJSON`, attaches `Authorization: Bearer <token>`, wipes stored tokens
/// on `401`, and maps every wire error into `ClientHTTPError`.
public struct AccountHTTPClient: Sendable {
  public static let currentConsentVersion: Int = GameWire.currentConsentVersion

  public let baseURL: URL
  private let transport: any HTTPTransport
  private let tokenStore: any TokenStoring

  public init(
    baseURL: URL,
    transport: any HTTPTransport = URLSessionHTTPTransport(),
    tokenStore: any TokenStoring
  ) {
    self.baseURL = baseURL
    self.transport = transport
    self.tokenStore = tokenStore
  }

  public func requestChallenge() async throws(ClientHTTPError) -> ClientAuthChallenge {
    let response = try await perform(
      method: "POST",
      path: "/v1/auth/apple/challenge",
      requiresAuth: false
    )
    let wire: AuthChallengeResponse = try decode(response.body)
    return ClientAuthChallenge(wire: wire)
  }

  public func signInWithApple(
    nonce: String,
    identityToken: String,
    authorizationCode: String
  ) async throws(ClientHTTPError) -> ClientAuthSession {
    let payload = AppleSignInRequest(
      nonce: nonce,
      identityToken: identityToken,
      authorizationCode: authorizationCode
    )
    let body = try encode(payload)
    let response = try await perform(
      method: "POST",
      path: "/v1/auth/apple",
      body: body,
      requiresAuth: false
    )
    let wire: AuthSessionResponse = try decode(response.body)
    let session = ClientAuthSession(wire: wire)
    try await saveStoredToken(session.sessionToken)
    return session
  }

  /// Deletion-only endpoint for suspended accounts (App Store Guideline 5.1.1(v)).
  public func deleteSuspendedAccount(
    nonce: String,
    identityToken: String,
    authorizationCode: String
  ) async throws(ClientHTTPError) {
    let payload = AppleSignInRequest(
      nonce: nonce,
      identityToken: identityToken,
      authorizationCode: authorizationCode
    )
    let body = try encode(payload)
    _ = try await perform(
      method: "POST",
      path: "/v1/auth/apple/delete-suspended",
      body: body,
      requiresAuth: false
    )
    try await clearStoredToken()
  }

  public func updateAccountBases(
    _ bases: CategoryBaseProfile
  ) async throws(ClientHTTPError) -> ClientAccount {
    struct UpdateBasesPayload: Encodable {
      let bases: [TopicCategory: Ideology]
    }
    let body = try encode(UpdateBasesPayload(bases: bases.bases))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/bases",
      body: body,
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func signOut() async throws(ClientHTTPError) {
    var requestError: ClientHTTPError?
    do {
      _ = try await perform(
        method: "POST",
        path: "/v1/auth/signout",
        requiresAuth: true
      )
    } catch {
      requestError = error
    }
    try await clearStoredToken()
    if let requestError {
      throw requestError
    }
  }

  public func fetchAccount() async throws(ClientHTTPError) -> ClientAccount {
    let response = try await perform(
      method: "GET",
      path: "/v1/account",
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func updateUsername(_ username: String) async throws(ClientHTTPError) -> ClientAccount {
    let body = try encode(UpdateUsernameRequest(username: username))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/username",
      body: body,
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func acceptConsent(
    version: Int = AccountHTTPClient.currentConsentVersion
  ) async throws(ClientHTTPError) -> ClientAccount {
    let body = try encode(UpdateConsentRequest(version: version))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/consent",
      body: body,
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func withdrawConsent() async throws(ClientHTTPError) -> ClientAccount {
    let response = try await perform(
      method: "DELETE",
      path: "/v1/account/consent",
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func deleteAccountRemote() async throws(ClientHTTPError) {
    _ = try await perform(
      method: "DELETE",
      path: "/v1/account",
      requiresAuth: true
    )
  }

  public func deleteAccount() async throws(ClientHTTPError) {
    try await deleteAccountRemote()
    try await clearStoredToken()
  }

  public func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard {
    let response = try await perform(
      method: "GET",
      path: "/v1/leaderboard",
      requiresAuth: true
    )
    let wire: LeaderboardResponse = try decode(response.body)
    return ClientLeaderboard(wire: wire)
  }

  public func fetchHallOfFame(seasonId: String? = nil) async throws(ClientHTTPError)
    -> ClientHallOfFame
  {
    let path: String
    if let seasonId {
      let encoded =
        seasonId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? seasonId
      path = "/v1/seasons/\(encoded)/hall-of-fame"
    } else {
      path = "/v1/hall-of-fame"
    }
    let response = try await perform(
      method: "GET",
      path: path,
      requiresAuth: true
    )
    let wire: HallOfFameResponse = try decode(response.body)
    return ClientHallOfFame(wire: wire)
  }

  public func fetchMetaReports(seasonId: String? = nil) async throws(ClientHTTPError)
    -> ClientMetaReports
  {
    let path: String
    if let seasonId {
      var components = URLComponents()
      components.path = "/v1/reports/meta"
      components.queryItems = [URLQueryItem(name: "season", value: seasonId)]
      path = components.string ?? "/v1/reports/meta"
    } else {
      path = "/v1/reports/meta"
    }
    let response = try await perform(
      method: "GET",
      path: path,
      requiresAuth: true
    )
    let wire: MetaReportsResponse = try decode(response.body)
    return ClientMetaReports(wire: wire)
  }

  public func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
    let response = try await perform(
      method: "GET",
      path: "/v1/passes",
      requiresAuth: true
    )
    let wire: PassStatusResponse = try decode(response.body)
    return ClientPassStatus(wire: wire)
  }

  public func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
    let body = try encode(SetActivePassRequest(seasonId: seasonId))
    let response = try await perform(
      method: "PUT",
      path: "/v1/passes/active",
      body: body,
      requiresAuth: true
    )
    let wire: PassStatusResponse = try decode(response.body)
    return ClientPassStatus(wire: wire)
  }

  public func claimPassRewards(
    seasonId: String,
    track: PassTrackKind? = nil,
    level: Int? = nil,
    claimAll: Bool = false
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    let segmentAllowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
    let encodedSeason =
      seasonId.addingPercentEncoding(withAllowedCharacters: segmentAllowed) ?? seasonId
    let body = try encode(
      ClaimPassRewardsRequest(track: track, level: level, claimAll: claimAll))
    let response = try await perform(
      method: "POST",
      path: "/v1/passes/\(encodedSeason)/claim",
      body: body,
      requiresAuth: true
    )
    let wire: PassStatusResponse = try decode(response.body)
    return ClientPassStatus(wire: wire)
  }

  public func verifyPurchase(
    signedTransactionInfo: String
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    let body = try encode(VerifyPurchaseRequest(signedTransactionInfo: signedTransactionInfo))
    let response = try await perform(
      method: "POST",
      path: "/v1/purchases/verify",
      body: body,
      requiresAuth: true
    )
    let wire: PassStatusResponse = try decode(response.body)
    return ClientPassStatus(wire: wire)
  }

  public func fetchYourStats() async throws(ClientHTTPError) -> ClientYourStats {
    let response = try await perform(
      method: "GET",
      path: "/v1/stats/me",
      requiresAuth: true
    )
    let wire: WireYourStatsResponse = try decode(response.body)
    return ClientYourStats(wire: wire)
  }

  public func fetchPlayerProfile(userId: UUID) async throws(ClientHTTPError) -> ClientPlayerProfile
  {
    let response = try await perform(
      method: "GET",
      path: "/v1/players/\(userId.uuidString)/profile",
      requiresAuth: true
    )
    let wire: WirePlayerProfileResponse = try decode(response.body)
    return ClientPlayerProfile(wire: wire)
  }

  public func reportPlayer(
    userId: UUID,
    reason: ClientReportReason,
    details: String? = nil
  ) async throws(ClientHTTPError) -> UUID {
    let body = try encode(
      ReportPlayerRequest(
        reportedUserId: userId,
        reason: reason.wireReason,
        details: details
      )
    )
    let response = try await perform(
      method: "POST",
      path: "/v1/moderation/report",
      body: body,
      requiresAuth: true
    )
    let wire: ReportPlayerResponse = try decode(response.body)
    return wire.reportId
  }

  public func blockPlayer(userId: UUID) async throws(ClientHTTPError) {
    let body = try encode(BlockPlayerRequest(blockedUserId: userId))
    _ = try await perform(
      method: "POST",
      path: "/v1/moderation/blocks",
      body: body,
      requiresAuth: true
    )
  }

  public func unblockPlayer(userId: UUID) async throws(ClientHTTPError) {
    _ = try await perform(
      method: "DELETE",
      path: "/v1/moderation/blocks/\(userId.uuidString)",
      requiresAuth: true
    )
  }

  public func fetchBlockedPlayers() async throws(ClientHTTPError) -> [UUID] {
    let response = try await perform(
      method: "GET",
      path: "/v1/moderation/blocks",
      requiresAuth: true
    )
    let wire: BlockedPlayersResponse = try decode(response.body)
    return wire.blockedUserIds
  }

  public func fetchBlockedPlayerProfiles() async throws(ClientHTTPError) -> [ClientBlockedPlayer] {
    let response = try await perform(
      method: "GET",
      path: "/v1/moderation/blocks",
      requiresAuth: true
    )
    let wire: BlockedPlayersResponse = try decode(response.body)
    if let players = wire.blockedPlayers {
      return players.map(ClientBlockedPlayer.init(wire:))
    }
    return wire.blockedUserIds.map {
      ClientBlockedPlayer(userId: $0, username: nil, blockedAt: Date(timeIntervalSince1970: 0))
    }
  }

  // MARK: - Party Elections

  public func fetchElectionStandings(seasonId: String? = nil) async throws(ClientHTTPError)
    -> ClientElectionStandings
  {
    var components = URLComponents()
    components.path = "/v1/elections/standings"
    if let seasonId {
      components.queryItems = [URLQueryItem(name: "season", value: seasonId)]
    }
    let response = try await perform(
      method: "GET",
      path: components.string ?? components.path,
      requiresAuth: true
    )
    let wire: ElectionStandingsResponse = try decode(response.body)
    return ClientElectionStandings(wire: wire)
  }

  public func switchParty(
    partyId: String,
    bases: CategoryBaseProfile
  ) async throws(ClientHTTPError) -> ClientSwitchPartyResult {
    let body = try encode(SwitchPartyRequest(partyId: partyId, bases: bases.normalized().bases))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/party",
      body: body,
      requiresAuth: true
    )
    let wire: SwitchPartyResponse = try decode(response.body)
    return ClientSwitchPartyResult(wire: wire)
  }

  // MARK: - Friend Challenges

  public func createFriendChallenge(
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async throws(ClientHTTPError) -> ClientCreatedFriendChallenge {
    let body = try encode(
      CreateFriendChallengeRequest(
        bases: bases.normalized().bases, partyId: partyId, look: look, stageLook: stageLook))
    let response = try await perform(
      method: "POST",
      path: "/v1/challenges",
      body: body,
      requiresAuth: true
    )
    let wire: CreateFriendChallengeResponse = try decode(response.body)
    return ClientCreatedFriendChallenge(wire: wire)
  }

  /// Pass the `etag` of the last `.updated` result as `ifNoneMatch` to poll cheaply.
  public func fetchFriendChallengeStatus(
    code: String,
    ifNoneMatch: String? = nil
  ) async throws(ClientHTTPError) -> ClientFriendChallengePollResult {
    let response = try await perform(
      method: "GET",
      path: challengePath(code),
      requiresAuth: true,
      ifNoneMatch: ifNoneMatch
    )
    if response.statusCode == 304 {
      return .notModified
    }
    let wire: FriendChallengeStatusResponse = try decode(response.body)
    let etag = response.headers.first { $0.key.caseInsensitiveCompare("ETag") == .orderedSame }
    return .updated(ClientFriendChallengeStatusSnapshot(wire: wire), etag: etag?.value)
  }

  public func acceptFriendChallenge(
    code: String,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async throws(ClientHTTPError) -> ClientAcceptedFriendChallenge {
    let body = try encode(
      AcceptFriendChallengeRequest(
        bases: bases.normalized().bases, partyId: partyId, look: look, stageLook: stageLook))
    let response = try await perform(
      method: "POST",
      path: "\(challengePath(code))/accept",
      body: body,
      requiresAuth: true
    )
    let wire: AcceptFriendChallengeResponse = try decode(response.body)
    return ClientAcceptedFriendChallenge(wire: wire)
  }

  public func cancelFriendChallenge(code: String) async throws(ClientHTTPError) {
    _ = try await perform(
      method: "DELETE",
      path: challengePath(code),
      requiresAuth: true
    )
  }

  // MARK: - Internal Helpers

  /// Sends a typed or pasted code in its canonical form. Anything else is escaped into one path
  /// segment, so the server answers it as an unknown challenge.
  private func challengePath(_ code: String) -> String {
    let segment =
      FriendInviteCode(normalizing: code)?.value
      ?? code.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    return "/v1/challenges/\(segment)"
  }

  internal func loadStoredToken() async throws(ClientHTTPError) -> String? {
    do {
      return try await tokenStore.loadToken()
    } catch {
      throw .tokenStorageFailed(error.localizedDescription)
    }
  }

  internal func saveStoredToken(_ token: String) async throws(ClientHTTPError) {
    do {
      try await tokenStore.saveToken(token)
    } catch {
      throw .tokenStorageFailed(error.localizedDescription)
    }
  }

  internal func clearStoredToken() async throws(ClientHTTPError) {
    do {
      try await tokenStore.clearToken()
    } catch {
      throw .tokenStorageFailed(error.localizedDescription)
    }
  }

  internal func perform(
    method: String,
    path: String,
    body: Data? = nil,
    requiresAuth: Bool,
    ifNoneMatch: String? = nil
  ) async throws(ClientHTTPError) -> HTTPResponse {
    var request = URLRequest(url: endpointURL(path: path))
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    if let body {
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }

    if let ifNoneMatch {
      request.setValue(ifNoneMatch, forHTTPHeaderField: "If-None-Match")
      // The caller holds the cached copy, so a 304 must reach it rather than URLSession's cache.
      request.cachePolicy = .reloadIgnoringLocalCacheData
    }

    var attachedToken: String?
    if requiresAuth {
      guard let token = try await loadStoredToken(), !token.isEmpty else {
        throw .missingSessionToken
      }
      attachedToken = token
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }

    let response: HTTPResponse
    do {
      response = try await transport.send(request)
    } catch let error as ClientHTTPError {
      throw error
    } catch {
      throw .transportFailed(error.localizedDescription)
    }

    if response.statusCode == 401 {
      // Only wipe the stored token for authenticated requests whose token is still current.
      if requiresAuth, let attachedToken {
        let currentToken = try await loadStoredToken()
        if currentToken == attachedToken {
          try await clearStoredToken()
        }
      }
      if let wireError = try? WireJSON.makeDecoder().decode(
        HTTPErrorResponse.self,
        from: response.body
      ) {
        throw .server(
          statusCode: 401,
          code: ClientHTTPErrorCode(wire: wireError.code),
          retryAfter: wireError.retryAfter,
          message: wireError.message
        )
      }
      let message = String(data: response.body, encoding: .utf8)
      throw .server(
        statusCode: 401,
        code: .unauthorized,
        retryAfter: nil,
        message: message
      )
    }

    let isExpectedNotModified = response.statusCode == 304 && ifNoneMatch != nil
    guard (200...299).contains(response.statusCode) || isExpectedNotModified else {
      if let wireError = try? WireJSON.makeDecoder().decode(
        HTTPErrorResponse.self,
        from: response.body
      ) {
        throw .server(
          statusCode: response.statusCode,
          code: ClientHTTPErrorCode(wire: wireError.code),
          retryAfter: wireError.retryAfter,
          message: wireError.message
        )
      }
      let message = String(data: response.body, encoding: .utf8)
      throw .unexpectedStatus(statusCode: response.statusCode, message: message)
    }

    return response
  }

  internal func encode<T: Encodable>(_ value: T) throws(ClientHTTPError) -> Data {
    do {
      return try WireJSON.makeEncoder().encode(value)
    } catch {
      throw .decodingFailed(error.localizedDescription)
    }
  }

  internal func decode<T: Decodable>(_ data: Data) throws(ClientHTTPError) -> T {
    do {
      return try WireJSON.makeDecoder().decode(T.self, from: data)
    } catch {
      throw .decodingFailed(error.localizedDescription)
    }
  }

  private func endpointURL(path: String) -> URL {
    let trimmedBase = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
    return URL(string: trimmedBase + normalizedPath) ?? baseURL.appendingPathComponent(path)
  }
}
