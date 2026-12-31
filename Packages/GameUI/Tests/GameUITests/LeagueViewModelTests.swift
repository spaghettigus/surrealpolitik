import Foundation
import GameClient
import GameCore
import GameUI
import Testing

private actor AsyncGate {
  private var isOpen = false
  private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
  private var entered = false
  private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

  func waitToPass() async {
    entered = true
    let waiters = enteredWaiters
    enteredWaiters.removeAll()
    for waiter in waiters {
      waiter.resume()
    }
    if isOpen { return }
    await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        if isOpen {
          continuation.resume()
        } else {
          releaseWaiters.append(continuation)
        }
      }
    } onCancel: {
      Task { await self.open() }
    }
  }

  func waitUntilEntered() async {
    if entered { return }
    await withCheckedContinuation { continuation in
      if entered {
        continuation.resume()
      } else {
        enteredWaiters.append(continuation)
      }
    }
  }

  func open() {
    isOpen = true
    let waiters = releaseWaiters
    releaseWaiters.removeAll()
    for waiter in waiters {
      waiter.resume()
    }
  }
}

private actor GatedLeagueDataFetcher: LeagueDataFetching {
  private var leaderboardGate: AsyncGate?
  private var hallGates: [String?: AsyncGate] = [:]
  private var metaGates: [String?: AsyncGate] = [:]

  private var leaderboardResult: Result<ClientLeaderboard, ClientHTTPError>
  private var hallResults: [String?: Result<ClientHallOfFame, ClientHTTPError>]
  private var defaultHallResult: Result<ClientHallOfFame, ClientHTTPError>
  private var metaResults: [String?: Result<ClientMetaReports, ClientHTTPError>]
  private var defaultMetaResult: Result<ClientMetaReports, ClientHTTPError>

  private(set) var leaderboardCallCount: Int = 0
  private(set) var hallRequests: [String?] = []
  private(set) var metaRequests: [String?] = []

  init(
    leaderboard: Result<ClientLeaderboard, ClientHTTPError> = .failure(.missingSessionToken),
    hallOfFame: Result<ClientHallOfFame, ClientHTTPError> = .failure(.missingSessionToken),
    hallOfFameBySeason: [String?: Result<ClientHallOfFame, ClientHTTPError>] = [:],
    metaReports: Result<ClientMetaReports, ClientHTTPError> = .failure(.missingSessionToken),
    metaReportsBySeason: [String?: Result<ClientMetaReports, ClientHTTPError>] = [:]
  ) {
    self.leaderboardResult = leaderboard
    self.defaultHallResult = hallOfFame
    self.hallResults = hallOfFameBySeason
    self.defaultMetaResult = metaReports
    self.metaResults = metaReportsBySeason
  }

  func setLeaderboardGate(_ gate: AsyncGate?) {
    leaderboardGate = gate
  }

  func setHallGate(_ gate: AsyncGate?, for seasonId: String?) {
    hallGates[seasonId] = gate
  }

  func setMetaGate(_ gate: AsyncGate?, for seasonId: String?) {
    metaGates[seasonId] = gate
  }

  func setLeaderboardResult(_ result: Result<ClientLeaderboard, ClientHTTPError>) {
    leaderboardResult = result
  }

  func setHallResult(_ result: Result<ClientHallOfFame, ClientHTTPError>, for seasonId: String?) {
    hallResults[seasonId] = result
  }

  func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard {
    leaderboardCallCount += 1
    if let gate = leaderboardGate {
      await gate.waitToPass()
    }
    if Task.isCancelled {
      throw .transportFailed("cancelled")
    }
    return try leaderboardResult.get()
  }

  func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame {
    hallRequests.append(seasonId)
    if let gate = hallGates[seasonId] {
      await gate.waitToPass()
    }
    if Task.isCancelled {
      throw .transportFailed("cancelled")
    }
    let result = hallResults[seasonId] ?? defaultHallResult
    return try result.get()
  }

  func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports {
    metaRequests.append(seasonId)
    if let gate = metaGates[seasonId] {
      await gate.waitToPass()
    }
    if Task.isCancelled {
      throw .transportFailed("cancelled")
    }
    let result = metaResults[seasonId] ?? defaultMetaResult
    return try result.get()
  }
}

