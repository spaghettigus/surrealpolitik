import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import Testing

@testable import App

extension PostgresSuite {
  /// Each test runs against both stores, so the fake cannot drift from Postgres.
  @Suite("MatchStore parity")
  struct StoreTests {
    @Test("W0 stamps the season and stores both seats and turn 0", arguments: Backend.allCases)
    func create(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let first = try await harness.addUser(1200)
        let second = try await harness.addUser(1300)
        let input = Fixtures.input(first, second, firstBase: .liberal, secondBase: .conservative)
        let record = try await harness.store.createMatch(input)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = calendar.dateComponents([.year, .month], from: record.txnNow)
        let quarter = (try #require(now.month) - 1) / 3 + 1
        #expect(record.seasonId == "\(try #require(now.year))-Q\(quarter)")
        #expect(record.roomEpoch == 1)
        #expect(seconds(from: record.txnNow, to: record.openedAt, isAbout: 6))
        #expect(seconds(from: record.openedAt, to: record.deadlineAt, isAbout: 15.75))

        let match = try await harness.store.loadMatch(matchId: input.matchId)
        #expect(match.seasonId == record.seasonId)
        #expect(match.status == .inProgress)
        #expect(match.ownerInstance == input.ownerInstance)
        #expect(match.rules == input.rules)
        #expect(match.schedule == input.schedule)
        #expect(match.revealMs == 4_000)
        #expect(match.graceMs == 750)
        #expect(match.players.map(\.seat) == [.playerOne, .playerTwo])
        #expect(match.players.map(\.userId) == [first, second])
        #expect(match.players.map(\.isActive) == [true, true])
        #expect(match.players.map(\.look) == [.boarMagnate, nil])
        #expect(match.players.map(\.eloBefore) == [1200, 1300])
        #expect(match.players.map(\.eloAfter) == [nil, nil])
        for player in match.players {
          #expect(Set(try #require(player.bases).bases.keys) == Set(Fixtures.categories))
        }
        #expect(match.players[0].bases == record.p1Bases)
        #expect(match.players[1].bases?.bases[.impossibleTransit] == .conservative)

        let turn = try #require(match.turns.first)
        #expect(match.turns.count == 1)
        #expect(turn.turnIndex == 0)
        #expect(turn.category == .monetarySurrealism)
        #expect(turn.promptId == "monetarySurrealism-0")
        #expect(turn.result == nil)
        #expect(try await harness.store.findActiveMatch(for: second) == input.matchId)
      }
    }

