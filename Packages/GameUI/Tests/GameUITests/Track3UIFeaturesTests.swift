import Foundation
import GameClient
import GameCore
import Testing

@testable import GameUI

@MainActor
@Suite("Stage 3C Track 3 UI — v4 Rules, Rematch Ladder, Queue Fallback, Stats & Moderation")
struct Track3UIFeaturesTests {
  @Test("MatchFlowModel defaults to v4Offline, supports assistiveTimer, and formats 15-turn HUD")
  func v4DefaultsAndAssistiveTimer() {
    let model = MatchFlowModel(
      seed: 42,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    #expect(model.rules == .v4Offline)
    #expect(model.targetScoreLabel == "TO 12.0")

    model.startMatch(playSound: false, assistiveTimer: true)
    #expect(model.rules == .v4PracticeAccessible)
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
    #expect(model.canOfferRematch == true)
    #expect(model.rematchButtonTitle == "Double Down 2×")

    model.requestRematch()
    #expect(model.screen == .debate)
    #expect(model.activeSeriesBadge == "DOUBLE DOWN · 2×")

    let game2PromptIds = Set(
      model.visibleState?.schedule.blocks.flatMap { $0.prompts.map(\.id) } ?? []
    )
    #expect(game2PromptIds.count == 15)
    #expect(game1PromptIds.isDisjoint(with: game2PromptIds))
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

private actor Track3MockOnlineClient: OnlineMatchClient {
  nonisolated let events: AsyncStream<ClientMatchEvent>
  private let continuation: AsyncStream<ClientMatchEvent>.Continuation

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

  func joinQueue(bases: CategoryBaseProfile, look: CandidateLook, stageLook: StageLook?) async {}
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
