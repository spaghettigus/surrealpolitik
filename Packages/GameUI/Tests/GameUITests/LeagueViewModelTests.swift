import Foundation
import GameClient
import GameCore
import GameUI
import Testing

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

  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook) async {}
  func leaveQueue() async {}
  func submitMove(turnIndex: Int, ideology: Ideology) async {}
  func quitMatch() async {}
  func reconnectToActiveMatch() async {}
  func handleAppBackground() async {}
  func handleAppForeground() async {}
  func close() async {}
}

@MainActor
@Suite("LeagueViewModel, Phase 8 Flow Wiring, and Account Badges")
struct LeagueViewModelTests {
  private func waitUntil(
    timeoutMs: Int = 1_000,
    condition: @MainActor () async -> Bool
  ) async {
    let deadline = ContinuousClock.now + .milliseconds(timeoutMs)
    while await !condition(), ContinuousClock.now < deadline {
      await Task.yield()
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  @Test("Standings loads qualified and unranked states with accurate remaining match counts")
  func standingsQualifiedAndUnranked() async {
    let qualifiedBoard = ClientLeaderboard(
      seasonId: "2026-Q4",
      seasonEndsAt: Date(timeIntervalSince1970: 1_798_761_600),
      minimumMatches: 5,
      entries: [
        ClientSeasonStandingEntry(
          rank: 1, username: "MadameVelvet", currentSeasonElo: 1_492, lifetimeBestElo: 1_518,
          matchesPlayed: 38
        )
      ],
      yourStanding: ClientYourStanding(
        rank: 14,
        username: "BaronessVex",
        currentSeasonElo: 1_284,
        lifetimeBestElo: 1_310,
        matchesPlayed: 12,
        minimumMatches: 5
      )
    )
    let unrankedBoard = ClientLeaderboard(
      seasonId: "2026-Q4",
      seasonEndsAt: Date(timeIntervalSince1970: 1_798_761_600),
      minimumMatches: 5,
      entries: qualifiedBoard.entries,
      yourStanding: ClientYourStanding(
        rank: nil,
        username: "BaronessVex",
        currentSeasonElo: 1_212,
        lifetimeBestElo: 1_228,
        matchesPlayed: 3,
        minimumMatches: 5
      )
    )

    let fetcher = InMemoryLeagueDataFetcher(leaderboard: .success(qualifiedBoard))
    let model = LeagueViewModel(fetcher: fetcher)
    await model.loadInitialIfNeeded()

    #expect(model.leaderboard == qualifiedBoard)
    #expect(model.isQualifiedForStandings == true)
    #expect(model.remainingQualificationMatches == 0)
    #expect(model.activeSeasonLabel == "2026-Q4")

    await fetcher.setLeaderboardResult(.success(unrankedBoard))
    await model.refreshActiveTab()

    #expect(model.isQualifiedForStandings == false)
    #expect(model.remainingQualificationMatches == 2)
  }

  @Test("Hall of Fame handles final with Former Candidate, season switch, and closing state")
  func hallOfFameFinalClosingAndFormerCandidate() async {
    let finalQ3 = ClientHallOfFame(
      seasonId: "2026-Q3",
      status: .final,
      availableSeasons: ["2026-Q4", "2026-Q3"],
      entries: [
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
    )
    let closingQ4 = ClientHallOfFame(
      seasonId: "2026-Q4",
      status: .closing,
      availableSeasons: ["2026-Q4", "2026-Q3"],
      entries: []
    )

    let fetcher = InMemoryLeagueDataFetcher(
      hallOfFame: .success(finalQ3),
      hallOfFameBySeason: ["2026-Q4": .success(closingQ4), "2026-Q3": .success(finalQ3)]
    )
    let model = LeagueViewModel(fetcher: fetcher)
    model.selectTab(.hallOfFame)
    await waitUntil { model.hallOfFame != nil }

    #expect(model.activeTab == .hallOfFame)
    #expect(model.hallOfFame?.status == .final)
    #expect(model.hallOfFame?.entries.last?.isFormerCandidate == true)
    #expect(model.hallOfFame?.entries.last?.finalElo == nil)
    #expect(model.hallOfFame?.entries.last?.look == nil)

    model.selectHallSeason("2026-Q4")
    await waitUntil { model.hallOfFame?.seasonId == "2026-Q4" }

    #expect(model.hallOfFame?.status == .closing)
    #expect(model.hallOfFame?.entries.isEmpty == true)
  }

  @Test(
    "Meta Reports computes matrix averages, win rate, losses, speed median/peak, and privacy gate")
  func metaReportsMathAndPrivacyGate() async {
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
          distance: 0, picks: 60, turnWins: 30, ties: 10, halfPoints: 120, matchWins: 36
        ),
        ClientBaseLoyaltyBucket(
          distance: 1, picks: 40, turnWins: 18, ties: 8, halfPoints: 36, matchWins: 20
        ),
      ],
      pickSpeed: [
        ClientPickSpeedBucket(secondBucket: -1, picks: 10),
        ClientPickSpeedBucket(secondBucket: 3, picks: 40),
        ClientPickSpeedBucket(secondBucket: 15, picks: 20),
      ],
      popularParts: [
        ClientPopularPartCount(slot: "face", value: "boar", players: 25, matches: 100),
        ClientPopularPartCount(slot: "face", value: "octopus", players: 10, matches: 40),
        ClientPopularPartCount(slot: "accessory", value: "top_hat", players: 20, matches: 80),
      ]
    )
    let gated = ClientMetaReports(
      seasonId: "2026-Q3",
      availableSeasons: ["2026-Q4", "2026-Q3"],
      distinctPlayers: 6,
      minimumPlayers: 10,
      isAvailable: false,
      matchupMatrix: [],
      baseLoyalty: [],
      pickSpeed: [],
      popularParts: []
    )

    let fetcher = InMemoryLeagueDataFetcher(
      metaReports: .success(reports),
      metaReportsBySeason: ["2026-Q3": .success(gated)]
    )
    let model = LeagueViewModel(fetcher: fetcher)
    model.selectTab(.reports)
    await waitUntil { model.metaReports != nil }

    #expect(model.selectedMatrixPair == MatrixPair(pick: .radical, opponent: .liberal))
    #expect(model.matchWinRatePercent(for: cell) == 58)
    #expect(model.averagePointsText(for: cell) == "+1.50")
    #expect(model.matchLosses(for: cell) == 35)
    #expect(model.loyaltySharePercent(for: reports.baseLoyalty[0]) == 60)
    #expect(model.loyaltyAveragePointsText(for: reports.baseLoyalty[0]) == "+1.00")
    #expect(model.normalizedPickSpeedBuckets.count == 17)
    #expect(model.pickSpeedPeakBucket?.secondBucket == 3)
    #expect(model.pickSpeedMedianBucket == 3)
    #expect(LeagueViewModel.pickSpeedBucketLabel(-1) == "Early")
    #expect(LeagueViewModel.pickSpeedBucketLabel(15) == "15s+")

    #expect(model.filteredPopularParts.map(\.value) == ["boar", "octopus"])
    #expect(model.partSharePercent(for: model.filteredPopularParts[0]) == 50)

    model.selectPartSlot(.accessory)
    #expect(model.filteredPopularParts.map(\.value) == ["top_hat"])

    model.selectMetaSeason("2026-Q3")
    await waitUntil { model.metaReports?.seasonId == "2026-Q3" }
    #expect(model.metaReports?.isAvailable == false)
    #expect(model.metaReports?.distinctPlayers == 6)
  }

