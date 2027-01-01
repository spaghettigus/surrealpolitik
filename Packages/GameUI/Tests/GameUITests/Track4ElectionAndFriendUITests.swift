import Foundation
import GameClient
import GameCore
import GameUI
import Testing

private actor Track4MockHTTPTransport: HTTPTransport {
  struct RecordedRequest: Sendable {
    let method: String
    let path: String
    let ifNoneMatch: String?
  }

  private var handlers: [String: @Sendable (URLRequest) async throws -> HTTPResponse] = [:]
  private(set) var requests: [RecordedRequest] = []

  func stub(
    method: String,
    path: String,
    handler: @escaping @Sendable (URLRequest) async throws -> HTTPResponse
  ) {
    handlers["\(method) \(path)"] = handler
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    let method = request.httpMethod ?? "GET"
    let path = request.url?.path ?? ""
    requests.append(
      RecordedRequest(
        method: method,
        path: path,
        ifNoneMatch: request.value(forHTTPHeaderField: "If-None-Match")
      )
    )
    guard let handler = handlers["\(method) \(path)"] else {
      return HTTPResponse(statusCode: 404, body: Data())
    }
    return try await handler(request)
  }
}

@MainActor
private final class Track4FakeOnlineDriver: MatchDriving {
  private var sink: (@MainActor (MatchUpdate) -> Void)?

  func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void) {
    self.sink = sink
  }

  func begin(_ request: MatchRequest) {}
  func submit(turnIndex: Int, ideology: Ideology) {}
  func leave() {}

  func emit(_ update: MatchUpdate) {
    sink?(update)
  }
}

private actor Track4GatedElectionFetcher: LeagueDataFetching {
  private var continuations: [CheckedContinuation<ClientElectionStandings, ClientHTTPError>] = []

  func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard {
    DebugLeagueFixtures.standingsQualified
  }

  func fetchElectionStandings(seasonId: String?) async throws(ClientHTTPError)
    -> ClientElectionStandings
  {
    try await withCheckedThrowingContinuation { cont in
      continuations.append(cont)
    }
  }

  func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame {
    DebugLeagueFixtures.hallOfFameFinal
  }

  func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports {
    DebugLeagueFixtures.metaReportsAvailable
  }

  func pendingCount() -> Int {
    continuations.count
  }

  func resume(index: Int, with result: Result<ClientElectionStandings, ClientHTTPError>) {
    guard continuations.indices.contains(index) else { return }
    continuations[index].resume(with: result)
  }
}

@MainActor
@Suite("Track 4 Election Tab, Friend Challenges & Party Switch UI Models")
struct Track4ElectionAndFriendUITests {
  private static func makeSignedInAccountModel(
    transport: Track4MockHTTPTransport,
    partyId: String? = PoliticalPartyCatalog.hornedUpID,
    tokenStore: InMemoryTokenStore = InMemoryTokenStore(initialToken: "track4-test-token")
  ) -> AccountSessionModel {
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.invalid")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let model = AccountSessionModel(accountClient: client, tokenStore: tokenStore)
    let account = ClientAccount(
      userId: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
      username: "BaronessVex",
      currentSeasonElo: 1_284,
      lifetimeBestElo: 1_512,
      consentVersion: AccountHTTPClient.currentConsentVersion,
      requiredConsentVersion: AccountHTTPClient.currentConsentVersion,
      partyId: partyId
    )
    model.applyDebugSignedInSession(
      ClientAuthSession(
        sessionToken: "track4-test-token",
        expiresAt: Date().addingTimeInterval(3_600),
        account: account
      )
    )
    return model
  }

