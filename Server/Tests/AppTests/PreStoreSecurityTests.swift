import FluentPostgresDriver
import Foundation
import GameCore
import GameWire
import JWT
import Logging
import NIOConcurrencyHelpers
import Testing
import Vapor
import VaporTesting

@testable import App

@Suite("Pre-Store Security & Hardening")
struct PreStoreSecurityTests {
  @Test("Universal Link AASA and /c/:code HTML fallback work without DB access and escape output")
  func universalLinkAASAAndFallbackPage() async throws {
    let store = InMemoryMatchStore()
    try await withApp { app in
      try configure(
        app, store: store, clock: TestClock(),
        publicConfig: ServerPublicConfig(
          shareBaseURL: "https://api.surrealpolitik.surrealdente.com",
          appleTeamId: "ABCDE12345",
          bundleId: "com.surrealdente.surrealpolitik"
        )
      )
      try await app.testing().test(.GET, ".well-known/apple-app-site-association") { res async in
        #expect(res.status == .ok)
        #expect(res.headers.contentType == .json)
        let body = res.body.string
        #expect(body.contains("ABCDE12345.com.surrealdente.surrealpolitik"))
        #expect(body.contains("/c/*"))
      }

      try await app.testing().test(.GET, "c/k7m-9px") { res async in
        #expect(res.status == .ok)
        #expect(res.headers.contentType == .html)
        #expect(
          res.headers.first(name: .contentSecurityPolicy)?.contains("default-src 'none'") == true)
        #expect(res.body.string.contains("K7M-9PX"))
        #expect(res.body.string.contains("K7M9PX"))
      }

      try await app.testing().test(.GET, "c/INVALID") { res async in
        #expect(res.status == .notFound)
        #expect(res.headers.contentType == .html)
        #expect(res.body.string.contains("Dispatch Not Found"))
      }
    }

