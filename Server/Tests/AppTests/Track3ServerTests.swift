import Fluent
import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Logging
import Testing
import Vapor
import VaporTesting

@testable import App

@Suite(
  "Track 3: Computer Fallback, v4 Fast-Forward, Rematch Series & Fair Play", .timeLimit(.minutes(2))
)
struct Track3EngineTests {
  // MARK: - 30s Computer Offer Timing, Season Hold & Atomic Human Race

  @Test(
    "Computer offer requires 30s wait, is suppressed during season hold, and accepts cleanly at 30s"
  )
  func computerOfferTimingAndAcceptance() async throws {
    let engine = Engine(rules: .v4Online, computerOfferDelay: .seconds(30))
    let user = await engine.addUser(rating: 1_200)
    let channel = FakeOutboundChannel()
    await engine.join(user, on: channel, seq: 1)
    guard case .queueStatus(let initial) = try await channel.next() else {
      throw UnexpectedMessage()
    }
    #expect(initial.computerOffer == nil)

    // Before 30s -> rejected with computerOfferNotReady
    engine.clock.advance(by: .seconds(29))
    await engine.matchmaker.acceptComputerMatch(
      userId: user, connectionId: channel.id, difficulty: .hard, clientSeq: 2)
    #expect(
      try await channel.next() == .error(WireError(code: .computerOfferNotReady, clientSeq: 2)))

