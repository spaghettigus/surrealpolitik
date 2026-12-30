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

    // Unqualified party: all-moderate profile cannot join Bread & Barricades Syndicate
    await engine.matchmaker.joinQueue(
      userId: user,
      channel: channel,
      join: JoinQueue(
        bases: Self.allModerateBases,
        look: .boarMagnate,
        partyId: PoliticalPartyCatalog.breadAndBarricadesID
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
        partyId: PoliticalPartyCatalog.velvetTechnocratCaucusID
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
    "Best-of-3 rotates in sitting-out categories with 0 repeated prompts, and post-takeover restricts to persisted categories"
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
        partyId: PoliticalPartyCatalog.breadAndBarricadesID
      ),
      clientSeq: 1
    )
    await engine.matchmaker.joinQueue(
      userId: p2,
      channel: ch2,
      join: JoinQueue(
        bases: Self.maverickBases,
        look: .vultureSenator,
        partyId: PoliticalPartyCatalog.grandMaverickCoalitionID
      ),
      clientSeq: 1
    )

    guard case .matchFound(let found1) = try await ch1.next("matchFound") else {
      throw UnexpectedMessage()
    }
    guard case .matchFound = try await ch2.next("matchFound") else {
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
      room: room1, ch1: ch1, ch2: ch2, p1WinsBias: true)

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
    let maverickPartyBases = PoliticalPartyCatalog.grandMaverickCoalition.platformProfile(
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
    _ = try await ch1After.next("matchSnapshot")
    _ = try await ch2After.next("matchSnapshot")

    // Play Game 2 to completion with P2 winning so REALPOLITIK (3x) unlocks
    _ = try await playOutMatch(
      room: takenOverRoom, ch1: ch1After, ch2: ch2After, p1WinsBias: false)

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
    let game3Categories = Set(found3.setup.schedule.blocks.map(\.category))
    #expect(game3Categories == game2Categories)
    #expect(found3.setup.series?.stage == .realpolitik)
    #expect(found3.setup.series?.stakesMultiplier == 3)
  }

  // MARK: - 3. Server-hosted Automaton fallback picks qualified party & scores v5 turns

  @Test("Server-hosted Automaton fallback picks a qualified party and scores v5 turns accurately")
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
        partyId: PoliticalPartyCatalog.breadAndBarricadesID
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
    #expect(found.setup.yourPartyId == PoliticalPartyCatalog.breadAndBarricadesID)
    let computerPartyId = try #require(found.setup.opponentPartyId)
    #expect(PoliticalPartyCatalog.party(id: computerPartyId) != nil)
    #expect(found.setup.opponentPartyBases?.count == 5)

    // Submit turn 0 for human and verify turn resolves with non-nil party bases
    let (room, _) = try #require(await engine.registry.seat(of: human))
    let legalPick = try #require(found.progress.yourOptions.first)
    await room.submitMove(seat: .playerOne, turnIndex: 0, ideology: legalPick, clientSeq: 3)
    guard case .turnResolved(let resolved) = try await ch.next("turnResolved") else {
      throw UnexpectedMessage()
    }
    #expect(resolved.result.yourPartyBase != nil)
    #expect(resolved.result.opponentPartyBase != nil)
  }

  /// Helper driving a room until `matchFinished` arrives on both channels, returning played prompt IDs.
  private func playOutMatch(
    room: MatchRoomActor<TestClock>,
    ch1: FakeOutboundChannel,
    ch2: FakeOutboundChannel,
    p1WinsBias: Bool
  ) async throws -> Set<String> {
    var playedPrompts: Set<String> = []
    var seq = 10
    while true {
      let mirrorState = try #require(Mirror(reflecting: room).descendant("state") as? MatchState)
      if mirrorState.isFinished { break }
      let turnIndex = try #require(mirrorState.currentTurnIndex)
      let p1Opts = mirrorState.availableOptions(for: .playerOne)
      let p2Opts = mirrorState.availableOptions(for: .playerTwo)

      // Pick a pair where the biased side wins if possible
      var chosenP1 = p1Opts[0]
      var chosenP2 = p2Opts[0]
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
      _ = try await ch2.next("turnResolved")
      if let pid = t1.result.promptId { playedPrompts.insert(pid) }
      if case .finished = t1.progress.phase { break }
    }
    _ = try await ch1.next("matchFinished")
    _ = try await ch2.next("matchFinished")
    return playedPrompts
  }
}

