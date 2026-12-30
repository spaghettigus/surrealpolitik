import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Logging
import Testing
import VaporTesting

@testable import App

@Suite("Track 3D: Political Parties, RuleSet v5, Category Rotation & Privacy")
struct Track3DPartyAndV5ServerTests {
  // MARK: - Helpers

  private static let allModerateBases: [TopicCategory: Ideology] = CategoryBaseProfile.uniform(
    .moderate
  ).bases

  private static let maverickBases: [TopicCategory: Ideology] = [
    .monetarySurrealism: .radical,
    .impossibleTransit: .liberal,
    .publicSpectacle: .moderate,
    .parlorBureaucracy: .conservative,
    .celestialCustoms: .reactionary,
    .landAndIndustry: .radical,
    .healthAndWelfare: .conservative,
  ]

  private static let syndicateBases: [TopicCategory: Ideology] = [
    .monetarySurrealism: .radical,
    .impossibleTransit: .radical,
    .publicSpectacle: .liberal,
    .parlorBureaucracy: .radical,
    .celestialCustoms: .liberal,
    .landAndIndustry: .radical,
    .healthAndWelfare: .radical,
  ]

  // MARK: - 1. Anti-cheat party validation on joinQueue

  @Test("joinQueue rejects unqualified and unknown partyId with .invalidParty")
  func joinQueueRejectsUnqualifiedAndUnknownParty() async throws {
    let engine = Engine(rules: .v5Online)
    let user = await engine.addUser()
    let channel = FakeOutboundChannel()

    // Unqualified party: all-moderate profile cannot join Witches & Stitches
    await engine.matchmaker.joinQueue(
      userId: user,
      channel: channel,
      join: JoinQueue(
        bases: Self.allModerateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.witchesAndStitchesID
      ),
      clientSeq: 1
    )
    let firstMsg = try await channel.next()
    #expect(firstMsg == .error(WireError(code: .invalidParty, clientSeq: 1)))

    // Unknown partyId is also rejected
    await engine.matchmaker.joinQueue(
      userId: user,
      channel: channel,
      join: JoinQueue(
        bases: Self.allModerateBases,
        look: .boarMagnate,
        partyId: "secret_illuminati_caucus"
      ),
      clientSeq: 2
    )
    let secondMsg = try await channel.next()
    #expect(secondMsg == .error(WireError(code: .invalidParty, clientSeq: 2)))

    // Qualified party succeeds and enters queue
    await engine.matchmaker.joinQueue(
      userId: user,
      channel: channel,
      join: JoinQueue(
        bases: Self.allModerateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.honestHairplugsID
      ),
      clientSeq: 3
    )
    let thirdMsg = try await channel.next()
    guard case .queueStatus = thirdMsg else {
      Issue.record("Expected queueStatus for qualified party, got \(thirdMsg)")
      return
    }
  }

  // MARK: - 2. Double Down (2x) & REALPOLITIK (3x) category rotation + post-takeover restriction