private actor StubOnlineMatchClient: OnlineMatchClient {
  nonisolated let events: AsyncStream<ClientMatchEvent>
  private let continuation: AsyncStream<ClientMatchEvent>.Continuation

  init() {
    let (stream, continuation) = AsyncStream.makeStream(of: ClientMatchEvent.self)
    self.events = stream
    self.continuation = continuation
  }

  func emit(_ event: ClientMatchEvent) {
    continuation.yield(event)
  }

  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook, stageLook: StageLook?) async {}
  func leaveQueue() async {}
  func submitMove(turnIndex: Int, ideology: Ideology) async {}
  func quitMatch() async {}
  func reconnectToActiveMatch() async {}
  func handleAppBackground() async {}
  func handleAppForeground() async {}
  func close() async {}
}

private actor SendableCounter {
  private var count = 0
  func increment() -> Int {
    count += 1
    return count
  }
}

private struct StubHTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

@MainActor
@Suite("LeagueViewModel, Phase 8 Flow Wiring, and Account Badges")
struct LeagueViewModelTests {
  private static func makeLeaderboard(
    rank: Int?,
    matchesPlayed: Int,
    minimumMatches: Int = 5,
    currentElo: Int = 1_284,
    bestElo: Int = 1_512
  ) -> ClientLeaderboard {
    ClientLeaderboard(
      seasonId: "2026-Q4",
      seasonEndsAt: Date(timeIntervalSince1970: 1_798_761_600),
      minimumMatches: minimumMatches,
      entries: [
        ClientSeasonStandingEntry(
          rank: 1, username: "MadameVelvet", currentSeasonElo: 1_492, lifetimeBestElo: 1_518,
          matchesPlayed: 38
        )
      ],
      yourStanding: ClientYourStanding(
        rank: rank,
        username: "BaronessVex",
        currentSeasonElo: currentElo,
        lifetimeBestElo: bestElo,
        matchesPlayed: matchesPlayed,
        minimumMatches: minimumMatches
      )
    )
  }

  private static func makeHall(
    seasonId: String,
    status: ClientHallOfFameStatus = .final
  ) -> ClientHallOfFame {
    ClientHallOfFame(
      seasonId: seasonId,
      status: status,
      availableSeasons: ["2026-Q4", "2026-Q3", "2026-Q2"],
      entries: status == .final
        ? [
          ClientHallOfFameEntry(
            rank: 1,
            displayName: "BaronessVex",
            isFormerCandidate: false,
            finalElo: 1_512,
            look: .boarMagnate,
            badge: .seasonChampion
          ),
          ClientHallOfFameEntry(
            rank: 5,
            displayName: "Former Candidate",
            isFormerCandidate: true,
            finalElo: nil,
            look: nil,
            badge: nil
          ),
        ]
        : []
    )
  }

  @Test("Qualification boundary: 4 matches unranked, 5 matches nil rank is ranked outside top 100")
  func qualificationBoundary() async {
    let fourUnranked = Self.makeLeaderboard(rank: nil, matchesPlayed: 4)
    let fiveOutsideTop100 = Self.makeLeaderboard(rank: nil, matchesPlayed: 5)
    let fiveRanked = Self.makeLeaderboard(rank: 14, matchesPlayed: 5)

    let fetcher = InMemoryLeagueDataFetcher(leaderboard: .success(fourUnranked))
    let model = LeagueViewModel(fetcher: fetcher)
    await model.loadInitialIfNeeded()

    #expect(model.isQualifiedForStandings == false)
    #expect(model.isOutsideTopHundred == false)
    #expect(model.remainingQualificationMatches == 1)

    await fetcher.setLeaderboardResult(.success(fiveOutsideTop100))
    await model.refreshActiveTab()
    #expect(model.isQualifiedForStandings == true)
    #expect(model.isOutsideTopHundred == true)
    #expect(model.remainingQualificationMatches == 0)

    await fetcher.setLeaderboardResult(.success(fiveRanked))
    await model.refreshActiveTab()
    #expect(model.isQualifiedForStandings == true)
    #expect(model.isOutsideTopHundred == false)
    #expect(model.remainingQualificationMatches == 0)
  }