  @Test(
    "LeagueViewModel surfaces errors, dismisses cleanly, handles 401 callback, and resets on sign-out"
  )
  func errorHandlingUnauthorizedAndSignOutReset() async {
    let fetcher = InMemoryLeagueDataFetcher(
      leaderboard: .failure(.transportFailed("offline"))
    )
    let model = LeagueViewModel(fetcher: fetcher)
    var unauthorizedCount = 0
    model.onUnauthorized = { unauthorizedCount += 1 }

    await model.loadInitialIfNeeded()
    #expect(model.errorMessage != nil)
    #expect(unauthorizedCount == 0)

    model.dismissError()
    #expect(model.errorMessage == nil)

    await fetcher.setLeaderboardResult(
      .failure(.server(statusCode: 401, code: .unauthorized, retryAfter: nil, message: nil))
    )
    await model.refreshActiveTab()
    #expect(unauthorizedCount == 1)

    model.selectTab(.reports)
    model.selectReportSection(.parts)
    model.selectPartSlot(.outfit)
    model.resetOnSignOut()

    #expect(model.activeTab == .standings)
    #expect(model.activeReportSection == .matrix)
    #expect(model.selectedPartSlot == .face)
    #expect(model.leaderboard == nil)
    #expect(model.hallOfFame == nil)
    #expect(model.metaReports == nil)
    #expect(model.errorMessage == nil)
  }

