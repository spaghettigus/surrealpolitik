# GameClient

Online networking, authentication, reconnect state machine, and wire-to-`GameCore` state assembly for Surrealpolitik. Builds in Swift 6 mode on iOS 26+ and macOS 15+ without default MainActor isolation or `@unchecked Sendable`.

## File Map

- `Sources/GameClient/ClientTypes.swift`: Public `Sendable, Equatable` domain types (`ClientAccount`, `ClientLastMatch`, `ClientAuthSession` with redacted descriptions, `ClientQueueProgress`, `ClientTurnDeadline`, `ClientMatchBoard`, `ClientMatchEvent`, `ClientLinkState`, `ClientStopReason`, `ClientHTTPError`) plus internal wire mappers.
- `Sources/GameClient/TurnDeadlineAnchor.swift`: `ClientClock` protocol, `SystemClientClock`, and `TurnDeadlineAnchor` anchoring `opensInMs` and `remainingMs` onto monotonic `ContinuousClock.Instant` values captured at frame arrival.
- `Sources/GameClient/ReconnectStateMachine.swift`: Pure synchronous `ReconnectStateMachine` (`reduce(event:) -> [ReconnectEffect]`) governing close codes `4001-4005`, full-jitter backoff (0.5s doubling to 8s cap), 60s match reconnect budget, background/foreground suspension, and the idle zero-socket invariant.
- `Sources/GameClient/WireStateAssembler.swift`: Lossless reconstruction of `GameCore.PlayerVisibleMatchState` from `WireMatchSetup`, `WireMatchProgress`, and `[WireTurnResult]`, plus incremental `TurnResolved` and `MatchFinished` updates.
- `Sources/GameClient/URLSessionTransports.swift`: Injectable `WebSocketTransport`, `WebSocketConnection`, `HTTPTransport`, and `TokenStoring` protocols alongside `URLSessionWebSocketTransport`, `URLSessionHTTPTransport`, and `InMemoryTokenStore`.
- `Sources/GameClient/AccountHTTPClient.swift`: Authenticated HTTP client for Sign in with Apple challenge/exchange, sign-out, account fetch, username updates, consent management, and account deletion. Wipes stored tokens on `401`.
- `Sources/GameClient/DebugTestSignInClient.swift`: Wholly enclosed in `#if DEBUG`; calls `POST /v1/auth/test-signin-local` for local simulator testing so Release builds contain zero copies of the route literal.
- `Sources/GameClient/GameClient.swift`: Actor owning at most one live WebSocket connection with a single sequential receive loop, arrival-time timestamp capture, client-initiated 10s ping / 5s pong liveness timer, per-connection sequence deduplication and gap-triggered `requestSnapshot`, and unacknowledged pick replay/miss handling.

## Visibility Boundary

Every source file in `Sources/GameClient/` imports `GameWire` using `internal import GameWire`. No `GameWire` DTO or enum appears in any `public` API of `GameClient`, preventing `GameUI` from coupling to wire types. `Tests/GameClientTests/VisibilityBoundaryTests.swift` imports only `GameCore` and `GameClient` to verify this boundary at compile time.

## Transport Close-Code Spike Result

`Tests/GameClientTests/URLSessionCloseCodeSpikeTests.swift` spins up a local loopback RFC-6455 TCP WebSocket server using `Network` and `CryptoKit` (zero external dependencies) and sends explicit Close frames for codes `4001` (`roomMoved`), `4002` (`serverDraining`), `4003` (`sessionReplaced`), `4004` (`unauthorized`), and `4005` (`protocolError`).

Verified empirically against Apple's `URLSessionWebSocketTask`:
- `URLSessionWebSocketDelegate.urlSession(_:webSocketTask:didCloseWith:reason:)` surfaces the exact raw integer code (`4001-4005`) and UTF-8 reason payload for all five codes.
- `task.closeCode.rawValue` and `task.closeReason` also report the exact code and reason once `task.receive()` terminates.
- No extra wire closing message is needed.

## Reconnect and Zero-Socket Invariants

- **Single socket / zero idle sockets:** `GameClient` owns at most one open WebSocket task (`openSocketCount <= 1`), and `openSocketCount == 0` whenever `desired == .none` (after `matchFinished`, `queueLeft(requested: true)`, `leaveQueue()`, `quitMatch()`, `close()`, `4003`, `4004`, `4005`, or reconnect budget exhaustion). Verified across 600 randomized event sequences in `ReconnectStateMachineTests`.
- **Single receive loop:** Each live connection runs one sequential `for await` loop over its `AsyncStream` and never spawns a `Task` per incoming message.
- **Liveness:** Because `URLSessionWebSocketTask` does not surface server pings, `GameClient` sends client pings every 10 seconds with a 5-second pong timeout on the injected `ClientClock`.