  @Test("D1: invalidateAfterMatch, staleness clock, and refreshActiveTab refetch fresh data")
  func stalenessAndInvalidationRefetch() async {
    var currentDate = Date(timeIntervalSince1970: 1_700_000_000)
    let firstBoard = Self.makeLeaderboard(rank: 14, matchesPlayed: 12, currentElo: 1_284)
    let secondBoard = Self.makeLeaderboard(rank: 12, matchesPlayed: 13, currentElo: 1_302)
    let thirdBoard = Self.makeLeaderboard(rank: 11, matchesPlayed: 14, currentElo: 1_318)

    let fetcher = GatedLeagueDataFetcher(leaderboard: .success(firstBoard))
    let model = LeagueViewModel(
      fetcher: fetcher,
      nowProvider: { currentDate },
      staleInterval: 60
    )

    await model.loadInitialIfNeeded()
    #expect(model.leaderboard == firstBoard)
    #expect(await fetcher.leaderboardCallCount == 1)

    // Still fresh (< 60s): loadInitialIfNeeded does not refetch.
    currentDate = currentDate.addingTimeInterval(30)
    await model.loadInitialIfNeeded()
    #expect(await fetcher.leaderboardCallCount == 1)

    // After invalidateAfterMatch(): loadInitialIfNeeded refetches immediately.
    await fetcher.setLeaderboardResult(.success(secondBoard))
    model.invalidateAfterMatch()
    await model.loadInitialIfNeeded()
    #expect(model.leaderboard == secondBoard)
    #expect(await fetcher.leaderboardCallCount == 2)

    // After 60s elapsed: loadInitialIfNeeded refetches automatically.
    await fetcher.setLeaderboardResult(.success(thirdBoard))
    currentDate = currentDate.addingTimeInterval(61)
    await model.loadInitialIfNeeded()
    #expect(model.leaderboard == thirdBoard)
    #expect(await fetcher.leaderboardCallCount == 3)

    // Explicit refreshActiveTab always refetches even while fresh.
    await model.refreshActiveTab()
    #expect(await fetcher.leaderboardCallCount == 4)
  }

  @Test("D4: concurrent tab switch preserves Standings when switching to Hall of Fame")
  func concurrentTabSwitchPreservesStandings() async {
    let standingsBoard = Self.makeLeaderboard(rank: 14, matchesPlayed: 12)
    let hallQ3 = Self.makeHall(seasonId: "2026-Q3")
    let standingsGate = AsyncGate()

    let fetcher = GatedLeagueDataFetcher(
      leaderboard: .success(standingsBoard),
      hallOfFame: .success(hallQ3)
    )
    await fetcher.setLeaderboardGate(standingsGate)

    let model = LeagueViewModel(fetcher: fetcher)
    let standingsTask = Task { await model.loadInitialIfNeeded() }
    await standingsGate.waitUntilEntered()
    #expect(model.isLoadingStandings == true)
    #expect(model.isLoading == true)

    // Switch to Hall of Fame while Standings is still in-flight.
    await model.selectTabAndLoad(.hallOfFame)
    #expect(model.activeTab == .hallOfFame)
    #expect(model.hallOfFame == hallQ3)
    #expect(model.isLoadingHall == false)
    #expect(model.isLoadingStandings == true)

    // Release Standings; per-tab generation preserves its response!
    await standingsGate.open()
    await standingsTask.value
    #expect(model.leaderboard == standingsBoard)
    #expect(model.isLoadingStandings == false)
    #expect(model.hallOfFame == hallQ3)
  }