  @Test(
    "MatchFlowModel propagates yourRating on win and double forfeit, queue hold, and league route")
  func matchFlowRatingQueueHoldAndLeagueRoute() async {
    let client = StubOnlineMatchClient()
    let driver = OnlineMatchDriver(client: client)
    let model = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      onlineDriver: driver
    )

    model.openLeague()
    #expect(model.screen == .league)
    #expect(model.activeRoute == .league)
    model.closeLeague()
    #expect(model.screen == .home)

    model.startOnlineMatch()
    await client.emit(
      .searching(
        ClientQueueProgress(
          waitSeconds: 18,
          ratingWindow: 150,
          hold: .seasonRollingOver
        )
      )
    )
    await waitUntil { model.queueProgress?.hold == .seasonRollingOver }
    #expect(model.queueProgress?.hold == .seasonRollingOver)
    #expect(model.queueProgress?.waitedMs == 18_000)

    await client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .completed,
          forfeitedBy: nil,
          yourTotalHalfPoints: 14,
          opponentTotalHalfPoints: 9,
          yourRating: ClientRatingChange(before: 1_268, after: 1_284)
        )
      )
    )
    await waitUntil { model.screen == .result }
    #expect(model.matchEnding?.yourRating == ClientRatingChange(before: 1_268, after: 1_284))
    #expect(model.matchEnding?.yourRating?.delta == 16)

    await client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .draw,
          reason: .doubleForfeit,
          forfeitedBy: nil,
          yourTotalHalfPoints: 0,
          opponentTotalHalfPoints: 0,
          yourRating: ClientRatingChange(before: 1_284, after: 1_284)
        )
      )
    )
    await waitUntil { model.matchEnding?.endReason == .doubleForfeit }
    #expect(model.matchEnding?.yourRating?.delta == 0)
    driver.leave()
  }

  @Test("AccountSessionModel projects badges and gates League entry on Sign in with Apple")
  func accountBadgesAndLeagueGate() {
    let tokenStore = InMemoryTokenStore()
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.test")!,
      tokenStore: tokenStore
    )
    let accountModel = AccountSessionModel(accountClient: client, tokenStore: tokenStore)

    var openedLeagueCount = 0
    accountModel.onReadyToOpenLeague = { openedLeagueCount += 1 }

    // Signed out -> opens Sign In modal with notice
    accountModel.requestOpenLeague()
    #expect(openedLeagueCount == 0)
    #expect(accountModel.activeModal == .signIn)
    #expect(accountModel.pendingLeagueOpen == true)
    #expect(accountModel.bannerNotice != nil)

    // Signed in with badges -> opens League directly
    let badge = ClientSeasonBadge(
      seasonId: "2026-Q3",
      badge: .seasonChampion,
      awardedAt: Date(timeIntervalSince1970: 1_790_812_800)
    )
    let session = ClientAuthSession(
      sessionToken: "tok",
      expiresAt: Date().addingTimeInterval(3_600),
      account: ClientAccount(
        userId: UUID(),
        username: "BaronessVex",
        currentSeasonElo: 1_284,
        lifetimeBestElo: 1_310,
        consentVersion: 1,
        requiredConsentVersion: 1,
        badges: [badge]
      )
    )
    #if DEBUG
      accountModel.applyDebugSignedInSession(session)
      #expect(accountModel.account?.badges == [badge])
      accountModel.requestOpenLeague()
      #expect(openedLeagueCount == 1)
    #endif
  }
}