    // Production refuses placeholder Team ID.
    #expect(throws: ServerPublicConfigError.missingAppleTeamIdInProduction) {
      try ServerPublicConfig().validate(for: .production)
    }
    try ServerPublicConfig(appleTeamId: "ABCDE12345").validate(for: .production)
  }

  @Test(
    "Drained instance flips /healthz/ready to 503 while keeping /healthz/live 200 (never triggers Cloud Run restart loop)"
  )
  func drainedInstanceReady503AndLive200() async throws {
    let clock = TestClock()
    let store = InMemoryMatchStore()
    try await withApp { app in
      let runtime = try configure(app, store: store, clock: clock)
      try await app.asyncBoot()

      try await app.testing().test(.GET, "healthz/live") { res async in
        #expect(res.status == .ok)
      }
      try await app.testing().test(.GET, "healthz/ready") { res async in
        #expect(res.status == .ok)
      }

      let holderUser = UUID()
      let holderChan = SequencedChannel(transport: FakeOutboundChannel())
      let holdGate = WriteGate()
      let accepted = runtime.connections.start(userId: holderUser, channel: holderChan) {
        await holdGate.pass()
      }
      #expect(accepted)

      let newer = await store.claimDeployGeneration()
      runtime.handleDeployGeneration(newer)
      for _ in 0..<50 { await Task.yield() }

      try await app.testing().test(.GET, "healthz/ready") { res async in
        #expect(res.status == .serviceUnavailable)
      }
      clock.advance(by: .seconds(120))
      // /healthz/live stays 200 both while draining and once empty so Cloud Run scales down
      // naturally instead of restarting an old revision and re-claiming deploy_generation.
      try await app.testing().test(.GET, "healthz/live") { res async in
        #expect(res.status == .ok)
      }
      await holdGate.open()
      for _ in 0..<200 { await Task.yield() }
      try await app.testing().test(.GET, "healthz/live") { res async in
        #expect(res.status == .ok)
      }
      try await app.testing().test(.GET, "healthz/ready") { res async in
        #expect(res.status == .serviceUnavailable)
      }
    }
  }

  @Test(
    "BearerInvalidTokenGuard sheds forged floods before DB, keeps valid NAT sessions working, and rejects revoked tokens immediately"
  )
  func forgedBearerFloodReturns429WithoutLockingOutValidNATUser() async throws {
    let clock = TestClock()
    let baseStore = InMemoryMatchStore()
    let validUserId = UUID()
    let validToken = "legit-session-token-on-shared-nat"
    await baseStore.addUser(validUserId, rating: 1_250, username: "LegitNAT")
    await baseStore.addSession(
      token: validToken, userId: validUserId, expiresAt: Date().addingTimeInterval(3_600))

    let dbLookupCount = NIOLockedValueBox(0)
    let countingStore = FlakyStore(baseStore)
    countingStore.beforeLookup.withLock {
      $0 = { dbLookupCount.withLockedValue { $0 += 1 } }
    }

    try await withApp { app in
      try configure(app, store: countingStore, clock: clock)

      // 1. Legitimate player on shared NAT authenticates once (records known-good token hash).
      try await app.testing().test(
        .GET, "v1/account",
        headers: [
          "Authorization": "Bearer \(validToken)",
          "X-Forwarded-For": "203.0.113.42",
        ]
      ) { res async in
        #expect(res.status == .ok)
      }

      // 2. Attacker behind the SAME NAT sends 30 forged tokens -> 401; 31st..35th -> 429 BEFORE DB!
      for i in 1...30 {
        try await app.testing().test(
          .GET, "v1/account",
          headers: [
            "Authorization": "Bearer forged-token-\(i)",
            "X-Forwarded-For": "203.0.113.42",
          ]
        ) { res async in
          #expect(res.status == .unauthorized)
        }
      }
      let lookupsAfter30 = dbLookupCount.withLockedValue { $0 }

      for i in 31...35 {
        try await app.testing().test(
          .GET, "v1/account",
          headers: [
            "Authorization": "Bearer forged-token-\(i)",
            "X-Forwarded-For": "203.0.113.42",
          ]
        ) { res async in
          #expect(res.status == .tooManyRequests)
        }
      }
      // Zero additional DB lookups during the 429 shed phase!
      #expect(dbLookupCount.withLockedValue { $0 } == lookupsAfter30)

      // 3. Even 45s into a sustained flood (well past old 20s TTL), valid NAT user STILL gets 200!
      clock.advance(by: .seconds(45))
      try await app.testing().test(
        .GET, "v1/account",
        headers: [
          "Authorization": "Bearer \(validToken)",
          "X-Forwarded-For": "203.0.113.42",
        ]
      ) { res async in
        #expect(res.status == .ok)
      }

      // 4. Revoke that known-good token -> STILL fails immediately with 401/429 (ZERO cache staleness!).
      try await baseStore.revokeSession(bearerToken: validToken)
      try await app.testing().test(
        .GET, "v1/account",
        headers: [
          "Authorization": "Bearer \(validToken)",
          "X-Forwarded-For": "203.0.113.42",
        ]
      ) { res async in
        #expect(res.status == .unauthorized || res.status == .tooManyRequests)
      }

      // 5. A different IP is unaffected (zero global lockout).
      try await app.testing().test(
        .GET, "v1/account",
        headers: [
          "Authorization": "Bearer other-ip-bad-token",
          "X-Forwarded-For": "203.0.113.99",
        ]
      ) { res async in
        #expect(res.status == .unauthorized)
      }
    }
  }

  @Test("Failed verifySchemaReady aborts boot WITHOUT incrementing deploy generation")
  func failedSchemaCheckDoesNotClaimDeployGeneration() async throws {
    let baseStore = InMemoryMatchStore()
    let brokenStore = FlakyStore(baseStore)
    let schemaFailed = NIOLockedValueBox(true)
    brokenStore.beforeSchemaCheck.withLock {
      $0 = {
        if schemaFailed.withLockedValue({ $0 }) {
          throw MatchStoreError.schemaNotReady("user_suspensions missing")
        }
      }
    }

    try await withApp { app in
      _ = try configure(app, store: brokenStore, clock: TestClock(), startsBackgroundWork: true)
      await #expect(throws: MatchStoreError.self) {
        try await app.asyncBoot()
      }
      // Deploy generation MUST still be 0 (never drained any healthy running instance!).
      #expect(await baseStore.currentDeployGeneration() == 0)
    }
  }

  @Test(
    "MatchRoomActor lost-ack recovery rejects mismatched epoch takeover instead of fabricating outcome"
  )
  func lostAckRecoveryRejectsMismatchedEpochTakeover() async throws {
    let store = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await store.addUser(p1, rating: 1_200, username: "RoomA")
    await store.addUser(p2, rating: 1_200, username: "RoomB")
    let matchId = UUID()
    let schedule = Fixtures.schedule
    let created = try await store.createMatch(
      NewMatchInput(
        matchId: matchId, ownerInstance: UUID(), rules: .v6Online, schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200)))

    // Simulate another server taking over at epoch 2 and finishing via forfeit while Room A still holds epoch 1.
    let taken = try await store.takeoverMatch(
      matchId: matchId, newOwnerInstance: UUID(), resumeWindowMs: 10_000)
    #expect(taken.newEpoch == 2)
    _ = try await store.recordQuitForfeit(
      QuitForfeitWrite(matchId: matchId, roomEpoch: 2, quitter: .playerTwo))

    let chan1 = FakeOutboundChannel()
    let chan2 = FakeOutboundChannel()
    let evicted = NIOLockedValueBox(false)
    let roomA = MatchRoomActor(
      matchId: matchId,
      roomEpoch: 1,
      state: MatchState(
        p1Bases: .uniform(.moderate), p2Bases: .uniform(.moderate), rules: .v6Online,
        schedule: schedule),
      seats: RoomSeats(
        p1UserId: p1, p2UserId: p2, p1Look: .boarMagnate, p2Look: .octopusDiva,
        p1Username: "RoomA", p2Username: "RoomB"),
      revealMs: 0,
      graceMs: 10_000,
      turnTimeLimitMs: 20_000,
      window: StoredTurnWindow(
        txnNow: created.txnNow, openedAt: created.openedAt, deadlineAt: created.deadlineAt),
      store: store,
      clock: TestClock(),
      lifecycle: RoomLifecycle(
        finished: { _ in },
        evicted: { _, _ in evicted.withLockedValue { $0 = true } }),
      logger: Logger(label: "lost-ack-epoch-test"),
      seatChannels: [.playerOne: chan1, .playerTwo: chan2]
    )

    // P2 attempts quit on stale Room A (epoch 1) -> write fails fencedOut, stored epoch is 2 != 1,
    // so Room A MUST stop and evict instead of broadcasting stale epoch-1 matchFinished!
    await roomA.quitMatch(seat: .playerTwo)
    for _ in 0..<100 { await Task.yield() }
    #expect(evicted.withLockedValue { $0 } == true)
    let sentMessages = await chan1.sent
    let sentMatchFinished = sentMessages.contains(where: { envelope in
      if case .matchFinished = envelope.message { return true }
      return false
    })
    #expect(sentMatchFinished == false)
  }

  @Test(
    "WebhookInvalidGuard blocks abusing IPs before verification without starving genuine webhooks")
  func webhookInvalidGuardStopsAbuseWithoutStarvingApple() async throws {
    let clock = TestClock()
    let guardActor = WebhookInvalidGuard(
      invalidLimitPerWindow: 3, window: .seconds(60), clock: clock)

    // Attacker IP fails 3 times -> 4th check is blocked BEFORE signature verification!
    #expect(await guardActor.isRateLimited(key: "198.51.100.7") == false)
    #expect(await guardActor.recordFailure(key: "198.51.100.7") == true)
    #expect(await guardActor.recordFailure(key: "198.51.100.7") == true)
    #expect(await guardActor.recordFailure(key: "198.51.100.7") == true)
    #expect(await guardActor.isRateLimited(key: "198.51.100.7") == true)

    // Apple's IP never failed -> never rate-limited!
    #expect(await guardActor.isRateLimited(key: "17.253.144.10") == false)
  }

  @Test(
    "App Store webhook route blocks forged floods with 429 BEFORE verifier executes while other IPs stay open"
  )
  func appStoreWebhookRouteGuardsVerifierCPU() async throws {
    final class CountingFailVerifier: AppStoreJWSVerifying, Sendable {
      let calls = NIOLockedValueBox(0)
      func verifyTransaction(signedTransactionInfo: String) async throws
        -> VerifiedAppStoreTransaction
      {
        throw AppStoreVerificationError.invalidSignature("forged")
      }
      func verifyNotification(signedPayload: String) async throws -> VerifiedAppStoreNotification {
        calls.withLockedValue { $0 += 1 }
        throw AppStoreVerificationError.invalidSignature("forged")
      }
    }

    let verifier = CountingFailVerifier()
    let store = InMemoryMatchStore()
    try await withApp { app in
      try configure(
        app, store: store, clock: TestClock(),
        authRateLimit: 3,
        appStoreVerifier: verifier
      )
      // Default WebhookInvalidGuard limit is max(120, authRateLimit) = 120; send 120 invalid payloads
      // from attacker IP -> 121st & 122nd MUST return 429 with ZERO extra verifier calls!
      let badBody = ByteBuffer(string: #"{"signedPayload":"forged.jwt.payload"}"#)
      for _ in 1...120 {
        try await app.testing().test(
          .POST, "v1/apple/appstore-notifications",
          headers: [
            "Content-Type": "application/json",
            "X-Forwarded-For": "198.51.100.88",
          ],
          body: badBody
        ) { res async in
          #expect(res.status == .unauthorized || res.status == .tooManyRequests)
        }
      }
      let callsAfterCap = verifier.calls.withLockedValue { $0 }
      #expect(callsAfterCap == 120)

      for _ in 1...3 {
        try await app.testing().test(
          .POST, "v1/apple/appstore-notifications",
          headers: [
            "Content-Type": "application/json",
            "X-Forwarded-For": "198.51.100.88",
          ],
          body: badBody
        ) { res async in
          #expect(res.status == .tooManyRequests)
        }
      }
      #expect(verifier.calls.withLockedValue { $0 } == callsAfterCap)

      // Different IP still reaches verifier cleanly (not starved by attacker IP).
      try await app.testing().test(
        .POST, "v1/apple/appstore-notifications",
        headers: [
          "Content-Type": "application/json",
          "X-Forwarded-For": "17.253.144.10",
        ],
        body: badBody
      ) { res async in
        #expect(res.status == .unauthorized)
      }
      #expect(verifier.calls.withLockedValue { $0 } == callsAfterCap + 1)
    }
  }

  @Test(
    "Concurrent rematch offers never clobber across suspension await, and handleUserSuspended closes live sockets"
  )
  func concurrentRematchOffersAndLiveSocketEviction() async throws {
    let clock = TestClock()
    let baseStore = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await baseStore.addUser(p1, rating: 1_200, username: "RematchA")
    await baseStore.addUser(p2, rating: 1_200, username: "RematchB")
    let gate = WriteGate()
    let store = FlakyStore(baseStore)
    store.beforeSuspensionCheck.withLock {
      $0 = { await gate.pass() }
    }

    let config = ConnectionConfig()
    let logger = Logger(label: "rematch-reentrancy-test")
    let registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let coordinator = RematchCoordinatorActor(
      store: store, registry: registry, clock: clock, logger: logger)

    let raw1 = FakeOutboundChannel()
    let raw2 = FakeOutboundChannel()
    let seq1 = SequencedChannel(transport: raw1)
    let seq2 = SequencedChannel(transport: raw2)

    let matchId = UUID()
    let nextSeries = RematchSeriesState(
      seriesId: UUID().uuidString, gameNumber: 2, usedPromptIds: [],
      lastGameCategories: Array(TopicCategory.allCases.prefix(5)))
    _ = await coordinator.openWindow(
      matchId: matchId,
      rules: .v6Online,
      nextSeries: nextSeries,
      p1: RematchCoordinatorActor.SeatSnapshot(
        userId: p1, username: "RematchA", bases: .uniform(.moderate), look: .boarMagnate,
        stageLook: .standardBroadsheet, channel: seq1, hasFullSevenBases: true),
      p2: RematchCoordinatorActor.SeatSnapshot(
        userId: p2, username: "RematchB", bases: .uniform(.moderate), look: .octopusDiva,
        stageLook: .standardBroadsheet, channel: seq2, hasFullSevenBases: true)
    )

    // Fire BOTH rematch offers concurrently and hold BOTH at `isUserSuspended` so they MUST
    // interleave across the await before resuming (old buggy code clobbered offeredBy here!).
    let task1 = Task {
      await coordinator.offerRematch(userId: p1, connectionId: seq1.id, channel: seq1)
    }
    let task2 = Task {
      await coordinator.offerRematch(userId: p2, connectionId: seq2.id, channel: seq2)
    }
    try await gate.waitForArrivals(2)
    await gate.open()
    await task1.value
    await task2.value

    let p1Sent = await raw1.sent
    let launched = p1Sent.contains(where: { env in
      if case .matchFound = env.message { return true }
      return false
    })
    #expect(launched == true)

    // Verify ServerRuntime.handleUserSuspended immediately closes a live socket with .unauthorized.
    try await withApp { app in
      let runtime = try configure(app, store: baseStore, clock: clock)
      let liveRaw = FakeOutboundChannel()
      let liveSeq = SequencedChannel(transport: liveRaw)
      let holdGate = WriteGate()
      let started = runtime.connections.start(userId: p1, channel: liveSeq) {
        await holdGate.pass()
      }
      #expect(started == true)
      await runtime.handleUserSuspended(p1)
      #expect(await liveRaw.closeCodes.contains(.unauthorized) == true)
      await holdGate.open()
    }
  }

  @Test(
    "Lost-ack recovery delivers real cumulative season vote totals instead of fabricating from delta"
  )
  func lostAckRecoveryDeliversRealSeasonTotals() async throws {
    let baseStore = InMemoryMatchStore()
    let p1 = UUID()
    let p2 = UUID()
    await baseStore.addUser(p1, rating: 1_200, username: "AckA")
    await baseStore.addUser(p2, rating: 1_200, username: "AckB")
    let matchId = UUID()
    let schedule = Fixtures.schedule
    let created = try await baseStore.createMatch(
      NewMatchInput(
        matchId: matchId, ownerInstance: UUID(), rules: .v6Online, schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: p1, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200),
        playerTwo: NewMatchPlayer(
          userId: p2, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200)))

    // Pre-commit the finished match at epoch 1 with real cumulative totals (420 / 380) != delta (150),
    // then force MatchRoomActor's recordQuitForfeit write to fail with fencedOut (simulating lost ack).
    _ = try await baseStore.recordQuitForfeit(
      QuitForfeitWrite(matchId: matchId, roomEpoch: 1, quitter: .playerTwo))
    await baseStore.setTestPlayerVoteTotals(
      matchId: matchId, seat: .playerOne, delta: 150, seasonTotal: 420, effectiveTotal: 380)

    let chan1 = FakeOutboundChannel()
    let chan2 = FakeOutboundChannel()
    let room = MatchRoomActor(
      matchId: matchId,
      roomEpoch: 1,
      state: MatchState(
        p1Bases: .uniform(.moderate), p2Bases: .uniform(.moderate), rules: .v6Online,
        schedule: schedule),
      seats: RoomSeats(
        p1UserId: p1, p2UserId: p2, p1Look: .boarMagnate, p2Look: .octopusDiva,
        p1Username: "AckA", p2Username: "AckB"),
      revealMs: 0,
      graceMs: 10_000,
      turnTimeLimitMs: 20_000,
      window: StoredTurnWindow(
        txnNow: created.txnNow, openedAt: created.openedAt, deadlineAt: created.deadlineAt),
      store: baseStore,
      clock: TestClock(),
      lifecycle: RoomLifecycle(finished: { _ in }, evicted: { _, _ in }),
      logger: Logger(label: "lost-ack-success-test"),
      seatChannels: [.playerOne: chan1, .playerTwo: chan2]
    )

    await room.quitMatch(seat: .playerTwo)
    for _ in 0..<100 { await Task.yield() }
    let sent = await chan1.sent
    var recoveredElection: WireMatchElectionResult?
    for env in sent {
      if case .matchFinished(let payload) = env.message {
        recoveredElection = payload.electionResult
      }
    }
    let result = try #require(recoveredElection)
    #expect(result.yourPartyVotesDelta == 150)
    #expect(result.yourPartyVotesTotal == 420)
    #expect(result.yourEffectiveVotes == 380)
  }

  @Test("Session cap of 5, revoke-all endpoint, and 24h quiz bases retake cooldown")
  func sessionCapRevokeAllAndBasesCooldown() async throws {
    let nowBox = NIOLockedValueBox(Date(timeIntervalSince1970: 1_800_000_000))
    let store = InMemoryMatchStore(now: { nowBox.withLockedValue { $0 } })
    let cipher = try AppleTokenCipher(keyData: Data(repeating: 0x42, count: 32), keyVersion: 1)
    let hmac = cipher.subjectHMAC(for: "apple-sub-cap")

    var tokens: [String] = []
    var userId: UUID?
    for i in 1...6 {
      nowBox.withLockedValue { $0 = $0.addingTimeInterval(10) }
      let raw = "session-token-\(i)"
      tokens.append(raw)
      let res = try await store.signInWithApple(
        appleSub: "apple-sub-cap",
        appleSubHMAC: hmac,
        encryptedRefreshToken: Data([1, 2, 3]),
        tokenKeyVersion: 1,
        sessionTokenHash: SessionTokenHasher.hash(raw),
        sessionLifetimeDays: 90
      )
      userId = res.userId
    }
    // Oldest session (#1) was evicted by 5-session cap; #2..#6 stay active.
    #expect(try await store.authenticateSession(bearerToken: tokens[0]) == nil)
    #expect(try await store.authenticateSession(bearerToken: tokens[5]) != nil)

    let uid = try #require(userId)
    _ = try await store.updateConsent(userId: uid, version: GameWire.currentConsentVersion)

    try await withApp { app in
      try configure(app, store: store, clock: TestClock())
      let moderatePayload = try JSONEncoder().encode(
        ["bases": CategoryBaseProfile.uniform(.moderate).bases]
      )
      let liberalPayload = try JSONEncoder().encode(
        ["bases": CategoryBaseProfile.uniform(.liberal).bases]
      )
      // Initial save succeeds.
      try await app.testing().test(
        .PUT, "v1/account/bases",
        headers: [
          "Authorization": "Bearer \(tokens[5])",
          "Content-Type": "application/json",
        ],
        body: ByteBuffer(data: moderatePayload)
      ) { res async in
        #expect(res.status == .ok)
      }
      // Identical payload is an idempotent no-op (200 OK).
      try await app.testing().test(
        .PUT, "v1/account/bases",
        headers: [
          "Authorization": "Bearer \(tokens[5])",
          "Content-Type": "application/json",
        ],
        body: ByteBuffer(data: moderatePayload)
      ) { res async in
        #expect(res.status == .ok)
      }
      // Changing bases inside 24h returns 429 basesCooldown!
      try await app.testing().test(
        .PUT, "v1/account/bases",
        headers: [
          "Authorization": "Bearer \(tokens[5])",
          "Content-Type": "application/json",
        ],
        body: ByteBuffer(data: liberalPayload)
      ) { res async throws in
        #expect(res.status == .tooManyRequests)
        let err = try WireJSON.makeDecoder().decode(
          HTTPErrorResponse.self, from: Data(buffer: res.body))
        #expect(err.code == .basesCooldown)
      }

      // Revoke all sessions logs out every remaining device token.
      try await app.testing().test(
        .POST, "v1/auth/sessions/revoke-all",
        headers: ["Authorization": "Bearer \(tokens[5])"]
      ) { res async in
        #expect(res.status == .noContent)
      }
      #expect(try await store.authenticateSession(bearerToken: tokens[5]) == nil)
      #expect(try await store.authenticateSession(bearerToken: tokens[4]) == nil)
    }
  }

  @Test("Exhausted Apple revocations move to dead-letter instead of dropping, and can be replayed")
  func appleRevocationDeadLetterAndReplay() async throws {
    struct AlwaysFailRevoker: AppleTokenRevoking {
      func revokeRefreshToken(_ refreshToken: String, clientSecret: String) async throws {
        throw AppleRevocationError.upstreamStatus(503)
      }
    }
    let clock = TestClock()
    let store = InMemoryMatchStore()
    let cipher = try AppleTokenCipher(keyData: Data(repeating: 0x77, count: 32), keyVersion: 1)
    let encrypted = try cipher.encrypt("refresh-tok-deadletter")

    let userRes = try await store.signInWithApple(
      appleSub: "sub-dl",
      appleSubHMAC: cipher.subjectHMAC(for: "sub-dl"),
      encryptedRefreshToken: encrypted.ciphertext,
      tokenKeyVersion: encrypted.keyVersion,
      sessionTokenHash: SessionTokenHasher.hash("tok-dl"),
      sessionLifetimeDays: 90
    )
    let outcome = try await store.deleteAccount(userId: userRes.userId, enqueueRevocation: true)
    guard case .deleted(let revId?) = outcome else {
      Issue.record("Expected enqueued revocation")
      return
    }

    let outbox = AppleRevocationOutbox(
      store: store,
      cipher: cipher,
      mintClientSecret: { "client-secret" },
      revoker: AlwaysFailRevoker(),
      clock: clock,
      logger: Logger(label: "dead-letter-test")
    )

    for _ in 0..<(AppleRevocationOutbox<TestClock>.maxAttempts - 1) {
      try await store.recordAppleRevocationFailure(
        id: revId, nextAttemptDelaySeconds: 0, incrementAttempts: true)
    }
    await outbox.processRevocation(id: revId)

    let deadLetters = try await store.listDeadLetterAppleRevocations(limit: 10)
    #expect(deadLetters.count == 1)
    #expect(deadLetters[0].id == revId)

    let replayed = try await store.replayDeadLetterAppleRevocations(id: revId)
    #expect(replayed == 1)
    #expect(try await store.listDeadLetterAppleRevocations(limit: 10).isEmpty)
    #expect(try await store.claimAppleRevocation(id: revId, leaseSeconds: 60)?.attempts == 0)
  }

  @Test("ClientIPConfig respects trustedProxyHops and X-Surreal-Client-IP behind ALB")
  func clientIPConfigProxyHops() async throws {
    try await withApp { app in
      let req = Request(application: app, on: app.eventLoopGroup.next())
      req.headers.replaceOrAdd(
        name: "X-Forwarded-For", value: "198.51.100.10, 203.0.113.5, 10.0.0.1")
      req.headers.replaceOrAdd(name: "X-Surreal-Client-IP", value: "192.0.2.77")

      #expect(
        AuthRateLimiter<TestClock>.clientKey(
          for: req, ipConfig: ClientIPConfig(trustedProxyHops: 1)) == "10.0.0.1")
      #expect(
        AuthRateLimiter<TestClock>.clientKey(
          for: req, ipConfig: ClientIPConfig(trustedProxyHops: 2)) == "203.0.113.5")
      #expect(
        AuthRateLimiter<TestClock>.clientKey(
          for: req,
          ipConfig: ClientIPConfig(trustedProxyHops: 2, trustLoadBalancerClientIPHeader: true))
          == "192.0.2.77")
    }
  }
}