  @Test("D4: rapid season switch discards stale earlier response and failure keeps picker aligned")
  func rapidSeasonSwitchAndFailureSafety() async {
    let q3 = Self.makeHall(seasonId: "2026-Q3")
    let q2 = Self.makeHall(seasonId: "2026-Q2")
    let q4Closing = Self.makeHall(seasonId: "2026-Q4", status: .closing)
    let q2Gate = AsyncGate()

    let fetcher = GatedLeagueDataFetcher(
      hallOfFame: .success(q3),
      hallOfFameBySeason: [
        "2026-Q3": .success(q3),
        "2026-Q2": .success(q2),
        "2026-Q4": .success(q4Closing),
      ]
    )
    let model = LeagueViewModel(fetcher: fetcher)
    await model.selectTabAndLoad(.hallOfFame)
    #expect(model.selectedHallSeasonId == "2026-Q3")

    // Start slow Q2 switch, then rapidly switch to Q4 before Q2 returns.
    await fetcher.setHallGate(q2Gate, for: "2026-Q2")
    let q2Task = Task { await model.selectHallSeasonAndLoad("2026-Q2") }
    await q2Gate.waitUntilEntered()

    await model.selectHallSeasonAndLoad("2026-Q4")
    #expect(model.hallOfFame?.seasonId == "2026-Q4")
    #expect(model.selectedHallSeasonId == "2026-Q4")

    // Late Q2 response arrives after Q4 and must be discarded!
    await q2Gate.open()
    await q2Task.value
    #expect(model.hallOfFame?.seasonId == "2026-Q4")
    #expect(model.selectedHallSeasonId == "2026-Q4")

    // Failed season switch keeps selectedHallSeasonId on Q4.
    // Pull-to-refresh (refreshActiveTab) must refresh the displayed season (Q4),
    // while explicit Retry (retryActiveTab) targets the failed season (Q2).
    await fetcher.setHallGate(nil, for: "2026-Q2")
    await fetcher.setHallResult(.failure(.transportFailed("offline")), for: "2026-Q2")
    await model.selectHallSeasonAndLoad("2026-Q2")
    #expect(model.selectedHallSeasonId == "2026-Q4")
    #expect(model.hallOfFame?.seasonId == "2026-Q4")
    #expect(model.failedHallSeasonId == "2026-Q2")
    #expect(model.errorMessage != nil)

    await fetcher.setHallResult(.success(q2), for: "2026-Q2")
    await model.refreshActiveTab()
    #expect(model.hallOfFame?.seasonId == "2026-Q4")
    #expect(model.selectedHallSeasonId == "2026-Q4")

    // Fail Q2 again, then verify explicit retryActiveTab targets Q2.
    await fetcher.setHallResult(.failure(.transportFailed("offline")), for: "2026-Q2")
    await model.selectHallSeasonAndLoad("2026-Q2")
    #expect(model.failedHallSeasonId == "2026-Q2")

    await fetcher.setHallResult(.success(q2), for: "2026-Q2")
    await model.retryActiveTab()
    #expect(model.hallOfFame?.seasonId == "2026-Q2")
    #expect(model.selectedHallSeasonId == "2026-Q2")
    #expect(model.failedHallSeasonId == nil)
    #expect(model.errorMessage == nil)
  }

  @Test("D4/D5: production selectTab queued task is cancelled cleanly on resetOnSignOut")
  func productionSelectTabCancelledOnSignOut() async {
    let gate = AsyncGate()
    let fetcher = GatedLeagueDataFetcher(
      metaReports: .failure(.missingSessionToken)
    )
    await fetcher.setMetaGate(gate, for: nil)

    let model = LeagueViewModel(fetcher: fetcher)
    var unauthorizedCalls = 0
    model.onUnauthorized = { unauthorizedCalls += 1 }

    // Calls the production fire-and-forget selectTab(_:) intent, then immediately signs out.
    model.selectTab(.reports)
    model.resetOnSignOut()
    await gate.open()
    await Task.yield()

    #expect(model.activeTab == .standings)
    #expect(model.metaReports == nil)
    #expect(model.errorMessage == nil)
    #expect(unauthorizedCalls == 0)
  }

  @Test("D3: cancelled fetch does not surface an errorMessage")
  func cancelledFetchDoesNotSetError() async {
    let gate = AsyncGate()
    let fetcher = GatedLeagueDataFetcher(
      leaderboard: .success(Self.makeLeaderboard(rank: 14, matchesPlayed: 12))
    )
    await fetcher.setLeaderboardGate(gate)

    let model = LeagueViewModel(fetcher: fetcher)
    let task = Task { await model.loadInitialIfNeeded() }
    await gate.waitUntilEntered()
    task.cancel()
    await task.value

    #expect(model.errorMessage == nil)
    #expect(model.leaderboard == nil)
    #expect(model.isLoadingStandings == false)
  }

