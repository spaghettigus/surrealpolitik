import Foundation
import GameCore
import GameWire
import Testing

@testable import App

@Suite("Matchmaker", .timeLimit(.minutes(1)))
struct MatchmakerTests {
  @Test("The 4-phase Elo tolerance widens by 25 per second and rescues at 26s")
  func bracket() {
    let brackets = [0, 5, 10, 20, 25, 26, 29].map {
      MatchmakerActor<TestClock>.bracket(.seconds($0))
    }
    #expect(brackets == [75, 200, 325, 575, 700, 1_000, 1_000])
  }

  @Test("1200 and 1400 cross-party do not pair at 4 seconds and do at 5")
  func bracketWidening() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let (first, second) = (await engine.addUser(rating: 1_200), await engine.addUser(rating: 1_400))
    await engine.join(first, on: a, join: .valid)
    await engine.join(second, on: b, join: .validAlternate)
    #expect(try await a.next() == .queueStatus(QueueStatus(waitedMs: 0, ratingBracket: 75)))
    #expect(try await b.next() == .queueStatus(QueueStatus(waitedMs: 0, ratingBracket: 75)))
    await engine.matchmaker.start()

    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(4))
    // Sent after that second's pairing attempt (`75 + 25*4 = 175 < 200`).
    #expect(try await a.next() == .queueStatus(QueueStatus(waitedMs: 4_000, ratingBracket: 175)))
    #expect(try await b.next() == .queueStatus(QueueStatus(waitedMs: 4_000, ratingBracket: 175)))
    #expect(try await engine.store.findActiveMatch(for: first) == nil)

    try await engine.clock.waitForSleeper(at: .seconds(5))
    engine.clock.advance(by: .seconds(1))
    let found = try await a.nextEnvelope()
    #expect(found.message.type == "matchFound")
    #expect(try await b.next().type == "matchFound")
    #expect(try await engine.store.findActiveMatch(for: second) == found.matchId)
    let stored = try await engine.store.loadMatch(matchId: #require(found.matchId))
    #expect(stored.players.map(\.eloBefore) == [1_200, 1_400])
    #expect(stored.rules == .standardOnline)
    await engine.matchmaker.drain()
  }

  @Test("Cross-party matchmaker uses the longer wait of the pair")
  func longerWaitDecides() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(await engine.addUser(rating: 1_200), on: a, join: .valid)
    engine.clock.advance(by: .seconds(10))
    await engine.join(await engine.addUser(rating: 1_400), on: b, join: .validAlternate)
    // max(waitA=10, waitB=0) = 10 -> tol = 325 >= 200, so they pair immediately.
    #expect(try await a.next("matchFound").type == "matchFound")
    #expect(try await b.next("matchFound").type == "matchFound")
    await engine.matchmaker.drain()
  }

  @Test("The oldest ticket chooses first: closest rating, then the longer wait")
  func sweepOrder() async throws {
    let engine = Engine()
    // 1500 is radical; 1350, 1650 are moderate (cross-party with 1500); 1780 is radical (cross-party with 1650).
    var channels: [Int: FakeOutboundChannel] = [:]
    let specs: [(Int, JoinQueue)] = [
      (1_500, .validAlternate),
      (1_350, .valid),
      (1_650, .valid),
      (1_780, .validAlternate),
    ]
    for (rating, join) in specs {
      let channel = FakeOutboundChannel()
      channels[rating] = channel
      await engine.join(await engine.addUser(rating: rating), on: channel, join: join)
    }
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(3))
    // At t=3s, tol=150: 1350 and 1650 are equally close to 1500; 1350 joined first, leaving 1650 for 1780.
    let ids = try await [1_500, 1_350, 1_650, 1_780].asyncMap { rating in
      while true {
        let envelope = try await channels[rating]!.nextEnvelope()
        if envelope.message.type == "matchFound" { return envelope.matchId }
      }
    }
    #expect(ids[0] == ids[1])
    #expect(ids[2] == ids[3])
    #expect(ids[0] != ids[2])
    await engine.matchmaker.drain()
  }

  @Test("A closer rating outranks a longer wait")
  func closestRating() async throws {
    let engine = Engine()
    let (oldest, older, closer) = (
      FakeOutboundChannel(), FakeOutboundChannel(), FakeOutboundChannel()
    )
    await engine.join(await engine.addUser(rating: 1_500), on: oldest, join: .validAlternate)
    await engine.join(await engine.addUser(rating: 1_350), on: older, join: .valid)
    await engine.join(await engine.addUser(rating: 1_610), on: closer, join: .valid)
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(2))
    #expect(try await oldest.next("matchFound").type == "matchFound")
    #expect(try await closer.next("matchFound").type == "matchFound")
    await engine.matchmaker.drain()
    #expect(await older.count("matchFound") == 0)
  }

  @Test("Joining twice keeps one ticket, never pairs a player with themselves, and resets the wait")
  func doubleJoin() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let (old, new) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(user, on: old)
    engine.clock.advance(by: .seconds(5))
    await engine.join(user, on: new)
    #expect(try await old.next("queueLeft") == .queueLeft(QueueLeft(reason: .replaced)))
    #expect(try await engine.store.findActiveMatch(for: user) == nil)

    // The replaced socket closing must not drop the new ticket.
    await engine.matchmaker.disconnect(userId: user, connectionId: old.id)
    await engine.matchmaker.leaveQueue(userId: user, connectionId: old.id)
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(6))
    engine.clock.advance(by: .seconds(1))
    _ = try await new.next()
    #expect(try await new.next() == .queueStatus(QueueStatus(waitedMs: 1_000, ratingBracket: 100)))
    #expect(await old.count("queueStatus") == 1)

    let opponent = FakeOutboundChannel()
    await engine.join(await engine.addUser(), on: opponent)
    #expect(try await new.next().type == "matchFound")
    #expect(await old.count("matchFound") == 0)
    await engine.matchmaker.drain()
  }

  @Test(
    "A join overtaken while the replaced socket is being told sends no stale status",
    arguments: [false, true])
  func overtakenJoin(byPairing: Bool) async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let gate = WriteGate()
    let old = FakeOutboundChannel(onSend: { message in
      if message.type == "queueLeft" { await gate.pass() }
    })
    let new = FakeOutboundChannel()
    await engine.join(user, on: old)
    let rejoin = Task { await engine.join(user, on: new) }
    try await gate.waitForArrivals(1)
    if byPairing {
      await engine.join(await engine.addUser(), on: FakeOutboundChannel())
    } else {
      await engine.matchmaker.leaveQueue(userId: user, connectionId: new.id)
    }
    await gate.open()
    await rejoin.value
    await engine.matchmaker.drain()
    #expect(await new.sent.map(\.message.type) == [byPairing ? "matchFound" : "queueLeft"])
  }

  @Test("Leaving or disconnecting removes the ticket", arguments: [false, true])
  func leave(byDisconnecting: Bool) async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let channel = FakeOutboundChannel()
    await engine.join(user, on: channel)
    _ = try await channel.next()
    if byDisconnecting {
      await engine.matchmaker.disconnect(userId: user, connectionId: channel.id)
    } else {
      await engine.matchmaker.leaveQueue(userId: user, connectionId: channel.id)
      #expect(try await channel.next() == .queueLeft(QueueLeft(reason: .requested)))
    }
    let other = FakeOutboundChannel()
    let otherUser = await engine.addUser()
    await engine.join(otherUser, on: other)
    await engine.matchmaker.drain()
    #expect(try await engine.store.findActiveMatch(for: otherUser) == nil)
    #expect(await other.count("matchFound") == 0)
  }

  @Test("An incomplete profile or unknown look is refused by name")
  func invalidJoin() async throws {
    let engine = Engine()
    let user = await engine.addUser()
    let channel = FakeOutboundChannel()
    var look = CandidateLook.boarMagnate
    look.head = "walrus"
    let bases = JoinQueue.valid.bases
    await engine.matchmaker.joinQueue(
      userId: user, channel: channel,
      join: JoinQueue(bases: [.monetarySurrealism: .liberal], look: .boarMagnate), clientSeq: 1)
    await engine.matchmaker.joinQueue(
      userId: user, channel: channel, join: JoinQueue(bases: bases, look: look), clientSeq: 2)
    #expect(try await channel.next() == .error(WireError(code: .incompleteBases, clientSeq: 1)))
    #expect(
      try await channel.next()
        == .error(
          WireError(code: .invalidLook, clientSeq: 2, unknownParts: ["head": "walrus"])))
    #expect(await channel.sent.count == 2)
  }

  @Test("Queueing during a match is refused and puts the player back in it")
  func alreadyInMatch() async throws {
    let engine = Engine()
    let match = try await engine.startMatch()
    let channel = FakeOutboundChannel()
    await engine.join(match.p1User, on: channel, seq: 4)
    #expect(try await channel.next() == .error(WireError(code: .alreadyInMatch, clientSeq: 4)))
    let snapshot = try await channel.nextEnvelope()
    #expect(snapshot.message.type == "matchSnapshot")
    #expect(snapshot.matchId == match.room.matchId)
    #expect(await match.p1.closeCodes == [.sessionReplaced])
  }

  @Test("Losing the race to a second match drops that player and keeps the other's wait")
  func forcedRace() async throws {
    let engine = Engine()
    let (offender, innocent) = (
      await engine.addUser(rating: 1_200), await engine.addUser(rating: 1_400)
    )
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    await engine.join(offender, on: a, seq: 7)
    await engine.join(innocent, on: b)
    // Another server seats the first player while both wait here.
    let elsewhere = try await engine.storedMatch(offender, await engine.addUser())
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(5))

    #expect(try await a.next("error") == .error(WireError(code: .alreadyInMatch, clientSeq: 7)))
    let snapshot = try await a.nextEnvelope()
    #expect(snapshot.message.type == "matchSnapshot")
    #expect(snapshot.matchId == elsewhere)

    try await engine.clock.waitForSleeper(at: .seconds(6))
    engine.clock.advance(by: .seconds(1))
    #expect(
      try await b.next("queueStatus") == .queueStatus(QueueStatus(waitedMs: 0, ratingBracket: 75)))
    #expect(try await b.next() == .queueStatus(QueueStatus(waitedMs: 6_000, ratingBracket: 225)))
    #expect(await b.count("error") == 0)
    #expect(try await engine.store.findActiveMatch(for: innocent) == nil)
    await engine.matchmaker.drain()
  }

  @Test("A failed match write keeps both players queued with their wait")
  func storeFailure() async throws {
    let engine = Engine()
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    engine.flaky.failNextWrites([ConnectionDropped()])
    await engine.join(await engine.addUser(), on: a, seq: 1)
    await engine.join(await engine.addUser(), on: b, seq: 2)
    #expect(try await a.next("error") == .error(WireError(code: .serverBusy, clientSeq: 1)))
    #expect(try await b.next("error") == .error(WireError(code: .serverBusy, clientSeq: 2)))
    await engine.matchmaker.start()
    try await engine.clock.waitForSleeper(at: .seconds(1))
    engine.clock.advance(by: .seconds(1))
    #expect(try await a.next().type == "matchFound")
    #expect(try await b.next().type == "matchFound")
    await engine.matchmaker.drain()
  }

  @Test("A player who leaves while the match is being written is not queued again when it fails")
  func departureDuringFailedWrite() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let elsewhere = await engine.addUser()
    let gate = await engine.holdWrites()
    await engine.join(first, on: a)
    await engine.join(second, on: b)
    try await gate.waitForArrivals(1)
    await engine.matchmaker.leaveQueue(userId: first, connectionId: a.id)
    // The held write now loses to a match that seats the second player.
    await engine.store.setBeforeWrite(nil)
    _ = try await engine.storedMatch(second, elsewhere)
    await gate.open()
    #expect(try await a.next("queueLeft") == .queueLeft(QueueLeft(reason: .requested)))

    let third = FakeOutboundChannel()
    await engine.join(await engine.addUser(), on: third)
    await engine.matchmaker.drain()
    #expect(await third.count("matchFound") == 0)
  }

  @Test("Queueing again from another connection while the match is written moves the match there")
  func requeueDuringWrite() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let (a, b, newer) = (FakeOutboundChannel(), FakeOutboundChannel(), FakeOutboundChannel())
    let gate = await engine.holdWrites()
    await engine.join(first, on: a)
    await engine.join(second, on: b)
    try await gate.waitForArrivals(1)
    await engine.join(first, on: newer)
    // Compatible with the new ticket, which must wait for the match already being written.
    let third = FakeOutboundChannel()
    await engine.join(await engine.addUser(), on: third)
    await gate.open()
    #expect(try await newer.next("matchSnapshot").type == "matchSnapshot")
    #expect(try await a.waitForClose() == .sessionReplaced)
    await engine.matchmaker.drain()
    #expect(await gate.arrivals == 1)
    #expect(await third.count("matchFound") == 0)
  }

  @Test("evictUser preserves disconnected departure while pairing is in flight")
  func evictUserPreservesDisconnected() async throws {
    let engine = Engine()
    let (first, second) = (await engine.addUser(), await engine.addUser())
    let (a, b) = (FakeOutboundChannel(), FakeOutboundChannel())
    let elsewhere = await engine.addUser()
    let gate = await engine.holdWrites()
    await engine.join(first, on: a)
    await engine.join(second, on: b)
    try await gate.waitForArrivals(1)

    // Player 1 disconnects while match creation is in flight, then is evicted (e.g. consent withdrawal).
    await engine.matchmaker.disconnect(userId: first, connectionId: a.id)
    await engine.matchmaker.evictUser(first)

    // Force the held write to fail so restore() runs for player 1.
    await engine.store.setBeforeWrite(nil)
    _ = try await engine.storedMatch(second, elsewhere)
    await gate.open()
    await engine.matchmaker.drain()

    // Because .disconnected was preserved, restore() must not send .queueLeft to the dead channel.
    #expect(await a.count("queueLeft") == 0)
  }

  @Test("Draining tells queued players and closes their sockets")
  func drain() async throws {
    let engine = Engine()
    let channel = FakeOutboundChannel()
    await engine.matchmaker.start()
    await engine.join(await engine.addUser(), on: channel)
    await engine.matchmaker.drain()
    #expect(try await channel.next("queueLeft") == .queueLeft(QueueLeft(reason: .serverDraining)))
    #expect(await channel.closeCodes == [.serverDraining])
    #expect(engine.clock.deadlines.isEmpty)

    let late = FakeOutboundChannel()
    await engine.join(await engine.addUser(), on: late)
    #expect(await late.sent.map(\.message) == [.queueLeft(QueueLeft(reason: .serverDraining))])
    #expect(await late.closeCodes == [.serverDraining])
  }
}

extension Array {
  fileprivate func asyncMap<Value>(_ transform: (Element) async throws -> Value) async rethrows
    -> [Value]
  {
    var values: [Value] = []
    for element in self { values.append(try await transform(element)) }
    return values
  }
}
