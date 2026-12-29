import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Testing
import VaporTesting

@testable import App

@Suite("Deploy announcements", .timeLimit(.minutes(1)))
struct DeployNoticeTests {
  @Test("A deploy notice and a takeover notice are told apart; anything else is refused")
  func parsing() {
    #expect(ServerNotification(payload: "deploy|7") == .deployGeneration(7))
    let takeover = "\(UUID().uuidString)|2|\(UUID().uuidString)"
    #expect(
      ServerNotification(payload: takeover)
        == RoomNotice(payload: takeover).map(ServerNotification.roomTakeover))
    for payload in ["", "deploy", "deploy|", "deploy|x", "deploy|1|2", "redeploy|1", "sentinel"] {
      #expect(ServerNotification(payload: payload) == nil, "\(payload)")
    }
  }

  @Test("A server drains for a newer generation only, and only once it holds one")
  func newerOnly() async throws {
    let store = InMemoryMatchStore()
    try await withApp { app in
      let runtime = try configure(app, store: store, clock: TestClock())
      runtime.handleDeployGeneration(5)
      #expect(!runtime.isDraining)
      try await app.asyncBoot()
      let mine = await store.currentDeployGeneration()
      #expect(mine > 0)
      runtime.handleDeployGeneration(mine)
      runtime.handleDeployGeneration(mine - 1)
      #expect(!runtime.isDraining)
      runtime.handleDeployGeneration(mine + 1)
      #expect(runtime.isDraining)
    }
  }

  @Test("A boot that serves nobody claims no generation")
  func oneOffCommand() async throws {
    let store = InMemoryMatchStore()
    try await withApp { app in
      try configure(app, store: store, clock: TestClock(), startsBackgroundWork: false)
      try await app.asyncBoot()
      #expect(await store.currentDeployGeneration() == 0)
    }
  }

  @Test("A sweep stopped by a drain that beat its start stays stopped")
  func sweepStaysStopped() async throws {
    let engine = Engine()
    let sweep = OrphanSweep(
      store: engine.store, registry: engine.registry, clock: engine.clock, config: engine.config,
      logger: engine.logger)
    await sweep.stop()
    await sweep.start()
    for _ in 0..<2_000 { await Task.yield() }
    #expect(engine.clock.deadlines.isEmpty)
    await sweep.stop()
  }

  @Test("Shutdown joins a deploy drain stuck on a write, and still meets its own deadline")
  func shutdownDuringDeployDrain() async throws {
    let (store, clock) = (InMemoryMatchStore(), TestClock())
    try await withApp { app in
      let runtime = try configure(app, store: store, clock: clock)
      try await app.asyncBoot()
      func player() async -> NewMatchPlayer {
        let user = UUID()
        await store.addUser(user, rating: 1_200)
        return NewMatchPlayer(
          userId: user, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200)
      }
      let channel = FakeOutboundChannel()
      let room = try await runtime.registry.createRoom(
        schedule: Fixtures.schedule, playerOne: await player(), playerTwo: await player(),
        looks: (.boarMagnate, .octopusDiva), channels: (channel, FakeOutboundChannel()))
      let gate = WriteGate()
      await store.setBeforeWrite { await gate.pass() }
      await room.submitMove(seat: .playerOne, turnIndex: 0, ideology: .moderate, clientSeq: 1)
      try await gate.waitForArrivals(1)

      runtime.handleDeployGeneration(await store.claimDeployGeneration())
      let shutdown = Task { await runtime.shutdownAsync(app) }
      try await clock.waitForSleeper(at: .seconds(runtime.config.drainDeadlineSeconds))
      #expect(await channel.closeCodes.isEmpty)
      clock.advance(by: .seconds(runtime.config.drainDeadlineSeconds))
      await shutdown.value
      #expect(await channel.closeCodes == [.roomMoved])
      await gate.open()
    }
  }
}

