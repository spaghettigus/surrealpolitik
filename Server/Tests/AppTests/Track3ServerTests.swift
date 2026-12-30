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

    // Turn 2: P1 submits -> resolves IMMEDIATELY (0ms clock advance!) via fast-forward!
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

  // MARK: - Best-of-3 Series (1x -> Double Down 2x -> 1-1 REALPOLITIK 3x) & 24h Win-Trade Cap

  @Test(
    "Best-of-3 series runs 1x -> Double Down 2x -> REALPOLITIK 3x with fresh prompts and full stakes; Series 2 within 24h is 0/0"
  )
  func bestOfThreeSeriesAnd24hCap() async throws {
    let engine = Engine(rules: .v4Online, rematchWindowDuration: .seconds(30))
    await engine.registry.setRematchCoordinator(engine.rematchCoordinator)

    let p1User = await engine.addUser(rating: 1_200)
    let p2User = await engine.addUser(rating: 1_200)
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

    // u3 joins -> pairs with u1 (oldest non-blocked ticket), leaving u2 queued!
    await engine.join(u3, on: c3)
    #expect(try await c1.next("matchFound").type == "matchFound")
    #expect(try await c3.next("matchFound").type == "matchFound")
    #expect(await c2.count("matchFound") == 0)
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
          func playCompletedHumanMatch() async throws {
            var r = try await Room(
              store: runtime.store, input: Fixtures.input(u1, u2, rules: .legacyV3Online))
            while !r.state.isFinished {
              _ = try await r.turn(.moderate, r.state.history.isEmpty ? .conservative : .moderate)
            }
          }
          try await playCompletedHumanMatch()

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

          // Play 9 more completed human matches (total 10) -> tendencies unlocked!
          for _ in 0..<9 { try await playCompletedHumanMatch() }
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
  }
}
