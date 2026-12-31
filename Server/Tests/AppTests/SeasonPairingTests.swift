import Foundation
import GameCore
import GameWire
import Logging
import Synchronization
import Testing
import VaporTesting

@testable import App

private let endedSeason = "2026-Q4"
/// 1 January 2027, before the engine's clock starts.
private let endedAt = Date(timeIntervalSince1970: 1_798_761_600)

extension Engine {
  fileprivate func endSeason() async {
    await store.addSeason(endedSeason, endsAt: endedAt)
  }

  /// A match of the ended season that is still being played.
  fileprivate func unfinishedMatch() async throws -> UUID {
    let matchId = try await storedMatch(await addUser(), await addUser())
    await store.edit(matchId) { $0.seasonId = endedSeason }
    await endSeason()
    return matchId
  }
}

private func status(
  _ waitedMs: Int, held: Bool, bracket: Int? = nil
) -> ServerMessage {
  let expectedBracket = bracket ?? MatchmakerActor<TestClock>.bracket(.milliseconds(waitedMs))
  return .queueStatus(
    QueueStatus(
      waitedMs: waitedMs, ratingBracket: expectedBracket, hold: held ? .seasonRollingOver : nil))
}

@Suite("Pairing during a season rollover", .timeLimit(.minutes(1)))
struct SeasonPairingTests {
  @Test("A refused pair keeps its wait, and finishing the rollover reads ratings again")
  func holdAndClear() async throws {
    let engine = Engine()
    let attempts = Mutex(0)
    await engine.matchmaker.setOnSeasonRollingOver { attempts.withLock { $0 += 1 } }
    await engine.endSeason()
    let (first, second) = (await engine.addUser(rating: 1_600), await engine.addUser(rating: 1_680))
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(first, on: a)
    engine.clock.advance(by: .seconds(3))
    await engine.join(second, on: b)

    #expect(try await a.next() == status(0, held: false))
    #expect(try await a.next() == status(3_000, held: true))
    #expect(try await b.next() == status(0, held: false))
    #expect(try await b.next() == status(0, held: true))
    try await eventually { attempts.withLock(\.self) == 1 }
    #expect(try await engine.store.findActiveMatch(for: first) == nil)

    let outcome = try await engine.store.runSeasonRollover()
    #expect(outcome == .completed(seasonId: endedSeason, rankedCount: 0))
    // The season is closed, but nothing pairs until the hold runs out or is cleared.
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(4))
    engine.clock.advance(by: .seconds(1))
    #expect(try await a.next() == status(4_000, held: true))
    #expect(try await b.next() == status(1_000, held: true))

    // Far apart now: pairing on the tickets' old ratings would still match them.
    await engine.store.setRating(second, current: 1_900, best: 1_900)
    await engine.matchmaker.clearSeasonHold()
    try await engine.clock.waitForSleeper(at: .seconds(5))
    engine.clock.advance(by: .seconds(1))
    #expect(try await a.next() == status(5_000, held: false))
    #expect(try await b.next() == status(2_000, held: false))

    await engine.store.setRating(second, current: 1_440, best: 1_680)
    await engine.matchmaker.clearSeasonHold()
    let found = try await a.nextEnvelope()
    #expect(found.message.type == "matchFound")
    let stored = try await engine.store.loadMatch(matchId: #require(found.matchId))
    #expect(stored.players.map(\.eloBefore) == [1_400, 1_440])
    await engine.matchmaker.drain()
  }

