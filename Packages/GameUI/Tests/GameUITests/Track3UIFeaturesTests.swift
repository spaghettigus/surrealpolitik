import Foundation
import GameClient
import GameCore
import SwiftUI
import Testing
import UIKit

@testable import GameUI

@MainActor
@Suite("Stage 3C Track 3 UI — v4 Rules, Rematch Ladder, Queue Fallback, Stats & Moderation")
struct Track3UIFeaturesTests {
  @Test(
    "MatchFlowModel defaults to v6Offline 50/50 Poll, supports assistiveTimer, and formats 15-turn HUD"
  )
  func v6DefaultsAndAssistiveTimer() {
    let model = MatchFlowModel(
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    #expect(model.rules == .v6Offline)
    #expect(model.targetScoreLabel == "POLL")

    model.startMatch(playSound: false, assistiveTimer: true)
    #expect(model.rules == .v6PracticeAccessible)
    #expect(model.playerScoreText == "50%")
    #expect(model.opponentScoreText == "50%")
    #expect(model.compactCategoryProgressLabel.hasSuffix("1/15"))
    #expect(model.activeSeriesBadge == nil)
  }

  @Test("Offline Practice Double Down 2x advances with fresh non-repeating prompts")
  func practiceDoubleDownRematchFreshPrompts() {
    let model = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch(playSound: false)
    let game1PromptIds = Set(
      model.visibleState?.schedule.blocks.flatMap { $0.prompts.map(\.id) } ?? []
    )
    #expect(game1PromptIds.count == 15)

    var guardSteps = 0
    while model.screen != .result, guardSteps < 25 {
      if let pick = model.availableOptions.first {
        model.castBallot(pick)
        model.advanceAfterReveal()
      }
      guardSteps += 1
    }

    #expect(model.screen == .result)
    let game1PlayedPromptIds = Set(
      model.visibleState?.history.compactMap { $0.prompt?.id } ?? []
    )
    #expect(!game1PlayedPromptIds.isEmpty)
    #expect(model.canOfferRematch == true)
    #expect(model.rematchButtonTitle == "Double Down 2×")

    model.requestRematch()
    #expect(model.screen == .debate)
    #expect(model.activeSeriesBadge == "DOUBLE DOWN · 2×")

    let game2PromptIds = Set(
      model.visibleState?.schedule.blocks.flatMap { $0.prompts.map(\.id) } ?? []
    )
    #expect(game2PromptIds.count == 15)
    #expect(game1PlayedPromptIds.isDisjoint(with: game2PromptIds))
  }

  @Test("Online 30s computer offer, rematch offer/decline, and rival report card auto-dismiss")
  func onlineFallbackRematchAndRivalCard() async {
    let client = Track3MockOnlineClient()
    let onlineDriver = OnlineMatchDriver(client: client)
    let clockNow = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 99,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      nowProvider: { clockNow },
      onlineDriver: onlineDriver
    )

    model.startOnlineMatch()
    let offer = ClientComputerOffer(
      options: [
        ClientComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
        ClientComputerStakeOption(difficulty: .medium, winDelta: 3, lossDelta: -5),
        ClientComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
      ],
      isCapped: false,
      seasonNetGain: 6,
      seasonCap: 30
    )
    client.emit(
      .searching(ClientQueueProgress(waitSeconds: 31, ratingWindow: 250, computerOffer: offer)))
    await waitUntil { model.queueProgress?.computerOffer == offer }

    #expect(model.queueProgress?.computerOffer == offer)
    model.acceptOnlineComputerMatch(difficulty: .hard)
    await waitUntil { await client.acceptedComputerDifficulties == [.hard] }
    #expect(await client.acceptedComputerDifficulties == [.hard])

    // Start a human online match with a report card
    var rng = SeededRandomNumberGenerator(seed: 7)
    let state = MatchState.start(
      p1Bases: .defaultSurrealProfile,
      p2Bases: .uniform(.conservative),
      rules: .v4Online,
      using: &rng
    )
    let card = PlayerReportCard(
      completedHumanMatches: 12,
      minimumMatchesRequired: 10,
      hasEnoughData: true,
      wins: 8,
      losses: 4,
      draws: 0,
      recentForm: [.you, .you, .opponent],
      strongestCategory: .monetarySurrealism,
      weakestCategory: .celestialCustoms,
      loyaltyRateBps: 6_000,
      holdRateBps: 4_000,
      averagePickMilliseconds: 5_000,
      postWinHoldRateBps: 5_000,
      postLossShiftRateBps: 7_000,
      comebackWins: 2
    )
    client.emit(
      .started(
        ClientMatchBoard(
          visibleState: state.visibleState(for: .playerOne),
          rules: .v4Online,
          opponentLook: .vultureSenator,
          yourUsername: "BaronessVex",
          opponentUsername: "LordOctavius",
          opponentUserId: UUID(),
          opponentReportCard: card
        )
      )
    )
    client.emit(.linkChanged(.live))
    await waitUntil { model.screen == .debate && model.linkStatus == .live }

    model.toggleRivalReportCard()
    #expect(model.isShowingRivalReportCard == true)
    if let pick = model.availableOptions.first {
      model.castBallot(pick)
    }
    #expect(model.isShowingRivalReportCard == false)

    // Finish Game 1 with 30s rematch window, receive opponent offer, then decline via returnToHome()
    let series = ClientRematchSeries(
      seriesId: "s-1",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .completed,
          yourTotalHalfPoints: 24,
          opponentTotalHalfPoints: 18,
          series: series,
          rematchWindowMs: 30_000,
          opponentIsComputer: false
        )
      )
    )
    client.emit(
      .rematchOffer(
        ClientRematchOffer(
          seriesId: "s-1",
          nextStage: .doubleDown,
          stakesMultiplier: 2,
          offeredByOpponent: true,
          expiresInMs: 25_000
        )
      )
    )
    await waitUntil { model.canOfferRematch && model.incomingRematchOffer != nil }

    #expect(model.canOfferRematch == true)
    #expect(model.rematchButtonTitle == "Accept 2×")

    model.returnToHome()
    await waitUntil { await client.declinedRematchCount == 1 }
    #expect(await client.declinedRematchCount == 1)
  }

  @Test("LeagueViewModel loads Your Stats, opens PlayerProfileSheet, and toggles block")
  func leagueStatsAndPlayerProfile() async {
    let profileId = UUID()
    let profile = ClientPlayerProfile(
      userId: profileId,
      username: "MadameVelvet",
      currentSeasonElo: 1_492,
      lifetimeBestElo: 1_518,
      look: .octopusDiva,
      stageLook: .midnightGrandOpera,
      badges: [],
      reportCard: DebugLeagueFixtures.sampleReportCard,
      isBlocked: false
    )
    let fetcher = InMemoryLeagueDataFetcher(
      yourStats: .success(DebugLeagueFixtures.yourStats),
      playerProfilesById: [profileId: .success(profile)]
    )
    let league = LeagueViewModel(fetcher: fetcher)

    await league.selectTabAndLoad(.stats)
    #expect(league.activeTab == .stats)
    #expect(league.yourStats == DebugLeagueFixtures.yourStats)

    league.openPlayerProfile(userId: profileId)
    await waitUntil { league.inspectedPlayerProfile?.userId == profileId }
    #expect(league.inspectedPlayerProfile?.userId == profileId)
    #expect(league.inspectedPlayerProfile?.isBlocked == false)

    await league.toggleBlockInspectedPlayer()
    #expect(league.inspectedPlayerProfile?.isBlocked == true)
    #expect(await fetcher.blockedUserIds == [profileId])

    await league.toggleBlockInspectedPlayer()
    #expect(league.inspectedPlayerProfile?.isBlocked == false)
    #expect(await fetcher.unblockedUserIds == [profileId])
  }

  @Test(
    "playAgain() during open online rematch window does not call declineRematch and keeps searching"
  )
  func playAgainDuringRematchWindowDoesNotDeclineOrWipeSearch() async {
    let client = Track3MockOnlineClient()
    let onlineDriver = OnlineMatchDriver(client: client)
    let clockNow = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 101,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      nowProvider: { clockNow },
      onlineDriver: onlineDriver
    )

    model.startOnlineMatch()
    let series = ClientRematchSeries(
      seriesId: "s-race",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .completed,
          yourTotalHalfPoints: 24,
          opponentTotalHalfPoints: 18,
          series: series,
          rematchWindowMs: 30_000,
          opponentIsComputer: false
        )
      )
    )
    await waitUntil { model.screen == .result && model.canOfferRematch }

    model.playAgain()
    #expect(model.isSearchingOnline == true)
    #expect(model.isOnlineSession == true)
    #expect(await client.declinedRematchCount == 0)
    await waitUntil { await client.joinQueueCallCount >= 2 }
    #expect(model.isSearchingOnline == true)
    #expect(await client.declinedRematchCount == 0)
  }

  @Test("Link .idle while on .result clears stale rematch offer and waiting state")
  func linkIdleOnResultClearsStaleRematchBanner() async {
    let client = Track3MockOnlineClient()
    let onlineDriver = OnlineMatchDriver(client: client)
    let clockNow = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 102,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      nowProvider: { clockNow },
      onlineDriver: onlineDriver
    )

    model.startOnlineMatch()
    let series = ClientRematchSeries(
      seriesId: "s-idle",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    client.emit(
      .finished(
        ClientMatchFinished(
          outcome: .youWon,
          reason: .completed,
          yourTotalHalfPoints: 24,
          opponentTotalHalfPoints: 18,
          series: series,
          rematchWindowMs: 30_000,
          opponentIsComputer: false
        )
      )
    )
    client.emit(
      .rematchOffer(
        ClientRematchOffer(
          seriesId: "s-idle",
          nextStage: .doubleDown,
          stakesMultiplier: 2,
          offeredByOpponent: true,
          expiresInMs: 25_000
        )
      )
    )
    await waitUntil { model.screen == .result && model.incomingRematchOffer != nil }

    client.emit(.linkChanged(.idle))
    await waitUntil { model.linkStatus == .idle && model.incomingRematchOffer == nil }

    #expect(model.canOfferRematch == false)
    #expect(model.incomingRematchOffer == nil)
    #expect(model.didSendRematchOffer == false)
    #expect(model.rematchWindowDeadline == nil)
    #expect(model.rematchStatusNotice == "Rematch window closed.")
  }

  @Test("LocalMatchDriver Practice rematch excludes sudden-death prompts from state.history")
  func localMatchDriverExcludesSuddenDeathPrompts() throws {
    let rules = RuleSet(
      categoriesPerMatch: 1,
      questionsPerCategory: 1,
      standardTurns: 1,
      maxSuddenDeathTurns: 1,
      enforceDialWindow: false,
      targetHalfPoints: 24
    )

    // Pick whichever ideology matches the computer's deterministic turn-0 pick to force sudden death.
    var forcedSuddenDeathDriver: LocalMatchDriver?
    for candidatePick in Ideology.allCases {
      let driver = LocalMatchDriver(
        seed: 77,
        makeOpponentBases: { _ in .uniform(.radical) }
      )
      driver.begin(
        MatchRequest(
          playerBases: .uniform(.radical),
          playerLook: .boarMagnate,
          opponentStrategy: .optimal,
          rules: rules,
          seed: 77
        )
      )
      driver.submit(turnIndex: 0, ideology: candidatePick)
      if let state = driver.matchState, !state.isFinished {
        forcedSuddenDeathDriver = driver
        break
      }
    }

    let driver = try #require(
      forcedSuddenDeathDriver, "Expected a turn-0 tie to enter sudden death")
    driver.submit(turnIndex: 1, ideology: .liberal)

    let state = try #require(driver.matchState)
    #expect(state.isFinished == true)
    #expect(state.history.count == 2)

    let blockPromptIds = Set(state.schedule.blocks.flatMap { $0.prompts.map(\.id) })
    let suddenDeathPromptId = try #require(state.history[1].prompt?.id)
    #expect(!blockPromptIds.contains(suddenDeathPromptId))

    let nextSeries = try #require(driver.nextPracticeSeriesState())
    let usedSet = Set(nextSeries.usedPromptIds)
    #expect(usedSet.contains(suddenDeathPromptId))
  }

  @Test(
    "AccountSessionModel sign-out clears blockedPlayers and discards in-flight pre-sign-out loads")
  func accountSignOutClearsBlockedPlayersAndDropsStaleLoad() async {
    let blockedId = UUID()
    let blockedGate = Track3AsyncGate()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-active")

    let transport = Track3StubHTTPTransport { request in
      let path = request.url?.path ?? ""
      let method = request.httpMethod ?? "GET"
      if path.hasSuffix("/v1/account") && method == "GET" {
        let body = Data(
          """
          {
            "userId": "00000000-0000-0000-0000-000000000001",
            "username": "BaronessVex",
            "currentSeasonElo": 1280,
            "lifetimeBestElo": 1350,
            "consentVersion": \(AccountHTTPClient.currentConsentVersion),
            "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
            "activeMatchId": null
          }
          """.utf8
        )
        return HTTPResponse(statusCode: 200, body: body)
      }
      if path.hasSuffix("/v1/moderation/blocks") && method == "GET" {
        await blockedGate.wait()
        let body = Data(
          """
          {
            "blockedUserIds": ["\(blockedId.uuidString)"],
            "blockedPlayers": [
              {
                "userId": "\(blockedId.uuidString)",
                "username": "DukeHeckler",
                "blockedAt": "2026-12-01T00:00:00Z"
              }
            ]
          }
          """.utf8
        )
        return HTTPResponse(statusCode: 200, body: body)
      }
      return HTTPResponse(statusCode: 204, body: Data())
    }

    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.test")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let account = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: InMemoryTokenStore()
    )
    await account.refreshSessionOnForeground()
    #expect(account.isSignedIn == true)

    let loadTask = Task {
      await account.loadBlockedPlayers()
    }
    await blockedGate.waitUntilEntered()

    await account.signOut()
    #expect(account.isSignedIn == false)
    #expect(account.blockedPlayers.isEmpty)

    await blockedGate.open()
    await loadTask.value
    #expect(account.blockedPlayers.isEmpty)
  }

  @Test("LeagueViewModel.toggleBlockInspectedPlayer drops stale completion after resetOnSignOut")
  func leagueToggleBlockDropsStaleCompletionAfterSignOut() async {
    let profileId = UUID()
    let blockGate = Track3AsyncGate()
    let profile = ClientPlayerProfile(
      userId: profileId,
      username: "MadameVelvet",
      currentSeasonElo: 1_492,
      lifetimeBestElo: 1_518,
      look: .octopusDiva,
      stageLook: .midnightGrandOpera,
      badges: [],
      reportCard: DebugLeagueFixtures.sampleReportCard,
      isBlocked: false
    )
    let fetcher = Track3GatedLeagueFetcher(profile: profile, blockGate: blockGate)
    let league = LeagueViewModel(fetcher: fetcher)

    league.openPlayerProfile(userId: profileId)
    await waitUntil { league.inspectedPlayerProfile?.userId == profileId }

    let toggleTask = Task {
      await league.toggleBlockInspectedPlayer()
    }
    await blockGate.waitUntilEntered()

    league.resetOnSignOut()
    #expect(league.inspectedPlayerProfile == nil)

    await blockGate.open()
    await toggleTask.value
    #expect(league.inspectedPlayerProfile == nil)
    #expect(league.profileActionNotice == nil)
  }

  @Test(
    "AccountSessionModel reportPlayer, blockPlayer, and unblockPlayer succeed and surface errors")
  func accountModerationActionsSucceedAndSurfaceErrors() async {
    let targetId = UUID()
    let shouldFail = Track3MutableFlag()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-mod")

    let transport = Track3StubHTTPTransport { request in
      let path = request.url?.path ?? ""
      let method = request.httpMethod ?? "GET"
      if path.hasSuffix("/v1/account") && method == "GET" {
        let body = Data(
          """
          {
            "userId": "00000000-0000-0000-0000-000000000001",
            "username": "BaronessVex",
            "currentSeasonElo": 1280,
            "lifetimeBestElo": 1350,
            "consentVersion": \(AccountHTTPClient.currentConsentVersion),
            "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
            "activeMatchId": null
          }
          """.utf8
        )
        return HTTPResponse(statusCode: 200, body: body)
      }
      if await shouldFail.value {
        throw ClientHTTPError.transportFailed("offline")
      }
      if path.hasSuffix("/v1/moderation/report") && method == "POST" {
        let body = Data(
          """
          {
            "reportId": "\(UUID().uuidString)",
            "status": "submitted"
          }
          """.utf8
        )
        return HTTPResponse(statusCode: 201, body: body)
      }
      return HTTPResponse(statusCode: 204, body: Data())
    }

    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.test")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let account = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: InMemoryTokenStore()
    )
    await account.refreshSessionOnForeground()

    await account.blockPlayer(userId: targetId)
    #expect(account.bannerNotice == "Candidate blocked.")

    await account.unblockPlayer(userId: targetId)
    #expect(account.bannerNotice == "Candidate unblocked.")

    account.openReportPlayer(userId: targetId, username: "LordOctavius")
    await account.reportPlayer(userId: targetId, reason: .abusiveBehavior, details: "Rude")
    #expect(account.activeModal == nil)
    #expect(account.bannerNotice?.contains("Report submitted") == true)

    await shouldFail.set(true)
    account.dismissBannerNotice()
    await account.blockPlayer(userId: targetId)
    #expect(account.bannerNotice != nil)

    account.openReportPlayer(userId: targetId, username: "LordOctavius")
    await account.reportPlayer(userId: targetId, reason: .cheating, details: nil)
    #expect(account.modalErrorMessage != nil)
  }

  @Test("loseCrimson on vellumElevated meets strict WCAG AAA (>= 7.0:1) across all 3 chromes")
  func loseCrimsonOnVellumElevatedMeetsAAA() {
    func relativeLuminance(_ color: SwiftUI.Color) -> Double {
      var r: CGFloat = 0
      var g: CGFloat = 0
      var b: CGFloat = 0
      var a: CGFloat = 0
      UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
      func linear(_ c: CGFloat) -> Double {
        let v = Double(max(0, min(1, c)))
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrastRatio(_ fg: SwiftUI.Color, on bg: SwiftUI.Color) -> Double {
      let l1 = relativeLuminance(fg)
      let l2 = relativeLuminance(bg)
      return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    let palettes: [(String, SurrealpolitikTheme.Palette)] = [
      ("fineCotton", .lightSurrealTheater),
      ("parchmentGilded", .parchmentGildedTheater),
      ("velvetPlaybill", .velvetPlaybillTheater),
    ]
    for (name, palette) in palettes {
      let ratio = contrastRatio(palette.loseCrimson, on: palette.vellumElevated)
      #expect(
        ratio >= 7.0,
        "\(name) loseCrimson on vellumElevated contrast \(ratio) must be >= 7.0"
      )
    }
  }

  @Test("HTTP 401 during moderation calls signs out and resets isWorking to false")
  func moderation401ResetsIsWorkingAndClearsSession() async {
    let targetId = UUID()
    let failModeration = Track3MutableFlag()
    let tokenStore = InMemoryTokenStore(initialToken: "tok-exp")
    let transport = Track3StubHTTPTransport { request in
      let path = request.url?.path ?? ""
      let method = request.httpMethod ?? "GET"
      if path.hasSuffix("/v1/account") && method == "GET" {
        let body = Data(
          """
          {
            "userId": "00000000-0000-0000-0000-000000000001",
            "username": "BaronessVex",
            "currentSeasonElo": 1280,
            "lifetimeBestElo": 1350,
            "consentVersion": \(AccountHTTPClient.currentConsentVersion),
            "requiredConsentVersion": \(AccountHTTPClient.currentConsentVersion),
            "activeMatchId": null
          }
          """.utf8)
        return HTTPResponse(statusCode: 200, body: body)
      }
      if await failModeration.value {
        return HTTPResponse(
          statusCode: 401,
          body: Data(#"{"code":"unauthorized","message":"Session expired."}"#.utf8)
        )
      }
      return HTTPResponse(statusCode: 204, body: Data())
    }
    let client = AccountHTTPClient(
      baseURL: URL(string: "https://example.invalid")!,
      transport: transport,
      tokenStore: tokenStore
    )
    let account = AccountSessionModel(
      accountClient: client,
      tokenStore: tokenStore,
      appleUserIDStore: InMemoryTokenStore()
    )

    await failModeration.set(true)
    for action in [
      { await account.loadBlockedPlayers() },
      { await account.blockPlayer(userId: targetId) },
      { await account.unblockPlayer(userId: targetId) },
      {
        await account.reportPlayer(
          userId: targetId, reason: .cheating, details: nil)
      },
    ] {
      await tokenStore.saveToken("tok-exp")
      await account.refreshSessionOnForeground()
      #expect(account.isSignedIn == true)
      await action()
      #expect(account.isSignedIn == false)
      #expect(account.isWorking == false)
    }
  }

  private func waitUntil(
    timeoutIterations: Int = 200,
    condition: @MainActor () async -> Bool
  ) async {
    for _ in 0..<timeoutIterations {
      if await condition() { return }
      try? await Task.sleep(for: .milliseconds(5))
    }
  }
}

private actor Track3AsyncGate {
  private var isOpen = false
  private var hasEntered = false
  private var waiters: [CheckedContinuation<Void, Never>] = []
  private var enterWaiters: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    hasEntered = true
    let pendingEnter = enterWaiters
    enterWaiters.removeAll()
    for waiter in pendingEnter {
      waiter.resume()
    }
    if isOpen { return }
    await withCheckedContinuation { continuation in
      waiters.append(continuation)
    }
  }

  func waitUntilEntered() async {
    if hasEntered { return }
    await withCheckedContinuation { continuation in
      enterWaiters.append(continuation)
    }
  }

  func open() {
    isOpen = true
    let pending = waiters
    waiters.removeAll()
    for waiter in pending {
      waiter.resume()
    }
  }
}

private actor Track3MutableFlag {
  var value: Bool = false
  func set(_ newValue: Bool) { value = newValue }
}

private struct Track3StubHTTPTransport: HTTPTransport {
  let handler: @Sendable (URLRequest) async throws -> HTTPResponse

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try await handler(request)
  }
}

