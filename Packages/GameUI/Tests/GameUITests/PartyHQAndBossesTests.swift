import Foundation
import GameClient
import GameCore
import GameUI
import Testing

@MainActor
@Suite("Phase C — Party HQ, 8 Ballyhoo Bosses, Party Crests & Broadsheet Moments")
struct PartyHQAndBossesTests {
  @Test("Party HQ routing opens and closes cleanly and preserves active party & debug stages")
  func partyHQRoutingAndDebugStages() {
    let model = MatchFlowModel(
      rules: .standardOffline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    #expect(model.screen == .home)

    model.openPartyHQ()
    #expect(model.screen == .partyHQ)
    #expect(model.playerPose == .idle)

    model.closePartyHQ()
    #expect(model.screen == .home)

    // Debug stages mount Party HQ cleanly across Light, Parlor Emerald (Trailing), and Opera!
    let leadingModel = MatchFlowModel(
      rules: .standardOffline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1926, initialStage: "party-hq")
    )
    #expect(leadingModel.screen == .partyHQ)
    #expect(leadingModel.activeParty.id == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(!leadingModel.debugPartyHQTrailingPreview)

    let trailingModel = MatchFlowModel(
      rules: .standardOffline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "party-hq-trailing")
    )
    #expect(trailingModel.screen == .partyHQ)
    #expect(trailingModel.activeParty.id == PoliticalPartyCatalog.cryptoKeepersID)
    #expect(trailingModel.debugPartyHQTrailingPreview)

    let operaModel = MatchFlowModel(
      rules: .standardOffline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "party-hq-opera")
    )
    #expect(operaModel.screen == .partyHQ)
    #expect(operaModel.activeParty.id == PoliticalPartyCatalog.witchesAndStitchesID)
    #expect(operaModel.playerStageLook.themeId == StageCatalog.midnightGrandOperaId)
  }

  @Test(
    "All 8 Party Bosses bind cleanly into RiveAvatarController with .bossBust framing and zero rebuilds"
  )
  func allEightPartyBossesBindIntoRiveWithZeroRebuilds() async throws {
    let controller = RiveAvatarController()
    let firstBoss = PartyBossCatalog.all[0]
    await controller.loadIfNeeded(
      initialLook: firstBoss.look,
      pose: .idle,
      mirrored: true,
      reduceMotion: false,
      gaze: .center
    )
    #expect(controller.isLoaded)
    #expect(controller.playerCreationCount == 1)

    for boss in PartyBossCatalog.all {
      #expect(boss.look.isValid, "Boss \(boss.name) look must be valid")
      controller.apply(
        look: boss.look,
        pose: .speaking,
        mirrored: true,
        reduceMotion: false,
        gaze: .center
      )
      #expect(controller.playerCreationCount == 1)
      #expect(
        PartyCrestAsset.image(forPartyId: boss.partyId) != nil,
        "Missing wax-seal Party Crest image for \(boss.partyId)")
    }
    #expect(StageArtAsset.image(for: .podiumCaucusDesk) != nil)
  }

  @Test(
    "Rival grudge debug stage pairs Witches & Stitches vs Crypto Keepers and triggers matchup banner"
  )
  func rivalGrudgeStageMatchesCanonBanner() {
    let model = MatchFlowModel(
      rules: .standardOffline,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "debate-grudge-banner")
    )
    #expect(model.screen == .debate)
    #expect(model.isShowingElectionSplash)
    let banner = PartyBossCatalog.matchupBanner(
      partyAId: model.matchYourParty.id,
      partyBId: model.opponentParty?.id
    )
    #expect(banner?.id == "grudge_groans_bozos")
    #expect(banner?.headline == "TEASPOON MEETS SUITCASE!")
  }

  @Test("LeagueViewModel stages enriched Party HQ election fixtures with matching yourPartyId")
  func leagueViewModelStagesElectionStandingsForPartyHQ() {
    let expected: [(String, String)] = [
      ("party-hq", PoliticalPartyCatalog.taurineThicknecksID),
      ("party-hq-trailing", PoliticalPartyCatalog.cryptoKeepersID),
      ("party-hq-opera", PoliticalPartyCatalog.witchesAndStitchesID),
    ]
    for (stage, expectedPartyId) in expected {
      let vm = LeagueViewModel(fetcher: InMemoryLeagueDataFetcher())
      vm.applyDebugVisualStage(stage)
      #expect(vm.electionStandings != nil, "Expected staged electionStandings for \(stage)")
      #expect(
        vm.electionStandings?.yourPartyId == expectedPartyId,
        "Expected yourPartyId \(expectedPartyId) for \(stage)")
      #expect(vm.electionStandings?.yourBestArena != nil)
      #expect((vm.electionStandings?.yourSeasonUpsets ?? 0) > 0)
    }
  }

  @Test(
    "MatchFlowModel result helpers distinguish early KO/Sweep, counted upsets, and 2x vs 3x rematch offers"
  )
  func resultHelpersSweepUpsetAndRematchStage() {
    // 1. Staged result-election has an upset win with positive General Election Party Votes
    let electionResultModel = MatchFlowModel(
      rules: .v6Online,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "result-election")
    )
    #expect(electionResultModel.screen == .result)
    #expect(electionResultModel.resultIsUpsetWin)
    #expect(
      electionResultModel.resultTomorrowsFrontPageHeadline.contains("UPSET")
        || electionResultModel.resultTomorrowsFrontPageHeadline.contains("LANDSLIDE"))

    // 2. Staged 3x REALPOLITIK offer must NOT emit .doubleDown Boss quip
    let realpolitikOfferModel = MatchFlowModel(
      rules: .v6Online,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "online-result-rematch")
    )
    #expect(realpolitikOfferModel.resultBossQuipEvent != .doubleDown)

    // 3. Forfeit win on turn 0 is never misclassified as a Poll Sweep / Mathematical KO
    let forfeitModel = MatchFlowModel(
      rules: .v6Online,
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(
        initialSeed: 1926, initialStage: "online-result-forfeit")
    )
    #expect(!forfeitModel.resultIsSweepOrKO)
    #expect(!forfeitModel.resultIsUpsetWin)
  }

  @Test(
    "prepareInitialTab sets activeTab without firing an unauthenticated fetch or onUnauthorized"
  )
  func prepareInitialTabDoesNotFetchWhileSignedOut() async {
    let fetcher = InMemoryLeagueDataFetcher(electionStandings: .failure(.missingSessionToken))
    let vm = LeagueViewModel(fetcher: fetcher)
    var unauthorizedFired = false
    vm.onUnauthorized = { unauthorizedFired = true }

    vm.prepareInitialTab(.reports)
    #expect(vm.activeTab == .reports)
    vm.prepareInitialTab(.election)
    #expect(vm.activeTab == .election)

    await Task.yield()
    #expect(!unauthorizedFired)
    let requests = await fetcher.electionStandingsRequests
    #expect(requests.isEmpty)
  }
}
