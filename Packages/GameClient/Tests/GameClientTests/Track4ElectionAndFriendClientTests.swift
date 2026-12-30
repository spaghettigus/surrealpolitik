import Foundation
import GameCore
import GameWire
import Testing
import os

@testable import GameClient

private struct Track4HTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

private final class Track4WSConnection: WebSocketConnection, Sendable {
  let inbound: AsyncStream<WebSocketInboundEvent>
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation

  init() {
    (inbound, continuation) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
  }

  func send(text: String) async throws {}
  func sendPing() async throws {}
  func close(code: UInt16?, reason: String?) async { continuation.finish() }

  func emit(_ message: ServerMessage, matchId: UUID, seq: Int) throws {
    let data = try WireJSON.makeEncoder().encode(
      WireEnvelope(matchId: matchId, seq: seq, message: message))
    continuation.yield(.text(String(decoding: data, as: UTF8.self), receivedAt: .now))
  }
}

private final class Track4WSTransport: WebSocketTransport, Sendable {
  private let connection = OSAllocatedUnfairLock<Track4WSConnection?>(initialState: nil)

  func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection {
    let next = Track4WSConnection()
    connection.withLock { $0 = next }
    return next
  }

  var latest: Track4WSConnection? { connection.withLock { $0 } }
}

@Suite("Track 4 Party Election & Friend Challenge Client")
struct Track4ElectionAndFriendClientTests {
  private static let date = Date(timeIntervalSince1970: 1_775_001_600)
  private static let matchId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
  private static let switchStatus = WirePartySwitchStatus(
    canSwitch: false, denialReason: .frontrunnerEmbargo, graceSwitchUsed: true,
    midSeasonSwitchCount: 0, filingFreezeActive: false, daysUntilRollover: 40,
    frontrunnerPartyId: "bleached_brass")

  private static func client(
    tokenStore: InMemoryTokenStore = InMemoryTokenStore(initialToken: "tok"),
    handler: @escaping @Sendable (URLRequest) async throws -> HTTPResponse
  ) throws -> AccountHTTPClient {
    AccountHTTPClient(
      baseURL: try #require(URL(string: "https://api.example.com")),
      transport: Track4HTTPTransport(handler: handler),
      tokenStore: tokenStore)
  }

  private static func ok<T: Encodable>(
    _ value: T, headers: [String: String] = [:]
  ) throws -> HTTPResponse {
    HTTPResponse(
      statusCode: 200, body: try WireJSON.makeEncoder().encode(value), headers: headers)
  }

  private static func expect(
    _ request: URLRequest, _ method: String, _ path: String
  ) {
    #expect(request.httpMethod == method)
    #expect(request.url?.path(percentEncoded: true) == path)
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
  }