  @Test("D5: sign-out mid-fetch cancels and discards in-flight response cleanly")
  func signOutMidFetchDiscardsResponse() async {
    let gate = AsyncGate()
    let board = Self.makeLeaderboard(rank: 14, matchesPlayed: 12)
    let fetcher = GatedLeagueDataFetcher(leaderboard: .success(board))
    await fetcher.setLeaderboardGate(gate)

    let model = LeagueViewModel(fetcher: fetcher)
    let task = Task { await model.loadInitialIfNeeded() }
    await gate.waitUntilEntered()

    model.resetOnSignOut()
    await gate.open()
    await task.value

    #expect(model.leaderboard == nil)
    #expect(model.errorMessage == nil)
    #expect(model.isLoadingStandings == false)
  }

  @Test("Unauthorized, invalidToken, and missingSessionToken all invoke onUnauthorized with copy")
  func unauthorizedVariantsInvokeCallback() async {
    let fetcher = InMemoryLeagueDataFetcher()
    let model = LeagueViewModel(fetcher: fetcher)
    var unauthorizedCount = 0
    model.onUnauthorized = { unauthorizedCount += 1 }

    await fetcher.setLeaderboardResult(
      .failure(.server(statusCode: 401, code: .unauthorized, retryAfter: nil, message: nil))
    )
    await model.refreshActiveTab()
    #expect(unauthorizedCount == 1)
    #expect(model.errorMessage == "Your session expired. Sign in again to view the League.")

    await fetcher.setLeaderboardResult(
      .failure(.server(statusCode: 401, code: .invalidToken, retryAfter: nil, message: nil))
    )
    await model.refreshActiveTab()
    #expect(unauthorizedCount == 2)
    #expect(model.errorMessage == "Your session expired. Sign in again to view the League.")

    await fetcher.setLeaderboardResult(.failure(.missingSessionToken))
    await model.refreshActiveTab()
    #expect(unauthorizedCount == 3)
    #expect(model.errorMessage == "Sign in with Apple to view the League.")
  }