    @Test("W0 refuses offline rules and an incomplete profile", arguments: Backend.allCases)
    func refusedInput(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let first = try await harness.addUser(1200)
        let second = try await harness.addUser(1200)
        await #expect(
          throws: MatchStoreError.invalidRules("an online match needs a positive turn time limit")
        ) {
          try await harness.store.createMatch(
            Fixtures.input(first, second, rules: .standardOffline))
        }
        await #expect(
          throws: MatchStoreError.invalidRules("an online match needs a positive turn time limit")
        ) {
          try await harness.store.createMatch(
            Fixtures.input(first, second, rules: RuleSet(turnTimeLimitMilliseconds: 0)))
        }
        var input = Fixtures.input(first, second)
        input.playerTwo.bases = CategoryBaseProfile(bases: [.monetarySurrealism: .liberal])
        await #expect(
          throws: MatchStoreError.invalidRules("no base for scheduled category impossibleTransit")
        ) {
          try await harness.store.createMatch(input)
        }
        #expect(try await harness.store.findActiveMatch(for: first) == nil)
      }
    }

    @Test(
      "W0 refuses a busy user in either seat and leaves nothing behind", arguments: Backend.allCases
    )
    func busyUser(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let busy = try await harness.addUser(1200)
        let other = try await harness.addUser(1200)
        let free = try await harness.addUser(1200)
        let running = Fixtures.input(busy, other)
        _ = try await harness.store.createMatch(running)

        for input in [Fixtures.input(busy, free), Fixtures.input(free, busy)] {
          await #expect(throws: MatchStoreError.userAlreadyInActiveMatch(userId: busy)) {
            try await harness.store.createMatch(input)
          }
          await #expect(throws: MatchStoreError.matchNotFound) {
            try await harness.store.loadMatch(matchId: input.matchId)
          }
        }
        await #expect(throws: MatchStoreError.userAlreadyInActiveMatch(userId: free)) {
          try await harness.store.createMatch(Fixtures.input(free, free))
        }
        #expect(try await harness.store.findActiveMatch(for: free) == nil)
        #expect(try await harness.store.findActiveMatch(for: busy) == running.matchId)
      }
    }

    @Test("W1 stores exactly one first pick", arguments: Backend.allCases)
    func firstPick(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        try await room.pick(.playerTwo, .liberal, latencyMs: 640)

        let turn = try await harness.store.loadMatch(matchId: room.matchId).turns[0]
        #expect(turn.p2Move == .liberal)
        #expect(turn.p2LatencyMs == 640)
        #expect(turn.p1Move == nil)
        #expect(turn.result == nil)

        for (turnIndex, seat) in [(0, PlayerSeat.playerTwo), (0, .playerOne), (1, .playerOne)] {
          let write = FirstPickWrite(
            matchId: room.matchId, roomEpoch: 1, turnIndex: turnIndex, seat: seat,
            move: .moderate, latencyMs: nil)
          await #expect(throws: MatchStoreError.self) {
            try await harness.store.recordFirstPick(write)
          }
        }
        #expect(try await harness.store.loadMatch(matchId: room.matchId).turns[0] == turn)
      }
    }

    @Test("W2 resolves the turn and opens the next one", arguments: Backend.allCases)
    func advance(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        try await room.pick(.playerOne, .moderate, latencyMs: 700)
        let step = try MatchReducer.reduce(
          state: room.state,
          event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .liberal))
        room.state = step.state
        let resolution = try #require(step.resolution)
        let receipt = try await harness.store.resolveTurn(room.write(resolution))

        let opened = try #require(receipt.nextOpenedAt)
        #expect(seconds(from: receipt.txnNow, to: opened, isAbout: 4))
        #expect(seconds(from: opened, to: try #require(receipt.nextDeadlineAt), isAbout: 15.75))

        let match = try await harness.store.loadMatch(matchId: room.matchId)
        #expect(match.turns.map(\.turnIndex) == [0, 1])
        #expect(match.turns[0].p1Move == .moderate)
        #expect(match.turns[0].p2Move == .liberal)
        // The first pick's latency survives a resolution that does not restate it.
        #expect(match.turns[0].p1LatencyMs == 700)
        #expect(match.turns[0].p2LatencyMs == 1_200)
        let result = try #require(match.turns[0].result)
        #expect(result.p1DeltaHalfPoints == resolution.p1DeltaHalfPoints)
        #expect(result.p2DeltaHalfPoints == resolution.p2DeltaHalfPoints)
        #expect(result.p2AnchorAfter == .liberal)
        #expect(
          match.players.map(\.halfPoints)
            == [resolution.p1TotalHalfPoints, resolution.p2TotalHalfPoints])
        #expect(resolution.p1TotalHalfPoints != resolution.p2TotalHalfPoints)
        #expect(match.turns[1].promptId == "monetarySurrealism-1")
        #expect(match.turns[1].result == nil)
      }
    }

    @Test("W2 refuses a different pick, a repeat and a skipped turn", arguments: Backend.allCases)
    func refusedResolution(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        let before = room.state
        try await room.pick(.playerOne, .moderate)

        // Scores a pick other than the one already committed, then drops it altogether.
        for other: Ideology? in [.liberal, nil] {
          var forged = before
          if let other {
            forged = try MatchReducer.reduce(
              state: forged, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: other)
            ).state
          }
          let step = try MatchReducer.reduce(state: forged, event: .turnTimedOut(turnIndex: 0))
          var copy = room
          copy.state = step.state
          let write = try copy.write(try #require(step.resolution))
          await #expect(
            throws: MatchStoreError.turnStateConflict("turn 0 is not open with these picks")
          ) { try await harness.store.resolveTurn(write) }
        }

        let step = try MatchReducer.reduce(state: room.state, event: .turnTimedOut(turnIndex: 0))
        room.state = step.state
        let resolution = try #require(step.resolution)
        var skipping = try room.write(resolution)
        skipping.continuation = .nextTurn(
          NextTurnInput(
            turnIndex: 2, isSuddenDeath: false, category: .monetarySurrealism, promptId: nil,
            revealMs: 0, graceMs: 0, turnTimeLimitMs: 15_000))
        await #expect(throws: MatchStoreError.turnStateConflict("turn 2 cannot follow turn 0")) {
          try await harness.store.resolveTurn(skipping)
        }

        _ = try await harness.store.resolveTurn(room.write(resolution))
        await #expect(throws: MatchStoreError.self) {
          try await harness.store.resolveTurn(room.write(resolution))
        }
        #expect(try await harness.store.loadMatch(matchId: room.matchId).turns.count == 2)
      }
    }

    @Test("W2 finishes a completed match and frees both seats", arguments: Backend.allCases)
    func completion(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let first = try await harness.addUser(1200)
        let second = try await harness.addUser(1200)
        var room = try await Room(store: harness.store, input: Fixtures.input(first, second))
        var receipt: TurnResolutionReceipt?
        while !room.state.isFinished {
          // Moderate defeats conservative, so player one wins on points.
          receipt = try await room.turn(
            .moderate, room.state.history.isEmpty ? .conservative : .moderate)
        }
        #expect(receipt?.nextOpenedAt == nil)
        #expect(receipt?.nextDeadlineAt == nil)

        let match = try await harness.store.loadMatch(matchId: room.matchId)
        #expect(match.status == .finished)
        #expect(match.endReason == .completed)
        #expect(match.outcome.map(MatchPhase.finished) == room.state.phase)
        #expect(match.turns.count == room.state.history.count)
        #expect(match.players.map(\.isActive) == [false, false])
        #expect(try await harness.store.findActiveMatch(for: first) == nil)
        #expect(try MatchRebuilder.rebuild(from: match) == room.state)
        _ = try await harness.store.createMatch(Fixtures.input(first, second))
      }
    }

    @Test("W2 finishes a match forfeited by two misses", arguments: Backend.allCases)
    func missedTurns(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        try await room.turn(nil, .moderate)
        try await room.turn(nil, .moderate)

        let match = try await harness.store.loadMatch(matchId: room.matchId)
        #expect(match.status == .finished)
        #expect(match.endReason == .forfeitMissedTurns)
        #expect(match.outcome == .winner(.playerTwo))
        #expect(match.turns.count == 2)
        #expect(try MatchRebuilder.rebuild(from: match) == room.state)
      }
    }

    @Test("W3 drops the open turn and finishes against the quitter", arguments: Backend.allCases)
    func quit(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let first = try await harness.addUser(1200)
        var room = try await Room(
          store: harness.store, input: Fixtures.input(first, harness.addUser(1200)))
        try await room.turn(.moderate, .moderate)
        try await room.pick(.playerOne, .moderate)
        try await harness.store.recordQuitForfeit(
          QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerOne))

        let match = try await harness.store.loadMatch(matchId: room.matchId)
        #expect(match.status == .finished)
        #expect(match.endReason == .forfeitQuit)
        #expect(match.outcome == .winner(.playerTwo))
        #expect(match.turns.map(\.turnIndex) == [0])
        #expect(match.players.map(\.isActive) == [false, false])
        #expect(try await harness.store.findActiveMatch(for: first) == nil)
        let rebuilt = try MatchRebuilder.rebuild(from: match)
        #expect(rebuilt.forfeitedBy == .playerOne)
        #expect(rebuilt.phase == .finished(.winner(.playerTwo)))
      }
    }

    @Test("Takeover bumps the epoch, restarts the timer and rebuilds", arguments: Backend.allCases)
    func takeover(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        try await room.playIntoSuddenDeath()
        let owner = UUID()
        let result = try await harness.store.takeoverMatch(
          matchId: room.matchId, newOwnerInstance: owner, resumeWindowMs: 5_000)

        #expect(result.newEpoch == 2)
        #expect(result.rebuiltState == room.state)
        #expect(result.rebuiltState.pendingP2Move == .reactionary)
        #expect(seconds(from: result.txnNow, to: result.openTurnOpenedAt, isAbout: 5))
        #expect(
          seconds(from: result.openTurnOpenedAt, to: result.openTurnDeadlineAt, isAbout: 15.75))
        #expect(result.bundle.roomEpoch == 2)
        #expect(result.bundle.ownerInstance == owner)
        let stored = try await harness.store.loadMatch(matchId: room.matchId)
        #expect(stored == result.bundle)
        #expect(stored.turns.last?.openedEpoch == 2)
        #expect(stored.turns.last?.openedAt == result.openTurnOpenedAt)
        #expect(stored.turns.last?.deadlineAt == result.openTurnDeadlineAt)
      }
    }

    @Test("A stale epoch is fenced out of W1, W2 and W3", arguments: Backend.allCases)
    func fence(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        _ = try await harness.store.takeoverMatch(
          matchId: room.matchId, newOwnerInstance: UUID(), resumeWindowMs: 5_000)
        let before = try await harness.store.loadMatch(matchId: room.matchId)

        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.store.recordFirstPick(
            FirstPickWrite(
              matchId: room.matchId, roomEpoch: 1, turnIndex: 0, seat: .playerOne,
              move: .moderate, latencyMs: nil))
        }
        let step = try MatchReducer.reduce(state: room.state, event: .turnTimedOut(turnIndex: 0))
        room.state = step.state
        let write = try room.write(try #require(step.resolution))
        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.store.resolveTurn(write)
        }
        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.store.recordQuitForfeit(
            QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerOne))
        }
        #expect(try await harness.store.loadMatch(matchId: room.matchId) == before)
      }
    }

    @Test(
      "W2 times the next turn from the write, not from the match row", arguments: Backend.allCases)
    func carriedTiming(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        var room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        let step = try MatchReducer.reduce(state: room.state, event: .turnTimedOut(turnIndex: 0))
        room.state = step.state
        var write = try room.write(try #require(step.resolution))
        write.continuation = .nextTurn(
          try #require(
            NextTurnInput(state: room.state, revealMs: 1_000, graceMs: 500, turnTimeLimitMs: 2_000))
        )
        let receipt = try await harness.store.resolveTurn(write)
        let opened = try #require(receipt.nextOpenedAt)
        #expect(seconds(from: receipt.txnNow, to: opened, isAbout: 1))
        #expect(seconds(from: opened, to: try #require(receipt.nextDeadlineAt), isAbout: 2.5))
      }
    }

    @Test(
      "Takeover voids a match it cannot replay and frees both players", arguments: Backend.allCases)
    func voided(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let users = [try await harness.addUser(1200), try await harness.addUser(1200)]
        let quick = RuleSet(turnTimeLimitMilliseconds: 1, forfeitAfterConsecutiveMisses: 2)
        var input = Fixtures.input(users[0], users[1], rules: quick, introMs: 0, graceMs: 0)
        input.revealMs = 0
        var room = try await Room(store: harness.store, input: input)
        // A resolution whose score the reducer would never produce.
        let step = try MatchReducer.reduce(state: room.state, event: .turnTimedOut(turnIndex: 0))
        room.state = step.state
        let real = try #require(step.resolution)
        let forged = TurnResolution(
          turnIndex: 0, isSuddenDeath: false, category: real.category, prompt: nil,
          p1Base: real.p1Base, p2Base: real.p2Base, p1Move: nil, p2Move: nil,
          p1AnchorAfter: real.p1AnchorAfter, p2AnchorAfter: real.p2AnchorAfter,
          p1DeltaHalfPoints: 4, p2DeltaHalfPoints: 0, p1TotalHalfPoints: 4, p2TotalHalfPoints: 0)
        _ = try await harness.store.resolveTurn(room.write(forged))
        try await Task.sleep(for: .milliseconds(20))
        let store = harness.store
        #expect(
          try await store.findOrphanedMatches(slackSeconds: 0, limit: 10) == [room.matchId])

        func takeOver() async throws {
          _ = try await store.takeoverMatch(
            matchId: room.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
        }
        await #expect(throws: MatchStoreError.matchVoided) { try await takeOver() }

        let match = try await store.loadMatch(matchId: room.matchId)
        #expect(match.status == .voided)
        #expect(match.outcome == nil)
        #expect(match.endReason == nil)
        #expect(match.roomEpoch == 1)
        #expect(match.players.map(\.isActive) == [false, false])
        #expect(match.turns.map(\.turnIndex) == [0])
        #expect(try await store.findOrphanedMatches(slackSeconds: 0, limit: 10).isEmpty)
        for user in users { #expect(try await store.findActiveMatch(for: user) == nil) }
        await #expect(throws: MatchStoreError.matchNotInProgress) { try await takeOver() }
        _ = try await store.createMatch(Fixtures.input(users[0], users[1]))
      }
    }

    @Test("Takeover leaves a match from a newer server untouched", arguments: Backend.allCases)
    func newerRules(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let version = RuleSet.currentVersion + 1
        let first = try await harness.addUser(1200)
        let newer = RuleSet(
          version: version, turnTimeLimitMilliseconds: 15_000, forfeitAfterConsecutiveMisses: 2)
        let input = Fixtures.input(first, try await harness.addUser(1200), rules: newer)
        _ = try await harness.store.createMatch(input)
        let before = try await harness.store.loadMatch(matchId: input.matchId)
        await #expect(throws: MatchStoreError.unsupportedRulesVersion(version)) {
          try await harness.store.takeoverMatch(
            matchId: input.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
        }
        #expect(try await harness.store.loadMatch(matchId: input.matchId) == before)
        #expect(before.status == .inProgress)
        #expect(try await harness.store.findActiveMatch(for: first) == input.matchId)
      }
    }

    @Test("Voiding is fenced like any other write", arguments: Backend.allCases)
    func fencedVoid(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let input = Fixtures.input(try await harness.addUser(1200), try await harness.addUser(1200))
        _ = try await harness.store.createMatch(input)
        _ = try await harness.store.takeoverMatch(
          matchId: input.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
        let before = try await harness.store.loadMatch(matchId: input.matchId)
        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.voidMatch(input.matchId, 1)
        }
        #expect(try await harness.store.loadMatch(matchId: input.matchId) == before)
      }
    }

    @Test("Stored rules a newer server wrote are never decoded, and unreadable ones of ours void")
    func undecodableRules() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        for (version, expected) in [
          (RuleSet.currentVersion, MatchStoreError.matchVoided),
          (RuleSet.currentVersion + 1, .unsupportedRulesVersion(RuleSet.currentVersion + 1)),
        ] {
          let input = Fixtures.input(try await addUser(sql), try await addUser(sql))
          _ = try await store.createMatch(input)
          try await sql.raw(
            """
            UPDATE matches SET rules_version = \(bind: version),
              rules = jsonb_build_object('version', \(bind: version)::integer)
            WHERE id = \(bind: input.matchId)
            """
          ).run()
          await #expect(throws: expected) {
            try await store.takeoverMatch(
              matchId: input.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
          }
          let active = try await store.findActiveMatch(for: try #require(input.playerOne.userId))
          #expect(active == (version == RuleSet.currentVersion ? nil : input.matchId))
        }
      }
    }

    @Test(
      "A takeover that fails after another server took the match does not void it",
      .timeLimit(.minutes(1)))
    func contestedVoid() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let input = Fixtures.input(try await addUser(sql), try await addUser(sql))
        _ = try await store.createMatch(input)
        try await sql.raw("UPDATE match_turns SET turn_index = 5").run()

        let pending = try await app.db(.psql).transaction { transaction in
          let holder = try #require(transaction as? any SQLDatabase)
          try await holder.raw("UPDATE matches SET room_epoch = 2").run()
          let pending = Task {
            try await store.takeoverMatch(
              matchId: input.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
          }
          // It has read epoch 1 and now waits for this transaction's row lock.
          try await eventually {
            // Outside that transaction, which would keep reading one cached view of the activity.
            try await sql.raw(
              """
              SELECT 1 FROM pg_stat_activity
              WHERE datname = current_database() AND wait_event_type = 'Lock'
              """
            ).first() != nil
          }
          return pending
        }
        await #expect(throws: MatchStoreError.fencedOut) { try await pending.value }
        let match = try await store.loadMatch(matchId: input.matchId)
        #expect(match.status == .inProgress)
        #expect(match.roomEpoch == 2)
        #expect(match.players.map(\.isActive) == [true, true])
      }
    }

    @Test("A look that no longer decodes costs neither the session nor the match")
    func malformedLooks() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let input = Fixtures.input(try await addUser(sql), try await addUser(sql))
        _ = try await store.createMatch(input)
        try await sql.raw("UPDATE users SET look = '{\"parts\":123}'").run()
        try await sql.raw("UPDATE match_players SET look = '{\"parts\":123}'").run()
        try await sql.raw(
          """
          INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
          VALUES (\(bind: UUID()), \(bind: input.playerOne.userId),
                  \(bind: SessionTokenHasher.hash("token")), now(), now() + interval '1 hour')
          """
        ).run()

        #expect(
          try await store.authenticateSession(bearerToken: "token")?.userId
            == input.playerOne.userId)
        #expect(
          try await store.loadMatch(matchId: input.matchId).players.map(\.look) == [nil, nil])
        let taken = try await store.takeoverMatch(
          matchId: input.matchId, newOwnerInstance: UUID(), resumeWindowMs: 0)
        #expect(taken.newEpoch == 2)
        #expect(taken.bundle.players.map(\.look) == [nil, nil])
      }
    }

    private func addUser(_ sql: any SQLDatabase) async throws -> UUID {
      let id = UUID()
      let username = "P\(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
      try await sql.raw(
        """
        INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                           created_at, updated_at)
        VALUES (\(bind: id), \(bind: username), \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
        """
      ).run()
      return id
    }

    @Test("Takeover refuses unknown and finished matches", arguments: Backend.allCases)
    func refusedTakeover(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        func takeOver(_ id: UUID) async throws {
          _ = try await harness.store.takeoverMatch(
            matchId: id, newOwnerInstance: UUID(), resumeWindowMs: 0)
        }
        await #expect(throws: MatchStoreError.matchNotFound) { try await takeOver(UUID()) }

        try await harness.store.recordQuitForfeit(
          QuitForfeitWrite(matchId: room.matchId, roomEpoch: 1, quitter: .playerTwo))
        await #expect(throws: MatchStoreError.matchNotInProgress) {
          try await takeOver(room.matchId)
        }
      }
    }

    @Test(
      "Orphans are running matches past deadline plus slack, oldest first",
      arguments: Backend.allCases)
    func orphans(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let quick = RuleSet(turnTimeLimitMilliseconds: 1, forfeitAfterConsecutiveMisses: 2)
        func start(rules: RuleSet) async throws -> UUID {
          let input = Fixtures.input(
            try await harness.addUser(1200), try await harness.addUser(1200),
            rules: rules, introMs: 0, graceMs: 0)
          _ = try await harness.store.createMatch(input)
          return input.matchId
        }
        let older = try await start(rules: quick)
        try await Task.sleep(for: .milliseconds(20))
        let newer = try await start(rules: quick)
        _ = try await start(rules: .standardOnline)
        let finished = try await start(rules: quick)
        try await harness.store.recordQuitForfeit(
          QuitForfeitWrite(matchId: finished, roomEpoch: 1, quitter: .playerOne))
        try await Task.sleep(for: .milliseconds(20))

        let store = harness.store
        #expect(try await store.findOrphanedMatches(slackSeconds: 0, limit: 10) == [older, newer])
        #expect(try await store.findOrphanedMatches(slackSeconds: 0, limit: 1) == [older])
        #expect(try await store.findOrphanedMatches(slackSeconds: 60, limit: 10).isEmpty)
      }
    }

    @Test("Only a live session authenticates", arguments: Backend.allCases)
    func sessions(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let user = try await harness.addUser(1450)
        try await harness.addSession("good", user, 3_600, false)
        try await harness.addSession("expired", user, -60, false)
        try await harness.addSession("revoked", user, 3_600, true)
        let authenticator = SessionAuthenticator(store: harness.store)

        #expect(
          try await authenticator.authenticate(bearerToken: "good")
            == AuthenticatedUser(userId: user, sessionTokenHash: SessionTokenHasher.hash("good")))
        for token in ["wrong", "expired", "revoked", ""] {
          #expect(try await authenticator.authenticate(bearerToken: token) == nil, "\(token)")
        }
        #expect(try await harness.store.loadUserRating(userId: user) == 1450)
        #expect(try await harness.store.loadUserRating(userId: UUID()) == nil)
      }
    }

    @Test("Deploy generations start at 0 and each claim is higher", arguments: Backend.allCases)
    func deployGenerations(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let store = harness.store
        let unclaimed = try await store.currentDeployGeneration()
        let first = try await store.claimDeployGeneration()
        let afterFirst = try await store.currentDeployGeneration()
        let second = try await store.claimDeployGeneration()
        let afterSecond = try await store.currentDeployGeneration()
        #expect([unclaimed, first, afterFirst, second, afterSecond] == [0, 1, 1, 2, 2])
      }
    }

    @Test("Simultaneous claims never share a generation", arguments: Backend.allCases)
    func deployGenerationRace(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let claimed = try await withThrowingTaskGroup(of: Int64.self) { group in
          for _ in 0..<8 { group.addTask { try await harness.store.claimDeployGeneration() } }
          return try await group.reduce(into: []) { $0.append($1) }
        }
        let current = try await harness.store.currentDeployGeneration()
        #expect(claimed.sorted() == Array(1...8))
        #expect(current == 8)
      }
    }

    @Test("A claim announces its generation on the room channel")
    func deployNotification() async throws {
      try await withStore(.postgres) { harness in
        let settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        let connection = try await PostgresConnection.connect(
          configuration: try settings.makePostgresConnectionConfiguration(),
          id: 1, logger: Logger(label: "listen"))
        do {
          try await connection.listen(on: PostgresMatchStore.notificationChannel) { notifications in
            _ = try await harness.store.claimDeployGeneration()
            // A second notification bounds the wait if the claim sent none.
            try await connection.query(
              "SELECT pg_notify('surrealpolitik_room', 'sentinel')", logger: Logger(label: "listen")
            )
            var iterator = notifications.makeAsyncIterator()
            #expect(try await iterator.next()?.payload == "deploy|1")
          }
        } catch {
          try await connection.close()
          throw error
        }
        try await connection.close()
      }
    }

    @Test("Takeover announces the new owner on the room channel")
    func notification() async throws {
      try await withStore(.postgres) { harness in
        let room = try await Room(
          store: harness.store,
          input: Fixtures.input(harness.addUser(1200), harness.addUser(1200)))
        let settings = try DatabaseSettings.fromEnvironment(
          for: .testing, defaultName: "surrealpolitik_test")
        let connection = try await PostgresConnection.connect(
          configuration: try settings.makePostgresConnectionConfiguration(),
          id: 1, logger: Logger(label: "listen"))
        let owner = UUID()
        do {
          try await connection.listen(on: PostgresMatchStore.notificationChannel) { notifications in
            _ = try await harness.store.takeoverMatch(
              matchId: room.matchId, newOwnerInstance: owner, resumeWindowMs: 0)
            // A second notification bounds the wait if takeover sent none.
            try await connection.query(
              "SELECT pg_notify('surrealpolitik_room', 'sentinel')", logger: Logger(label: "listen")
            )
            var iterator = notifications.makeAsyncIterator()
            let payload = try await iterator.next()?.payload
            #expect(
              payload
                == "\(room.matchId.uuidString.lowercased())|2|\(owner.uuidString.lowercased())")
          }
        } catch {
          try await connection.close()
          throw error
        }
        try await connection.close()
      }
    }

    @Test("A write waits for an uncommitted takeover, then is fenced out")
    func fenceWaits() async throws {
      try await withPostgres { app, _ in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let users = [UUID(), UUID()]
        let sql = try #require(app.db(.psql) as? any SQLDatabase)
        for id in users {
          let username = "P\(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
          try await sql.raw(
            """
            INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                               created_at, updated_at)
            VALUES (\(bind: id), \(bind: username), \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
            """
          ).run()
        }
        let input = Fixtures.input(users[0], users[1])
        _ = try await store.createMatch(input)
        let write = FirstPickWrite(
          matchId: input.matchId, roomEpoch: 1, turnIndex: 0, seat: .playerOne, move: .moderate,
          latencyMs: nil)

        // Separate loops, so the writer can never wait for the holder's pool.
        let loops = app.eventLoopGroup.makeIterator().map(\.self)
        try #require(loops.count > 1)
        let holder = try #require(
          app.databases.database(.psql, logger: app.logger, on: loops[0]))
        let writer = try #require(
          app.databases.database(.psql, logger: app.logger, on: loops[1]))
        let writerStore = PostgresMatchStore(database: { writer })

        let pending = try await holder.transaction { transaction in
          let sql = try #require(transaction as? any SQLDatabase)
          try await sql.raw(
            "UPDATE matches SET room_epoch = 2 WHERE id = \(bind: input.matchId)"
          ).run()
          let pending = Task { try await writerStore.recordFirstPick(write) }
          try await Task.sleep(for: .milliseconds(300))
          return pending
        }
        await #expect(throws: MatchStoreError.fencedOut) { try await pending.value }
        #expect(try await store.loadMatch(matchId: input.matchId).turns[0].p1Move == nil)
      }
    }

    @Test("Racing creations for one user admit exactly one")
    func creationRace() async throws {
      try await withStore(.postgres) { harness in
        let user = try await harness.addUser(1200)
        var inputs: [NewMatchInput] = []
        for _ in 0..<6 {
          inputs.append(Fixtures.input(user, try await harness.addUser(1200)))
        }
        let created = try await withThrowingTaskGroup(of: Bool.self) { group in
          for input in inputs {
            group.addTask {
              do {
                _ = try await harness.store.createMatch(input)
                return true
              } catch MatchStoreError.userAlreadyInActiveMatch(let busy) where busy == user {
                return false
              }
            }
          }
          return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(created == 1)
      }
    }

    @Test(
      "W0 persists fresh users.current_season_elo into elo_before even when input is stale",
      arguments: Backend.allCases
    )
    func freshEloBefore(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let first = try await harness.addUser(1_450)
        let second = try await harness.addUser(1_150)
        var input = Fixtures.input(first, second)
        input.playerOne.eloBefore = 999
        input.playerTwo.eloBefore = nil
        _ = try await harness.store.createMatch(input)

        let match = try await harness.store.loadMatch(matchId: input.matchId)
        #expect(match.players.map(\.eloBefore) == [1_450, 1_150])
        #expect(match.players.map(\.eloAfter) == [nil, nil])
      }
    }

    @Test(
      "W2 normal win, draw, missed-turn forfeit, and W3 quit forfeit update Elo and lifetime best",
      arguments: Backend.allCases
    )
    func eloUpdatesAcrossEndings(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        // 1. Normal win (1400 defeats 1200 on 1st match -> +7 / -8; loser lifetime_best_elo stays 1200).
        let p1 = try await harness.addUser(1_400)
        let p2 = try await harness.addUser(1_200)
        var room1 = try await Room(store: harness.store, input: Fixtures.input(p1, p2))
        var lastReceipt: TurnResolutionReceipt?
        while !room1.state.isFinished {
          lastReceipt = try await room1.turn(
            .moderate, room1.state.history.isEmpty ? .conservative : .moderate)
        }
        #expect(
          lastReceipt?.ratingChanges
            == MatchRatingChanges(
              playerOne: WireRatingChange(before: 1_400, after: 1_407),
              playerTwo: WireRatingChange(before: 1_200, after: 1_192)))
        let p1Profile1 = try #require(await harness.store.loadAccountProfile(userId: p1))
        let p2Profile1 = try #require(await harness.store.loadAccountProfile(userId: p2))
        #expect(p1Profile1.currentSeasonElo == 1_407)
        #expect(p1Profile1.lifetimeBestElo == 1_407)
        #expect(p2Profile1.currentSeasonElo == 1_192)
        #expect(p2Profile1.lifetimeBestElo == 1_200)
        let match1 = try await harness.store.loadMatch(matchId: room1.matchId)
        #expect(match1.players.map(\.eloBefore) == [1_400, 1_200])
        #expect(match1.players.map(\.eloAfter) == [1_407, 1_192])

        // Replaying the finish write throws .fencedOut and does not alter ratings.
        let lastResolution = try #require(room1.state.history.last)
        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.store.resolveTurn(room1.write(lastResolution))
        }
        #expect(try await harness.store.loadUserRating(userId: p1) == 1_407)
        #expect(try await harness.store.loadUserRating(userId: p2) == 1_192)

        // 2. Draw (1400 vs 1200 -> -8 / +8).
        let d1 = try await harness.addUser(1_400)
        let d2 = try await harness.addUser(1_200)
        var drawRoom = try await Room(store: harness.store, input: Fixtures.input(d1, d2))
        var drawReceipt: TurnResolutionReceipt?
        while !drawRoom.state.isFinished {
          drawReceipt = try await drawRoom.turn(.moderate, .moderate)
        }
        #expect(
          drawReceipt?.ratingChanges
            == MatchRatingChanges(
              playerOne: WireRatingChange(before: 1_400, after: 1_392),
              playerTwo: WireRatingChange(before: 1_200, after: 1_208)))
        let d1Profile = try #require(await harness.store.loadAccountProfile(userId: d1))
        let d2Profile = try #require(await harness.store.loadAccountProfile(userId: d2))
        #expect(d1Profile.currentSeasonElo == 1_392)
        #expect(d1Profile.lifetimeBestElo == 1_400)
        #expect(d2Profile.currentSeasonElo == 1_208)
        #expect(d2Profile.lifetimeBestElo == 1_208)
        let drawMatch = try await harness.store.loadMatch(matchId: drawRoom.matchId)
        #expect(drawMatch.players.map(\.eloAfter) == [1_392, 1_208])

        // 3. Missed-turn forfeit (p2 misses twice -> p1 wins; 1200 vs 1300 on 1st match -> +15 / -20).
        let m1 = try await harness.addUser(1_200)
        let m2 = try await harness.addUser(1_300)
        var missRoom = try await Room(store: harness.store, input: Fixtures.input(m1, m2))
        _ = try await missRoom.turn(.moderate, nil)
        let missReceipt = try await missRoom.turn(.moderate, nil)
        #expect(
          missReceipt.ratingChanges
            == MatchRatingChanges(
              playerOne: WireRatingChange(before: 1_200, after: 1_215),
              playerTwo: WireRatingChange(before: 1_300, after: 1_280)))
        let m2Profile = try #require(await harness.store.loadAccountProfile(userId: m2))
        #expect(m2Profile.currentSeasonElo == 1_280)
        #expect(m2Profile.lifetimeBestElo == 1_300)
        let missMatch = try await harness.store.loadMatch(matchId: missRoom.matchId)
        #expect(missMatch.players.map(\.eloAfter) == [1_215, 1_280])

        // 4. Quit forfeit (p1 quits -> p2 wins; 1300 vs 1200 on 1st match -> -20 / +15).
        let q1 = try await harness.addUser(1_300)
        let q2 = try await harness.addUser(1_200)
        let quitRoom = try await Room(store: harness.store, input: Fixtures.input(q1, q2))
        let quitChanges = try await harness.store.recordQuitForfeit(
          QuitForfeitWrite(matchId: quitRoom.matchId, roomEpoch: 1, quitter: .playerOne))
        #expect(
          quitChanges
            == MatchRatingChanges(
              playerOne: WireRatingChange(before: 1_300, after: 1_280),
              playerTwo: WireRatingChange(before: 1_200, after: 1_215)))
        let q1Profile = try #require(await harness.store.loadAccountProfile(userId: q1))
        let q2Profile = try #require(await harness.store.loadAccountProfile(userId: q2))
        #expect(q1Profile.currentSeasonElo == 1_280)
        #expect(q1Profile.lifetimeBestElo == 1_300)
        #expect(q2Profile.currentSeasonElo == 1_215)
        #expect(q2Profile.lifetimeBestElo == 1_215)
        let quitMatch = try await harness.store.loadMatch(matchId: quitRoom.matchId)
        #expect(quitMatch.players.map(\.eloAfter) == [1_280, 1_215])

        // Replaying the quit write throws .fencedOut and leaves ratings unchanged.
        await #expect(throws: MatchStoreError.fencedOut) {
          try await harness.store.recordQuitForfeit(
            QuitForfeitWrite(matchId: quitRoom.matchId, roomEpoch: 1, quitter: .playerOne))
        }
        #expect(try await harness.store.loadUserRating(userId: q1) == 1_280)
        #expect(try await harness.store.loadUserRating(userId: q2) == 1_215)
      }
    }

    @Test(
      "Double forfeit keeps ratings unchanged and leaves elo_after nil; voidMatch leaves elo_after nil",
      arguments: Backend.allCases
    )
    func doubleForfeitAndVoidElo(_ backend: Backend) async throws {
      try await withStore(backend) { harness in
        let a = try await harness.addUser(1_500)
        let b = try await harness.addUser(1_100)
        var dfRoom = try await Room(store: harness.store, input: Fixtures.input(a, b))
        _ = try await dfRoom.turn(nil, nil)
        let dfReceipt = try await dfRoom.turn(nil, nil)
        #expect(
          dfReceipt.ratingChanges
            == MatchRatingChanges(
              playerOne: WireRatingChange(before: 1_500, after: 1_500),
              playerTwo: WireRatingChange(before: 1_100, after: 1_100)))
        #expect(try await harness.store.loadUserRating(userId: a) == 1_500)
        #expect(try await harness.store.loadUserRating(userId: b) == 1_100)
        let dfMatch = try await harness.store.loadMatch(matchId: dfRoom.matchId)
        #expect(dfMatch.players.map(\.eloBefore) == [1_500, 1_100])
        #expect(dfMatch.players.map(\.eloAfter) == [nil, nil])

        // Voiding a match must not touch Elo or record elo_after.
        let voidInput = Fixtures.input(a, b)
        _ = try await harness.store.createMatch(voidInput)
        try await harness.voidMatch(voidInput.matchId, 1)
        #expect(try await harness.store.loadUserRating(userId: a) == 1_500)
        #expect(try await harness.store.loadUserRating(userId: b) == 1_100)
        let voided = try await harness.store.loadMatch(matchId: voidInput.matchId)
        #expect(voided.status == .voided)
        #expect(voided.players.map(\.eloAfter) == [nil, nil])
      }
    }

    @Test("voidMatch racing an uncommitted consent withdrawal waits on FOR SHARE and scrubs bases")
    func voidMatchWaitsForConsentWithdrawal() async throws {
      try await withPostgres { app, _ in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let users = [UUID(), UUID()]
        let sql = try #require(app.db(.psql) as? any SQLDatabase)
        for id in users {
          let username = "V\(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8))"
          try await sql.raw(
            """
            INSERT INTO users (id, username, bases_consent_version, bases_consent_at,
                               created_at, updated_at)
            VALUES (\(bind: id), \(bind: username), \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
            """
          ).run()
        }
        let input = Fixtures.input(users[0], users[1])
        _ = try await store.createMatch(input)

        let loops = app.eventLoopGroup.makeIterator().map(\.self)
        try #require(loops.count > 1)
        let holder = try #require(
          app.databases.database(.psql, logger: app.logger, on: loops[0]))
        let writer = try #require(
          app.databases.database(.psql, logger: app.logger, on: loops[1]))
        let writerStore = PostgresMatchStore(database: { writer })

        // Hold an uncommitted consent withdrawal on users[0] while voidMatch runs concurrently.
        let voidTask = try await holder.transaction { transaction in
          let txSQL = try #require(transaction as? any SQLDatabase)
          try await txSQL.raw(
            """
            UPDATE users SET bases_consent_version = NULL, bases_consent_at = NULL
            WHERE id = \(bind: users[0])
            """
          ).run()
          let task = Task {
            try await writerStore.voidMatch(matchId: input.matchId, epoch: 1)
          }
          try await Task.sleep(for: .milliseconds(250))
          return task
        }

        try await voidTask.value
        let voided = try await store.loadMatch(matchId: input.matchId)
        #expect(voided.status == .voided)
        #expect(voided.players.map(\.eloAfter) == [nil, nil])
        let p1BasesRow = try await sql.raw(
          """
          SELECT bases IS NULL AS cleared FROM match_players
          WHERE match_id = \(bind: input.matchId) AND user_id = \(bind: users[0])
          """
        ).first()
        let p2BasesRow = try await sql.raw(
          """
          SELECT bases IS NULL AS cleared FROM match_players
          WHERE match_id = \(bind: input.matchId) AND user_id = \(bind: users[1])
          """
        ).first()
        #expect(try p1BasesRow?.decode(column: "cleared", as: Bool.self) == true)
        #expect(try p2BasesRow?.decode(column: "cleared", as: Bool.self) == false)
      }
    }
  }
}