  private static func body<T: Decodable>(_ request: URLRequest, as type: T.Type) throws -> T {
    try WireJSON.makeDecoder().decode(type, from: try #require(request.httpBody))
  }

  @Test("fetchElectionStandings queries the season and maps every level")
  func standings() async throws {
    let client = try Self.client { request in
      Self.expect(request, "GET", "/v1/elections/standings")
      let season = request.url?.query()
      return try Self.ok(
        ElectionStandingsResponse(
          seasonId: season ?? "current", seasonEndsAt: Self.date, k2SlateSize: 10,
          k3SlateSize: 3, totalActiveVoters: 42, computedAt: Self.date,
          standings: [
            WirePartyElectionStanding(
              partyId: "horned_up", displayRank: 1, multiplierRank: 2, activeMembers: 12,
              effectiveVotes: 900, tier1Bps: 450, tier2Bps: 500, tier3Bps: 300,
              totalBps: 1_250, meetsPrivacyThreshold: true,
              cabinetLeaders: [
                WireCabinetLeader(
                  role: .president, username: "Ada", cabinetScore: 1_420, seasonalElo: 1_400,
                  publicNetVotes: 500, publicGEMatches: 26, look: .boarMagnate)
              ])
          ],
          winningPartyId: "horned_up", yourPartyId: "bleached_brass", yourPublicNetVotes: 10,
          yourFriendNetVotes: 5, yourEffectiveVotes: 15, yourPublicGEMatches: 2,
          yourCabinetScore: 1_200, yourCaucusRank: 7, partySwitchStatus: Self.switchStatus))
    }

    #expect(try await client.fetchElectionStandings().seasonId == "current")
    let standings = try await client.fetchElectionStandings(seasonId: "2026-Q1")
    #expect(standings.seasonId == "season=2026-Q1")
    #expect(standings.winningPartyId == "horned_up")
    #expect(standings.yourCaucusRank == 7)
    #expect(standings.yourCabinetScore == 1_200)
    #expect(standings.standings.first?.multiplierRank == 2)
    #expect(standings.standings.first?.cabinetLeaders.first?.role == .president)
    #expect(standings.standings.first?.cabinetLeaders.first?.look == .boarMagnate)
    #expect(standings.partySwitchStatus.denialReason == .frontrunnerEmbargo)
    #expect(standings.partySwitchStatus.frontrunnerPartyId == "bleached_brass")
  }

  @Test("switchParty sends all seven bases and maps the result")
  func switchParty() async throws {
    let client = try Self.client { request in
      Self.expect(request, "PUT", "/v1/account/party")
      let sent = try Self.body(request, as: SwitchPartyRequest.self)
      #expect(sent.partyId == "horned_up")
      #expect(sent.bases == CategoryBaseProfile.uniform(.radical).bases)
      return try Self.ok(
        SwitchPartyResponse(
          partyId: "horned_up", switchKind: "mid_season", partySwitchStatus: Self.switchStatus))
    }
    let sparse = CategoryBaseProfile(bases: [:], defaultBase: .radical)
    let result = try await client.switchParty(partyId: "horned_up", bases: sparse)
    #expect(result.switchKind == "mid_season")
    #expect(result.partySwitchStatus.daysUntilRollover == 40)
  }

  @Test("createFriendChallenge posts the candidate and maps the code")
  func createChallenge() async throws {
    let client = try Self.client { request in
      Self.expect(request, "POST", "/v1/challenges")
      let sent = try Self.body(request, as: CreateFriendChallengeRequest.self)
      #expect(sent.look == .boarMagnate)
      #expect(sent.stageLook == .midnightGrandOpera)
      #expect(sent.bases.count == TopicCategory.allCases.count)
      return try Self.ok(
        CreateFriendChallengeResponse(
          code: "BCDFGH", shareUrl: "https://surrealpolitik.app/c/BCDFGH", expiresAt: Self.date,
          starterEfficiencyBps: 3_333, starterEfficiencyTier: .reduced,
          weeklyFriendMatchesUsed: 11, weeklyFullCap: 10, weeklyHardCap: 22))
    }
    let created = try await client.createFriendChallenge(
      bases: .uniform(.radical), partyId: "horned_up", look: .boarMagnate,
      stageLook: .midnightGrandOpera)
    #expect(created.code == "BCDFGH")
    #expect(created.starterEfficiencyTier == .reduced)
    #expect(created.expiresAt == Self.date)
    #expect(created.weeklyHardCap == 22)
  }

  @Test("Status poll normalizes the code, returns the ETag and maps 304 to notModified")
  func conditionalPoll() async throws {
    let client = try Self.client { request in
      Self.expect(request, "GET", "/v1/challenges/BCDFGH")
      if let tag = request.value(forHTTPHeaderField: "If-None-Match") {
        #expect(tag == "\"v1\"")
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        return HTTPResponse(statusCode: 304, body: Data())
      }
      return try Self.ok(
        FriendChallengeStatusResponse(
          code: "BCDFGH", status: .accepted, expiresAt: Self.date, matchId: Self.matchId,
          efficiencyBps: 0, efficiencyTier: .salonExhibition, challengerUsername: "Ada"),
        headers: ["Etag": "\"v1\""])
    }
    let first = try await client.fetchFriendChallengeStatus(code: " bcd-fgh ")
    guard case .updated(let snapshot, let etag) = first else {
      Issue.record("Expected an update, got \(first)")
      return
    }
    #expect(snapshot.status == .accepted)
    #expect(snapshot.matchId == Self.matchId)
    #expect(snapshot.efficiencyTier == .salonExhibition)
    #expect(etag == "\"v1\"")
    #expect(
      try await client.fetchFriendChallengeStatus(code: "BCDFGH", ifNoneMatch: etag)
        == .notModified)
  }