  @Test("Meta Reports computes matrix, loyalty multipliers, pick speed, duplicate keys, and parts")
  func metaReportsMathAndFormatting() async {
    let cell = ClientMatchupMatrixCell(
      pick: .radical,
      opponent: .liberal,
      picks: 100,
      turnWins: 100,
      halfPoints: 300,
      matchWins: 58,
      matchDraws: 7
    )
    let reports = ClientMetaReports(
      seasonId: "2026-Q4",
      availableSeasons: ["2026-Q4", "2026-Q3"],
      distinctPlayers: 50,
      minimumPlayers: 10,
      isAvailable: true,
      matchupMatrix: [cell],
      baseLoyalty: [
        ClientBaseLoyaltyBucket(
          distance: 0, picks: 10, turnWins: 5, ties: 1, halfPoints: 20, matchWins: 5
        ),
        // Duplicate distance key must safely keep latest instead of trapping
        ClientBaseLoyaltyBucket(
          distance: 0, picks: 60, turnWins: 30, ties: 10, halfPoints: 120, matchWins: 36
        ),
        ClientBaseLoyaltyBucket(
          distance: 1, picks: 40, turnWins: 18, ties: 8, halfPoints: 36, matchWins: 20
        ),
      ],
      pickSpeed: [
        ClientPickSpeedBucket(secondBucket: -1, picks: 10),
        ClientPickSpeedBucket(secondBucket: 3, picks: 5),
        // Duplicate bucket key must safely keep latest instead of trapping
        ClientPickSpeedBucket(secondBucket: 3, picks: 40),
        ClientPickSpeedBucket(secondBucket: 15, picks: 20),
      ],
      popularParts: [
        ClientPopularPartCount(slot: "head", value: "boar", players: 25, matches: 100),
        ClientPopularPartCount(slot: "head", value: "octopus", players: 10, matches: 40),
        ClientPopularPartCount(slot: "hat", value: "top_hat", players: 20, matches: 80),
      ]
    )

    let fetcher = InMemoryLeagueDataFetcher(metaReports: .success(reports))
    let model = LeagueViewModel(fetcher: fetcher)
    await model.selectTabAndLoad(.reports)

    #expect(model.selectedMatrixPair == MatrixPair(pick: .radical, opponent: .liberal))
    #expect(model.matchupRelation(pick: .radical, opponent: .liberal) == .defeats)
    #expect(model.matchupRelation(pick: .radical, opponent: .radical) == .tie)
    #expect(model.matchupRelation(pick: .liberal, opponent: .radical) == .defeatedBy)
    #expect(model.matchupRelation(pick: .moderate, opponent: .radical) == .defeats)
    #expect(model.matchupRelation(pick: .moderate, opponent: .reactionary) == .defeats)
    #expect(model.matchupRelation(pick: .moderate, opponent: .liberal) == .defeatedBy)
    #expect(model.matchupRelation(pick: .liberal, opponent: .conservative) == .clash)
    #expect(model.matchupRelation(pick: .radical, opponent: .reactionary) == .clash)
    #expect(model.matchWinRatePercent(for: cell) == 58)
    #expect(model.averagePointsText(for: cell) == "+1.50")
    #expect(model.matchLosses(for: cell) == 35)
    #expect(model.sortedLoyaltyBuckets.count == 3)
    #expect(model.loyaltySharePercent(for: model.sortedLoyaltyBuckets[0]) == 60)
    #expect(model.loyaltyAveragePointsText(for: model.sortedLoyaltyBuckets[0]) == "+1.00")
    #expect(model.normalizedPickSpeedBuckets.count == 17)
    #expect(model.pickSpeedPeakBucket?.secondBucket == 3)
    #expect(model.pickSpeedMedianBucket == 3)
    #expect(LeagueViewModel.loyaltyTitle(for: 0) == "Own Stance (2×)")
    #expect(LeagueViewModel.loyaltyTitle(for: 1) == "Neighbor (1×)")
    #expect(LeagueViewModel.loyaltyTitle(for: 2) == "Opposite (0.5×)")
    #expect(LeagueViewModel.formatElo(1_512) == "1,512")

    #expect(model.filteredPopularParts.map(\.value) == ["boar", "octopus"])
    #expect(model.partSharePercent(for: model.filteredPopularParts[0]) == 50)
    model.selectPartSlot(.hat)
    #expect(model.filteredPopularParts.map(\.value) == ["top_hat"])
  }

  @Test("D2: post-match previousLifetimeBestElo and applyFinishedMatchRating across two matches")
  func postMatchCareerBestAcrossTwoMatches() async {
    let tokenStore = InMemoryTokenStore()
    await tokenStore.saveToken("tok")
    let accountJSON = Data(
      """
      {
        "userId": "00000000-0000-0000-0000-000000000001",
        "username": "BaronessVex",
        "currentSeasonElo": 1300,
        "lifetimeBestElo": 1310,
        "consentVersion": \(AccountHTTPClient.currentConsentVersion),
        "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
        "activeMatchId": null
      }
      """.utf8
    )
    let counter = SendableCounter()
    let transport = StubHTTPTransport { _ in
      if await counter.increment() == 1 {
        return HTTPResponse(statusCode: 200, body: accountJSON)
      }
      throw ClientHTTPError.transportFailed("offline")
    }
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.test")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let accountModel = AccountSessionModel(accountClient: client, tokenStore: tokenStore)
    await accountModel.refreshSessionOnForeground()
    #expect(accountModel.account?.lifetimeBestElo == 1_310)

    let leagueFetcher = GatedLeagueDataFetcher(
      leaderboard: .success(Self.makeLeaderboard(rank: 14, matchesPlayed: 12))
    )
    let leagueModel = LeagueViewModel(fetcher: leagueFetcher)
    await leagueModel.loadInitialIfNeeded()
    #expect(await leagueFetcher.leaderboardCallCount == 1)

    let matchClient = StubOnlineMatchClient()
    let driver = OnlineMatchDriver(client: matchClient)
    let flowModel = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      onlineDriver: driver
    )
    flowModel.currentLifetimeBestElo = { accountModel.account?.lifetimeBestElo }
    flowModel.onOnlineMatchFinished = { change in
      accountModel.applyFinishedMatchRating(change)
      leagueModel.invalidateAfterMatch()
    }