    // At 30s -> sweep delivers computerOffer with exact stakes
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(30))
    engine.clock.advance(by: .seconds(1))
    guard case .queueStatus(let offered) = try await channel.next("queueStatus") else {
      throw UnexpectedMessage()
    }
    let offer = try #require(offered.computerOffer)
    #expect(!offer.isCapped)
    #expect(offer.seasonNetGain == 0)
    #expect(offer.seasonCap == 30)
    #expect(
      offer.options == [
        WireComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
        WireComputerStakeOption(difficulty: .medium, winDelta: 3, lossDelta: -5),
        WireComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
      ])

    // Accepting at >= 30s creates a server-hosted computer match!
    await engine.matchmaker.acceptComputerMatch(
      userId: user, connectionId: channel.id, difficulty: .hard, clientSeq: 3)
    guard case .matchFound(let found) = try await channel.next("matchFound") else {
      throw UnexpectedMessage()
    }
    #expect(found.setup.opponentIsComputer == true)
    #expect(found.setup.opponentComputerDifficulty == .hard)
    #expect(found.setup.opponentUserId == nil)
    #expect(found.setup.opponentReportCard == nil)
    #expect(found.setup.opponentUsername == "Clockwork Automaton (Hard)")
    #expect(found.setup.rules.version == 4)

    await engine.matchmaker.drain()
    await engine.registry.drain()
  }

  @Test("Human-found-first atomic race wins over concurrent acceptComputerMatch")
  func humanFoundFirstWinsRace() async throws {
    let engine = Engine(rules: .v4Online, computerOfferDelay: .seconds(30))
    let u1 = await engine.addUser(rating: 1_200)
    let u2 = await engine.addUser(rating: 1_200)
    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()
    await engine.join(u1, on: ch1, seq: 1)
    _ = try await ch1.next("queueStatus")

    // Advance past 30s so computer offer is eligible, then hold writes while human u2 joins.
    engine.clock.advance(by: .seconds(35))
    let gate = await engine.holdWrites()
    await engine.join(u2, on: ch2, seq: 1)
    try await gate.waitForArrivals(1)

    // While the human match write is in flight, u1 sends acceptComputerMatch: must be ignored cleanly!
    await engine.matchmaker.acceptComputerMatch(
      userId: u1, connectionId: ch1.id, difficulty: .hard, clientSeq: 9)
    await gate.open()

    guard case .matchFound(let found1) = try await ch1.next("matchFound"),
      case .matchFound(let found2) = try await ch2.next("matchFound")
    else { throw UnexpectedMessage() }
    #expect(found1.setup.opponentIsComputer == nil)
    #expect(found2.setup.opponentIsComputer == nil)
    #expect(await ch1.count("matchFound") == 1)
    #expect(await ch1.count("error") == 0)

    await engine.matchmaker.drain()
    await engine.registry.drain()
  }

  @Test("Computer offer is suppressed while season is rolling over")
  func computerOfferSuppressedDuringSeasonHold() async throws {
    let engine = Engine(rules: .v4Online, computerOfferDelay: .seconds(30))
    await engine.store.addSeason("2020-Q1", endsAt: Date(timeIntervalSince1970: 1_000))
    let u1 = await engine.addUser(rating: 1_200)
    let u2 = await engine.addUser(rating: 1_200)
    let ch1 = FakeOutboundChannel()
    let ch2 = FakeOutboundChannel()
    await engine.join(u1, on: ch1, seq: 1)
    _ = try await ch1.next("queueStatus")
    await engine.join(u2, on: ch2, seq: 1)
    // Pairing refusal puts queue in season hold!
    guard case .queueStatus(let heldStatus) = try await ch1.next("queueStatus") else {
      throw UnexpectedMessage()
    }
    #expect(heldStatus.hold == .seasonRollingOver)
    #expect(heldStatus.computerOffer == nil)

    // Even if we try acceptComputerMatch during hold -> computerOfferNotReady
    await engine.matchmaker.acceptComputerMatch(
      userId: u1, connectionId: ch1.id, difficulty: .easy, clientSeq: 5)
    #expect(
      try await ch1.next("error") == .error(WireError(code: .computerOfferNotReady, clientSeq: 5)))
    await engine.matchmaker.drain()
  }

  // MARK: - v4 Auto-Pick, Fast-Forward, playerReturned, Absent-at-End & Rebuilder

  @Test(
    "v4 auto-pick, fast-forward after 2 consecutive auto-picks (0ms stall), playerReturned, and MatchRebuilder"
  )
  func v4AutoPickFastForwardAndReturn() async throws {
    let engine = Engine(rules: .v4Online)
    let match = try await engine.startMatch()

    // Turn 0 & Turn 1: P1 submits, P2 times out -> P2 gets 2 consecutive middle-choice auto-picks.
    for turn in 0..<2 {
      let deadline = try #require(engine.clock.deadlines.first)
      await match.room.submitMove(
        seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
      _ = try await match.p1.next("moveAccepted")
      engine.clock.advance(by: deadline - engine.clock.now.offset)
      guard case .turnResolved(let resolved) = try await match.p1.next("turnResolved") else {
        throw UnexpectedMessage()
      }
      #expect(resolved.result.opponentMove == .moderate)
      #expect(resolved.result.opponentMoveWasAutoPick == true)
      #expect(resolved.result.yourMoveWasAutoPick == nil)
      if turn == 1 {
        #expect(resolved.progress.opponentConsecutiveAutoPicks == 2)
        #expect(resolved.progress.opponentFastForwardActive == true)
      }
    }

    // Turn 2: detach P2 -> P1 submits -> resolves IMMEDIATELY (0ms clock advance!) via fast-forward!
    await match.room.detach(seat: .playerTwo, connectionId: match.p2.id)
    await match.room.submitMove(seat: .playerOne, turnIndex: 2, ideology: .liberal, clientSeq: 3)
    guard case .turnResolved(let ffResolved) = try await match.p1.next("turnResolved") else {
      throw UnexpectedMessage()
    }
    #expect(ffResolved.result.turnIndex == 2)
    #expect(ffResolved.result.opponentMove == .moderate)
    #expect(ffResolved.result.opponentMoveWasAutoPick == true)
    #expect(ffResolved.progress.opponentConsecutiveAutoPicks == 3)

    // Verify MatchRebuilder replays v4 auto-pick turns with 0 mismatch, and catches tampered flags!
    let bundle = try await engine.store.loadMatch(matchId: match.room.matchId)
    #expect(bundle.turns[0].p2IsAutoPick == true)
    #expect(bundle.turns[0].p1IsAutoPick == false)
    _ = try MatchRebuilder.rebuild(from: bundle)

    var tampered = bundle
    tampered.turns[2].p1IsAutoPick = true
    #expect(throws: MatchStoreError.self) {
      try MatchRebuilder.rebuild(from: tampered)
    }

    // Turn 3: P2 reattaches -> triggers .playerReturned, clearing fast-forward so P2 gets full timer!
    let p2Reconnect = FakeOutboundChannel()
    await match.room.attach(seat: .playerTwo, channel: p2Reconnect)
    guard case .matchSnapshot(let snap) = try await p2Reconnect.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    #expect(snap.progress.yourFastForwardActive == false)
    #expect(snap.progress.yourConsecutiveAutoPicks == 3)

    // Now P1 submits on turn 3 -> does NOT fast-forward resolve because P2 returned!
    await match.room.submitMove(seat: .playerOne, turnIndex: 3, ideology: .moderate, clientSeq: 4)
    _ = try await match.p1.next("moveAccepted")
    #expect(await match.p1.count("turnResolved") == 3)

    // P2 submits manually -> turn 3 resolves and resets P2's consecutiveAutoPicks to 0!
    await match.room.submitMove(seat: .playerTwo, turnIndex: 3, ideology: .moderate, clientSeq: 1)
    guard case .turnResolved(let recovered) = try await p2Reconnect.next("turnResolved") else {
      throw UnexpectedMessage()
    }
    #expect(recovered.progress.yourConsecutiveAutoPicks == 0)

    await engine.registry.drain()
  }

  @Test(
    "Attached returning player in fast-forward is NOT locked out before grace; requestSnapshot & stale move clear fast-forward"
  )
  func attachedFastForwardGraceAndPresenceRecovery() async throws {
    let engine = Engine(rules: .v4Online)
    let match = try await engine.startMatch()

    // Turn 0 & Turn 1: P2 stays attached but times out twice -> enters fast-forward.
    for turn in 0..<2 {
      let deadline = try #require(engine.clock.deadlines.first)
      await match.room.submitMove(
        seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
      _ = try await match.p1.next("moveAccepted")
      engine.clock.advance(by: deadline - engine.clock.now.offset)
      _ = try await match.p1.next("turnResolved")
    }

    // Turn 2: P2 is STILL ATTACHED. P1 submits -> must NOT resolve at 0ms!
    await match.room.submitMove(seat: .playerOne, turnIndex: 2, ideology: .moderate, clientSeq: 3)
    _ = try await match.p1.next("moveAccepted")
    #expect(await match.p1.count("turnResolved") == 2)

    // P2 sends requestSnapshot -> proof of active presence clears fast-forward and restores full timer!
    await match.room.requestSnapshot(seat: .playerTwo)
    guard case .matchSnapshot(let snap) = try await match.p2.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    #expect(snap.progress.yourFastForwardActive == false)

    // Advance 4s (past 3s attachedFastForwardGrace, still well before 20s limit) -> must NOT time out!
    engine.clock.advance(by: .seconds(4))
    #expect(await match.p1.count("turnResolved") == 2)

    // P2 submits manually -> turn 2 resolves normally!
    await match.room.submitMove(seat: .playerTwo, turnIndex: 2, ideology: .moderate, clientSeq: 1)
    _ = try await match.p1.next("turnResolved")

    // Re-enter fast-forward on turns 3 & 4, then prove a stale move also clears fast-forward!
    for turn in 3..<5 {
      let deadline = try #require(engine.clock.deadlines.first)
      await match.room.submitMove(
        seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
      _ = try await match.p1.next("moveAccepted")
      engine.clock.advance(by: deadline - engine.clock.now.offset)
      _ = try await match.p1.next("turnResolved")
    }
    await match.room.submitMove(seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 99)
    _ = try await match.p2.next("moveRejected")
    await match.room.requestSnapshot(seat: .playerTwo)
    guard case .matchSnapshot(let snap2) = try await match.p2.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    #expect(snap2.progress.yourFastForwardActive == false)

    // Re-enter fast-forward on turns 5 & 6, then prove `attach` during the 3s grace window
    // reschedules the full 20s timer instead of letting the stale grace timer auto-pick at 3s!
    for turn in 5..<7 {
      let deadline = try #require(engine.clock.deadlines.first)
      await match.room.submitMove(
        seat: .playerOne, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
      _ = try await match.p1.next("moveAccepted")
      engine.clock.advance(by: deadline - engine.clock.now.offset)
      _ = try await match.p1.next("turnResolved")
    }
    let resolvedBeforeAttach = await match.p1.count("turnResolved")
    await match.room.submitMove(seat: .playerOne, turnIndex: 7, ideology: .moderate, clientSeq: 8)
    _ = try await match.p1.next("moveAccepted")
    engine.clock.advance(by: .seconds(1))
    let p2Reconnect = FakeOutboundChannel()
    await match.room.attach(seat: .playerTwo, channel: p2Reconnect)
    guard case .matchSnapshot(let snap3) = try await p2Reconnect.next("matchSnapshot") else {
      throw UnexpectedMessage()
    }
    #expect(snap3.progress.yourFastForwardActive == false)
    engine.clock.advance(by: .seconds(5))
    #expect(await match.p1.count("turnResolved") == resolvedBeforeAttach)

    // Also verify InMemoryMatchStore preserves reportCards on updateUsername and updateConsent.
    let memStore = InMemoryMatchStore()
    let m1 = UUID()
    let m2 = UUID()
    await memStore.addUser(m1, rating: 1_200, username: "PreservedOne")
    await memStore.addUser(m2, rating: 1_200, username: "PreservedTwo")
    var memRoom = try await Room(
      store: memStore, input: Fixtures.input(m1, m2, rules: .legacyV3Online))
    while !memRoom.state.isFinished {
      _ = try await memRoom.turn(.moderate, .conservative)
    }
    #expect(try await memStore.loadPlayerReportCard(userId: m1).completedHumanMatches == 1)
    _ = try await memStore.updateUsername(userId: m1, username: "PreservedRenamed")
    #expect(try await memStore.loadPlayerReportCard(userId: m1).completedHumanMatches == 1)
    _ = try await memStore.updateConsent(userId: m1, version: GameWire.currentConsentVersion)
    #expect(try await memStore.loadPlayerReportCard(userId: m1).completedHumanMatches == 1)

    await engine.registry.drain()
  }

  @Test(
    "Rematch offer dedup sends only one rematchOffer; decline, disconnect & expiry close idle channels"
  )
  func rematchOfferDedupAndIdleSocketTeardown() async throws {
    let engine = Engine(rules: .v4Online, rematchWindowDuration: .seconds(30))
    let p1 = await engine.addUser()
    let p2 = await engine.addUser()

    func openPair() async -> (FakeOutboundChannel, FakeOutboundChannel) {
      let c1 = FakeOutboundChannel()
      let c2 = FakeOutboundChannel()
      let next = RematchSeriesState(
        seriesId: UUID().uuidString.lowercased(), gameNumber: 2, p1Wins: 1)
      let snap1 = RematchCoordinatorActor<TestClock>.SeatSnapshot(
        userId: p1, username: "One", bases: .uniform(.moderate), look: .boarMagnate,
        stageLook: .standardBroadsheet, channel: c1)
      let snap2 = RematchCoordinatorActor<TestClock>.SeatSnapshot(
        userId: p2, username: "Two", bases: .uniform(.moderate), look: .octopusDiva,
        stageLook: .standardBroadsheet, channel: c2)
      _ = await engine.rematchCoordinator.openWindow(
        matchId: UUID(), rules: .v4Online, nextSeries: next, p1: snap1, p2: snap2)
      return (c1, c2)
    }

    // 1. Repeat offerRematch from P1 sends ONLY 1 rematchOffer to P2!
    let (o1, o2) = await openPair()
    await engine.rematchCoordinator.offerRematch(userId: p1, connectionId: o1.id, channel: o1)
    await engine.rematchCoordinator.offerRematch(userId: p1, connectionId: o1.id, channel: o1)
    await engine.rematchCoordinator.offerRematch(userId: p1, connectionId: o1.id, channel: o1)
    #expect(try await o2.next().type == "rematchOffer")
    #expect(await o2.count("rematchOffer") == 1)

    // Decline closes opponent's idle socket after rematchUnavailable
    await engine.rematchCoordinator.declineRematch(userId: p2, connectionId: o2.id)
    #expect(
      try await o1.next()
        == .rematchUnavailable(RematchUnavailable(reason: .opponentDeclined)))
    #expect(await o1.closeCodes == [.roomMoved])

    // 2. Expiry closes BOTH idle channels after rematchUnavailable(.expired)
    let (e1, e2) = await openPair()
    try await engine.clock.waitForSleeper(at: engine.clock.now.offset + .seconds(30))
    engine.clock.advance(by: .seconds(30))
    #expect(try await e1.next() == .rematchUnavailable(RematchUnavailable(reason: .expired)))
    #expect(try await e2.next() == .rematchUnavailable(RematchUnavailable(reason: .expired)))
    #expect(await e1.closeCodes == [.roomMoved])
    #expect(await e2.closeCodes == [.roomMoved])
  }

  // MARK: - Best-of-3 Series (1x -> Double Down 2x -> 1-1 REALPOLITIK 3x) & 24h Win-Trade Cap

  @Test(
    "Best-of-3 series runs 1x -> Double Down 2x -> REALPOLITIK 3x with fresh prompts and full stakes; Series 2 within 24h is 0/0"
  )
  func bestOfThreeSeriesAnd24hCap() async throws {
    let engine = Engine(rules: .v4Online, rematchWindowDuration: .seconds(30))
    await engine.registry.setRematchCoordinator(engine.rematchCoordinator)

    let p1User = await engine.addUser(rating: 1_200)
    let p2User = await engine.addUser(rating: 1_200)
    _ = try await engine.store.grantPassEntitlement(
      userId: p1User, seasonId: PassCatalog.activeSeasonId, ownsPass: true, ownsCompletion: true)
    _ = try await engine.store.grantPassEntitlement(
      userId: p2User, seasonId: PassCatalog.activeSeasonId, ownsPass: true, ownsCompletion: true)
    let p1Ch = FakeOutboundChannel()
    let p2Ch = FakeOutboundChannel()

    // Helper: plays out a room so `winner` wins every turn until match finishes.
    func playToCompletion(
      room: MatchRoomActor<TestClock>,
      winner: PlayerSeat
    ) async throws -> (MatchFinished, MatchFinished, Set<String>) {
      var turn = 0
      var prompts: Set<String> = []
      while true {
        // Moderate defeats Conservative
        let p1Pick: Ideology = winner == .playerOne ? .moderate : .conservative
        let p2Pick: Ideology = winner == .playerOne ? .conservative : .moderate
        // Keep picks inside dial window: turn 0 anchor is .moderate; after .conservative anchor is .conservative
        // Moderate is in conservative's window! Conservative is in moderate's window!
        await room.submitMove(
          seat: .playerOne, turnIndex: turn, ideology: p1Pick, clientSeq: turn + 1)
        await room.submitMove(
          seat: .playerTwo, turnIndex: turn, ideology: p2Pick, clientSeq: turn + 1)
        guard case .turnResolved(let r1) = try await p1Ch.next("turnResolved"),
          case .turnResolved = try await p2Ch.next("turnResolved")
        else { throw UnexpectedMessage() }
        if let pid = r1.result.promptId { prompts.insert(pid) }
        turn += 1
        if case .finished = r1.progress.phase { break }
      }
      guard case .matchFinished(let f1) = try await p1Ch.next("matchFinished"),
        case .matchFinished(let f2) = try await p2Ch.next("matchFinished")
      else { throw UnexpectedMessage() }
      return (f1, f2, prompts)
    }

    // Game 1 (1x): P1 wins
    let room1 = try await engine.registry.createRoom(
      rules: .v4Online,
      schedule: MatchmakerSchedule.random(rules: .v4Online),
      playerOne: NewMatchPlayer(
        userId: p1User, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200,
        stageLook: StageLook(themeId: "midnight_grand_opera")),
      playerTwo: NewMatchPlayer(
        userId: p2User, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200,
        stageLook: StageLook(themeId: "sunlit_conservatory")),
      looks: (.boarMagnate, .octopusDiva),
      channels: (p1Ch, p2Ch),
      stageHostSeat: .playerOne,
      stageLooks: (
        StageLook(themeId: "midnight_grand_opera"), StageLook(themeId: "sunlit_conservatory")
      ))
    guard case .matchFound(let found1) = try await p1Ch.next("matchFound"),
      case .matchFound = try await p2Ch.next("matchFound")
    else { throw UnexpectedMessage() }
    #expect(found1.setup.stage?.host == .you)
    #expect(found1.setup.stage?.activeThemeId == "midnight_grand_opera")

    let (g1p1, g1p2, g1Prompts) = try await playToCompletion(room: room1, winner: .playerOne)
    #expect(g1p1.outcome == .youWon)
    #expect(g1p1.series?.nextAvailableStage == .doubleDown)
    #expect(g1p1.rematchWindowMs == 30_000)
    #expect(g1p2.series?.nextAvailableStage == .doubleDown)
    let g1Rating = try #require(g1p1.yourRating)
    let g1Delta = g1Rating.after - g1Rating.before
    #expect(g1Delta > 0)

    // P1 offers Double Down -> P2 receives rematchOffer -> P2 accepts -> Game 2 (2x) starts!
    await engine.rematchCoordinator.offerRematch(
      userId: p1User, connectionId: p1Ch.id, channel: p1Ch)
    guard case .rematchOffer(let offer2) = try await p2Ch.next("rematchOffer") else {
      throw UnexpectedMessage()
    }
    #expect(offer2.nextStage == .doubleDown)
    #expect(offer2.stakesMultiplier == 2)
    #expect(offer2.offeredByOpponent == true)

    await engine.rematchCoordinator.acceptRematch(
      userId: p2User, connectionId: p2Ch.id, channel: p2Ch)
    guard case .matchFound(let found2p1) = try await p1Ch.next("matchFound"),
      case .matchFound(let found2p2) = try await p2Ch.next("matchFound")
    else { throw UnexpectedMessage() }
    #expect(found2p1.setup.series?.stage == .doubleDown)
    #expect(found2p1.setup.series?.stakesMultiplier == 2)
    // Active players keep their own customized stages!
    #expect(found2p1.setup.stage?.host == .you)
    #expect(found2p1.setup.stage?.activeThemeId == "midnight_grand_opera")
    #expect(found2p2.setup.stage?.host == .you)
    #expect(found2p2.setup.stage?.activeThemeId == "sunlit_conservatory")

    let (room2, _) = try #require(await engine.registry.seat(of: p1User))
    // Game 2 (2x): P2 wins -> series tied 1-1 -> REALPOLITIK (3x) unlocked!
    let (g2p1, g2p2, g2Prompts) = try await playToCompletion(room: room2, winner: .playerTwo)
    #expect(g2p2.outcome == .youWon)
    #expect(g2p1.series?.nextAvailableStage == .realpolitik)
    #expect(g2p1.rematchWindowMs == 30_000)
    // Fresh non-repeating prompts!
    #expect(g1Prompts.isDisjoint(with: g2Prompts))
    let g2Rating = try #require(g2p2.yourRating)
    let g2Delta = g2Rating.after - g2Rating.before
    #expect(g2Delta >= 14)  // 2x stakes!

    // Launch Game 3 (REALPOLITIK 3x)
    await engine.rematchCoordinator.offerRematch(
      userId: p2User, connectionId: p2Ch.id, channel: p2Ch)
    _ = try await p1Ch.next("rematchOffer")
    await engine.rematchCoordinator.acceptRematch(
      userId: p1User, connectionId: p1Ch.id, channel: p1Ch)
    guard case .matchFound(let found3) = try await p1Ch.next("matchFound"),
      case .matchFound = try await p2Ch.next("matchFound")
    else { throw UnexpectedMessage() }
    #expect(found3.setup.series?.stage == .realpolitik)
    #expect(found3.setup.series?.stakesMultiplier == 3)

    let (room3, _) = try #require(await engine.registry.seat(of: p1User))
    let (g3p1, _, g3Prompts) = try await playToCompletion(room: room3, winner: .playerOne)
    #expect(g3p1.outcome == .youWon)
    #expect(g3p1.series?.nextAvailableStage == nil)
    #expect(g3p1.rematchWindowMs == nil)
    #expect(g3Prompts.isDisjoint(with: g1Prompts.union(g2Prompts)))
    let g3Rating = try #require(g3p1.yourRating)
    let g3Delta = g3Rating.after - g3Rating.before
    #expect(g3Delta >= 21)  // 3x stakes!

    // Series 2 between the same two players within 24h -> 0/0 unrated & no rematch window!
    let roomSeries2 = try await engine.registry.createRoom(
      rules: .v4Online,
      schedule: MatchmakerSchedule.random(rules: .v4Online),
      playerOne: NewMatchPlayer(
        userId: p1User, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
      playerTwo: NewMatchPlayer(
        userId: p2User, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200),
      looks: (.boarMagnate, .octopusDiva),
      channels: (p1Ch, p2Ch))
    _ = try await p1Ch.next("matchFound")
    _ = try await p2Ch.next("matchFound")
    let (s2p1, s2p2, _) = try await playToCompletion(room: roomSeries2, winner: .playerOne)
    #expect(s2p1.yourRating?.before == s2p1.yourRating?.after)
    #expect(s2p2.yourRating?.before == s2p2.yourRating?.after)
    #expect(s2p1.rematchWindowMs == nil)

    await engine.rematchCoordinator.drain()
    await engine.registry.drain()
  }

  @Test("Rematch window sends immediate rematchUnavailable on decline, disconnect, and 30s expiry")
  func rematchWindowDeclineDisconnectExpiry() async throws {
    let engine = Engine(rules: .v4Online, rematchWindowDuration: .seconds(30))
    let p1 = await engine.addUser()
    let p2 = await engine.addUser()

    func openPair() async -> (FakeOutboundChannel, FakeOutboundChannel) {
      let c1 = FakeOutboundChannel()
      let c2 = FakeOutboundChannel()
      let next = RematchSeriesState(
        seriesId: UUID().uuidString.lowercased(), gameNumber: 2, p1Wins: 1)
      let snap1 = RematchCoordinatorActor<TestClock>.SeatSnapshot(
        userId: p1, username: "One", bases: .uniform(.moderate), look: .boarMagnate,
        stageLook: .standardBroadsheet, channel: c1)
      let snap2 = RematchCoordinatorActor<TestClock>.SeatSnapshot(
        userId: p2, username: "Two", bases: .uniform(.moderate), look: .octopusDiva,
        stageLook: .standardBroadsheet, channel: c2)
      _ = await engine.rematchCoordinator.openWindow(
        matchId: UUID(), rules: .v4Online, nextSeries: next, p1: snap1, p2: snap2)
      return (c1, c2)
    }

    // 1. Decline
    let (d1, d2) = await openPair()
    await engine.rematchCoordinator.declineRematch(userId: p1, connectionId: d1.id)
    #expect(
      try await d2.next()
        == .rematchUnavailable(RematchUnavailable(reason: .opponentDeclined)))

    // 2. Disconnect
    let (dc1, dc2) = await openPair()
    await engine.rematchCoordinator.handleDisconnect(userId: p2, connectionId: dc2.id)
    #expect(
      try await dc1.next()
        == .rematchUnavailable(RematchUnavailable(reason: .opponentLeft)))

    // 3. 30s Expiry
    let (e1, e2) = await openPair()
    try await engine.clock.waitForSleeper(at: engine.clock.now.offset + .seconds(30))
    engine.clock.advance(by: .seconds(30))
    #expect(try await e1.next() == .rematchUnavailable(RematchUnavailable(reason: .expired)))
    #expect(try await e2.next() == .rematchUnavailable(RematchUnavailable(reason: .expired)))
  }

  // MARK: - Repeat-Leaver Cooldown & Blocked Users Never Paired

  @Test(
    "Repeat-leaver cooldown: 1st drop has no cooldown, 2nd drop triggers queueCooldown, completed match clears"
  )
  func repeatLeaverEscalatingCooldown() async throws {
    let engine = Engine(rules: .legacyV3Online)
    let offender = await engine.addUser(rating: 1_200)
    let victim1 = await engine.addUser(rating: 1_200)
    let victim2 = await engine.addUser(rating: 1_200)

    // 1st abandon -> NO cooldown
    let m1 = try await engine.store.createMatch(Fixtures.input(offender, victim1))
    try await engine.store.recordQuitForfeit(
      QuitForfeitWrite(matchId: m1.matchId, roomEpoch: 1, quitter: .playerOne))
    let ch1 = FakeOutboundChannel()
    await engine.join(offender, on: ch1, seq: 1)
    #expect(try await ch1.next().type == "queueStatus")
    await engine.matchmaker.leaveQueue(userId: offender, connectionId: ch1.id)

    // 2nd abandon -> 60s queueCooldown!
    let m2 = try await engine.store.createMatch(Fixtures.input(offender, victim2))
    try await engine.store.recordQuitForfeit(
      QuitForfeitWrite(matchId: m2.matchId, roomEpoch: 1, quitter: .playerOne))
    let ch2 = FakeOutboundChannel()
    await engine.join(offender, on: ch2, seq: 2)
    guard case .error(let err) = try await ch2.next() else { throw UnexpectedMessage() }
    #expect(err.code == .queueCooldown)
    #expect((err.retryAfterSeconds ?? 0) > 0)

    // Advance 61s so cooldown expires, complete a match -> resets streak so next single drop has NO cooldown!
    engine.clock.advance(by: .seconds(61))
    var completedRoom = try await Room(
      store: engine.store, input: Fixtures.input(offender, victim1))
    while !completedRoom.state.isFinished {
      _ = try await completedRoom.turn(.moderate, .moderate)
    }
    let m4 = try await engine.store.createMatch(Fixtures.input(offender, victim2))
    try await engine.store.recordQuitForfeit(
      QuitForfeitWrite(matchId: m4.matchId, roomEpoch: 1, quitter: .playerOne))
    let ch3 = FakeOutboundChannel()
    await engine.join(offender, on: ch3, seq: 3)
    #expect(try await ch3.next().type == "queueStatus")
    await engine.matchmaker.drain()
  }

  @Test("Blocked users are never paired by MatchmakerActor")
  func blockedUsersNeverPaired() async throws {
    let engine = Engine(rules: .v4Online)
    let u1 = await engine.addUser(rating: 1_200)
    let u2 = await engine.addUser(rating: 1_200)
    let u3 = await engine.addUser(rating: 1_200)
    try await engine.store.blockPlayer(blockerId: u1, blockedId: u2)

    let c1 = FakeOutboundChannel()
    let c2 = FakeOutboundChannel()
    let c3 = FakeOutboundChannel()
    await engine.join(u1, on: c1)
    await engine.join(u2, on: c2)
    #expect(await c1.count("matchFound") == 0)
    #expect(await c2.count("matchFound") == 0)

    // u3 joins (opposing party to u1) -> pairs with u1 (oldest non-blocked ticket), leaving u2 queued!
    await engine.join(u3, on: c3, join: .validAlternate)
    #expect(try await c1.next("matchFound").type == "matchFound")
    #expect(try await c3.next("matchFound").type == "matchFound")
    #expect(await c2.count("matchFound") == 0)

    // Mid-queue block race: u4 and u5 join without blocking, then u4 blocks u5 before pairing fires!
    let u4 = await engine.addUser(rating: 1_000)
    let u5 = await engine.addUser(rating: 1_500)
    let c4 = FakeOutboundChannel()
    let c5 = FakeOutboundChannel()
    await engine.join(u4, on: c4)
    await engine.join(u5, on: c5)
    _ = try await c4.next("queueStatus")
    _ = try await c5.next("queueStatus")
    // Block occurs while both are already queued (stale tickets don't know about the block yet!)
    try await engine.store.blockPlayer(blockerId: u4, blockedId: u5)
    // Widen bracket so pairWaiting() attempts to pair u4 and u5 -> createMatch re-check must abort!
    await engine.matchmaker.start()
    engine.clock.advance(by: .seconds(120))
    try await Task.sleep(for: .milliseconds(30))
    #expect(await c4.count("matchFound") == 0)
    #expect(await c5.count("matchFound") == 0)

    await engine.matchmaker.drain()
    await engine.registry.drain()
  }
}