@Suite("InMemoryMatchStore")
struct InMemoryMatchStoreTests {
  /// Holds the first caller until released.
  private actor Gate {
    private var held: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?
    private var taken = false

    func pass() async {
      guard !taken else { return }
      taken = true
      await withCheckedContinuation { continuation in
        held = continuation
        arrival?.resume()
        arrival = nil
      }
    }

    func waitForArrival() async {
      guard held == nil else { return }
      await withCheckedContinuation { arrival = $0 }
    }

    func release() {
      held?.resume()
      held = nil
    }
  }

  @Test("A write suspended by the hook is checked against what happened meanwhile")
  func suspendedWrite() async throws {
    let store = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1_200)
    await store.addUser(p2, rating: 1_200)
    let input = Fixtures.input(p1, p2)
    _ = try await store.createMatch(input)
    let gate = Gate()
    await store.setBeforeWrite { await gate.pass() }
    func write(_ seat: PlayerSeat) -> FirstPickWrite {
      FirstPickWrite(
        matchId: input.matchId, roomEpoch: 1, turnIndex: 0, seat: seat, move: .moderate,
        latencyMs: nil)
    }

    let slow = write(.playerOne)
    let suspended = Task { try await store.recordFirstPick(slow) }
    await gate.waitForArrival()
    try await store.recordFirstPick(write(.playerTwo))
    await gate.release()

    await #expect(throws: MatchStoreError.self) { try await suspended.value }
    let turn = try await store.loadMatch(matchId: input.matchId).turns[0]
    #expect(turn.p1Move == nil)
    #expect(turn.p2Move == .moderate)
  }
}
