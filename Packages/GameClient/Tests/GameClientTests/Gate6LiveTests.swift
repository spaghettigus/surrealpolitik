#if DEBUG
  import Foundation
  import GameClient
  import GameCore
  import Testing

  /// Live end-to-end Gate 6 verification suite driven by `run_gate6.py` against a real compiled
  /// Vapor `Run` server backed by Postgres 17 through a live TCP fault proxy.
  ///
  /// Skipped cleanly in normal `swift test` runs unless `SURREALPOLITIK_GATE6_PROXY_URL` is set.
  @Suite(
    "Gate 6 Live Fault-Proxy & Server-Restart Harness",
    .enabled(if: ProcessInfo.processInfo.environment["SURREALPOLITIK_GATE6_PROXY_URL"] != nil),
    .timeLimit(.minutes(5))
  )
  struct Gate6LiveTests {
    @Test(
      "Live 5s blackout, 10s background/foreground, SIGTERM & kill -9 restart, 20s miss, 45s forfeit, and zero-socket idle"
    )
    func fullGate6FaultMatrix() async throws {
      let env = ProcessInfo.processInfo.environment
      let proxyBase = try #require(env["SURREALPOLITIK_GATE6_PROXY_URL"].flatMap(URL.init(string:)))
      let directBase = try #require(
        env["SURREALPOLITIK_GATE6_DIRECT_URL"].flatMap(URL.init(string:)))
      let controlBase = try #require(
        env["SURREALPOLITIK_GATE6_CONTROL_URL"].flatMap(URL.init(string:)))

      func control(_ path: String) async throws {
        guard let url = URL(string: path, relativeTo: controlBase) else {
          throw CancellationError()
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        let (_, resp) = try await URLSession.shared.data(for: req)
        let http = try #require(resp as? HTTPURLResponse)
        #expect(http.statusCode == 200)
      }

      func wsURL(from base: URL) -> URL {
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        comps.scheme = "ws"
        comps.path = "/v1/ws"
        return comps.url!
      }

      let tokenStoreA = InMemoryTokenStore()
      let tokenStoreB = InMemoryTokenStore()

      // Sign in both test users via real POST /v1/auth/test-signin-local
      let signInA = DebugTestSignInClient(baseURL: proxyBase, tokenStore: tokenStoreA)
      let signInB = DebugTestSignInClient(baseURL: directBase, tokenStore: tokenStoreB)
      let sessionA = try await signInA.signInTestUser(handle: "GateAlpha", withConsent: true)
      let sessionB = try await signInB.signInTestUser(handle: "GateBeta", withConsent: true)
      #expect(sessionA.account.username == "GateAlpha")
      #expect(sessionB.account.username == "GateBeta")

      let accountA = AccountHTTPClient(baseURL: proxyBase, tokenStore: tokenStoreA)
      let accountB = AccountHTTPClient(baseURL: directBase, tokenStore: tokenStoreB)
      let clientA = GameClient(
        websocketURL: wsURL(from: proxyBase),
        accountClient: accountA,
        tokenStore: tokenStoreA,
        pingInterval: .seconds(4),
        pongTimeout: .seconds(2)
      )
      let clientB = GameClient(
        websocketURL: wsURL(from: directBase),
        accountClient: accountB,
        tokenStore: tokenStoreB,
        pingInterval: .seconds(4),
        pongTimeout: .seconds(2)
      )

      actor Collector {
        var events: [ClientMatchEvent] = []
        var latestBoard: ClientMatchBoard?
        var resolvedTurns: [Int] = []
        var lockedTurns: Set<Int> = []
        var finished: ClientMatchFinished?

        func append(_ event: ClientMatchEvent) {
          events.append(event)
          switch event {
          case .started(let b), .synced(let b):
            latestBoard = b
          case .resolved(let r, let b):
            latestBoard = b
            resolvedTurns.append(r.turnIndex)
          case .moveLocked(let t):
            lockedTurns.insert(t)
          case .finished(let f):
            finished = f
          default:
            break
          }
        }

        func wait(
          _ description: String,
          timeout: Duration = .seconds(30),
          _ predicate: @Sendable (Collector) async -> Bool
        ) async throws {
          let deadline = ContinuousClock.now.advanced(by: timeout)
          while !(await predicate(self)) {
            if ContinuousClock.now >= deadline {
              Issue.record("Timed out waiting for: \(description)")
              throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(50))
          }
        }
      }

      let colA = Collector()
      let colB = Collector()
      let pumpA = Task {
        for await ev in clientA.events { await colA.append(ev) }
      }
      let pumpB = Task {
        for await ev in clientB.events { await colB.append(ev) }
      }
      defer {
        pumpA.cancel()
        pumpB.cancel()
      }

      // Pair both real clients on the real Vapor + Postgres 17 server!
      await clientA.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)
      await clientB.joinQueue(bases: .uniform(.liberal), look: .vultureSenator)

      try await colA.wait("Client A matchFound") { await $0.latestBoard != nil }
      try await colB.wait("Client B matchFound") { await $0.latestBoard != nil }

      // Scenario 1: 5s TCP blackout on Client A -> same-turn recovery on Turn 0!
      try await control("/blackout?seconds=5")
      try await Task.sleep(for: .seconds(6))
      try await colA.wait("Client A live after 5s blackout") { _ in
        await clientA.currentLinkState == .live
      }
      let optA0 = try #require(await colA.latestBoard?.visibleState.myAvailableOptions.first)
      let optB0 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientA.submitMove(turnIndex: 0, ideology: optA0)
      await clientB.submitMove(turnIndex: 0, ideology: optB0)
      try await colA.wait("Turn 0 resolved on A") { await $0.resolvedTurns.contains(0) }
      try await colB.wait("Turn 0 resolved on B") { await $0.resolvedTurns.contains(0) }

      // Scenario 2: 10s mid-turn background/foreground on Client A -> 0 open sockets while bg!
      await clientA.handleAppBackground()
      #expect(await clientA.openSocketCount == 0)
      try await Task.sleep(for: .seconds(10))
      #expect(await clientA.openSocketCount == 0)
      await clientA.handleAppForeground()
      try await colA.wait("Client A live after 10s foreground") { _ in
        await clientA.currentLinkState == .live
      }
      let optA1 = try #require(await colA.latestBoard?.visibleState.myAvailableOptions.first)
      let optB1 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientA.submitMove(turnIndex: 1, ideology: optA1)
      await clientB.submitMove(turnIndex: 1, ideology: optB1)
      try await colA.wait("Turn 1 resolved on A") { await $0.resolvedTurns.contains(1) }
      try await colB.wait("Turn 1 resolved on B") { await $0.resolvedTurns.contains(1) }

      // Scenario 3a: SIGTERM server restart mid-turn preserving Player A's pending pick on Turn 2!
      let optA2 = try #require(await colA.latestBoard?.visibleState.myAvailableOptions.first)
      await clientA.submitMove(turnIndex: 2, ideology: optA2)
      try await colA.wait("Turn 2 locked in Postgres") { await $0.lockedTurns.contains(2) }
      try await control("/restart?signal=TERM")
      try await colA.wait("Client A reconnected after SIGTERM") { _ in
        await clientA.currentLinkState == .live
      }
      try await colB.wait("Client B reconnected after SIGTERM") { _ in
        await clientB.currentLinkState == .live
      }
      let optB2 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientB.submitMove(turnIndex: 2, ideology: optB2)
      try await colA.wait("Turn 2 resolved with preserved pick after SIGTERM") {
        await $0.resolvedTurns.contains(2)
      }
      try await colB.wait("Turn 2 resolved on B") { await $0.resolvedTurns.contains(2) }

      // Scenario 3b: kill -9 server crash mid-turn preserving Player A's pending pick on Turn 3!
      let optA3 = try #require(await colA.latestBoard?.visibleState.myAvailableOptions.first)
      await clientA.submitMove(turnIndex: 3, ideology: optA3)
      try await colA.wait("Turn 3 locked in Postgres") { await $0.lockedTurns.contains(3) }
      try await control("/restart?signal=KILL")
      try await colA.wait("Client A reconnected after SIGKILL") { _ in
        await clientA.currentLinkState == .live
      }
      try await colB.wait("Client B reconnected after SIGKILL") { _ in
        await clientB.currentLinkState == .live
      }
      let optB3 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientB.submitMove(turnIndex: 3, ideology: optB3)
      try await colA.wait("Turn 3 resolved with preserved pick after SIGKILL") {
        await $0.resolvedTurns.contains(3)
      }
      try await colB.wait("Turn 3 resolved on B") { await $0.resolvedTurns.contains(3) }

      // Scenario 4: 20s blackout on Client A -> honest missed-turn resolution on Turn 4!
      try await control("/blackout?seconds=21")
      let optB4 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientB.submitMove(turnIndex: 4, ideology: optB4)
      try await colB.wait("Turn 4 timed out cleanly on B", timeout: .seconds(35)) {
        await $0.resolvedTurns.contains(4)
      }
      try await colA.wait("Client A recovered on Turn 5 after 21s blackout", timeout: .seconds(35))
      {
        let isLive = await clientA.currentLinkState == .live
        let hasTurn4 =
          await $0.latestBoard?.visibleState.history.contains(where: { $0.turnIndex == 4 }) == true
        return isLive && hasTurn4
      }

      // Play Turn 5 cleanly so consecutiveMisses resets to 0 before the 45s blackout forfeit test!
      let optA5 = try #require(await colA.latestBoard?.visibleState.myAvailableOptions.first)
      let optB5Play = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientA.submitMove(turnIndex: 5, ideology: optA5)
      await clientB.submitMove(turnIndex: 5, ideology: optB5Play)
      try await colA.wait("Turn 5 resolved on A") { await $0.resolvedTurns.contains(5) }
      try await colB.wait("Turn 5 resolved on B") { await $0.resolvedTurns.contains(5) }

      // Scenario 5: 45s blackout on Client A -> 2 consecutive misses (Turns 6 & 7) -> forfeitMissedTurns!
      try await control("/blackout?seconds=45")
      let optB6 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientB.submitMove(turnIndex: 6, ideology: optB6)
      try await colB.wait("Turn 6 timed out on B", timeout: .seconds(35)) {
        await $0.resolvedTurns.contains(6)
      }
      let optB7 = try #require(await colB.latestBoard?.visibleState.myAvailableOptions.first)
      await clientB.submitMove(turnIndex: 7, ideology: optB7)
      try await colB.wait("Client B receives forfeitMissedTurns victory", timeout: .seconds(35)) {
        await $0.finished != nil
      }
      let finB = try #require(await colB.finished)
      #expect(finB.outcome == .youWon)
      #expect(finB.reason == .forfeitMissedTurns)

      // Client A recovers after the 45s blackout and fetches the finished forfeit result!
      try await colA.wait("Client A receives forfeitMissedTurns defeat", timeout: .seconds(45)) {
        await $0.finished != nil
      }
      let finA = try #require(await colA.finished)
      #expect(finA.outcome == .opponentWon)
      #expect(finA.reason == .forfeitMissedTurns)

      // Scenario 6: Zero-socket idle Home invariant on BOTH clients!
      try await colA.wait("Client A returns idle") { _ in await clientA.currentLinkState == .idle }
      try await colB.wait("Client B returns idle") { _ in await clientB.currentLinkState == .idle }
      #expect(await clientA.openSocketCount == 0)
      #expect(await clientB.openSocketCount == 0)
    }
  }
#endif