// MARK: - Postgres Integration: Computer Invariants (#2 & #4), Stats, Moderation & Deletion

extension PostgresSuite {
  @Suite(
    "Track 3: Postgres Computer Matches, League Exclusions, Stats & Moderation",
    .timeLimit(.minutes(2)))
  struct Track3PostgresTests {
    @Test(
      "Server-hosted computer match survives takeover, respects +30 cap, and is excluded from all human league/stats surfaces"
    )
    func computerMatchTakeoverCapAndLeagueExclusions() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let clock = TestClock()
        let config = ConnectionConfig()
        let logger = Logger(label: "track3-pg")
        let registry1 = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)

        let human = try await insertUser(elo: 1_200, on: sql)
        let humanCh = FakeOutboundChannel()
        let humanPlayer = NewMatchPlayer(
          userId: human, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200,
          username: "HumanHero")

        // Start a Hard computer match (+6 / -6), play turn 0, then simulate crash & takeover on registry2!
        let room1 = try await registry1.createComputerRoom(
          rules: .v4Online,
          schedule: MatchmakerSchedule.random(rules: .v4Online),
          human: humanPlayer, humanLook: .boarMagnate, humanChannel: humanCh,
          difficulty: .hard, stageHostSeat: .playerOne)
        _ = try await humanCh.next("matchFound")
        await room1.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
        _ = try await humanCh.next("turnResolved")