  @Test("A 304 nobody asked for is an error")
  func unsolicitedNotModified() async throws {
    let client = try Self.client { _ in HTTPResponse(statusCode: 304, body: Data()) }
    await #expect(throws: ClientHTTPError.unexpectedStatus(statusCode: 304, message: "")) {
      try await client.fetchFriendChallengeStatus(code: "BCDFGH")
    }
  }

  @Test("acceptFriendChallenge posts to the accept path and maps the banner")
  func acceptChallenge() async throws {
    let client = try Self.client { request in
      Self.expect(request, "POST", "/v1/challenges/BCDFGH/accept")
      let sent = try Self.body(request, as: AcceptFriendChallengeRequest.self)
      #expect(sent.partyId == "horned_up")
      return try Self.ok(
        AcceptFriendChallengeResponse(
          matchId: Self.matchId, efficiencyBps: 10_000, efficiencyTier: .full,
          electionBanner: WireMatchElectionBanner(
            context: .friendMatch, winPartyVotes: 100, lossPartyVotes: -2)))
    }
    let accepted = try await client.acceptFriendChallenge(
      code: "BCDFGH", bases: .uniform(.radical), partyId: "horned_up", look: .boarMagnate,
      stageLook: nil)
    #expect(accepted.matchId == Self.matchId)
    #expect(accepted.efficiencyTier == .full)
    #expect(accepted.electionBanner?.context == .friendMatch)
    #expect(accepted.electionBanner?.lossPartyVotes == -2)
  }

  @Test("cancelFriendChallenge deletes; a malformed code cannot escape its path segment")
  func cancelChallenge() async throws {
    let paths = OSAllocatedUnfairLock<[String]>(initialState: [])
    let client = try Self.client { request in
      #expect(request.httpMethod == "DELETE")
      paths.withLock { $0.append(request.url?.path(percentEncoded: true) ?? "") }
      return HTTPResponse(statusCode: 204, body: Data())
    }
    try await client.cancelFriendChallenge(code: "bcdfgh")
    try await client.cancelFriendChallenge(code: "../account")
    #expect(
      paths.withLock { $0 } == ["/v1/challenges/BCDFGH", "/v1/challenges/%2E%2E%2Faccount"])
  }

  @Test("Challenge errors arrive as named codes with the server's message")
  func namedErrorCodes() async throws {
    let client = try Self.client { _ in
      HTTPResponse(
        statusCode: 404,
        body: try WireJSON.makeEncoder().encode(
          HTTPErrorResponse(code: .challengeNotFound, message: "No such challenge.")))
    }
    await #expect(
      throws: ClientHTTPError.server(
        statusCode: 404, code: .challengeNotFound, retryAfter: nil,
        message: "No such challenge.")
    ) {
      try await client.cancelFriendChallenge(code: "BCDFGH")
    }
    #expect(ClientHTTPErrorCode(wire: .filingFreezeActive) == .filingFreezeActive)
    #expect(ClientHTTPErrorCode(wire: .frontrunnerEmbargo) == .unknown("frontrunner_embargo"))
  }

  @Test("A 401 on any new endpoint wipes the token")
  func unauthorizedWipesToken() async throws {
    typealias Call = @Sendable (AccountHTTPClient) async throws -> Void
    let calls: [Call] = [
      { _ = try await $0.fetchElectionStandings() },
      { _ = try await $0.switchParty(partyId: "horned_up", bases: .uniform(.radical)) },
      {
        _ = try await $0.createFriendChallenge(
          bases: .uniform(.radical), partyId: "horned_up", look: .boarMagnate, stageLook: nil)
      },
      { _ = try await $0.fetchFriendChallengeStatus(code: "BCDFGH", ifNoneMatch: "\"v1\"") },
      {
        _ = try await $0.acceptFriendChallenge(
          code: "BCDFGH", bases: .uniform(.radical), partyId: "horned_up", look: .boarMagnate,
          stageLook: nil)
      },
      { try await $0.cancelFriendChallenge(code: "BCDFGH") },
    ]
    for call in calls {
      let tokenStore = InMemoryTokenStore(initialToken: "tok")
      let client = try Self.client(tokenStore: tokenStore) { _ in
        HTTPResponse(statusCode: 401, body: Data())
      }
      await #expect(throws: ClientHTTPError.self) { try await call(client) }
      #expect(await tokenStore.loadToken() == nil)
    }
  }

  @Test("Hall of Fame maps Cabinet seats and the winning party")
  func hallOfFameCabinet() async throws {
    let client = try Self.client { _ in
      try Self.ok(
        HallOfFameResponse(
          seasonId: "2026-Q1", status: .final, availableSeasons: [],
          entries: [
            HallOfFameEntry(
              rank: 1, displayName: "Ada", isFormerCandidate: false,
              cabinetRole: .vicePresident, cabinetScore: 1_500)
          ],
          winningPartyId: "horned_up"))
    }
    let hall = try await client.fetchHallOfFame()
    #expect(hall.winningPartyId == "horned_up")
    #expect(hall.entries.first?.cabinetRole == .vicePresident)
    #expect(hall.entries.first?.cabinetScore == 1_500)
  }

  private static func setupAndProgress() -> (WireMatchSetup, WireMatchProgress) {
    let prompt = DebatePrompt(id: "m1", category: .monetarySurrealism, headline: "H", detail: "D")
    let state = MatchState(
      p1Bases: .uniform(.radical), p2Bases: .uniform(.conservative), rules: .v4Online,
      schedule: TopicSchedule(
        blocks: [TopicBlock(category: .monetarySurrealism, prompts: [prompt])],
        suddenDeathCategory: .monetarySurrealism, suddenDeathPrompts: [prompt]))
    let projected = WireProjector.setup(
      state: state, seat: .playerOne, yourLook: .boarMagnate, opponentLook: .vultureSenator)
    let setup = WireMatchSetup(
      rules: projected.rules, schedule: projected.schedule, yourLook: projected.yourLook,
      opponentLook: projected.opponentLook, yourBases: projected.yourBases,
      opponentBases: projected.opponentBases,
      electionBanner: WireMatchElectionBanner(
        context: .generalElection, yourPartyRank: 8, opponentPartyRank: 1, winPartyVotes: 150,
        lossPartyVotes: 0))
    return (setup, WireProjector.progress(state: state, seat: .playerOne))
  }

  @Test("The banner survives every board rebuild in the assembler")
  func bannerSurvivesRebuilds() throws {
    let (setup, progress) = Self.setupAndProgress()
    var assembler = WireStateAssembler()
    let started = assembler.assemble(
      setup: setup, progress: progress, history: [], receivedAt: .now)
    let banner = try #require(started.electionBanner)
    #expect(banner.context == .generalElection)
    #expect(banner.yourPartyRank == 8)
    #expect(assembler.applyOpponentPresence(isConnected: false)?.electionBanner == banner)
    #expect(assembler.applyOpponentLocked()?.electionBanner == banner)
    #expect(assembler.applyMoveAccepted(ideology: .radical)?.electionBanner == banner)

    let resolved = TurnResolved(
      result: WireTurnResult(
        turnIndex: 0, isSuddenDeath: false, category: .monetarySurrealism, promptId: "m1",
        yourBase: .radical, opponentBase: .conservative, yourMove: .radical,
        opponentMove: .liberal, yourAnchorAfter: .radical, opponentAnchorAfter: .liberal,
        yourDeltaHalfPoints: 4, opponentDeltaHalfPoints: 0, yourTotalHalfPoints: 4,
        opponentTotalHalfPoints: 0, winner: .you),
      progress: progress)
    #expect(
      assembler.apply(turnResolved: resolved, receivedAt: .now)?.1.electionBanner == banner)
    let finished = MatchFinished(
      outcome: .youWon, reason: .completed, forfeitedBy: nil, yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 0)
    #expect(assembler.apply(matchFinished: finished)?.electionBanner == banner)
  }

  @Test("The socket delivers the banner on start and the result on finish", .timeLimit(.minutes(1)))
  func socketDeliversBannerAndResult() async throws {
    let transport = Track4WSTransport()
    let tokenStore = InMemoryTokenStore(initialToken: "tok")
    let client = GameClient(
      websocketURL: try #require(URL(string: "wss://api.example.com/v1/ws")),
      wsTransport: transport,
      accountClient: try Self.client(tokenStore: tokenStore) { _ in
        HTTPResponse(statusCode: 200, body: Data())
      },
      tokenStore: tokenStore)
    await client.joinQueue(bases: .uniform(.radical), look: .boarMagnate)
    let connection = try #require(transport.latest)
    let (setup, progress) = Self.setupAndProgress()
    try connection.emit(
      .matchFound(MatchFound(setup: setup, progress: progress)), matchId: Self.matchId, seq: 1)
    try connection.emit(
      .matchFinished(
        MatchFinished(
          outcome: .youWon, reason: .completed, forfeitedBy: nil, yourTotalHalfPoints: 4,
          opponentTotalHalfPoints: 0,
          electionResult: WireMatchElectionResult(
            context: .generalElection, yourPartyVotesDelta: 150, yourPartyVotesTotal: 250,
            yourEffectiveVotes: 250, partyDisplayRankAfter: 7))),
      matchId: Self.matchId, seq: 2)

    var banner: ClientMatchElectionBanner?
    for await event in client.events {
      if case .started(let board) = event { banner = board.electionBanner }
      if case .finished(let ending) = event {
        #expect(ending.electionResult?.yourPartyVotesDelta == 150)
        #expect(ending.electionResult?.partyDisplayRankAfter == 7)
        break
      }
    }
    #expect(banner?.winPartyVotes == 150)
    await client.close()
  }
}