  @Test(
    "Best-of-3 rotates in sitting-out categories with 0 repeated prompts across all 3 games, and post-takeover restricts to persisted categories"
  )
  func bestOf3RotatesSittingOutCategoriesAndPostTakeoverRestricts() async throws {
    let engine = Engine(rules: .v5Online)
    await engine.registry.setRematchCoordinator(engine.rematchCoordinator)

    let p1 = await engine.addUser()
    let p2 = await engine.addUser()
    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()

    await engine.matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Self.syndicateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.witchesAndStitchesID
      ),
      clientSeq: 1
    )
    await engine.matchmaker.joinQueue(
      userId: p2,
      channel: ch2,
      join: JoinQueue(
        bases: Self.maverickBases,
        look: .vultureSenator,
        partyId: PoliticalPartyCatalog.hornedUpID
      ),
      clientSeq: 1
    )

    guard case .matchFound(let found1) = try await ch1.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound(let found1P2) = try await ch2.next("matchFound") else {
      throw UnexpectedMessage()
    }
    let game1Categories = Set(found1.setup.schedule.blocks.map(\.category))
    #expect(game1Categories.count == 5)
    let sittingOutGame1 = Set(TopicCategory.allCases).subtracting(game1Categories)
    #expect(sittingOutGame1.count == 2)
    // Sitting-out categories never cross the wire in setup
    for excluded in sittingOutGame1 {
      #expect(found1.setup.yourBases[excluded] == nil)
      #expect(found1.setup.yourPartyBases?[excluded] == nil)
      #expect(found1.setup.opponentBases[excluded] == nil)
      #expect(found1.setup.opponentPartyBases?[excluded] == nil)
    }

    // Play Game 1 to completion (P1 wins via repeated moves)
    let (room1, _) = try #require(await engine.registry.seat(of: p1))
    let game1Prompts = try await playOutMatch(
      room: room1, ch1: ch1, ch2: ch2,
      initialProgress1: found1.progress, initialProgress2: found1P2.progress,
      p1WinsBias: true)
    #expect(!game1Prompts.isEmpty)

    // Both players accept Double Down (2x)
    await engine.rematchCoordinator.offerRematch(userId: p1, connectionId: ch1.id, channel: ch1)
    await engine.rematchCoordinator.acceptRematch(userId: p2, connectionId: ch2.id, channel: ch2)

    guard case .matchFound(let found2) = try await ch1.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound = try await ch2.next("matchFound") else {
      throw UnexpectedMessage()
    }
    let game2Categories = Set(found2.setup.schedule.blocks.map(\.category))
    #expect(game2Categories.count == 5)
    // Both sitting-out categories from Game 1 MUST rotate into Game 2!
    #expect(sittingOutGame1.isSubset(of: game2Categories))
    // Real bases and party bases for the newly rotated categories are present and accurate
    let maverickProfile = CategoryBaseProfile(bases: Self.maverickBases)
    let maverickPartyBases = PoliticalPartyCatalog.hornedUp.platformProfile(
      for: maverickProfile)
    for cat in sittingOutGame1 {
      #expect(found2.setup.yourBases[cat] == Self.syndicateBases[cat])
      #expect(found2.setup.opponentBases[cat] == Self.maverickBases[cat])
      #expect(found2.setup.opponentPartyBases?[cat] == maverickPartyBases.base(for: cat))
    }
    // Zero repeated prompts between Game 1 and Game 2
    let game2AllPrompts = Set(found2.setup.schedule.allStandardPrompts.map(\.id))
    #expect(game1Prompts.isDisjoint(with: game2AllPrompts))

    // Simulate a server takeover mid-Game 2 so in-memory 7-category bases are lost!
    let (room2, _) = try #require(await engine.registry.seat(of: p1))
    let game2MatchId = room2.matchId
    await engine.registry.evict(matchId: game2MatchId, epoch: room2.roomEpoch)

    let takenOverRoom = try await engine.registry.roomForReconnect(matchId: game2MatchId)
    let ch1After = FakeOutboundChannel()
    let ch2After = FakeOutboundChannel()
    await takenOverRoom.attach(seat: .playerOne, channel: ch1After)
    await takenOverRoom.attach(seat: .playerTwo, channel: ch2After)
    guard case .matchSnapshot(let snap1) = try await ch1After.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    guard case .matchSnapshot(let snap2) = try await ch2After.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }

    // Play Game 2 to completion with P2 winning so REALPOLITIK (3x) unlocks
    let game2Prompts = try await playOutMatch(
      room: takenOverRoom, ch1: ch1After, ch2: ch2After,
      initialProgress1: snap1.progress, initialProgress2: snap2.progress,
      p1WinsBias: false)
    #expect(!game2Prompts.isEmpty)
    #expect(game1Prompts.isDisjoint(with: game2Prompts))

    // Both players accept REALPOLITIK (3x) after takeover:
    // Because full 7-category bases were evicted on takeover, Game 3 MUST restrict
    // strictly to Game 2's 5 persisted categories without fabricating defaults!
    await engine.rematchCoordinator.offerRematch(
      userId: p1, connectionId: ch1After.id, channel: ch1After)
    await engine.rematchCoordinator.acceptRematch(
      userId: p2, connectionId: ch2After.id, channel: ch2After)

    guard case .matchFound(let found3) = try await ch1After.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound(let found3P2) = try await ch2After.next("matchFound") else {
      throw UnexpectedMessage()
    }
    let game3Categories = Set(found3.setup.schedule.blocks.map(\.category))
    #expect(game3Categories == game2Categories)
    #expect(found3.setup.series?.stage == .realpolitik)
    #expect(found3.setup.series?.stakesMultiplier == 3)

    // Play Game 3 to completion and verify 0 repeated prompts across ALL 3 games!
    let (room3, _) = try #require(await engine.registry.seat(of: p1))
    let game3Prompts = try await playOutMatch(
      room: room3, ch1: ch1After, ch2: ch2After,
      initialProgress1: found3.progress, initialProgress2: found3P2.progress,
      p1WinsBias: true)
    #expect(!game3Prompts.isEmpty)
    let priorPrompts = game1Prompts.union(game2Prompts)
    #expect(priorPrompts.isDisjoint(with: game3Prompts))
  }

  // MARK: - 3. Server-hosted Automaton fallback picks qualified party & scores v5 turns

  @Test(
    "Server-hosted Automaton fallback picks a qualified party and scores exact v5 +2/+4/+6 deltas")
  func computerFallbackPicksQualifiedPartyAndScoresV5() async throws {
    let engine = Engine(rules: .v5Online, computerOfferDelay: .seconds(30))
    let human = await engine.addUser()
    let ch = FakeOutboundChannel()

    await engine.matchmaker.joinQueue(
      userId: human,
      channel: ch,
      join: JoinQueue(
        bases: Self.syndicateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.witchesAndStitchesID
      ),
      clientSeq: 1
    )
    _ = try await ch.next("queueStatus")
    engine.clock.advance(by: .seconds(31))

    await engine.matchmaker.acceptComputerMatch(
      userId: human, connectionId: ch.id, difficulty: .hard, clientSeq: 2)
    guard case .matchFound(let found) = try await ch.next("matchFound") else {
      throw UnexpectedMessage()
    }

    #expect(found.setup.opponentIsComputer == true)
    #expect(found.setup.rules.useDualPartyScoring == true)
    #expect(found.setup.yourPartyId == PoliticalPartyCatalog.witchesAndStitchesID)
    let computerPartyId = try #require(found.setup.opponentPartyId)
    let computerParty = try #require(PoliticalPartyCatalog.party(id: computerPartyId))
    let oppPartyBases = try #require(found.setup.opponentPartyBases)
    #expect(oppPartyBases.count == 5)

    // Verify computer's party bases match its party's platform and that a 7-category completion
    // of its scheduled bases qualifies for the assigned party.
    if let fixed = computerParty.fixedPlatform {
      for (cat, base) in oppPartyBases {
        #expect(base == fixed.base(for: cat))
      }
    } else {
      // Horned Up anchors 5 arenas to overall alignment with 2 shifted wild arenas.
      let matchesDynamicPlatform = Ideology.allCases.contains { overall in
        let expected = computerParty.platformProfile(for: .uniform(overall))
        return oppPartyBases.allSatisfy { $0.value == expected.base(for: $0.key) }
      }
      #expect(matchesDynamicPlatform)
    }
    let scheduledCats = Array(found.setup.opponentBases.keys)
    let missingCats = TopicCategory.allCases.filter { !scheduledCats.contains($0) }
    var foundQualifyingCompletion = false
    for a in Ideology.allCases {
      for b in Ideology.allCases {
        var full = found.setup.opponentBases
        if missingCats.count >= 1 { full[missingCats[0]] = a }
        if missingCats.count >= 2 { full[missingCats[1]] = b }
        if computerParty.isQualified(by: CategoryBaseProfile(bases: full)) {
          foundQualifyingCompletion = true
          break
        }
      }
      if foundQualifyingCompletion { break }
    }
    #expect(foundQualifyingCompletion)

    // Play turns until at least one non-tie turn resolves and verify exact v5 +2/+4/+6 deltas!
    let (room, _) = try #require(await engine.registry.seat(of: human))
    var progress = found.progress
    var sawNonTieDelta = false
    let rules = RuleSet.v5Online
    for seq in 3..<15 {
      guard case .awaitingMoves(let turnIndex, _) = progress.phase,
        let pick = progress.yourOptions.first
      else {
        break
      }
      await room.submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: pick, clientSeq: seq)
      guard case .turnResolved(let resolved) = try await ch.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      let r = resolved.result
      let myPartyBase = try #require(r.yourPartyBase)
      let oppPartyBase = try #require(r.opponentPartyBase)
      let myMove = try #require(r.yourMove)
      let oppMove = try #require(r.opponentMove)
      let expectedMyDelta: Int =
        if myMove.defeats(oppMove) {
          Scoring.halfPointsForWin(
            pick: myMove, base: r.yourBase, partyBase: myPartyBase, rules: rules)
        } else {
          0
        }
      let expectedOppDelta: Int =
        if oppMove.defeats(myMove) {
          Scoring.halfPointsForWin(
            pick: oppMove, base: r.opponentBase, partyBase: oppPartyBase, rules: rules)
        } else {
          0
        }
      #expect(r.yourDeltaHalfPoints == expectedMyDelta)
      #expect(r.opponentDeltaHalfPoints == expectedOppDelta)
      if expectedMyDelta > 0 || expectedOppDelta > 0 {
        #expect([2, 4, 6].contains(max(expectedMyDelta, expectedOppDelta)))
        sawNonTieDelta = true
        break
      }
      progress = resolved.progress
      if case .finished = progress.phase { break }
    }
    #expect(sawNonTieDelta)
  }

  // MARK: - 4. Mid-match consent withdrawal blocks RematchCoordinatorActor window

  @Test(
    "Mid-match consent withdrawal prevents RematchCoordinatorActor from opening a rematch window")
  func midMatchConsentWithdrawalPreventsRematchWindow() async throws {
    let engine = Engine(rules: .v5Online)
    await engine.registry.setRematchCoordinator(engine.rematchCoordinator)

    let p1 = await engine.addUser()
    let p2 = await engine.addUser()
    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()

    await engine.matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Self.syndicateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.witchesAndStitchesID
      ),
      clientSeq: 1
    )
    await engine.matchmaker.joinQueue(
      userId: p2,
      channel: ch2,
      join: JoinQueue(
        bases: Self.maverickBases,
        look: .vultureSenator,
        partyId: PoliticalPartyCatalog.hornedUpID
      ),
      clientSeq: 1
    )

    guard case .matchFound(let found1) = try await ch1.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound(let found2) = try await ch2.next("matchFound") else {
      throw UnexpectedMessage()
    }

    // Player 1 withdraws consent mid-match!
    let withdrawn = try await engine.store.withdrawConsent(userId: p1)
    #expect(withdrawn.consentVersion == nil)
    #expect(withdrawn.partyId == nil)

    // Play Game 1 to natural completion
    let (room1, _) = try #require(await engine.registry.seat(of: p1))
    let (finished1, _) = try await playOutMatchReturningFinished(
      room: room1, ch1: ch1, ch2: ch2,
      initialProgress1: found1.progress, initialProgress2: found2.progress,
      p1WinsBias: true)

    // Because P1 withdrew consent mid-match, NO rematch window is opened!
    #expect(finished1.rematchWindowMs == nil)

    // Even if P1 tries to offer rematch anyway, it is rejected with rematchUnavailable.
    await engine.rematchCoordinator.offerRematch(userId: p1, connectionId: ch1.id, channel: ch1)
    let reply = try await ch1.next()
    guard case .rematchUnavailable = reply else {
      Issue.record("Expected rematchUnavailable after mid-match withdrawal, got \(reply)")
      return
    }
  }

  @Test(
    "Mid-match consent withdrawal followed by re-consent before match end STILL blocks rematch window"
  )
  func midMatchWithdrawAndReconsentStillBlocksRematchWindow() async throws {
    let engine = Engine(rules: .v5Online)
    await engine.registry.setRematchCoordinator(engine.rematchCoordinator)

    let p1 = await engine.addUser()
    let p2 = await engine.addUser()
    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()

    await engine.matchmaker.joinQueue(
      userId: p1,
      channel: ch1,
      join: JoinQueue(
        bases: Self.syndicateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.witchesAndStitchesID
      ),
      clientSeq: 1
    )
    await engine.matchmaker.joinQueue(
      userId: p2,
      channel: ch2,
      join: JoinQueue(
        bases: Self.maverickBases,
        look: .vultureSenator,
        partyId: PoliticalPartyCatalog.hornedUpID
      ),
      clientSeq: 1
    )

    guard case .matchFound(let found1) = try await ch1.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound(let found2) = try await ch2.next("matchFound") else {
      throw UnexpectedMessage()
    }

    // Player 1 withdraws consent AND re-consents mid-match!
    _ = try await engine.store.withdrawConsent(userId: p1)
    let reconsented = try await engine.store.updateConsent(
      userId: p1, version: GameWire.currentConsentVersion)
    #expect(reconsented.consentVersion == GameWire.currentConsentVersion)
    #expect(reconsented.partyId == nil)

    // Play Game 1 to natural completion
    let (room1, _) = try #require(await engine.registry.seat(of: p1))
    let (finished1, _) = try await playOutMatchReturningFinished(
      room: room1, ch1: ch1, ch2: ch2,
      initialProgress1: found1.progress, initialProgress2: found2.progress,
      p1WinsBias: true)

    // Even after re-consent, stale pre-withdrawal RAM bases/party MUST NOT resurrect via rematch!
    #expect(finished1.rematchWindowMs == nil)
  }

  // MARK: - 5. MatchValidation.plan resolves nil partyBases on v5 before pruning

  @Test("MatchValidation.plan resolves nil partyBases on full 7 categories before pruning in v5")
  func matchValidationResolvesNilPartyBasesBeforePruning() async throws {
    let store = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1200, username: "Maverick_1")
    await store.addUser(p2, rating: 1200, username: "Lantern_2")

    var rng = SeededRandomNumberGenerator(seed: 1931)
    let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
    let fullP1 = CategoryBaseProfile(bases: Self.maverickBases)
    let fullP2 = CategoryBaseProfile.uniform(.liberal)
    let expectedP1Platform = PoliticalPartyCatalog.hornedUp.platformProfile(
      for: fullP1)

    let created = try await store.createMatch(
      NewMatchInput(
        matchId: UUID(),
        ownerInstance: UUID(),
        rules: .v5Online,
        schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: fullP1, look: .boarMagnate, eloBefore: 1200,
          partyId: PoliticalPartyCatalog.hornedUpID, partyBases: nil),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: fullP2, look: .vultureSenator, eloBefore: 1200,
          partyId: nil, partyBases: nil)
      )
    )
    let storedP1PartyBases = try #require(created.p1PartyBases)
    #expect(storedP1PartyBases.bases.count == 5)
    for (cat, base) in storedP1PartyBases.bases {
      #expect(base == expectedP1Platform.base(for: cat))
    }
    #expect(created.p1PartyId == PoliticalPartyCatalog.hornedUpID)
    #expect(created.p2PartyId != nil)
    #expect(created.p2PartyBases?.bases.count == 5)
  }

  // MARK: - 6. InMemoryMatchStore withdrawConsent parity (voided matches, Hall of Fame, profiles)

  @Test(
    "InMemoryMatchStore withdrawConsent scrubs finished, voided, Hall of Fame, and profile partyId")
  func inMemoryWithdrawConsentParity() async throws {
    let store = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1400, username: "Alpha_1")
    await store.addUser(p2, rating: 1200, username: "Beta_2")

    var rng = SeededRandomNumberGenerator(seed: 1932)
    let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
    let p1Bases = CategoryBaseProfile.uniform(.liberal)
    let p2Bases = CategoryBaseProfile.uniform(.conservative)
    let p1Party = PoliticalPartyCatalog.taurineThicknecks
    let p2Party = PoliticalPartyCatalog.bleachedBrass

    // Match 1: finished
    let m1 = UUID()
    let c1 = try await store.createMatch(
      NewMatchInput(
        matchId: m1, ownerInstance: UUID(), rules: .v5Online, schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: p1Bases, look: .boarMagnate, eloBefore: 1400,
          partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Bases)),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: p2Bases, look: .vultureSenator, eloBefore: 1200,
          partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Bases))
      ))
    _ = try await store.recordQuitForfeit(
      QuitForfeitWrite(matchId: m1, roomEpoch: c1.roomEpoch, quitter: .playerTwo))

    // Match 2: voided
    let m2 = UUID()
    let c2 = try await store.createMatch(
      NewMatchInput(
        matchId: m2, ownerInstance: UUID(), rules: .v5Online, schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: p1Bases, look: .boarMagnate, eloBefore: 1400,
          partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Bases)),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: p2Bases, look: .vultureSenator, eloBefore: 1200,
          partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Bases))
      ))
    try await store.voidMatch(matchId: m2, epoch: c2.roomEpoch)

    // Rollover season so p1 enters Hall of Fame with partyId
    await store.addSeason(c1.seasonId, endsAt: Date().addingTimeInterval(-60))
    _ = try await store.runSeasonRollover(minimumMatches: 1)
    let hofBefore = await store.hallOfFame(seasonId: c1.seasonId)
    #expect(hofBefore.first { $0.userId == p1 }?.partyId == p1Party.id)

    // Withdraw consent for p1
    let profile = try await store.withdrawConsent(userId: p1)
    #expect(profile.consentVersion == nil)
    #expect(profile.partyId == nil)

    // Finished AND voided matches are both scrubbed
    let b1 = try await store.loadMatch(matchId: m1)
    let b1P1 = try #require(b1.players.first { $0.seat == .playerOne })
    #expect(b1P1.bases == nil)
    #expect(b1P1.partyId == nil)
    #expect(b1P1.partyBases == nil)

    let b2 = try await store.loadMatch(matchId: m2)
    let b2P1 = try #require(b2.players.first { $0.seat == .playerOne })
    #expect(b2P1.bases == nil)
    #expect(b2P1.partyId == nil)
    #expect(b2P1.partyBases == nil)

    // Hall of Fame and public player profile hide partyId
    let hofAfter = await store.hallOfFame(seasonId: c1.seasonId)
    #expect(hofAfter.first { $0.userId == p1 }?.partyId == nil)
    let publicProfile = try #require(
      try await store.loadPlayerProfile(targetUserId: p1, viewerUserId: p2))
    #expect(publicProfile.partyId == nil)
  }

  /// Helper driving a room until `matchFinished` arrives on both channels using only public
  /// `WireMatchProgress` messages (zero `Mirror` reflection), returning played prompt IDs.
  private func playOutMatch(
    room: MatchRoomActor<TestClock>,
    ch1: FakeOutboundChannel,
    ch2: FakeOutboundChannel,
    initialProgress1: WireMatchProgress,
    initialProgress2: WireMatchProgress,
    p1WinsBias: Bool
  ) async throws -> Set<String> {
    var playedPrompts: Set<String> = []
    var prog1 = initialProgress1
    var prog2 = initialProgress2
    var seq = 10
    while true {
      guard case .awaitingMoves(let turnIndex, _) = prog1.phase else { break }
      let p1Opts = prog1.yourOptions
      let p2Opts = prog2.yourOptions

      var chosenP1 = try #require(p1Opts.first)
      var chosenP2 = try #require(p2Opts.first)
      outer: for m1 in p1Opts {
        for m2 in p2Opts {
          if p1WinsBias && m1.defeats(m2) {
            chosenP1 = m1
            chosenP2 = m2
            break outer
          } else if !p1WinsBias && m2.defeats(m1) {
            chosenP1 = m1
            chosenP2 = m2
            break outer
          }
        }
      }

      seq += 1
      await room.submitMove(
        seat: .playerOne, turnIndex: turnIndex, ideology: chosenP1, clientSeq: seq)
      seq += 1
      await room.submitMove(
        seat: .playerTwo, turnIndex: turnIndex, ideology: chosenP2, clientSeq: seq)

      guard case .turnResolved(let t1) = try await ch1.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      guard case .turnResolved(let t2) = try await ch2.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      if let pid = t1.result.promptId { playedPrompts.insert(pid) }
      prog1 = t1.progress
      prog2 = t2.progress
      if case .finished = prog1.phase { break }
    }
    _ = try await ch1.next("matchFinished")
    _ = try await ch2.next("matchFinished")
    return playedPrompts
  }

  private func playOutMatchReturningFinished(
    room: MatchRoomActor<TestClock>,
    ch1: FakeOutboundChannel,
    ch2: FakeOutboundChannel,
    initialProgress1: WireMatchProgress,
    initialProgress2: WireMatchProgress,
    p1WinsBias: Bool
  ) async throws -> (MatchFinished, MatchFinished) {
    var prog1 = initialProgress1
    var prog2 = initialProgress2
    var seq = 10
    while true {
      guard case .awaitingMoves(let turnIndex, _) = prog1.phase else { break }
      let p1Opts = prog1.yourOptions
      let p2Opts = prog2.yourOptions
      var chosenP1 = try #require(p1Opts.first)
      var chosenP2 = try #require(p2Opts.first)
      outer: for m1 in p1Opts {
        for m2 in p2Opts {
          if p1WinsBias && m1.defeats(m2) {
            chosenP1 = m1
            chosenP2 = m2
            break outer
          } else if !p1WinsBias && m2.defeats(m1) {
            chosenP1 = m1
            chosenP2 = m2
            break outer
          }
        }
      }
      seq += 1
      await room.submitMove(
        seat: .playerOne, turnIndex: turnIndex, ideology: chosenP1, clientSeq: seq)
      seq += 1
      await room.submitMove(
        seat: .playerTwo, turnIndex: turnIndex, ideology: chosenP2, clientSeq: seq)
      guard case .turnResolved(let t1) = try await ch1.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      guard case .turnResolved(let t2) = try await ch2.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      prog1 = t1.progress
      prog2 = t2.progress
      if case .finished = prog1.phase { break }
    }
    guard case .matchFinished(let f1) = try await ch1.next("matchFinished") else {
      throw UnexpectedMessage()
    }
    guard case .matchFinished(let f2) = try await ch2.next("matchFinished") else {
      throw UnexpectedMessage()
    }
    return (f1, f2)
  }
}