extension PostgresSuite {
  @Suite("Track 3D Postgres: Maverick Takeover Replay & Privacy Scrubs")
  struct Track3DPostgresTests {
    @Test("v5 match with grand_maverick_coalition replays bit-for-bit across Postgres takeover")
    func maverickV5TakeoverReplayParity() async throws {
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
        let p1Party = PoliticalPartyCatalog.grandMaverickCoalition
        let p2Party = PoliticalPartyCatalog.civicLanternLeague

        let ch1 = FakeOutboundChannel()
        let ch2 = FakeOutboundChannel()
        let room1 = try await registry.createRoom(
          rules: .v5Online,
          schedule: schedule,
          playerOne: NewMatchPlayer(
            userId: p1, bases: p1Profile, look: .boarMagnate, eloBefore: 1200,
            partyId: p1Party.id, partyBases: p1Party.platformProfile(for: p1Profile)),
          playerTwo: NewMatchPlayer(
            userId: p2, bases: p2Profile, look: .vultureSenator, eloBefore: 1200,
            partyId: p2Party.id, partyBases: p2Party.platformProfile(for: p2Profile)),
          looks: (.boarMagnate, .vultureSenator),
          channels: (ch1, ch2)
        )
        guard case .matchFound(let setupMsg) = try await ch1.next("matchFound") else {
          throw UnexpectedMessage()
        }
        _ = try await ch2.next("matchFound")

        // WireMatchSetup carries pruned 5-category party bases and never leaks sitting-out categories
        #expect(setupMsg.setup.yourPartyId == PoliticalPartyCatalog.grandMaverickCoalitionID)
        #expect(setupMsg.setup.opponentPartyId == PoliticalPartyCatalog.civicLanternLeagueID)
        #expect(setupMsg.setup.yourPartyBases?.count == 5)
        for excluded in sittingOut {
          #expect(setupMsg.setup.yourBases[excluded] == nil)
          #expect(setupMsg.setup.yourPartyBases?[excluded] == nil)
        }

        // Verify Postgres stored pruned 5-category party_bases and updated users.party_id
        let account1 = try #require(try await store.loadAccountProfile(userId: p1))
        #expect(account1.partyId == PoliticalPartyCatalog.grandMaverickCoalitionID)
        let bundleBefore = try await store.loadMatch(matchId: room1.matchId)
        let storedP1 = try #require(bundleBefore.players.first { $0.seat == .playerOne })
        #expect(storedP1.partyId == PoliticalPartyCatalog.grandMaverickCoalitionID)
        #expect(storedP1.partyBases?.bases.count == 5)
        for excluded in sittingOut {
          #expect(storedP1.partyBases?.bases[excluded] == nil)
        }

        // Play 3 turns, then take over on a second server instance and verify bit-for-bit parity
        for turn in 0..<3 {
          let stateNow = try #require(Mirror(reflecting: room1).descendant("state") as? MatchState)
          let m1 = try #require(stateNow.availableOptions(for: .playerOne).first)
          let m2 = try #require(stateNow.availableOptions(for: .playerTwo).last)
          await room1.submitMove(
            seat: .playerOne, turnIndex: turn, ideology: m1, clientSeq: turn + 1)
          await room1.submitMove(
            seat: .playerTwo, turnIndex: turn, ideology: m2, clientSeq: turn + 1)
          _ = try await ch1.next("turnResolved")
          _ = try await ch2.next("turnResolved")
        }

        let liveBeforeTakeover = try #require(
          Mirror(reflecting: room1).descendant("state") as? MatchState)
        let takeover = try await store.takeoverMatch(
          matchId: room1.matchId, newOwnerInstance: UUID(), resumeWindowMs: 3_000)
        #expect(takeover.rebuiltState == liveBeforeTakeover)
        #expect(takeover.rebuiltState.p1PartyId == PoliticalPartyCatalog.grandMaverickCoalitionID)
        #expect(takeover.rebuiltState.p1PartyBases == liveBeforeTakeover.p1PartyBases)
        await registry.drain()
      }
    }

    @Test(
      "Consent withdrawal (including mid-match) and account deletion scrub party_id and party_bases everywhere"
    )
    func consentWithdrawalAndAccountDeletionScrubPartyData() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let p1 = try await insertUser(elo: 1350, on: sql)
        let p2 = try await insertUser(elo: 1200, on: sql)

        var rng = SeededRandomNumberGenerator(seed: 1929)
        let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
        let p1Bases = CategoryBaseProfile.uniform(.liberal)
        let p2Bases = CategoryBaseProfile.uniform(.conservative)
        let p1Party = PoliticalPartyCatalog.civicLanternLeague
        let p2Party = PoliticalPartyCatalog.brassLedgerUnion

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

        // Insert a Hall of Fame row for p2 with party_id so we verify deletion scrubs it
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
          VALUES ('2025-Q4', 1, \(bind: p2), 1400, '{}'::jsonb, '{}'::jsonb, \(bind: p2Party.id))
          """
        ).run()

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

        // Finished match 1's p1 seat is scrubbed immediately
        let bundle1AfterWithdraw = try await store.loadMatch(matchId: matchId1)
        let m1P1 = try #require(bundle1AfterWithdraw.players.first { $0.seat == .playerOne })
        #expect(m1P1.bases == nil)
        #expect(m1P1.partyId == nil)
        #expect(m1P1.partyBases == nil)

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
            "SELECT user_id, party_id FROM seasonal_hall_of_fame WHERE season_id = '2025-Q4' AND rank = 1"
          ).first())
        #expect(try hofRow.decode(column: "user_id", as: UUID?.self) == nil)
        #expect(try hofRow.decode(column: "party_id", as: String?.self) == nil)
      }
    }
  }
}