  private static func makeSampleOnlineBoard(
    banner: ClientMatchElectionBanner?,
    historyCount: Int = 0
  ) -> (MatchBoard, MatchState) {
    var rng = SeededRandomNumberGenerator(seed: 1926)
    let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
    var state = MatchState(
      p1Bases: .defaultSurrealProfile,
      p2Bases: .uniform(.conservative),
      rules: .v5Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.hornedUpID,
      p2PartyId: PoliticalPartyCatalog.taurineThicknecksID
    )
    for _ in 0..<historyCount {
      let turnIndex = state.history.count
      let p1Pick = state.p1Anchor.availableDialOptions.first ?? .liberal
      let p2Pick = state.p2Anchor.availableDialOptions.first ?? .conservative
      if let afterP1 = try? MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: p1Pick)
      ),
        let afterP2 = try? MatchReducer.reduce(
          state: afterP1.state,
          event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: p2Pick)
        )
      {
        state = afterP2.state
      }
    }
    let board = MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: .v5Online,
      opponentLook: .octopusDiva,
      opponentName: "MadameVelvet",
      yourUsername: "BaronessVex",
      opponentUsername: "MadameVelvet",
      isOnline: true,
      electionBanner: banner
    )
    return (board, state)
  }

  private static func completeQuickQuiz(_ flow: MatchFlowModel, answer: Ideology = .liberal) {
    flow.openAlignmentQuiz(questionsPerCategory: 1)
    while flow.screen == .quiz {
      flow.selectQuizAnswer(answer)
      flow.advanceQuiz()
    }
  }

  @Test(
    "LeagueViewModel loads Election tab, inspects cabinet leaders, guards out-of-order responses, and debug stage selects .election"
  )
  func leagueElectionTabCabinetInspectionAndRaceGuard() async {
    #expect(LeagueViewModel.formatElectoralVotes(bps: 0) == "0.0")
    #expect(LeagueViewModel.formatElectoralVotes(bps: 1_250) == "125.0")
    #expect(LeagueViewModel.formatElectoralVotes(bps: 1_675) == "167.5")
    #expect(LeagueViewModel.formatElectoralVotes(bps: 10_000) == "1000.0")

    let fixture = DebugLeagueFixtures.electionStandings
    #expect(fixture.standings.reduce(0) { $0 + $1.totalBps } == 10_000)

    let fetcher = InMemoryLeagueDataFetcher(electionStandings: .success(fixture))
    let model = LeagueViewModel(fetcher: fetcher)
    #expect(model.activeTab == .standings)

    await model.selectTabAndLoad(.election)
    #expect(model.activeTab == .election)
    #expect(model.electionStandings?.seasonId == "2026-Q4")
    #expect(model.electionStandings?.standings.count == 8)
    #expect(model.electionStandings?.standings.filter { !$0.meetsPrivacyThreshold }.count == 2)
    #expect(await fetcher.electionStandingsRequests.count == 1)

    // Cabinet inspection ignores Former Candidate and opens showcase for real leader.
    let former = ClientCabinetLeader(
      role: .vicePresident,
      userId: nil,
      username: "Former Candidate",
      cabinetScore: 1_400,
      seasonalElo: 1_250,
      publicNetVotes: 1_500,
      publicGEMatches: 30
    )
    model.inspectCabinetLeader(
      former, partyId: PoliticalPartyCatalog.taurineThicknecksID, seasonId: "2026-Q4"
    )
    #expect(model.inspectedShowcase == nil)

    let president = ClientCabinetLeader(
      role: .president,
      userId: nil,
      username: "BaronessVex",
      cabinetScore: 1_712,
      seasonalElo: 1_512,
      publicNetVotes: 5_000,
      publicGEMatches: 75,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    model.inspectCabinetLeader(
      president, partyId: PoliticalPartyCatalog.taurineThicknecksID, seasonId: "2026-Q4"
    )
    #expect(model.inspectedShowcase?.displayName == "BaronessVex")
    model.dismissShowcase()

    // Debug stage selects .election directly.
    model.resetOnSignOut()
    #expect(model.activeTab == .standings)
    model.applyDebugVisualStage("league-election")
    #expect(model.activeTab == .election)
    #expect(model.electionStandings?.seasonId == "2026-Q4")

    // Out-of-order response guard discards stale earlier Election fetch.
    let gated = Track4GatedElectionFetcher()
    let raceModel = LeagueViewModel(fetcher: gated)
    // selectTab(.election) kicks off fetch #0; a second refresh kicks off fetch #1.
    raceModel.selectTab(.election)
    for _ in 0..<40 where await gated.pendingCount() < 1 {
      try? await Task.sleep(for: .milliseconds(5))
    }
    let t2 = Task { await raceModel.refreshActiveTab() }
    for _ in 0..<40 where await gated.pendingCount() < 2 {
      try? await Task.sleep(for: .milliseconds(5))
    }

    let newer = ClientElectionStandings(
      seasonId: "2027-Q1",
      seasonEndsAt: fixture.seasonEndsAt,
      k2SlateSize: 100,
      k3SlateSize: 10,
      totalActiveVoters: fixture.totalActiveVoters,
      computedAt: fixture.computedAt,
      standings: fixture.standings,
      winningPartyId: fixture.winningPartyId,
      yourPartyId: fixture.yourPartyId,
      yourPublicNetVotes: fixture.yourPublicNetVotes,
      yourFriendNetVotes: fixture.yourFriendNetVotes,
      yourEffectiveVotes: fixture.yourEffectiveVotes,
      yourPublicGEMatches: fixture.yourPublicGEMatches,
      yourCabinetScore: fixture.yourCabinetScore,
      yourCaucusRank: fixture.yourCaucusRank,
      partySwitchStatus: fixture.partySwitchStatus
    )
    // Newer request (#1) resolves first...
    await gated.resume(index: 1, with: .success(newer))
    await t2.value
    #expect(raceModel.electionStandings?.seasonId == "2027-Q1")

    // ...late resolution of older request (#0) must NOT overwrite newer season.
    await gated.resume(index: 0, with: .success(fixture))
    try? await Task.sleep(for: .milliseconds(25))
    #expect(raceModel.electionStandings?.seasonId == "2027-Q1")
  }

  @Test(
    "Friend Challenge: conditional 304 poll, foreground resume, accepted-via-poll, cancel-vs-accept race, failed retry polling, and background mid-create guard"
  )
  func friendChallengeFullLifecycleAndEdgeCases() async {
    let transport = Track4MockHTTPTransport()
    let acceptedMatchId = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
    let raceMatchId = UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF")!
    let bgMatchId = UUID(uuidString: "CCCCCCCC-DDDD-EEEE-FFFF-000000000000")!

    let createJSON = """
      {
        "code": "K7M9PX",
        "shareUrl": "https://surrealpolitik.app/c/K7M9PX",
        "expiresAt": "2027-01-01T00:15:00Z",
        "starterEfficiencyBps": 10000,
        "starterEfficiencyTier": "full",
        "weeklyFriendMatchesUsed": 3,
        "weeklyFullCap": 10,
        "weeklyHardCap": 22
      }
      """

    await transport.stub(method: "POST", path: "/v1/challenges") { _ in
      HTTPResponse(statusCode: 200, body: Data(createJSON.utf8))
    }

    await transport.stub(method: "GET", path: "/v1/challenges/K7M9PX") { request in
      if request.value(forHTTPHeaderField: "If-None-Match") == "\"fc-open-1\"" {
        return HTTPResponse(statusCode: 304, body: Data(), headers: ["ETag": "\"fc-open-1\""])
      }
      let json = """
        {
          "code": "K7M9PX",
          "status": "open",
          "expiresAt": "2027-01-01T00:15:00Z",
          "efficiencyBps": 10000,
          "efficiencyTier": "full",
          "challengerUsername": "BaronessVex",
          "challengerPartyId": "horned_up"
        }
        """
      return HTTPResponse(
        statusCode: 200, body: Data(json.utf8), headers: ["ETag": "\"fc-open-1\""])
    }

    // 1. Create -> 304 conditional poll -> background stops -> foreground resumes polling.
    let model = Self.makeSignedInAccountModel(transport: transport)
    var detectedMatches: [UUID] = []
    model.onActiveMatchDetected = { detectedMatches.append($0) }

    model.requestFriendChallenge()
    #expect(model.activeModal == .friendChallenge)

    await model.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    #expect(model.activeFriendChallenge?.code == "K7M9PX")
    #expect(model.isPollingFriendChallenge == true)

    await model.pollActiveFriendChallengeOnce()
    await model.pollActiveFriendChallengeOnce()
    let gets = await transport.requests.filter {
      $0.method == "GET" && $0.path == "/v1/challenges/K7M9PX"
    }
    #expect(gets.count == 2)
    #expect(gets[0].ifNoneMatch == nil)
    #expect(gets[1].ifNoneMatch == "\"fc-open-1\"")

    model.handleAppBackground()
    #expect(model.isPollingFriendChallenge == false)

    // Returning to foreground restarts polling immediately!
    model.handleAppForeground()
    #expect(model.isPollingFriendChallenge == true)

    // 2. Failed accept (mistyped / 404) keeps surviving code polling!
    await transport.stub(method: "POST", path: "/v1/challenges/M2N3P4/accept") { _ in
      let err = """
        {"code": "challengeNotFound", "message": "Not found."}
        """
      return HTTPResponse(statusCode: 404, body: Data(err.utf8))
    }
    await model.acceptFriendChallenge(
      rawCode: "M2N3P4",
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    #expect(model.activeFriendChallenge?.code == "K7M9PX")
    #expect(model.isPollingFriendChallenge == true)

    // 3. Failed cancel (500) restarts polling on surviving code!
    await transport.stub(method: "DELETE", path: "/v1/challenges/K7M9PX") { _ in
      HTTPResponse(statusCode: 500, body: Data())
    }
    await model.cancelActiveFriendChallenge()
    #expect(model.activeFriendChallenge?.code == "K7M9PX")
    #expect(model.isPollingFriendChallenge == true)

    // 4. Cancel-vs-accept race: DELETE returns 404 challengeNotFound, status probe reveals accepted -> joins match!
    await transport.stub(method: "DELETE", path: "/v1/challenges/K7M9PX") { _ in
      let err = """
        {"code": "challengeNotFound", "message": "Not found."}
        """
      return HTTPResponse(statusCode: 404, body: Data(err.utf8))
    }
    await transport.stub(method: "GET", path: "/v1/challenges/K7M9PX") { _ in
      let acceptedJSON = """
        {
          "code": "K7M9PX",
          "status": "accepted",
          "expiresAt": "2027-01-01T00:15:00Z",
          "matchId": "\(raceMatchId.uuidString)",
          "efficiencyBps": 10000,
          "efficiencyTier": "full",
          "challengerUsername": "BaronessVex",
          "challengerPartyId": "horned_up"
        }
        """
      return HTTPResponse(statusCode: 200, body: Data(acceptedJSON.utf8))
    }
    await model.cancelActiveFriendChallenge()
    #expect(detectedMatches == [raceMatchId])
    #expect(model.activeFriendChallenge == nil)
    #expect(model.activeModal == nil)

    // 5. Accepted-via-poll closes modal and triggers onActiveMatchDetected!
    model.requestFriendChallenge()
    await transport.stub(method: "GET", path: "/v1/challenges/K7M9PX") { _ in
      let acceptedJSON = """
        {
          "code": "K7M9PX",
          "status": "accepted",
          "expiresAt": "2027-01-01T00:15:00Z",
          "matchId": "\(acceptedMatchId.uuidString)",
          "efficiencyBps": 10000,
          "efficiencyTier": "full",
          "challengerUsername": "BaronessVex",
          "challengerPartyId": "horned_up"
        }
        """
      return HTTPResponse(statusCode: 200, body: Data(acceptedJSON.utf8))
    }
    await model.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    await model.pollActiveFriendChallengeOnce()
    #expect(detectedMatches.last == acceptedMatchId)
    #expect(model.activeModal == nil)
    #expect(model.activeFriendChallenge == nil)

    // 6. Expired challenge on poll clears active challenge with notice.
    model.requestFriendChallenge()
    await transport.stub(method: "GET", path: "/v1/challenges/K7M9PX") { _ in
      let expiredJSON = """
        {
          "code": "K7M9PX",
          "status": "expired",
          "expiresAt": "2026-01-01T00:15:00Z",
          "efficiencyBps": 10000,
          "efficiencyTier": "full",
          "challengerUsername": "BaronessVex",
          "challengerPartyId": "horned_up"
        }
        """
      return HTTPResponse(statusCode: 200, body: Data(expiredJSON.utf8))
    }
    await model.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    await model.pollActiveFriendChallengeOnce()
    #expect(model.activeFriendChallenge == nil)
    #expect(model.friendChallengeNotice?.contains("expired") == true)

    // 7. Backgrounding before create finishes prevents polling in background.
    model.handleAppBackground()
    await model.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    #expect(model.activeFriendChallenge?.code == "K7M9PX")
    #expect(model.isPollingFriendChallenge == false)

    // 8. Foreground refresh finding activeMatchId closes Friend Challenge sheet BEFORE reconnecting!
    await transport.stub(method: "GET", path: "/v1/account") { _ in
      let accountJSON = """
        {
          "userId": "11111111-2222-3333-4444-555555555555",
          "username": "BaronessVex",
          "currentSeasonElo": 1284,
          "lifetimeBestElo": 1512,
          "consentVersion": \(AccountHTTPClient.currentConsentVersion),
          "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
          "activeMatchId": "\(bgMatchId.uuidString)",
          "partyId": "horned_up"
        }
        """
      return HTTPResponse(statusCode: 200, body: Data(accountJSON.utf8))
    }
    await model.refreshSessionOnForeground()
    #expect(model.activeModal == nil)
    #expect(model.activeFriendChallenge == nil)
    #expect(detectedMatches.last == bgMatchId)

    // 9. Token-missing sign-out via refreshSessionOnForeground clears challenge & switch state.
    let tokenStore = InMemoryTokenStore(initialToken: "track4-test-token")
    let signOutModel = Self.makeSignedInAccountModel(transport: transport, tokenStore: tokenStore)
    signOutModel.requestFriendChallenge()
    await signOutModel.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.hornedUpID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    #expect(signOutModel.activeFriendChallenge != nil)
    await tokenStore.clearToken()
    await signOutModel.refreshSessionOnForeground()
    #expect(signOutModel.isSignedIn == false)
    #expect(signOutModel.activeFriendChallenge == nil)
    #expect(signOutModel.partySwitchStatus == nil)
    #expect(signOutModel.isPollingFriendChallenge == false)

    // 10. Custom guest partyId persists across modal close/reopen without altering seasonal party.
    let guestPartyModel = Self.makeSignedInAccountModel(
      transport: transport,
      partyId: PoliticalPartyCatalog.hornedUpID
    )
    guestPartyModel.requestFriendChallenge()
    await guestPartyModel.createFriendChallenge(
      bases: .defaultSurrealProfile,
      partyId: PoliticalPartyCatalog.taurineThicknecksID,
      look: .boarMagnate,
      stageLook: .standardBroadsheet
    )
    #expect(guestPartyModel.account?.partyId == PoliticalPartyCatalog.hornedUpID)
    #expect(
      guestPartyModel.friendChallengeStatus?.challengerPartyId
        == PoliticalPartyCatalog.taurineThicknecksID
    )
    guestPartyModel.dismissModal()
    #expect(guestPartyModel.activeModal == nil)
    guestPartyModel.requestFriendChallenge()
    #expect(
      guestPartyModel.friendChallengeStatus?.challengerPartyId
        == PoliticalPartyCatalog.taurineThicknecksID
    )
  }

  @Test(
    "Party switch: filing freeze refusal preserves bases, same-party retention succeeds, switch syncs account, offline refuses, mid-flight sign-out drops stale result"
  )
  func partySwitchBehavioralMatrix() async {
    let transport = Track4MockHTTPTransport()

    // 1. Filing freeze refusal leaves BOTH partyId and playerBases untouched.
    await transport.stub(method: "PUT", path: "/v1/account/party") { _ in
      let json = """
        {
          "code": "filingFreezeActive",
          "message": "Party switching is frozen during the final 14 days of the season."
        }
        """
      return HTTPResponse(statusCode: 409, body: Data(json.utf8))
    }

    let account = Self.makeSignedInAccountModel(
      transport: transport,
      partyId: PoliticalPartyCatalog.hornedUpID
    )
    let flow = MatchFlowModel(
      rules: .v5Offline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    flow.onConfirmPartyRemote = { partyId, bases in
      if account.isSignedIn {
        return await account.switchPartyRemote(partyId: partyId, bases: bases)
      }
      if account.hasOfflineStoredSession {
        return .failure(.transportFailed("Offline: reconnect before switching parties."))
      }
      return .failure(.missingSessionToken)
    }
    flow.describePartySwitchError = { account.describePartySwitchError($0) }

    let initialBases = flow.playerBases
    let initialParty = flow.playerPartyId
    Self.completeQuickQuiz(flow, answer: .conservative)
    #expect(flow.screen == .quizResult)

    flow.confirmPartySelectionAndFinishQuiz()
    for _ in 0..<25 where flow.isSubmittingPartySelection {
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(flow.screen == .quizResult)
    #expect(flow.playerPartyId == initialParty)
    #expect(flow.playerBases == initialBases)
    #expect(flow.partySelectionError?.contains("final 14 days") == true)

    // 2. Keeping current party (`account.partyId == chosenId`) falls through to `PUT /v1/account/bases` and updates bases!
    await transport.stub(method: "PUT", path: "/v1/account/party") { _ in
      let json = """
        {"code": "partySwitchDenied", "message": "Party switch is not permitted right now."}
        """
      return HTTPResponse(statusCode: 409, body: Data(json.utf8))
    }
    // Select all .liberal so player qualifies for Honest Hairplugs; set account partyId to match chosen party!
    Self.completeQuickQuiz(flow, answer: .liberal)
    let chosenSameParty = PoliticalPartyCatalog.resolve(
      partyId: flow.selectedPartyIdInReveal,
      for: flow.latestQuizEvaluation!.profile
    ).id
    await transport.stub(method: "PUT", path: "/v1/account/bases") { _ in
      let json = """
        {"userId":"00000000-0000-0000-0000-000000000010","username":"Ada","currentSeasonElo":1250,"lifetimeBestElo":1250,"consentVersion":3,"requiredConsentVersion":3,"badges":[],"partyId":"\(chosenSameParty)"}
        """
      return HTTPResponse(statusCode: 200, body: Data(json.utf8))
    }
    let samePartyAccount = Self.makeSignedInAccountModel(
      transport: transport,
      partyId: chosenSameParty
    )
    flow.onConfirmPartyRemote = { partyId, bases in
      await samePartyAccount.switchPartyRemote(partyId: partyId, bases: bases)
    }
    flow.confirmPartySelectionAndFinishQuiz()
    for _ in 0..<25 where flow.isSubmittingPartySelection {
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(flow.screen == .home)
    #expect(flow.playerPartyId == chosenSameParty)
    #expect(TopicCategory.allCases.allSatisfy { flow.playerBases.base(for: $0) == .liberal })

    // 3. Successful server party switch syncs BOTH account.partyId and flow.playerPartyId.
    let targetParty = PoliticalPartyCatalog.taurineThicknecksID
    await transport.stub(method: "PUT", path: "/v1/account/party") { _ in
      let json = """
        {
          "partyId": "\(targetParty)",
          "switchKind": "mid_season",
          "partySwitchStatus": {
            "canSwitch": false,
            "denialReason": "already_used_mid_season_switch",
            "graceSwitchUsed": true,
            "midSeasonSwitchCount": 1,
            "filingFreezeActive": false,
            "daysUntilRollover": 40,
            "frontrunnerPartyId": "taurine_thicknecks"
          }
        }
        """
      return HTTPResponse(statusCode: 200, body: Data(json.utf8))
    }
    let switchAccount = Self.makeSignedInAccountModel(
      transport: transport,
      partyId: PoliticalPartyCatalog.hornedUpID
    )
    flow.onConfirmPartyRemote = { partyId, bases in
      await switchAccount.switchPartyRemote(partyId: partyId, bases: bases)
    }
    Self.completeQuickQuiz(flow, answer: .moderate)
    flow.selectPartyInReveal(targetParty)
    flow.confirmPartySelectionAndFinishQuiz()
    for _ in 0..<25 where flow.isSubmittingPartySelection {
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(flow.screen == .home)
    #expect(switchAccount.account?.partyId == targetParty)
    #expect(switchAccount.partySwitchStatus?.canSwitch == false)

    // 4. Mid-flight sign-out drops stale response without mutating local party/bases, and Retake is blocked while submitting.
    let midFlightBases = flow.playerBases
    let midFlightParty = flow.playerPartyId
    Self.completeQuickQuiz(flow, answer: .radical)
    flow.onConfirmPartyRemote = { _, _ in
      try? await Task.sleep(for: .milliseconds(80))
      return .success(
        ClientSwitchPartyResult(
          partyId: PoliticalPartyCatalog.witchesAndStitchesID,
          switchKind: "grace",
          partySwitchStatus: ClientPartySwitchStatus(
            canSwitch: true,
            denialReason: nil,
            graceSwitchUsed: true,
            midSeasonSwitchCount: 0,
            filingFreezeActive: false,
            daysUntilRollover: 45,
            frontrunnerPartyId: nil
          )
        )
      )
    }
    flow.confirmPartySelectionAndFinishQuiz()
    #expect(flow.isSubmittingPartySelection == true)
    // Retake must be ignored while in-flight.
    flow.retakeQuizFromReveal()
    #expect(flow.screen == .quizResult)
    // Sign-out terminates pending party switch cleanly.
    flow.handleOnlineSessionTerminated()
    try? await Task.sleep(for: .milliseconds(120))
    #expect(flow.isSubmittingPartySelection == false)
    #expect(flow.playerPartyId == midFlightParty)
    #expect(flow.playerBases == midFlightBases)

    // 5. Offline stored session refuses without silent local mutation.
    Self.completeQuickQuiz(flow, answer: .reactionary)
    flow.onConfirmPartyRemote = { _, _ in
      .failure(
        .transportFailed("You are offline. Reconnect before updating your seasonal party ticket."))
    }
    flow.confirmPartySelectionAndFinishQuiz()
    for _ in 0..<25 where flow.isSubmittingPartySelection {
      try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(flow.screen == .quizResult)
    #expect(flow.playerBases == midFlightBases)
    #expect(flow.partySelectionError != nil)
  }

  @Test(
    "Fake online driver drives election splash on .started and first .synced (Friend Match), clears on .resolved, and propagates electionResult on .finished"
  )
  func fakeDriverElectionSplashAndResultFlow() {
    let fakeOnline = Track4FakeOnlineDriver()
    let flow = MatchFlowModel(
      rules: .v5Online,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      onlineDriver: fakeOnline
    )
    flow.startOnlineMatch()

    // 1. General Election .started opens splash.
    let geBanner = ClientMatchElectionBanner(
      context: .generalElection,
      yourPartyRank: 6,
      opponentPartyRank: 1,
      winPartyVotes: 137,
      lossPartyVotes: -14
    )
    let (geBoard, geState) = Self.makeSampleOnlineBoard(banner: geBanner, historyCount: 0)
    fakeOnline.emit(.started(geBoard))
    #expect(flow.screen == .debate)
    #expect(flow.isShowingElectionSplash == true)
    #expect(flow.board?.electionBanner?.winPartyVotes == 137)

    // 2. .resolved automatically clears election splash so reveal is never blocked!
    let p1Pick = geState.p1Anchor.availableDialOptions.first ?? .liberal
    let p2Pick = geState.p2Anchor.availableDialOptions.first ?? .conservative
    let afterP1 = try! MatchReducer.reduce(
      state: geState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: p1Pick)
    )
    let afterP2 = try! MatchReducer.reduce(
      state: afterP1.state,
      event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: p2Pick)
    )
    let nextBoard = MatchBoard(
      visibleState: afterP2.state.visibleState(for: .playerOne),
      rules: .v5Online,
      opponentLook: .octopusDiva,
      opponentName: "MadameVelvet",
      isOnline: true,
      electionBanner: geBanner
    )
    let resolution = afterP2.resolution!.visible(for: .playerOne)
    fakeOnline.emit(.resolved(resolution, nextBoard))
    #expect(flow.isShowingElectionSplash == false)

    // 3. .finished propagates electionResult cleanly to matchEnding.
    let ending = MatchEnding(
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 30,
      opponentTotalHalfPoints: 22,
      yourRating: ClientRatingChange(before: 1_284, after: 1_308),
      electionResult: ClientMatchElectionResult(
        context: .generalElection,
        yourPartyVotesDelta: 137,
        yourPartyVotesTotal: 2_547,
        yourEffectiveVotes: 2_887,
        partyDisplayRankAfter: 4
      )
    )
    fakeOnline.emit(.finished(ending))
    #expect(flow.matchEnding?.electionResult?.yourPartyVotesDelta == 137)
    #expect(flow.matchEnding?.electionResult?.partyDisplayRankAfter == 4)

    // 4. Friend Match joins via .synced on Turn 0 -> shows splash ONCE, not again on reconnect .synced!
    flow.returnToHome()
    flow.startOnlineMatch()
    let friendBanner = ClientMatchElectionBanner(
      context: .friendMatch,
      yourPartyRank: 4,
      opponentPartyRank: 2,
      winPartyVotes: 115,
      lossPartyVotes: -10,
      friendEfficiencyBps: 10_000,
      friendEfficiencyTier: .full
    )
    let (friendBoard, _) = Self.makeSampleOnlineBoard(banner: friendBanner, historyCount: 0)
    fakeOnline.emit(.synced(friendBoard))
    #expect(flow.screen == .debate)
    #expect(flow.isShowingElectionSplash == true)
    #expect(flow.board?.electionBanner?.context == .friendMatch)

    flow.dismissElectionSplash()
    #expect(flow.isShowingElectionSplash == false)

    // Reconnect .synced on the same match must NOT pop the splash back up.
    fakeOnline.emit(.synced(friendBoard))
    #expect(flow.isShowingElectionSplash == false)
  }
}