extension PostgresSuite {
  @Suite("Pre-Store Security Postgres Integration")
  struct PreStoreSecurityPostgresTests {
    @Test(
      "Pre-M20 NULL apple_sub_hmac backfill, live suspension revocation, anonymized PII-free reports, consent-preserved cooldown, and suspended deletion"
    )
    func postgresEndToEndModerationAndCooldown() async throws {
      try await withPostgres { app, sql in
        let cipher = try AppleTokenCipher(
          keyData: Data(repeating: 0x33, count: 32), keyVersion: 1,
          moderationPepper: Data("test-moderation-pepper-32-bytes!!".utf8))
        let store = PostgresMatchStore(
          database: { app.db(.psql) },
          reportsDatabase: { app.db(.reports) },
          subjectHMAC: { cipher.subjectHMAC(for: $0) }
        )

        // 1. Seed a legacy pre-M20 user with apple_sub present and apple_sub_hmac = NULL.
        let legacyUser = UUID()
        let legacySub = "legacy-pre-m20-apple-sub"
        let reporter = UUID()
        try await sql.raw(
          """
          INSERT INTO users (id, username, apple_sub, apple_sub_hmac, bases_consent_version, bases_consent_at, created_at, updated_at)
          VALUES (\(bind: legacyUser), 'LegacyBad', \(bind: legacySub), NULL, \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now()),
                 (\(bind: reporter), 'GoodCitizen', 'reporter-sub', NULL, \(bind: Int16(GameWire.currentConsentVersion)), now(), now(), now())
          """
        ).run()
        let legacyToken = "legacy-valid-token"
        try await sql.raw(
          """
          INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
          VALUES (\(bind: UUID()), \(bind: legacyUser), \(bind: SessionTokenHasher.hash(legacyToken)), now(), now() + interval '30 days')
          """
        ).run()

        // 2. Backfill populates apple_sub_hmac for pre-M20 rows!
        let backfilled = try await store.backfillMissingAppleSubHMACs {
          cipher.subjectHMAC(for: $0)
        }
        #expect(backfilled == 2)
        let resolvedHMAC = try #require(try await store.findSubjectHMAC(forUserId: legacyUser))
        #expect(resolvedHMAC == cipher.subjectHMAC(for: legacySub))

        // 3. Quiz bases cooldown survives consent withdrawal & re-consent on BOTH updateAccountBases and loadOrBindUserBases!
        _ = try await store.updateAccountBases(userId: legacyUser, bases: .uniform(.moderate))
        _ = try await store.withdrawConsent(userId: legacyUser)
        _ = try await store.updateConsent(
          userId: legacyUser, version: GameWire.currentConsentVersion)
        await #expect(throws: MatchStoreError.self) {
          _ = try await store.updateAccountBases(userId: legacyUser, bases: .uniform(.liberal))
        }
        await #expect(throws: MatchStoreError.self) {
          _ = try await store.loadOrBindUserBases(
            userId: legacyUser, candidateBases: .uniform(.liberal))
        }