  @Test("A refused pairing reads both ratings again, and waiting goes on counting")
  func refusalRefreshes() async throws {
    let engine = Engine()
    await engine.endSeason()
    let (first, second) = (await engine.addUser(rating: 1_600), await engine.addUser(rating: 1_660))
    // Changed while the refused match is being written.
    await engine.store.setBeforeWrite { [store = engine.store] in
      await store.setRating(second, current: 1_900, best: 1_900)
    }
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(first, on: a)
    await engine.join(second, on: b)
    _ = try await a.next()
    #expect(try await a.next() == status(0, held: true))
    await engine.store.setBeforeWrite(nil)
    // Ratings were refreshed to 1600 and 1900 (gap 300) before rollover: the old 60 gap would pair,
    // the new 300 gap waits until 9s (tol = 75 + 25*9 = 300; at 8s tol = 275 < 300).
    _ = try await engine.store.runSeasonRollover()

    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(8))
    guard case .queueStatus(let waitedStatus) = try await a.next() else {
      throw UnexpectedMessage()
    }
    #expect(waitedStatus.waitedMs == 8_000)
    #expect(waitedStatus.hold == nil)
    #expect(waitedStatus.ratingBracket == 275)
    #expect(await a.count("matchFound") == 0)
    try await engine.clock.waitForSleeper(at: .seconds(9))
    engine.clock.advance(by: .seconds(1))
    #expect(try await a.next("matchFound").type == "matchFound")
    await engine.matchmaker.drain()
  }

  @Test("Pairing retries after five seconds, one rollover attempt at a time")
  func retriesAndCoalesces() async throws {
    let engine = Engine()
    let gate = WriteGate()
    await engine.matchmaker.setOnSeasonRollingOver { await gate.pass() }
    let running = try await engine.unfinishedMatch()
    // Both matches are being written before either is refused.
    let writes = await engine.holdWrites()
    var channels: [FakeOutboundChannel] = []
    for _ in 0..<4 {
      let channel = FakeOutboundChannel()
      channels.append(channel)
      await engine.join(await engine.addUser(), on: channel)
    }
    try await writes.waitForArrivals(2)
    await writes.open()
    for channel in channels {
      #expect(try await channel.next() == status(0, held: false))
      #expect(try await channel.next() == status(0, held: true))
    }
    try await gate.waitForArrivals(1)

    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(4))
    #expect(try await channels[0].next() == status(4_000, held: true))
    #expect(await gate.arrivals == 1)

    await gate.releaseOne()
    try await engine.clock.waitForSleeper(at: .seconds(5))
    engine.clock.advance(by: .seconds(1))
    // The hold ran out, the pairs were tried and refused again, and a new attempt started.
    try await gate.waitForArrivals(2)
    #expect(await channels[0].count("matchFound") == 0)

    let match = try await engine.store.loadMatch(matchId: running)
    try await engine.store.recordQuitForfeit(
      QuitForfeitWrite(matchId: running, roomEpoch: match.roomEpoch, quitter: .playerOne))
    _ = try await engine.store.runSeasonRollover()
    await gate.open()
    await engine.matchmaker.clearSeasonHold()
    // A refusal still on its way back may hold pairing once more, so let the clock run.
    try await eventually {
      engine.clock.advance(by: .seconds(1))
      var matched = 0
      for channel in channels { matched += await channel.count("matchFound") }
      return matched == 4
    }
    await engine.matchmaker.drain()
  }

  @Test("The job retries while matches run, then fails at its deadline so it is run again")
  func jobDeadline() async throws {
    let engine = Engine()
    _ = try await engine.unfinishedMatch()
    let service = SeasonRolloverService(store: engine.store, logger: engine.logger)
    let job = Task {
      try await service.runJob(
        clock: engine.clock, config: engine.config, maxDuration: .seconds(12))
    }
    for wake in [5, 10, 15] {
      try await engine.clock.waitForSleeper(at: .seconds(wake))
      engine.clock.advance(by: .seconds(5))
    }
    await #expect(
      throws: SeasonRolloverError.matchesStillRunning(seasonId: endedSeason, remaining: 1)
    ) { try await job.value }
  }

  @Test("The job closes the season once its last match finishes, and reports the change once")
  func jobWaits() async throws {
    let engine = Engine()
    let running = try await engine.unfinishedMatch()
    let changes = Mutex(0)
    let service = SeasonRolloverService(
      store: engine.store, logger: engine.logger,
      onLeagueDataChanged: { changes.withLock { $0 += 1 } })
    let job = Task { try await service.runJob(clock: engine.clock, config: engine.config) }
    try await engine.clock.waitForSleeper(at: .seconds(5))
    #expect(changes.withLock(\.self) == 0)
    try await engine.store.recordQuitForfeit(
      QuitForfeitWrite(matchId: running, roomEpoch: 1, quitter: .playerOne))
    engine.clock.advance(by: .seconds(5))
    try await job.value
    #expect(changes.withLock(\.self) == 1)
    #expect(try await engine.store.runSeasonRollover() == .nothingToDo)
  }

  @Test("A serving boot closes a season whose scheduled run was missed")
  func bootCatchesUp() async throws {
    let store = InMemoryMatchStore()
    let user = UUID()
    await store.addUser(user, rating: 1_600)
    await store.addSeason("2020-Q1", endsAt: Date(timeIntervalSince1970: 1_585_699_200))
    let changes = Mutex(0)
    try await withApp(
      configure: { app in
        try configure(
          app, store: store, clock: TestClock(), registerAuthRoutes: false,
          onLeagueDataChanged: { changes.withLock { $0 += 1 } })
      },
      { app in
        try await app.asyncBoot()
        try await eventually { changes.withLock(\.self) == 1 }
        #expect(try await store.loadUserRating(userId: user) == 1_400)
      })
  }

  @Test("A refused pairing on the serving instance rolls the season over and then pairs")
  func servingInstance() async throws {
    let store = InMemoryMatchStore()
    let (first, second) = (UUID(), UUID())
    await store.addUser(first, rating: 1_600)
    await store.addUser(second, rating: 1_660)
    let runtime = Mutex<ServerRuntime<TestClock>?>(nil)
    try await withApp(
      configure: { app in
        let configured = try configure(
          app, store: store, clock: TestClock(), registerAuthRoutes: false)
        runtime.withLock { $0 = configured }
      },
      { app in
        try await app.asyncBoot()
        let booted = runtime.withLock { $0 }
        let server = try #require(booted)
        // Ends after the boot's own attempt, as a quarter does under a running server.
        await server.waitForBootRollover()
        await store.addSeason("2020-Q1", endsAt: Date(timeIntervalSince1970: 1_585_699_200))
        let matchmaker = server.matchmaker
        let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
        await matchmaker.joinQueue(userId: first, channel: a, join: .valid, clientSeq: 1)
        await matchmaker.joinQueue(userId: second, channel: b, join: .validAlternate, clientSeq: 1)

        let found = try await a.next("matchFound")
        #expect(found.type == "matchFound")
        let matchId = try #require(await store.findActiveMatch(for: first))
        let stored = try await store.loadMatch(matchId: matchId)
        #expect(stored.players.map(\.eloBefore) == [1_400, 1_430])
      })
  }

  @Test("Deleting an account reports that league data changed, once")
  func deletionReports() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let changes = Mutex(0)
    let deletion = AccountDeletionService(
      store: engine.store, matchmaker: engine.matchmaker, registry: engine.registry,
      connections: ConnectionTracker(), revocationOutbox: nil, logger: engine.logger,
      onLeagueDataChanged: { changes.withLock { $0 += 1 } })
    try await deletion.deleteAccount(userId: user, enqueueRevocation: false)
    #expect(changes.withLock(\.self) == 1)
    try await deletion.deleteAccount(userId: user, enqueueRevocation: false)
    #expect(changes.withLock(\.self) == 1)
  }
}