extension PostgresSuite {
  @Suite("Deploy handoff", .timeLimit(.minutes(1)))
  struct DeployHandoffTests {
    @Test("A newer server drains the older one, and its players carry on there")
    func handoff() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        try await withInstance { old in
          try await eventually { old.runtime.isListening }
          let (interrupted, a, b) = try await Interrupted.play(on: old, sql, pickingIn: 0)
          var match = interrupted
          let idle = try await RemotePlayer.connect(old.port, token: try await addPlayer(sql).token)
          _ = try await idle.next("hello")
          let queuedToken = try await addPlayer(sql).token
          let queued = try await RemotePlayer.connect(old.port, token: queuedToken)
          _ = try await queued.next("hello")
          let join = ClientMessage.joinQueue(.valid)
          try await queued.send(join, seq: 1)
          _ = try await queued.next("queueStatus")

          let serving = try await store.currentDeployGeneration()
          try await withInstance(background: false) { _ in
            let claimed = try await store.currentDeployGeneration()
            #expect(claimed == serving)
          }
          #expect(!old.runtime.isDraining)
          for client in [a, b, idle, queued] { #expect(await client.inbox.closeCodes.isEmpty) }

          try await withInstance { new in
            #expect(try await store.currentDeployGeneration() == serving + 1)
            try await eventually { old.runtime.isDraining }
            #expect(try await idle.inbox.waitForClose() == .serverDraining)
            #expect(
              try await queued.next("queueLeft")
                == .queueLeft(QueueLeft(reason: .serverDraining)))
            #expect(try await queued.inbox.waitForClose() == .serverDraining)
            #expect(try await a.inbox.waitForClose() == .roomMoved)
            #expect(try await b.inbox.waitForClose() == .roomMoved)
            try await eventually {
              !old.runtime.isListening && old.runtime.connections.liveCount == 0
            }
            try await old.app.testing().test(.GET, "healthz/ready") {
              #expect($0.status == .serviceUnavailable)
            }
            do {
              _ = try await RemotePlayer.connect(old.port, token: queuedToken)
              Issue.record("the drained server upgraded a socket")
            } catch WebSocketClient.Error.invalidResponseStatus(let head) {
              #expect(head.status == .serviceUnavailable)
            }

            let (c, d) = try await match.resume(on: new)
            let row = try await matchRow(match.matchId, sql)
            #expect(row.epoch == 2)
            #expect(row.owner == new.runtime.instanceId)
            try await match.finish(c, d, on: new, sql)
            #expect(!new.runtime.isDraining)
            let back = try await RemotePlayer.connect(new.port, token: queuedToken)
            _ = try await back.next("hello")
            try await back.send(join, seq: 1)
            _ = try await back.next("queueStatus")
          }
        }
      }
    }

    @Test("A deploy missed while LISTEN was down drains the older server when it reconnects")
    func missedAnnouncement() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        try await withInstance { old in
          try await eventually { old.runtime.isListening }
          let idle = try await RemotePlayer.connect(old.port, token: try await addPlayer(sql).token)
          _ = try await idle.next("hello")
          // Half a second apart from the matchmaker's sleep, so the listener's can be told apart.
          try await old.clock.waitForSleeper(at: .seconds(1))
          old.clock.advance(by: .milliseconds(500))
          try await sql.raw(
            """
            SELECT pg_terminate_backend(pid) FROM pg_stat_activity
            WHERE datname = current_database() AND query LIKE 'LISTEN%'
            """
          ).run()
          try await old.clock.waitForSleeper(at: .milliseconds(1_500))
          #expect(!old.runtime.isListening)

          _ = try await store.claimDeployGeneration()
          #expect(!old.runtime.isDraining)
          old.clock.advance(by: .seconds(1))
          try await eventually { old.runtime.isDraining }
          #expect(try await idle.inbox.waitForClose() == .serverDraining)
        }
      }
    }
  }
}