private actor Track3GatedLeagueFetcher: LeagueDataFetching {
  let profile: ClientPlayerProfile
  let blockGate: Track3AsyncGate

  init(profile: ClientPlayerProfile, blockGate: Track3AsyncGate) {
    self.profile = profile
    self.blockGate = blockGate
  }

  func fetchLeaderboard() async throws(ClientHTTPError) -> ClientLeaderboard {
    throw .transportFailed("unused")
  }
  func fetchHallOfFame(seasonId: String?) async throws(ClientHTTPError) -> ClientHallOfFame {
    throw .transportFailed("unused")
  }
  func fetchMetaReports(seasonId: String?) async throws(ClientHTTPError) -> ClientMetaReports {
    throw .transportFailed("unused")
  }
  func fetchYourStats() async throws(ClientHTTPError) -> ClientYourStats {
    throw .transportFailed("unused")
  }
  func fetchPlayerProfile(userId: UUID) async throws(ClientHTTPError) -> ClientPlayerProfile {
    profile
  }
  func blockPlayer(userId: UUID) async throws(ClientHTTPError) {
    await blockGate.wait()
  }
  func unblockPlayer(userId: UUID) async throws(ClientHTTPError) {
    await blockGate.wait()
  }
}

private actor Track3MockOnlineClient: OnlineMatchClient {
  nonisolated let events: AsyncStream<ClientMatchEvent>
  private let continuation: AsyncStream<ClientMatchEvent>.Continuation

  private(set) var joinQueueCallCount: Int = 0
  private(set) var acceptedComputerDifficulties: [ComputerMatchDifficulty] = []
  private(set) var offeredRematchCount: Int = 0
  private(set) var acceptedRematchCount: Int = 0
  private(set) var declinedRematchCount: Int = 0

  init() {
    let (stream, cont) = AsyncStream<ClientMatchEvent>.makeStream()
    self.events = stream
    self.continuation = cont
  }

  nonisolated func emit(_ event: ClientMatchEvent) {
    continuation.yield(event)
  }

  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook, stageLook: StageLook?) async {
    joinQueueCallCount += 1
  }
  func leaveQueue() async {}
  func acceptComputerMatch(difficulty: ComputerMatchDifficulty) async {
    acceptedComputerDifficulties.append(difficulty)
  }
  func offerRematch() async { offeredRematchCount += 1 }
  func acceptRematch() async { acceptedRematchCount += 1 }
  func declineRematch() async { declinedRematchCount += 1 }
  func submitMove(turnIndex: Int, ideology: Ideology) async {}
  func quitMatch() async {}
  func reconnectToActiveMatch() async {}
  func handleAppBackground() async {}
  func handleAppForeground() async {}
  func close() async {}
}