        // 4. Report legacy user, suspend by HMAC -> active session revoked immediately, isUserSuspended true,
        //    and createMatch refuses suspended seat!
        _ = try await store.submitPlayerReport(
          reporterId: reporter, reportedId: legacyUser, reason: .abusiveBehavior,
          details: "Spamming")
        try await store.suspendSubject(
          subjectHMAC: resolvedHMAC, reason: "Abuse", expiresAt: nil)
        #expect(try await store.isUserSuspended(userId: legacyUser) == true)
        #expect(
          try await store.isSessionActive(tokenHash: SessionTokenHasher.hash(legacyToken)) == false)
        #expect(try await store.authenticateSession(bearerToken: legacyToken) == nil)
        await #expect(throws: MatchStoreError.accountSuspended) {
          _ = try await store.createMatch(
            NewMatchInput(
              matchId: UUID(), ownerInstance: UUID(), rules: .v6Online, schedule: Fixtures.schedule,
              playerOne: NewMatchPlayer(
                userId: legacyUser, bases: .uniform(.moderate), look: .boarMagnate, eloBefore: 1_200
              ),
              playerTwo: NewMatchPlayer(
                userId: reporter, bases: .uniform(.moderate), look: .octopusDiva, eloBefore: 1_200)
            ))
        }

        // 5. Deleting the suspended user scrubs username & details from player_reports, keeps HMAC,
        //    and keeps the ban active against re-sign-in!
        _ = try await store.deleteAccount(userId: legacyUser, enqueueRevocation: false)
        let reports = try await store.listPlayerReports(limit: 10)
        #expect(reports.count == 1)
        #expect(reports[0].reportedUserId == nil)
        #expect(reports[0].reportedUsernameSnapshot == nil)
        #expect(reports[0].details == nil)
        #expect(reports[0].anonymizedAt != nil)
        #expect(
          reports[0].reportedSubjectHMACHex
            == resolvedHMAC.map { String(format: "%02x", $0) }.joined())

        await #expect(throws: MatchStoreError.accountSuspended) {
          _ = try await store.signInWithApple(
            appleSub: legacySub,
            appleSubHMAC: resolvedHMAC,
            encryptedRefreshToken: Data([1, 2]),
            tokenKeyVersion: 1,
            sessionTokenHash: SessionTokenHasher.hash("re-signin-tok"),
            sessionLifetimeDays: 90
          )
        }
      }
    }
  }
}

extension InMemoryMatchStore {
  func setTestPlayerVoteTotals(
    matchId: UUID, seat: PlayerSeat, delta: Int, seasonTotal: Int, effectiveTotal: Int
  ) {
    guard var bundle = matches[matchId] else { return }
    bundle.players = bundle.players.map { player in
      guard player.seat == seat else { return player }
      var next = player
      next.partyVotesDelta = delta
      next.seasonPartyVotesTotal = seasonTotal
      next.seasonEffectiveVotes = effectiveTotal
      return next
    }
    matches[matchId] = bundle
  }
}