    // Match 1: 1300 -> 1320 (previous best 1310) => NEW CAREER BEST
    flowModel.startOnlineMatch()
    let finished1 = AsyncGate()
    let originalCallback = flowModel.onOnlineMatchFinished
    flowModel.onOnlineMatchFinished = { change in
      originalCallback?(change)
      Task { await finished1.open() }
    }

    await matchClient.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .completed,
          forfeitedBy: nil,
          yourTotalHalfPoints: 14,
          opponentTotalHalfPoints: 9,
          yourRating: ClientRatingChange(before: 1_300, after: 1_320)
        )
      )
    )
    await finished1.waitToPass()

    #expect(flowModel.matchEnding?.previousLifetimeBestElo == 1_310)
    #expect(flowModel.matchEnding?.yourRating?.after == 1_320)
    #expect(
      (flowModel.matchEnding?.yourRating?.after ?? 0)
        > (flowModel.matchEnding?.previousLifetimeBestElo ?? Int.max)
    )
    #expect(accountModel.account?.currentSeasonElo == 1_320)
    #expect(accountModel.account?.lifetimeBestElo == 1_320)

    // League was invalidated after Match 1, so next loadInitialIfNeeded refetches.
    await leagueModel.loadInitialIfNeeded()
    #expect(await leagueFetcher.leaderboardCallCount == 2)

    // Match 2: 1320 -> 1315 (previous best 1320) => NOT new career best
    let finished2 = AsyncGate()
    flowModel.onOnlineMatchFinished = { change in
      originalCallback?(change)
      Task { await finished2.open() }
    }
    await matchClient.emit(
      .finished(
        ClientMatchFinished(
          outcome: .opponentWon,
          reason: .completed,
          forfeitedBy: nil,
          yourTotalHalfPoints: 6,
          opponentTotalHalfPoints: 12,
          yourRating: ClientRatingChange(before: 1_320, after: 1_315)
        )
      )
    )
    await finished2.waitToPass()

    #expect(flowModel.matchEnding?.previousLifetimeBestElo == 1_320)
    #expect(flowModel.matchEnding?.yourRating?.after == 1_315)
    #expect(
      !((flowModel.matchEnding?.yourRating?.after ?? 0)
        > (flowModel.matchEnding?.previousLifetimeBestElo ?? Int.max))
    )
    #expect(accountModel.account?.currentSeasonElo == 1_315)
    #expect(accountModel.account?.lifetimeBestElo == 1_320)

    driver.leave()
  }

  @Test("D5: AccountSessionModel foreground refresh invokes onSignedOut when token is missing")
  func foregroundRefreshInvokesOnSignedOut() async {
    let tokenStore = InMemoryTokenStore()
    await tokenStore.saveToken("tok")
    let accountJSON = Data(
      """
      {
        "userId": "00000000-0000-0000-0000-000000000001",
        "username": "BaronessVex",
        "currentSeasonElo": 1284,
        "lifetimeBestElo": 1512,
        "consentVersion": \(AccountHTTPClient.currentConsentVersion),
        "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
        "activeMatchId": null
      }
      """.utf8
    )
    let counter = SendableCounter()
    let transport = StubHTTPTransport { _ in
      if await counter.increment() == 1 {
        return HTTPResponse(statusCode: 200, body: accountJSON)
      }
      throw ClientHTTPError.transportFailed("offline")
    }
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.test")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let accountModel = AccountSessionModel(accountClient: client, tokenStore: tokenStore)
    await accountModel.refreshSessionOnForeground()
    #expect(accountModel.isSignedIn == true)

    var signedOutCount = 0
    accountModel.onSignedOut = { signedOutCount += 1 }

    // Clear token store while sessionState is signedIn -> must transition to signedOut & call onSignedOut.
    await tokenStore.clearToken()
    await accountModel.refreshSessionOnForeground()
    #expect(accountModel.isSignedIn == false)
    #expect(signedOutCount == 1)
  }
}