extension PostgresSuite {
  @Suite("Track 3D Postgres: Horned Up Takeover Replay & Privacy Scrubs")
  struct Track3DPostgresTests {
    @Test("v5 match with horned_up replays bit-for-bit across Postgres takeover")
    func hornedUpV5TakeoverReplayParity() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let clock = TestClock()
        let config = ConnectionConfig()
        let logger = Logger(label: "track3d-pg-test")
        let registry = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)

        let p1 = try await insertUser(elo: 1200, on: sql)
        let p2 = try await insertUser(elo: 1200, on: sql)

        var rng = SeededRandomNumberGenerator(seed: 1928)
        let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
        let scheduledCategories = WireProjector.scheduledCategories(in: schedule)
        let sittingOut = Set(TopicCategory.allCases).subtracting(scheduledCategories)
        #expect(sittingOut.count == 2)

        let p1Profile = CategoryBaseProfile(bases: [
          .monetarySurrealism: .radical,
          .impossibleTransit: .liberal,
          .publicSpectacle: .moderate,
          .parlorBureaucracy: .conservative,
          .celestialCustoms: .reactionary,
          .landAndIndustry: .radical,
          .healthAndWelfare: .conservative,
        ])
        let p2Profile = CategoryBaseProfile.uniform(.liberal)
        let p1Party = PoliticalPartyCatalog.hornedUp
        let p2Party = PoliticalPartyCatalog.taurineThicknecks
        let expectedP1Platform = p1Party.platformProfile(for: p1Profile)

