import Foundation
import GameCore
import GameWire
import Testing

@Suite("HTTP Wire Models & Golden Fixtures")
struct HTTPModelsTests {
  private static let fixedUserId = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
  private static let fixedMatchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

  // 2026-01-01T00:05:00Z
  private static let challengeExpiresAt = Date(timeIntervalSince1970: 1_767_225_900)
  // 2026-04-01T00:00:00Z
  private static let sessionExpiresAt = Date(timeIntervalSince1970: 1_775_001_600)
  // 2026-01-31T00:00:00Z
  private static let usernameCooldownAt = Date(timeIntervalSince1970: 1_769_817_600)
  // 2026-01-01T12:30:45Z
  private static let matchFinishedAt = Date(timeIntervalSince1970: 1_767_270_645)

  private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
    let data = try WireJSON.makeEncoder(sortedKeys: true).encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decodeJSON<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try WireJSON.makeDecoder().decode(type, from: Data(json.utf8))
  }

  @Test("GameWire.currentConsentVersion is pinned to 3")
  func currentConsentVersion() {
    #expect(GameWire.currentConsentVersion == 3)
  }

  @Test("WireJSON configures ISO-8601 dates and unescaped slashes")
  func wireJSONConfiguresISO8601AndSlashes() throws {
    let payload = HTTPErrorResponse(
      code: .internalError,
      retryAfter: Self.challengeExpiresAt,
      message: "See /v1/account"
    )
    let encoded = try Self.encodeJSON(payload)
    #expect(encoded.contains("2026-01-01T00:05:00Z"))
    #expect(encoded.contains("/v1/account"))
    #expect(!encoded.contains("\\/"))

    let defaultEncoderData = try WireJSON.makeEncoder().encode(payload)
    let decoded = try WireJSON.makeDecoder().decode(
      HTTPErrorResponse.self, from: defaultEncoderData)
    #expect(decoded == payload)
  }

  @Test("AuthChallengeResponse exact sorted-key JSON fixture")
  func authChallengeResponseFixture() throws {
    let value = AuthChallengeResponse(
      nonce: "dGVzdC1ub25jZS0zMi1ieXRlcy1iYXNlNjR1cmw",
      expiresAt: Self.challengeExpiresAt
    )
    let expected =
      #"{"expiresAt":"2026-01-01T00:05:00Z","nonce":"dGVzdC1ub25jZS0zMi1ieXRlcy1iYXNlNjR1cmw"}"#
    #expect(try Self.encodeJSON(value) == expected)
    #expect(try Self.decodeJSON(expected, as: AuthChallengeResponse.self) == value)
  }

  @Test("AppleSignInRequest exact sorted-key JSON fixture")
  func appleSignInRequestFixture() throws {
    let value = AppleSignInRequest(
      nonce: "dGVzdC1ub25jZS0zMi1ieXRlcy1iYXNlNjR1cmw",
      identityToken: "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJ0ZXN0In0.sig",
      authorizationCode: "c1234567890abcdef"
    )
    let expected =
      #"{"authorizationCode":"c1234567890abcdef","identityToken":"eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJ0ZXN0In0.sig","nonce":"dGVzdC1ub25jZS0zMi1ieXRlcy1iYXNlNjR1cmw"}"#
    #expect(try Self.encodeJSON(value) == expected)
    #expect(try Self.decodeJSON(expected, as: AppleSignInRequest.self) == value)
  }

  @Test("LastMatchSummary exact sorted-key JSON fixtures for completed and forfeit")
  func lastMatchSummaryFixtures() throws {
    let completed = LastMatchSummary(
      matchId: Self.fixedMatchId,
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      opponentUsername: "Baroness_V",
      opponentLook: .vultureSenator,
      yourTotalHalfPoints: 14,
      opponentTotalHalfPoints: 10,
      finishedAt: Self.matchFinishedAt
    )
    let expectedCompleted =
      #"{"finishedAt":"2026-01-01T12:30:45Z","matchId":"11111111-2222-3333-4444-555555555555","opponentLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"feathered_claws"},"body":{"item":"vulture_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"bowler"},"head":{"item":"vulture"},"lapel":{"item":"none"},"legs":{"item":"talons"},"outfit":{"item":"velvet_cape"}},"silkColor":"gold"},"opponentTotalHalfPoints":10,"opponentUsername":"Baroness_V","outcome":"youWon","reason":"completed","yourTotalHalfPoints":14}"#
    #expect(try Self.encodeJSON(completed) == expectedCompleted)
    #expect(try Self.decodeJSON(expectedCompleted, as: LastMatchSummary.self) == completed)

    let forfeit = LastMatchSummary(
      matchId: Self.fixedMatchId,
      outcome: .youWon,
      reason: .forfeitQuit,
      forfeitedBy: .opponent,
      opponentUsername: nil,
      opponentLook: nil,
      yourTotalHalfPoints: 6,
      opponentTotalHalfPoints: 2,
      finishedAt: Self.matchFinishedAt
    )
    let expectedForfeit =
      #"{"finishedAt":"2026-01-01T12:30:45Z","forfeitedBy":"opponent","matchId":"11111111-2222-3333-4444-555555555555","opponentTotalHalfPoints":2,"outcome":"youWon","reason":"forfeitQuit","yourTotalHalfPoints":6}"#
    #expect(try Self.encodeJSON(forfeit) == expectedForfeit)
    #expect(try Self.decodeJSON(expectedForfeit, as: LastMatchSummary.self) == forfeit)
  }

  @Test("AccountProfile exact sorted-key JSON fixtures with and without optional fields")
  func accountProfileFixtures() throws {
    let minimal = AccountProfile(
      userId: Self.fixedUserId,
      username: nil,
      usernameNextChangeAt: nil,
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: nil,
      requiredConsentVersion: GameWire.currentConsentVersion,
      activeMatchId: nil,
      lastMatch: nil
    )
    let expectedMinimal =
      #"{"badges":[],"currentSeasonElo":1200,"lifetimeBestElo":1200,"requiredConsentVersion":3,"userId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"}"#
    #expect(try Self.encodeJSON(minimal) == expectedMinimal)
    #expect(try Self.decodeJSON(expectedMinimal, as: AccountProfile.self) == minimal)

    // Legacy JSON without `"badges"` or `"partyId"` still decodes cleanly.
    let legacyMinimal =
      #"{"currentSeasonElo":1200,"lifetimeBestElo":1200,"requiredConsentVersion":3,"userId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"}"#
    #expect(try Self.decodeJSON(legacyMinimal, as: AccountProfile.self) == minimal)

    let lastMatch = LastMatchSummary(
      matchId: Self.fixedMatchId,
      outcome: .opponentWon,
      reason: .forfeitMissedTurns,
      forfeitedBy: .you,
      opponentUsername: "Lord_Clockwork",
      opponentLook: .boarMagnate,
      yourTotalHalfPoints: 2,
      opponentTotalHalfPoints: 8,
      finishedAt: Self.matchFinishedAt
    )
    let full = AccountProfile(
      userId: Self.fixedUserId,
      username: "Duke_Surreal",
      usernameNextChangeAt: Self.usernameCooldownAt,
      currentSeasonElo: 1345,
      lifetimeBestElo: 1410,
      consentVersion: 3,
      requiredConsentVersion: 3,
      activeMatchId: Self.fixedMatchId,
      lastMatch: lastMatch,
      partyId: PoliticalPartyCatalog.taurineThicknecksID
    )
    let expectedFull =
      #"{"activeMatchId":"11111111-2222-3333-4444-555555555555","badges":[],"consentVersion":3,"currentSeasonElo":1345,"lastMatch":{"finishedAt":"2026-01-01T12:30:45Z","forfeitedBy":"you","matchId":"11111111-2222-3333-4444-555555555555","opponentLook":{"emotes":{"celebration":"classic_bow","dance":"gentle_sway","reaction":"classic_gasp"},"parts":{"arms":{"item":"claws"},"body":{"item":"boar_ruff"},"glasses":{"item":"none"},"hair":{"item":"none"},"hat":{"item":"top_hat"},"head":{"item":"boar"},"lapel":{"item":"none"},"legs":{"item":"spats"},"outfit":{"item":"morning_coat"}},"silkColor":"vermilion"},"opponentTotalHalfPoints":8,"opponentUsername":"Lord_Clockwork","outcome":"opponentWon","reason":"forfeitMissedTurns","yourTotalHalfPoints":2},"lifetimeBestElo":1410,"partyId":"taurine_thicknecks","requiredConsentVersion":3,"userId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE","username":"Duke_Surreal","usernameNextChangeAt":"2026-01-31T00:00:00Z"}"#
    #expect(try Self.encodeJSON(full) == expectedFull)
    #expect(try Self.decodeJSON(expectedFull, as: AccountProfile.self) == full)
  }

  @Test("AuthSessionResponse exact sorted-key JSON fixture")
  func authSessionResponseFixture() throws {
    let account = AccountProfile(
      userId: Self.fixedUserId,
      username: "Duke_Surreal",
      usernameNextChangeAt: nil,
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      requiredConsentVersion: 1,
      activeMatchId: nil,
      lastMatch: nil
    )
    let value = AuthSessionResponse(
      sessionToken: "c2Vzc2lvbi10b2tlbi0zMi1ieXRlcw",
      expiresAt: Self.sessionExpiresAt,
      account: account
    )
    let expected =
      #"{"account":{"badges":[],"consentVersion":1,"currentSeasonElo":1200,"lifetimeBestElo":1200,"requiredConsentVersion":1,"userId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE","username":"Duke_Surreal"},"expiresAt":"2026-04-01T00:00:00Z","sessionToken":"c2Vzc2lvbi10b2tlbi0zMi1ieXRlcw"}"#
    #expect(try Self.encodeJSON(value) == expected)
    #expect(try Self.decodeJSON(expected, as: AuthSessionResponse.self) == value)
  }

  @Test("UpdateUsernameRequest and UpdateConsentRequest exact sorted-key JSON fixtures")
  func accountMutationRequestFixtures() throws {
    let usernameReq = UpdateUsernameRequest(username: "Madame_Monocle")
    let expectedUsername = #"{"username":"Madame_Monocle"}"#
    #expect(try Self.encodeJSON(usernameReq) == expectedUsername)
    #expect(try Self.decodeJSON(expectedUsername, as: UpdateUsernameRequest.self) == usernameReq)

    let consentReq = UpdateConsentRequest(version: 1)
    let expectedConsent = #"{"version":1}"#
    #expect(try Self.encodeJSON(consentReq) == expectedConsent)
    #expect(try Self.decodeJSON(expectedConsent, as: UpdateConsentRequest.self) == consentReq)
  }

  @Test("HTTPErrorResponse exact sorted-key JSON fixtures with and without retryAfter")
  func httpErrorResponseFixtures() throws {
    let simple = HTTPErrorResponse(code: .usernameTaken)
    let expectedSimple = #"{"code":"usernameTaken"}"#
    #expect(try Self.encodeJSON(simple) == expectedSimple)
    #expect(try Self.decodeJSON(expectedSimple, as: HTTPErrorResponse.self) == simple)

    let cooldown = HTTPErrorResponse(
      code: .usernameCooldown,
      retryAfter: Self.usernameCooldownAt,
      message: "You can change your stage name again after the cooldown."
    )
    let expectedCooldown =
      #"{"code":"usernameCooldown","message":"You can change your stage name again after the cooldown.","retryAfter":"2026-01-31T00:00:00Z"}"#
    #expect(try Self.encodeJSON(cooldown) == expectedCooldown)
    #expect(try Self.decodeJSON(expectedCooldown, as: HTTPErrorResponse.self) == cooldown)
  }

  @Test("HTTPErrorCode pins every known string literal and decodes unknown values safely")
  func httpErrorCodeLiteralsAndUnknown() throws {
    let cases: [(HTTPErrorCode, String)] = [
      (.invalidToken, #""invalidToken""#),
      (.expiredNonce, #""expiredNonce""#),
      (.invalidUsername, #""invalidUsername""#),
      (.usernameTaken, #""usernameTaken""#),
      (.usernameCooldown, #""usernameCooldown""#),
      (.reservedUsername, #""reservedUsername""#),
      (.invalidConsentVersion, #""invalidConsentVersion""#),
      (.unauthorized, #""unauthorized""#),
      (.accountNotFound, #""accountNotFound""#),
      (.activeMatchInProgress, #""activeMatchInProgress""#),
      (.invalidSeasonId, #""invalidSeasonId""#),
      (.seasonNotFound, #""seasonNotFound""#),
      (.internalError, #""internalError""#),
    ]

    for (code, literal) in cases {
      #expect(try Self.encodeJSON(code) == literal)
      #expect(try Self.decodeJSON(literal, as: HTTPErrorCode.self) == code)
    }

    let unknown = try Self.decodeJSON(#""futureHttpError""#, as: HTTPErrorCode.self)
    #expect(unknown == .unknown("futureHttpError"))
    #expect(try Self.encodeJSON(unknown) == #""futureHttpError""#)
  }

  @Test("Fractional-second dates normalize cleanly and retry deadlines round up")
  func fractionalDateNormalizationAndRoundTrip() throws {
    let fractional = Date(timeIntervalSince1970: 1_767_225_900.42)
    let floored = Date(timeIntervalSince1970: 1_767_225_900)
    let ceiled = Date(timeIntervalSince1970: 1_767_225_901)

    let challenge = AuthChallengeResponse(nonce: "n1", expiresAt: fractional)
    #expect(challenge.expiresAt == floored)
    let decodedChallenge = try WireJSON.makeDecoder().decode(
      AuthChallengeResponse.self, from: WireJSON.makeEncoder().encode(challenge))
    #expect(decodedChallenge == challenge)

    let error = HTTPErrorResponse(code: .usernameCooldown, retryAfter: fractional)
    #expect(error.retryAfter == ceiled)
    let decodedError = try WireJSON.makeDecoder().decode(
      HTTPErrorResponse.self, from: WireJSON.makeEncoder().encode(error))
    #expect(decodedError == error)

    let profile = AccountProfile(
      userId: Self.fixedUserId,
      username: "Orator",
      usernameNextChangeAt: fractional,
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200
    )
    #expect(profile.usernameNextChangeAt == ceiled)
    let decodedProfile = try WireJSON.makeDecoder().decode(
      AccountProfile.self, from: WireJSON.makeEncoder().encode(profile))
    #expect(decodedProfile == profile)
  }

  @Test("Auth DTO descriptions redact tokens and nonces")
  func authDescriptionsRedactSecrets() {
    let request = AppleSignInRequest(
      nonce: "secret-nonce-value",
      identityToken: "secret-jwt-value",
      authorizationCode: "secret-auth-code"
    )
    let requestText = "\(request) \(String(reflecting: request))"
    #expect(!requestText.contains("secret-nonce-value"))
    #expect(!requestText.contains("secret-jwt-value"))
    #expect(!requestText.contains("secret-auth-code"))

    let session = AuthSessionResponse(
      sessionToken: "secret-session-bearer",
      expiresAt: Self.sessionExpiresAt,
      account: AccountProfile(
        userId: Self.fixedUserId,
        currentSeasonElo: 1200,
        lifetimeBestElo: 1200
      )
    )
    let sessionText = "\(session) \(String(reflecting: session))"
    #expect(!sessionText.contains("secret-session-bearer"))
  }

  @Test("Dual-Track PassStatusResponse, ClaimPassRewardsRequest & itemMastery round-trip cleanly")
  func dualTrackPassAndMasteryWireRoundTrip() throws {
    let endsAt = Date(timeIntervalSince1970: 1_800_000_000)
    let status = PassStatusResponse(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: true,
      entitlements: [
        WirePassEntitlement(
          seasonId: PassCatalog.season1Id,
          ownsPass: true,
          ownsCompletion: false,
          earnedPoints: 6_400,
          claimedFreeLevels: [10, 1, 5],
          claimedPaidLevels: [2, 1],
          offerState: .specialReoffer,
          specialOfferEndsAt: endsAt,
          dailyBonusClaimedToday: true
        )
      ],
      itemMastery: [
        "hat:press_fedora": 9,
        "stage:standard_broadsheet": 12,
      ]
    )

    let encoded = try Self.encodeJSON(status)
    let decoded = try Self.decodeJSON(encoded, as: PassStatusResponse.self)
    #expect(decoded == status)
    #expect(decoded.entitlements.first?.claimedFreeLevels == [1, 5, 10])
    #expect(decoded.entitlements.first?.coreEntitlement.claimedPaidLevels == [1, 2])
    #expect(decoded.entitlements.first?.coreEntitlement.offerState == .specialReoffer)
    #expect(decoded.entitlements.first?.coreEntitlement.dailyBonusClaimedToday == true)
    #expect(decoded.itemMastery?["hat:press_fedora"] == 9)

    // Older minimal PassStatusResponse without new optional keys still decodes cleanly.
    let legacyJSON =
      #"{"activeSeasonId":"2027-s1","entitlements":[{"earnedPoints":500,"ownsCompletion":false,"ownsPass":false,"seasonId":"2027-s1"}],"purchasesEnabled":false,"selectedActivePassId":"2027-s1"}"#
    let legacyDecoded = try Self.decodeJSON(legacyJSON, as: PassStatusResponse.self)
    #expect(legacyDecoded.itemMastery == nil)
    #expect(legacyDecoded.entitlements.first?.coreEntitlement.offerState == .active)
    #expect(legacyDecoded.entitlements.first?.coreEntitlement.claimedFreeLevels.isEmpty == true)

    let claimSingle = ClaimPassRewardsRequest(track: .free, level: 5, claimAll: false)
    let claimSingleJSON = try Self.encodeJSON(claimSingle)
    #expect(try Self.decodeJSON(claimSingleJSON, as: ClaimPassRewardsRequest.self) == claimSingle)

    let claimAll = ClaimPassRewardsRequest(claimAll: true)
    let claimAllJSON = try Self.encodeJSON(claimAll)
    #expect(try Self.decodeJSON(claimAllJSON, as: ClaimPassRewardsRequest.self) == claimAll)

    // Error code passClaimNotEligible round-trips cleanly.
    let errJSON = try Self.encodeJSON(HTTPErrorCode.passClaimNotEligible)
    #expect(errJSON == #""passClaimNotEligible""#)
    #expect(try Self.decodeJSON(errJSON, as: HTTPErrorCode.self) == .passClaimNotEligible)

    // Non-classic bodyBuild in JoinQueue validates cleanly and rejects unknown builds.
    let fullBases = Dictionary(
      uniqueKeysWithValues: TopicCategory.allCases.map { ($0, Ideology.moderate) })
    let stoutValid = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: .bearIndustrialist))
    if case .valid(_, let validLook, _, _) = stoutValid {
      #expect(validLook.bodyBuild == "stout")
    } else {
      Issue.record("Expected valid stout look in JoinQueueValidator")
    }
    var badBuildLook = CandidateLook.bearIndustrialist
    badBuildLook.bodyBuild = "colossal"
    if case .invalidLook(let issues) = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: badBuildLook))
    {
      #expect(issues["bodyBuild"] == "colossal")
    } else {
      Issue.record("Expected invalidLook for unknown bodyBuild")
    }

    // Build 5 none options on body (Open Collar), ears, and nose pass JoinQueueValidator cleanly.
    var noneAccessoriesLook = CandidateLook.octopusDiva
    noneAccessoriesLook.body = "none"
    noneAccessoriesLook.ears = "none"
    noneAccessoriesLook.nose = "none"
    if case .valid(_, let validNoneLook, _, _) = JoinQueueValidator.validate(
      JoinQueue(bases: fullBases, look: noneAccessoriesLook))
    {
      #expect(validNoneLook.body == "none")
      #expect(validNoneLook.ears == "none")
      #expect(validNoneLook.nose == "none")
    } else {
      Issue.record("Expected valid look with body/ears/nose == none")
    }
  }
}