        // Take over on a second server instance
        let registry2 = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
        let room2 = try await registry2.roomForReconnect(matchId: room1.matchId)
        let reconnectCh = FakeOutboundChannel()
        await room2.attach(seat: .playerOne, channel: reconnectCh)
        guard case .matchSnapshot(let snap) = try await reconnectCh.next("matchSnapshot") else {
          throw UnexpectedMessage()
        }
        #expect(snap.setup.opponentIsComputer == true)
        #expect(snap.setup.opponentComputerDifficulty == .hard)
        #expect(snap.history.count == 1)

        // Finish 5 more Hard computer matches via store (total 6 computer matches) to test +30 cap
        try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: room1.matchId, roomEpoch: room2.roomEpoch, quitter: .playerTwo))
        for _ in 0..<5 {
          let mId = UUID()
          let comp = NewMatchPlayer(
            userId: nil, bases: .uniform(.moderate), look: .vultureSenator, eloBefore: nil,
            computerDifficulty: .hard)
          let input = NewMatchInput(
            matchId: mId, ownerInstance: UUID(), rules: .v4Online,
            schedule: MatchmakerSchedule.random(rules: .v4Online),
            playerOne: humanPlayer, playerTwo: comp, isComputerMatch: true)
          _ = try await store.createMatch(input)
          try await store.recordQuitForfeit(
            QuitForfeitWrite(matchId: mId, roomEpoch: 1, quitter: .playerTwo))
        }

        // §4.5 Invariant #2: 6 Hard wins (6 * +6 = +36) capped strictly at +30 -> 1230!
        let profile = try #require(await store.loadAccountProfile(userId: human))
        #expect(profile.currentSeasonElo == 1_230)
        // §4.5 Invariant #4: lifetime_best_elo NEVER increases from computer matches!
        #expect(profile.lifetimeBestElo == 1_200)

        // Further computer match after cap changes NOTHING (0 / 0)!
        let extraId = UUID()
        let extraInput = NewMatchInput(
          matchId: extraId, ownerInstance: UUID(), rules: .v4Online,
          schedule: MatchmakerSchedule.random(rules: .v4Online),
          playerOne: humanPlayer,
          playerTwo: NewMatchPlayer(
            userId: nil, bases: .uniform(.moderate), look: .vultureSenator, eloBefore: nil,
            computerDifficulty: .hard),
          isComputerMatch: true)
        _ = try await store.createMatch(extraInput)
        let extraChanges = try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: extraId, roomEpoch: 1, quitter: .playerOne))
        #expect(extraChanges?.playerOne == WireRatingChange(before: 1_230, after: 1_230))
        #expect(try await store.loadUserRating(userId: human) == 1_230)

        // §4.5 Invariant #4: excluded from 5-match Standings, Meta Reports, Report Cards, and Pass credits!
        let board = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 5)
        #expect(board.ranked.isEmpty)
        let meta = try await reportStore.loadMetaReports(seasonId: nil, minimumPlayers: 1)
        #expect(meta.distinctPlayers == 0)
        let stats = try await store.loadYourStats(userId: human)
        #expect(stats.summary.completedHumanMatches == 0)
        #expect(stats.seasonComputerNetGain == 30)
        #expect(stats.seasonComputerNetGainCap == 30)
        let passLib = try await store.loadUserPassLibrary(userId: human)
        #expect(passLib.passes.isEmpty)

        await registry1.drain()
        await registry2.drain()
      }
    }

    @Test("Stats, Player Profile (<10 vs >=10), Reports, Blocks & Account Deletion on Postgres")
    func statsProfileModerationAndDeletion() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations, purchase_transactions CASCADE"
          ).run()

          let u1 = try await insertUser(elo: 1_200, on: sql)
          let u2 = try await insertUser(elo: 1_200, on: sql)
          let token1 = "t3-tok-1"
          let token2 = "t3-tok-2"
          for (u, t) in [(u1, token1), (u2, token2)] {
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
              VALUES (\(bind: UUID()), \(bind: u), \(bind: SessionTokenHasher.hash(t)),
                      now(), now() + interval '90 days')
              """
            ).run()
          }
          let h1 = HTTPHeaders([("Authorization", "Bearer \(token1)")])

          // Play 1 completed human match -> < 10 matches hides tendencies on profile!
          func playCompletedHumanMatch(against opponent: UUID) async throws {
            var r = try await Room(
              store: runtime.store, input: Fixtures.input(opponent, u2, rules: .legacyV3Online))
            while !r.state.isFinished {
              _ = try await r.turn(.moderate, r.state.history.isEmpty ? .conservative : .moderate)
            }
          }
          try await playCompletedHumanMatch(against: u1)

          // GET /v1/stats/me
          try await app.testing().test(.GET, "v1/stats/me", headers: h1) { res async throws in
            #expect(res.status == .ok)
            let stats = try WireJSON.makeDecoder().decode(
              WireYourStatsResponse.self, from: Data(buffer: res.body))
            #expect(stats.summary.completedHumanMatches == 1)
            #expect(stats.summary.wins == 1)
            #expect(stats.ratingHistory.count == 1)
          }

          // GET /v1/players/:userId/profile (< 10 matches -> hasEnoughData == false, tendencies nil)
          try await app.testing().test(
            .GET, "v1/players/\(u2.uuidString)/profile", headers: h1
          ) { res async throws in
            #expect(res.status == .ok)
            let prof = try WireJSON.makeDecoder().decode(
              WirePlayerProfileResponse.self, from: Data(buffer: res.body))
            #expect(prof.userId == u2)
            #expect(prof.reportCard.completedHumanMatches == 1)
            #expect(prof.reportCard.hasEnoughData == false)
            #expect(prof.reportCard.loyaltyRateBps == nil)
            #expect(prof.isBlocked == false)
          }

          // Bad UUID -> 400 invalidPayload; Missing UUID -> 404 playerNotFound
          try await app.testing().test(.GET, "v1/players/not-a-uuid/profile", headers: h1) {
            res async throws in
            #expect(res.status == .badRequest)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: res.body))
            #expect(err.code == .unknown("invalidPayload"))
          }
          try await app.testing().test(.GET, "v1/players/\(UUID().uuidString)/profile", headers: h1)
          { res async throws in
            #expect(res.status == .notFound)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: res.body))
            #expect(err.code == .playerNotFound)
          }

          // Play 9 more rated human matches against distinct opponents (total 10) -> tendencies unlocked!
          for _ in 0..<9 {
            let freshOpp = try await insertUser(elo: 1_200, on: sql)
            try await playCompletedHumanMatch(against: freshOpp)
          }
          try await app.testing().test(
            .GET, "v1/players/\(u2.uuidString)/profile", headers: h1
          ) { res async throws in
            #expect(res.status == .ok)
            let prof = try WireJSON.makeDecoder().decode(
              WirePlayerProfileResponse.self, from: Data(buffer: res.body))
            #expect(prof.reportCard.completedHumanMatches == 10)
            #expect(prof.reportCard.hasEnoughData == true)
            #expect(prof.reportCard.loyaltyRateBps != nil)
          }

          // POST /v1/moderation/report: self-report 400, valid 200, duplicate 409
          let selfReport = try WireJSON.makeEncoder().encode(
            ReportPlayerRequest(reportedUserId: u1, reason: .cheating))
          try await app.testing().test(
            .POST, "v1/moderation/report", headers: h1,
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: selfReport)
            },
            afterResponse: { res async throws in
              #expect(res.status == .badRequest)
              let err = try WireJSON.makeDecoder().decode(
                HTTPErrorResponse.self, from: Data(buffer: res.body))
              #expect(err.code == .cannotReportSelf)
            })

          let validReport = try WireJSON.makeEncoder().encode(
            ReportPlayerRequest(reportedUserId: u2, reason: .abusiveBehavior, details: "rude"))
          try await app.testing().test(
            .POST, "v1/moderation/report", headers: h1,
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: validReport)
            },
            afterResponse: { res async throws in
              #expect(res.status == .ok)
              let resp = try WireJSON.makeDecoder().decode(
                ReportPlayerResponse.self, from: Data(buffer: res.body))
              #expect(resp.status == "submitted")
            })
          try await app.testing().test(
            .POST, "v1/moderation/report", headers: h1,
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: validReport)
            },
            afterResponse: { res async throws in
              #expect(res.status == .conflict)
              let err = try WireJSON.makeDecoder().decode(
                HTTPErrorResponse.self, from: Data(buffer: res.body))
              #expect(err.code == .reportAlreadySubmitted)
            })

          // POST / GET / DELETE /v1/moderation/blocks
          let blockBody = try WireJSON.makeEncoder().encode(BlockPlayerRequest(blockedUserId: u2))
          try await app.testing().test(
            .POST, "v1/moderation/blocks", headers: h1,
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: blockBody)
            },
            afterResponse: { res async in #expect(res.status == .noContent) })

          try await app.testing().test(.GET, "v1/moderation/blocks", headers: h1) {
            res async throws in
            #expect(res.status == .ok)
            let resp = try WireJSON.makeDecoder().decode(
              BlockedPlayersResponse.self, from: Data(buffer: res.body))
            #expect(resp.blockedUserIds == [u2])
            #expect(resp.blockedPlayers?.count == 1)
            #expect(resp.blockedPlayers?.first?.userId == u2)
          }

          try await app.testing().test(
            .DELETE, "v1/moderation/blocks/\(u2.uuidString)", headers: h1
          ) { res async in #expect(res.status == .noContent) }

          try await app.testing().test(.GET, "v1/moderation/blocks", headers: h1) {
            res async throws in
            let resp = try WireJSON.makeDecoder().decode(
              BlockedPlayersResponse.self, from: Data(buffer: res.body))
            #expect(resp.blockedUserIds.isEmpty)
          }

          // Re-block u2, then delete u2 -> verify report cards, rating history, blocks, and reports are scrubbed!
          try await runtime.store.blockPlayer(blockerId: u1, blockedId: u2)
          _ = try await runtime.store.deleteAccount(userId: u2, enqueueRevocation: false)
          for (table, col) in [
            ("player_report_cards", "user_id"),
            ("player_rating_history", "user_id"),
            ("player_blocks", "blocked_user_id"),
            ("player_reports", "reported_user_id"),
          ] {
            let row = try #require(
              try await sql.raw(
                "SELECT count(*) AS n FROM \(ident: table) WHERE \(ident: col) = \(bind: u2)"
              ).first())
            #expect(try row.decode(column: "n", as: Int.self) == 0)
          }
          _ = token2
        })
    }

    @Test(
      "Real Postgres Best-of-3 series (1x -> 2x with takeover -> 3x), NULL Game 1 series_id, exact deltas & 24h unrated cap"
    )
    func postgresBestOfThreeSeriesTakeoverAnd24hCap() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
        let clock = TestClock()
        let config = ConnectionConfig()
        let logger = Logger(label: "track3-pg-series")
        let registry1 = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
        let rematch1 = RematchCoordinatorActor(
          store: store, registry: registry1, clock: clock, logger: logger,
          windowDuration: .seconds(30))
        await registry1.setRematchCoordinator(rematch1)

        let u1 = try await insertUser(elo: 1_200, on: sql)
        let u2 = try await insertUser(elo: 1_200, on: sql)

        // Play Game 1 with series_id = NULL (normal match) directly via store -> verify Bug #1 fix!
        let g1Id = UUID()
        let g1Schedule = MatchmakerSchedule.random(rules: .v4Online)
        let g1Input = NewMatchInput(
          matchId: g1Id, ownerInstance: UUID(), rules: .v4Online, schedule: g1Schedule,
          playerOne: NewMatchPlayer(
            userId: u1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
          playerTwo: NewMatchPlayer(
            userId: u2, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200),
          seriesId: nil, seriesGame: 1, stakesMultiplier: 1, isComputerMatch: false)
        var g1Room = try await Room(store: store, input: g1Input)
        while !g1Room.state.isFinished {
          _ = try await g1Room.turn(.moderate, .conservative)
        }
        let g1PlayedPrompts = Set(g1Room.state.history.compactMap { $0.prompt?.id })
        #expect(!g1PlayedPrompts.isEmpty)

        // Bug #1 regression: excludingSeriesId = g1Id MUST return 0 even though Game 1 has series_id = NULL!
        let priorForSameSeries = try await store.countPriorRatedSeriesLast24h(
          between: u1, and: u2, excludingSeriesId: g1Id)
        #expect(priorForSameSeries == 0)
        // Without excluding g1Id, it counts as 1 prior series!
        let priorForNewSeries = try await store.countPriorRatedSeriesLast24h(
          between: u1, and: u2, excludingSeriesId: UUID())
        #expect(priorForNewSeries == 1)

        // Start Game 2 (2x Double Down, series_id = g1Id), play 1 turn, then TAKEOVER on registry2!
        let p1EloAfterG1 = try #require(await store.loadUserRating(userId: u1))
        let p2EloAfterG1 = try #require(await store.loadUserRating(userId: u2))
        let g2Schedule = MatchmakerSchedule.random(
          rules: .v4Online, excludedPromptIds: g1PlayedPrompts)
        let g2Ch1 = FakeOutboundChannel()
        let g2Ch2 = FakeOutboundChannel()
        let g2Series = RematchSeriesState(
          seriesId: g1Id.uuidString.lowercased(), gameNumber: 2, p1Wins: 1, p2Wins: 0, draws: 0,
          usedPromptIds: Array(g1PlayedPrompts))
        let room2Initial = try await registry1.createRoom(
          rules: .v4Online, schedule: g2Schedule,
          playerOne: NewMatchPlayer(
            userId: u1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: p1EloAfterG1),
          playerTwo: NewMatchPlayer(
            userId: u2, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: p2EloAfterG1),
          looks: (.boarMagnate, .octopusDiva),
          channels: (g2Ch1, g2Ch2),
          seriesState: g2Series)
        _ = try await g2Ch1.next("matchFound")
        _ = try await g2Ch2.next("matchFound")
        await room2Initial.submitMove(
          seat: .playerOne, turnIndex: 0, ideology: .conservative, clientSeq: 1)
        await room2Initial.submitMove(
          seat: .playerTwo, turnIndex: 0, ideology: .moderate, clientSeq: 1)
        _ = try await g2Ch1.next("turnResolved")
        _ = try await g2Ch2.next("turnResolved")

        // Takeover Game 2 on a fresh server instance -> verify series wins (1-0) & usedPromptIds survive!
        let registry2 = RoomRegistry(
          store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
        let rematch2 = RematchCoordinatorActor(
          store: store, registry: registry2, clock: clock, logger: logger,
          windowDuration: .seconds(30))
        await registry2.setRematchCoordinator(rematch2)
        let room2Recovered = try await registry2.roomForReconnect(matchId: room2Initial.matchId)
        #expect(room2Recovered.seats.series?.p1Wins == 1)
        #expect(room2Recovered.seats.series?.p2Wins == 0)
        #expect(Set(room2Recovered.seats.series?.usedPromptIds ?? []) == g1PlayedPrompts)

        let r2Ch1 = FakeOutboundChannel()
        let r2Ch2 = FakeOutboundChannel()
        await room2Recovered.attach(seat: .playerOne, channel: r2Ch1)
        await room2Recovered.attach(seat: .playerTwo, channel: r2Ch2)
        _ = try await r2Ch1.next("matchSnapshot")
        _ = try await r2Ch2.next("matchSnapshot")

        // Expected EXACT 2x Elo delta for P2 winning Game 2 (24-0):
        let expectedG2 = RatingSystem.resolveHumanMatch(
          p1: RatingPlayerSnapshot(
            rating: p1EloAfterG1, completedHumanMatches: 1, seasonHumanMatches: 1,
            seasonHumanWins: 1),
          p2: RatingPlayerSnapshot(
            rating: p2EloAfterG1, completedHumanMatches: 1, seasonHumanMatches: 1,
            seasonHumanWins: 0),
          outcome: .winner(.playerTwo), endReason: .completed,
          p1HalfPoints: 0, p2HalfPoints: 24,
          p1Bases: .uniform(.moderate), p2Bases: .uniform(.moderate),
          categories: g2Schedule.blocks.map(\.category),
          stakesMultiplier: 2, priorRatedSeriesWithOpponentLast24h: 0)

        var turn = 1
        while true {
          await room2Recovered.submitMove(
            seat: .playerOne, turnIndex: turn, ideology: .conservative, clientSeq: turn + 1)
          await room2Recovered.submitMove(
            seat: .playerTwo, turnIndex: turn, ideology: .moderate, clientSeq: turn + 1)
          guard case .turnResolved(let tr) = try await r2Ch1.next("turnResolved"),
            case .turnResolved = try await r2Ch2.next("turnResolved")
          else { throw UnexpectedMessage() }
          turn += 1
          if case .finished = tr.progress.phase { break }
        }
        guard case .matchFinished(let g2Fin1) = try await r2Ch1.next("matchFinished"),
          case .matchFinished(let g2Fin2) = try await r2Ch2.next("matchFinished")
        else { throw UnexpectedMessage() }

        // Post-match series score must show 1-1 & REALPOLITIK unlocked, with EXACT 2x delta!
        #expect(g2Fin1.series?.yourWins == 1)
        #expect(g2Fin1.series?.opponentWins == 1)
        #expect(g2Fin1.series?.nextAvailableStage == .realpolitik)
        #expect(g2Fin2.series?.yourWins == 1)
        #expect(g2Fin2.series?.opponentWins == 1)
        #expect(g2Fin2.series?.nextAvailableStage == .realpolitik)
        #expect(g2Fin2.yourRating?.after == expectedG2.playerTwo.after)
        #expect(g2Fin1.yourRating?.after == expectedG2.playerOne.after)

        // Launch Game 3 (REALPOLITIK 3x) via rematch2!
        await rematch2.offerRematch(userId: u2, connectionId: r2Ch2.id, channel: r2Ch2)
        _ = try await r2Ch1.next("rematchOffer")
        await rematch2.acceptRematch(userId: u1, connectionId: r2Ch1.id, channel: r2Ch1)
        guard case .matchFound(let g3Found) = try await r2Ch1.next("matchFound"),
          case .matchFound = try await r2Ch2.next("matchFound")
        else { throw UnexpectedMessage() }
        #expect(g3Found.setup.series?.stakesMultiplier == 3)

        let p1EloAfterG2 = try #require(await store.loadUserRating(userId: u1))
        let p2EloAfterG2 = try #require(await store.loadUserRating(userId: u2))
        let (room3, _) = try #require(await registry2.seat(of: u1))
        let expectedG3 = RatingSystem.resolveHumanMatch(
          p1: RatingPlayerSnapshot(
            rating: p1EloAfterG2, completedHumanMatches: 2, seasonHumanMatches: 2,
            seasonHumanWins: 1),
          p2: RatingPlayerSnapshot(
            rating: p2EloAfterG2, completedHumanMatches: 2, seasonHumanMatches: 2,
            seasonHumanWins: 1),
          outcome: .winner(.playerOne), endReason: .completed,
          p1HalfPoints: 24, p2HalfPoints: 0,
          p1Bases: .uniform(.moderate), p2Bases: .uniform(.moderate),
          categories: g3Found.setup.schedule.blocks.map(\.category),
          stakesMultiplier: 3, priorRatedSeriesWithOpponentLast24h: 0)

        var g3Turn = 0
        while true {
          await room3.submitMove(
            seat: .playerOne, turnIndex: g3Turn, ideology: .moderate, clientSeq: g3Turn + 1)
          await room3.submitMove(
            seat: .playerTwo, turnIndex: g3Turn, ideology: .conservative, clientSeq: g3Turn + 1)
          guard case .turnResolved(let tr) = try await r2Ch1.next("turnResolved"),
            case .turnResolved = try await r2Ch2.next("turnResolved")
          else { throw UnexpectedMessage() }
          g3Turn += 1
          if case .finished = tr.progress.phase { break }
        }
        guard case .matchFinished(let g3Fin1) = try await r2Ch1.next("matchFinished"),
          case .matchFinished = try await r2Ch2.next("matchFinished")
        else { throw UnexpectedMessage() }
        #expect(g3Fin1.series?.yourWins == 2)
        #expect(g3Fin1.series?.opponentWins == 1)
        #expect(g3Fin1.series?.nextAvailableStage == nil)
        #expect(g3Fin1.yourRating?.after == expectedG3.playerOne.after)

        // Snapshot counters after Series 1 (3 rated games)
        let u1BeforeS2 = try #require(
          try await sql.raw(
            """
            SELECT current_season_elo, lifetime_best_elo, season_human_matches,
                   season_human_wins, lifetime_human_matches
            FROM users WHERE id = \(bind: u1)
            """
          ).first())
        let statsBeforeS2 = try await store.loadYourStats(userId: u1)
        #expect(statsBeforeS2.summary.completedHumanMatches == 3)

        // Play Game 4 (Series 2 within 24h) -> 0/0 unrated, counters & report card & elo_after ALL untouched!
        let s2Id = UUID()
        var s2Room = try await Room(
          store: store,
          input: NewMatchInput(
            matchId: s2Id, ownerInstance: UUID(), rules: .v4Online,
            schedule: MatchmakerSchedule.random(rules: .v4Online),
            playerOne: NewMatchPlayer(
              userId: u1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
            playerTwo: NewMatchPlayer(
              userId: u2, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200),
            seriesId: nil, seriesGame: 1, stakesMultiplier: 1, isComputerMatch: false))
        while !s2Room.state.isFinished {
          _ = try await s2Room.turn(.moderate, .conservative)
        }

        let u1AfterS2 = try #require(
          try await sql.raw(
            """
            SELECT current_season_elo, lifetime_best_elo, season_human_matches,
                   season_human_wins, lifetime_human_matches
            FROM users WHERE id = \(bind: u1)
            """
          ).first())
        for col in [
          "current_season_elo", "lifetime_best_elo", "season_human_matches",
          "season_human_wins", "lifetime_human_matches",
        ] {
          #expect(
            try u1AfterS2.decode(column: col, as: Int.self)
              == u1BeforeS2.decode(column: col, as: Int.self))
        }
        // elo_after is NULL for unrated repeat rematch -> excluded from Standings!
        let s2EloAfter = try #require(
          try await sql.raw(
            "SELECT elo_after FROM match_players WHERE match_id = \(bind: s2Id) AND seat = 1"
          ).first())
        #expect(try s2EloAfter.decode(column: "elo_after", as: Int?.self) == nil)
        let statsAfterS2 = try await store.loadYourStats(userId: u1)
        #expect(statsAfterS2.summary.completedHumanMatches == 3)
        // Only 3 rated matches (not 4), so 4-game threshold still excludes u1 from Standings!
        let board = try await reportStore.loadLeaderboardSnapshot(minimumMatches: 4)
        #expect(board.ranked.isEmpty)

        await rematch1.drain()
        await rematch2.drain()
        await registry1.drain()
        await registry2.drain()
      }
    }

    @Test(
      "Postgres §4.5 Invariants #1, #2, #4 (computer cushion never raises lifetime_best_elo) & Season Rollover reset"
    )
    func postgresInvariantsAndSeasonRollover() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })

        let human = try await insertUser(elo: 1_200, on: sql)
        let rival = try await insertUser(elo: 1_200, on: sql)
        let humanPlayer = NewMatchPlayer(
          userId: human, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)

        // Win 5 Hard computer matches -> 1200 -> 1230 (+30 cap), lifetime_best_elo stays 1200
        for _ in 0..<5 {
          let mId = UUID()
          _ = try await store.createMatch(
            NewMatchInput(
              matchId: mId, ownerInstance: UUID(), rules: .v4Online,
              schedule: MatchmakerSchedule.random(rules: .v4Online),
              playerOne: humanPlayer,
              playerTwo: NewMatchPlayer(
                userId: nil, bases: .uniform(.moderate), look: .vultureSenator, eloBefore: nil,
                computerDifficulty: .hard),
              isComputerMatch: true))
          try await store.recordQuitForfeit(
            QuitForfeitWrite(matchId: mId, roomEpoch: 1, quitter: .playerTwo))
        }
        let afterComp = try #require(await store.loadAccountProfile(userId: human))
        #expect(afterComp.currentSeasonElo == 1_230)
        #expect(afterComp.lifetimeBestElo == 1_200)

        // Now LOSE a rated human match (1230 -> ~1211): computer cushion MUST NOT raise lifetime_best_elo!
        var humanLoss = try await Room(
          store: store,
          input: NewMatchInput(
            matchId: UUID(), ownerInstance: UUID(), rules: .v4Online,
            schedule: MatchmakerSchedule.random(rules: .v4Online),
            playerOne: NewMatchPlayer(
              userId: human, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_230),
            playerTwo: NewMatchPlayer(
              userId: rival, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200)))
        while !humanLoss.state.isFinished {
          _ = try await humanLoss.turn(.conservative, .moderate)
        }
        let afterLoss = try #require(await store.loadAccountProfile(userId: human))
        let rivalAfterWin = try #require(await store.loadAccountProfile(userId: rival))
        // §4.5 Invariant #1: human win > +6, human loss < -6
        #expect(rivalAfterWin.currentSeasonElo - 1_200 > 6)
        #expect(afterLoss.currentSeasonElo - 1_230 < -6)
        // §4.5 Invariant #4: lifetime_best_elo stays 1200 (never inflated by +30 computer gain!)
        #expect(afterLoss.lifetimeBestElo == 1_200)

        // Verify Meta Reports exclude computer matches (only the 1 human match counted)
        let meta = try await reportStore.loadMetaReports(seasonId: nil, minimumPlayers: 1)
        #expect(meta.distinctPlayers == 2)

        // Season Rollover resets season_computer_net_gain, season_human_matches, season_human_wins to 0
        try await sql.raw(
          "UPDATE seasons SET starts_at = LEAST(starts_at, now() - interval '2 hours'), ends_at = now() - interval '1 second'"
        ).run()
        let rollover = try await store.runSeasonRollover(minimumMatches: 5)
        if case .completed = rollover {
          let row = try #require(
            try await sql.raw(
              """
              SELECT season_computer_net_gain, season_human_matches, season_human_wins
              FROM users WHERE id = \(bind: human)
              """
            ).first())
          #expect(try row.decode(column: "season_computer_net_gain", as: Int.self) == 0)
          #expect(try row.decode(column: "season_human_matches", as: Int.self) == 0)
          #expect(try row.decode(column: "season_human_wins", as: Int.self) == 0)
        } else {
          Issue.record("Expected season rollover to complete, got \(rollover)")
        }
      }
    }

    @Test(
      "Postgres repeat-leaver cooldown escalation (0 -> 60s -> 300s -> 900s), computer match doesn't clear streak, human completion resets"
    )
    func postgresRepeatLeaverCooldownAndComputerIsolation() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let offender = try await insertUser(elo: 1_200, on: sql)
        let victim = try await insertUser(elo: 1_200, on: sql)

        func abandonHuman() async throws {
          let created = try await store.createMatch(Fixtures.input(offender, victim))
          try await store.recordQuitForfeit(
            QuitForfeitWrite(matchId: created.matchId, roomEpoch: 1, quitter: .playerOne))
        }

        // 1st abandon -> streak 1, no cooldown
        try await abandonHuman()
        #expect(
          try await store.loadUserQueueInfo(userId: offender)?.cooldownRemainingSeconds == nil)

        // 2nd abandon -> streak 2, ~60s cooldown
        try await abandonHuman()
        let cd2 = try #require(
          await store.loadUserQueueInfo(userId: offender)?.cooldownRemainingSeconds)
        #expect(cd2 > 0 && cd2 <= 60)

        // Completing a computer match MUST NOT clear human abandon_streak!
        let compId = UUID()
        _ = try await store.createMatch(
          NewMatchInput(
            matchId: compId, ownerInstance: UUID(), rules: .v4Online,
            schedule: MatchmakerSchedule.random(rules: .v4Online),
            playerOne: NewMatchPlayer(
              userId: offender, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
            playerTwo: NewMatchPlayer(
              userId: nil, bases: .uniform(.moderate), look: .vultureSenator, eloBefore: nil,
              computerDifficulty: .easy),
            isComputerMatch: true))
        try await store.recordQuitForfeit(
          QuitForfeitWrite(matchId: compId, roomEpoch: 1, quitter: .playerTwo))
        let streakAfterComp = try #require(
          try await sql.raw("SELECT abandon_streak FROM users WHERE id = \(bind: offender)")
            .first()?.decode(column: "abandon_streak", as: Int.self))
        #expect(streakAfterComp == 2)

        // 3rd abandon -> streak 3, ~300s cooldown
        try await abandonHuman()
        let cd3 = try #require(
          await store.loadUserQueueInfo(userId: offender)?.cooldownRemainingSeconds)
        #expect(cd3 > 60 && cd3 <= 300)

        // 4th abandon -> streak 4, ~900s cooldown
        try await abandonHuman()
        let cd4 = try #require(
          await store.loadUserQueueInfo(userId: offender)?.cooldownRemainingSeconds)
        #expect(cd4 > 300 && cd4 <= 900)

        // Completed human match resets abandon_streak to 0 and clears cooldown!
        var completed = try await Room(
          store: store, input: Fixtures.input(offender, victim, rules: .legacyV3Online))
        while !completed.state.isFinished {
          _ = try await completed.turn(.moderate, .moderate)
        }
        let streakReset = try #require(
          try await sql.raw("SELECT abandon_streak FROM users WHERE id = \(bind: offender)")
            .first()?.decode(column: "abandon_streak", as: Int.self))
        #expect(streakReset == 0)
        #expect(
          try await store.loadUserQueueInfo(userId: offender)?.cooldownRemainingSeconds == nil)
      }
    }

    @Test(
      "Postgres bidirectional block hides blocker profile (404), report details >1000 rejected (400), rate limit (429), consent withdrawal & auto-pick pass exclusion"
    )
    func postgresBlocksReportBoundsConsentAndAutoPickPass() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      var runtimeRef: ServerRuntime<ContinuousClock>?
      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          runtimeRef = try configure(
            app, store: store, clock: ContinuousClock(), startsBackgroundWork: false)
        },
        { app in
          try await migrateTestSchema(app)
          let runtime = try #require(runtimeRef)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations, purchase_transactions CASCADE"
          ).run()

          let u1 = try await insertUser(elo: 1_200, on: sql)
          let u2 = try await insertUser(elo: 1_200, on: sql)
          let t1 = "pg-sec-t1"
          let t2 = "pg-sec-t2"
          for (u, t) in [(u1, t1), (u2, t2)] {
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
              VALUES (\(bind: UUID()), \(bind: u), \(bind: SessionTokenHasher.hash(t)),
                      now(), now() + interval '90 days')
              """
            ).run()
          }
          let h1 = HTTPHeaders([("Authorization", "Bearer \(t1)")])
          let h2 = HTTPHeaders([("Authorization", "Bearer \(t2)")])

          // 1. Target blocks viewer -> viewer gets 404 playerNotFound on blocker's profile!
          try await runtime.store.blockPlayer(blockerId: u1, blockedId: u2)
          try await app.testing().test(
            .GET, "v1/players/\(u1.uuidString)/profile", headers: h2
          ) { res async throws in
            #expect(res.status == .notFound)
            let err = try WireJSON.makeDecoder().decode(
              HTTPErrorResponse.self, from: Data(buffer: res.body))
            #expect(err.code == .playerNotFound)
          }

          // 2. Report details > 1000 Unicode scalars rejected with 400 invalidPayload
          //    (both ASCII 1001 chars and 501 decomposed "e\u{0301}" = 501 graphemes / 1002 scalars!)
          for oversized in [
            String(repeating: "a", count: 1_001),
            String(repeating: "e\u{0301}", count: 501),
          ] {
            let longReport = try WireJSON.makeEncoder().encode(
              ReportPlayerRequest(reportedUserId: u2, reason: .cheating, details: oversized))
            try await app.testing().test(
              .POST, "v1/moderation/report", headers: h1,
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = .init(data: longReport)
              },
              afterResponse: { res async throws in
                #expect(res.status == .badRequest)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .unknown("invalidPayload"))
              })
          }

          // 3. Report rate limit: 10 requests succeed, 11th returns 429 rateLimited!
          let rateReporter = try await insertUser(elo: 1_200, on: sql)
          let rateToken = "pg-sec-rate"
          try await sql.raw(
            """
            INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
            VALUES (\(bind: UUID()), \(bind: rateReporter), \(bind: SessionTokenHasher.hash(rateToken)),
                    now(), now() + interval '90 days')
            """
          ).run()
          let hRate = HTTPHeaders([("Authorization", "Bearer \(rateToken)")])
          for i in 0..<10 {
            let target = try await insertUser(elo: 1_200, on: sql)
            let body = try WireJSON.makeEncoder().encode(
              ReportPlayerRequest(reportedUserId: target, reason: .cheating, details: "r\(i)"))
            try await app.testing().test(
              .POST, "v1/moderation/report", headers: hRate,
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = .init(data: body)
              },
              afterResponse: { res async in #expect(res.status == .ok) })
          }
          let extraTarget = try await insertUser(elo: 1_200, on: sql)
          let limitedBody = try WireJSON.makeEncoder().encode(
            ReportPlayerRequest(reportedUserId: extraTarget, reason: .cheating))
          try await app.testing().test(
            .POST, "v1/moderation/report", headers: hRate,
            beforeRequest: { req in
              req.headers.contentType = .json
              req.body = .init(data: limitedBody)
            },
            afterResponse: { res async throws in
              #expect(res.status == .tooManyRequests)
              let err = try WireJSON.makeDecoder().decode(
                HTTPErrorResponse.self, from: Data(buffer: res.body))
              #expect(err.code == .unknown("rateLimited"))
            })

          // 4. Consent withdrawal deletes player_report_cards & prevents mid-match write;
          //    also verify <10 privacy gate zeros wins/losses/draws/recentForm/comebackWins!
          try await runtime.store.unblockPlayer(blockerId: u1, blockedId: u2)
          var m = try await Room(
            store: runtime.store, input: Fixtures.input(u1, u2, rules: .v4Online))
          while !m.state.isFinished {
            _ = try await m.turn(.moderate, .conservative)
          }
          let card1 = try await runtime.store.loadPlayerReportCard(userId: u1)
          #expect(card1.completedHumanMatches == 1)
          #expect(card1.hasEnoughData == false)
          #expect(card1.wins == 0)
          #expect(card1.losses == 0)
          #expect(card1.draws == 0)
          #expect(card1.recentForm.isEmpty)
          #expect(card1.comebackWins == 0)

          // Start match 2, withdraw u1's consent mid-match, finish match 2 -> u1 has NO report card!
          let u3 = try await insertUser(elo: 1_200, on: sql)
          var midMatch = try await Room(
            store: runtime.store, input: Fixtures.input(u1, u3, rules: .v4Online))
          _ = try await runtime.store.withdrawConsent(userId: u1)
          let cardAfterWithdraw = try await sql.raw(
            "SELECT count(*) AS n FROM player_report_cards WHERE user_id = \(bind: u1)"
          ).first()
          #expect(try #require(cardAfterWithdraw).decode(column: "n", as: Int.self) == 0)
          while !midMatch.state.isFinished {
            _ = try await midMatch.turn(.moderate, .conservative)
          }
          let cardAfterMidFinish = try await sql.raw(
            "SELECT count(*) AS n FROM player_report_cards WHERE user_id = \(bind: u1)"
          ).first()
          #expect(try #require(cardAfterMidFinish).decode(column: "n", as: Int.self) == 0)

          // 5. v4 auto-picked turns do NOT count toward Pass credit!
          //    a1 plays actively on Turn 0 while a2 times out (p2_is_auto_pick = true, non-nil move),
          //    then a2 quits -> a1 wins by forfeit; without NOT p2_is_auto_pick, resolvedTurns == 1
          //    would wrongly pay +50 Pass points to a1!
          let a1 = try await insertUser(elo: 1_200, on: sql)
          let a2 = try await insertUser(elo: 1_200, on: sql)
          var autoRoom = try await Room(
            store: runtime.store, input: Fixtures.input(a1, a2, rules: .v4Online))
          let step1 = try MatchReducer.reduce(
            state: autoRoom.state,
            event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate))
          autoRoom.state = step1.state
          let step2 = try MatchReducer.reduce(
            state: autoRoom.state, event: .turnTimedOut(turnIndex: 0))
          autoRoom.state = step2.state
          let res0 = try #require(step2.resolution)
          #expect(res0.p1IsAutoPick == false)
          #expect(res0.p2IsAutoPick == true)
          let nextTurn1 = try #require(
            NextTurnInput(state: autoRoom.state, revealMs: 0, graceMs: 0, turnTimeLimitMs: 20_000))
          _ = try await runtime.store.resolveTurn(
            TurnResolutionWrite(
              matchId: autoRoom.matchId, roomEpoch: 1, resolution: res0,
              p1LatencyMs: 1_000, p2LatencyMs: nil, continuation: .nextTurn(nextTurn1)))
          _ = try await runtime.store.recordQuitForfeit(
            QuitForfeitWrite(matchId: autoRoom.matchId, roomEpoch: 1, quitter: .playerTwo))
          let autoPass = try await runtime.store.loadUserPassLibrary(userId: a1)
          let autoEarned = autoPass.passes.reduce(0) { $0 + $1.earnedPoints }
          #expect(autoEarned == 0)
        })
    }
  }
}