        let ch1 = FakeOutboundChannel()
        let ch2 = FakeOutboundChannel()
        let room1 = try await registry.createRoom(
          rules: .v5Online,
          schedule: schedule,
          playerOne: NewMatchPlayer(
            userId: p1, bases: p1Profile, look: .boarMagnate, eloBefore: 1200,
            partyId: p1Party.id, partyBases: expectedP1Platform),
          playerTwo: NewMatchPlayer(
            userId: p2, bases: p2Profile, look: .vultureSenator, eloBefore: 1200,
            partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Profile)),
          looks: (.boarMagnate, .vultureSenator),
          channels: (ch1, ch2)
        )
        guard case .matchFound(let setupMsg1) = try await ch1.next("matchFound") else {
          throw UnexpectedMessage()
        }
        guard case .matchFound(let setupMsg2) = try await ch2.next("matchFound") else {
          throw UnexpectedMessage()
        }

        // WireMatchSetup carries pruned 5-category party bases and never leaks sitting-out categories
        #expect(setupMsg1.setup.yourPartyId == PoliticalPartyCatalog.hornedUpID)
        #expect(setupMsg1.setup.opponentPartyId == PoliticalPartyCatalog.taurineThicknecksID)
        #expect(setupMsg1.setup.yourPartyBases?.count == 5)
        for excluded in sittingOut {
          #expect(setupMsg1.setup.yourBases[excluded] == nil)
          #expect(setupMsg1.setup.yourPartyBases?[excluded] == nil)
        }

        // Verify Postgres stored pruned 5-category party_bases and updated users.party_id
        let account1 = try #require(try await store.loadAccountProfile(userId: p1))
        #expect(account1.partyId == PoliticalPartyCatalog.hornedUpID)
        let bundleBefore = try await store.loadMatch(matchId: room1.matchId)
        let storedP1 = try #require(bundleBefore.players.first { $0.seat == .playerOne })
        #expect(storedP1.partyId == PoliticalPartyCatalog.hornedUpID)
        #expect(storedP1.partyBases?.bases.count == 5)
        for excluded in sittingOut {
          #expect(storedP1.partyBases?.bases[excluded] == nil)
        }

        // Play 3 turns using public WireProgress options (zero Mirror reflection), then take over
        var prog1 = setupMsg1.progress
        var prog2 = setupMsg2.progress
        for turn in 0..<3 {
          let m1 = try #require(prog1.yourOptions.first)
          let m2 = try #require(prog2.yourOptions.last)
          await room1.submitMove(
            seat: .playerOne, turnIndex: turn, ideology: m1, clientSeq: turn + 1)
          await room1.submitMove(
            seat: .playerTwo, turnIndex: turn, ideology: m2, clientSeq: turn + 1)
          guard case .turnResolved(let t1) = try await ch1.next("turnResolved") else {
            throw UnexpectedMessage()
          }
          guard case .turnResolved(let t2) = try await ch2.next("turnResolved") else {
            throw UnexpectedMessage()
          }
          prog1 = t1.progress
          prog2 = t2.progress
        }

        let takeover = try await store.takeoverMatch(
          matchId: room1.matchId, newOwnerInstance: UUID(), resumeWindowMs: 3_000)
        #expect(takeover.rebuiltState.history.count == 3)
        #expect(takeover.rebuiltState.p1HalfPoints == prog1.yourTotalHalfPoints)
        #expect(takeover.rebuiltState.p2HalfPoints == prog1.opponentTotalHalfPoints)
        #expect(takeover.rebuiltState.p1PartyId == PoliticalPartyCatalog.hornedUpID)
        #expect(takeover.rebuiltState.p1PartyBases == storedP1.partyBases)
        await registry.drain()
      }
    }

    @Test(
      "deleteAccount of unrelated user X never wipes live computer seat party/stage_look of user Y"
    )
    func deleteAccountDoesNotCorruptLiveComputerMatch() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let clock = TestClock()
        let config = ConnectionConfig()
        let logger = Logger(label: "track3d-pg-comp-delete")
        let registry = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)

        let playerX = try await insertUser(elo: 1200, on: sql)
        let playerY = try await insertUser(elo: 1250, on: sql)

        let chY = FakeOutboundChannel()
        let yBases = CategoryBaseProfile.uniform(.liberal)
        let yParty = PoliticalPartyCatalog.taurineThicknecks
        var compRng = SeededRandomNumberGenerator(seed: 1930)
        let compSchedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &compRng)
        let roomY = try await registry.createComputerRoom(
          rules: .v5Online,
          schedule: compSchedule,
          human: NewMatchPlayer(
            userId: playerY,
            bases: yBases,
            look: .boarMagnate,
            eloBefore: 1250,
            username: "Player_Y",
            stageLook: .standardBroadsheet,
            partyId: yParty.id,
            partyBases: yParty.platformProfile(for: yBases)
          ),
          humanLook: .boarMagnate,
          humanStageLook: .standardBroadsheet,
          humanChannel: chY,
          difficulty: .hard
        )
        guard case .matchFound(let foundY) = try await chY.next("matchFound") else {
          throw UnexpectedMessage()
        }

        // Resolve Turn 0 in Player Y's live computer match
        let pick0 = try #require(foundY.progress.yourOptions.first)
        await roomY.submitMove(seat: .playerOne, turnIndex: 0, ideology: pick0, clientSeq: 1)
        _ = try await chY.next("turnResolved")

        let beforeDelete = try await store.loadMatch(matchId: roomY.matchId)
        let compSeatBefore = try #require(beforeDelete.players.first { $0.seat == .playerTwo })
        #expect(compSeatBefore.userId == nil)
        #expect(compSeatBefore.computerDifficulty == .hard)
        #expect(compSeatBefore.partyId != nil)
        #expect(compSeatBefore.partyBases != nil)
        #expect(compSeatBefore.stageLook != nil)

        // Unrelated player X deletes their account!
        let outcome = try await store.deleteAccount(userId: playerX, enqueueRevocation: false)
        guard case .deleted = outcome else {
          Issue.record("Expected playerX deletion to succeed")
          return
        }

        // Player Y's live computer seat MUST remain completely intact!
        let afterDelete = try await store.loadMatch(matchId: roomY.matchId)
        let compSeatAfter = try #require(afterDelete.players.first { $0.seat == .playerTwo })
        #expect(compSeatAfter.partyId == compSeatBefore.partyId)
        #expect(compSeatAfter.partyBases == compSeatBefore.partyBases)
        #expect(compSeatAfter.stageLook == compSeatBefore.stageLook)

        // Takeover replays cleanly with zero voiding and identical computer party data!
        let takeover = try await store.takeoverMatch(
          matchId: roomY.matchId, newOwnerInstance: UUID(), resumeWindowMs: 3_000)
        #expect(takeover.rebuiltState.history.count == 1)
        #expect(takeover.rebuiltState.p2PartyId == compSeatBefore.partyId)
        #expect(takeover.rebuiltState.p2PartyBases == compSeatBefore.partyBases)
        await registry.drain()
      }
    }

    @Test(
      "Consent withdrawal (including mid-match & Hall of Fame) and account deletion scrub party_id everywhere and hide it on League/HoF/Profile"
    )
    func consentWithdrawalAndAccountDeletionScrubPartyData() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let p1 = try await insertUser(elo: 1350, on: sql)
        let p2 = try await insertUser(elo: 1200, on: sql)

        var rng = SeededRandomNumberGenerator(seed: 1929)
        let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
        let p1Bases = CategoryBaseProfile.uniform(.liberal)
        let p2Bases = CategoryBaseProfile.uniform(.conservative)
        let p1Party = PoliticalPartyCatalog.taurineThicknecks
        let p2Party = PoliticalPartyCatalog.bleachedBrass

        // Create and finish a match so both players have party_id and party_bases in match_players
        let matchId1 = UUID()
        let created1 = try await store.createMatch(
          NewMatchInput(
            matchId: matchId1,
            ownerInstance: UUID(),
            rules: .v5Online,
            schedule: schedule,
            playerOne: NewMatchPlayer(
              userId: p1, bases: p1Bases, look: .boarMagnate, eloBefore: 1350,
              partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Bases)),
            playerTwo: NewMatchPlayer(
              userId: p2, bases: p2Bases, look: .vultureSenator, eloBefore: 1200,
              partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Bases))
          ))
        _ = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: matchId1, roomEpoch: created1.roomEpoch, quitter: .playerTwo))

        // Insert Hall of Fame rows for BOTH p1 (who will withdraw consent) and p2 (who will delete account)
        try await sql.raw(
          """
          INSERT INTO seasons (id, starts_at, ends_at, reset_completed_at)
          VALUES ('2025-Q4', '2025-10-01T00:00:00Z'::timestamptz, '2026-01-01T00:00:00Z'::timestamptz, '2026-01-01T00:05:00Z'::timestamptz)
          ON CONFLICT DO NOTHING
          """
        ).run()
        try await sql.raw(
          """
          INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look, party_id)
          VALUES ('2025-Q4', 1, \(bind: p1), 1450, '{}'::jsonb, '{}'::jsonb, \(bind: p1Party.id)),
                 ('2025-Q4', 2, \(bind: p2), 1400, '{}'::jsonb, '{}'::jsonb, \(bind: p2Party.id))
          """
        ).run()

        // Before withdrawal, leaderboard, Hall of Fame, and player profile expose p1's partyId
        let lbBefore = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 1)
        #expect(lbBefore.ranked.first { $0.userId == p1 }?.entry.partyId == p1Party.id)
        let hofBefore = try await reportStore.loadHallOfFame(seasonId: "2025-Q4")
        #expect(hofBefore.entries.first { $0.userId == p1 }?.partyId == p1Party.id)
        let profBefore = try #require(
          try await store.loadPlayerProfile(targetUserId: p1, viewerUserId: p2))
        #expect(profBefore.partyId == p1Party.id)

        // Start a 2nd active match for p1, withdraw consent MID-MATCH, then finish it!
        let matchId2 = UUID()
        let created2 = try await store.createMatch(
          NewMatchInput(
            matchId: matchId2,
            ownerInstance: UUID(),
            rules: .v5Online,
            schedule: schedule,
            playerOne: NewMatchPlayer(
              userId: p1, bases: p1Bases, look: .boarMagnate, eloBefore: 1350,
              partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Bases)),
            playerTwo: NewMatchPlayer(
              userId: p2, bases: p2Bases, look: .vultureSenator, eloBefore: 1200,
              partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Bases))
          ))

        let withdrawnProfile = try await store.withdrawConsent(userId: p1)
        #expect(withdrawnProfile.consentVersion == nil)
        #expect(withdrawnProfile.partyId == nil)

        // Finished match 1's p1 seat AND p1's Hall of Fame row are scrubbed immediately!
        let bundle1AfterWithdraw = try await store.loadMatch(matchId: matchId1)
        let m1P1 = try #require(bundle1AfterWithdraw.players.first { $0.seat == .playerOne })
        #expect(m1P1.bases == nil)
        #expect(m1P1.partyId == nil)
        #expect(m1P1.partyBases == nil)

        let p1HofRow = try #require(
          try await sql.raw(
            "SELECT party_id FROM seasonal_hall_of_fame WHERE season_id = '2025-Q4' AND rank = 1"
          ).first())
        #expect(try p1HofRow.decode(column: "party_id", as: String?.self) == nil)

        // Leaderboard, Hall of Fame, and Player Profile all hide p1's partyId after withdrawal
        let lbAfter = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 1)
        #expect(lbAfter.ranked.first { $0.userId == p1 }?.entry.partyId == nil)
        let hofAfter = try await reportStore.loadHallOfFame(seasonId: "2025-Q4")
        #expect(hofAfter.entries.first { $0.userId == p1 }?.partyId == nil)
        let profAfter = try #require(
          try await store.loadPlayerProfile(targetUserId: p1, viewerUserId: p2))
        #expect(profAfter.partyId == nil)

        // Now finish match 2: mid-match consent withdrawal MUST scrub p1's party_id and party_bases on finish!
        _ = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: matchId2, roomEpoch: created2.roomEpoch, quitter: .playerOne))
        let bundle2AfterFinish = try await store.loadMatch(matchId: matchId2)
        let m2P1 = try #require(bundle2AfterFinish.players.first { $0.seat == .playerOne })
        #expect(m2P1.bases == nil)
        #expect(m2P1.partyId == nil)
        #expect(m2P1.partyBases == nil)

        // Delete p2's account: match_players AND seasonal_hall_of_fame party_id/party_bases must be scrubbed!
        let deletion = try await store.deleteAccount(userId: p2, enqueueRevocation: false)
        guard case .deleted = deletion else {
          Issue.record("Expected p2 deletion to succeed")
          return
        }
        let bundle1AfterDelete = try await store.loadMatch(matchId: matchId1)
        let m1P2 = try #require(bundle1AfterDelete.players.first { $0.seat == .playerTwo })
        #expect(m1P2.userId == nil)
        #expect(m1P2.bases == nil)
        #expect(m1P2.partyId == nil)
        #expect(m1P2.partyBases == nil)

        let hofRow = try #require(
          try await sql.raw(
            "SELECT user_id, party_id FROM seasonal_hall_of_fame WHERE season_id = '2025-Q4' AND rank = 2"
          ).first())
        #expect(try hofRow.decode(column: "user_id", as: UUID?.self) == nil)
        #expect(try hofRow.decode(column: "party_id", as: String?.self) == nil)

        // Rollback-era withdrawal hygiene: simulate a player whose consent was cleared or
        // downgraded to v2 on an older revision that did not know about party_id.
        try await sql.raw(
          """
          UPDATE users SET bases_consent_version = 2, bases_consent_at = now(), party_id = 'witches_and_stitches'
          WHERE id = \(bind: p1)
          """
        ).run()
        try await sql.raw(
          """
          UPDATE seasonal_hall_of_fame SET party_id = 'witches_and_stitches'
          WHERE season_id = '2025-Q4' AND rank = 1
          """
        ).run()
        let v2Account = try #require(try await store.loadAccountProfile(userId: p1))
        #expect(v2Account.partyId == nil)
        let v2Hof = try await reportStore.loadHallOfFame(seasonId: "2025-Q4")
        #expect(v2Hof.entries.first { $0.userId == p1 }?.partyId == nil)

        // Re-consenting to Consent v3 MUST scrub any leftover rollback-era party_id!
        let reconsentedP1 = try await store.updateConsent(
          userId: p1, version: GameWire.currentConsentVersion)
        #expect(reconsentedP1.partyId == nil)
        let v3Hof = try await reportStore.loadHallOfFame(seasonId: "2025-Q4")
        #expect(v3Hof.entries.first { $0.userId == p1 }?.partyId == nil)
      }
    }
  }
}
