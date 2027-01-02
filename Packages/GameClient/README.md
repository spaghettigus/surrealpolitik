# GameClient

Online networking, authentication, reconnect state machine, and wire-to-`GameCore` state assembly for Surrealpolitik. Builds in Swift 6 mode on iOS 26+ and macOS 15+ without default MainActor isolation and with zero `@unchecked Sendable` in `Sources/GameClient/`.

## File Map

- `Sources/GameClient/ClientTypes.swift`: Public `Sendable, Equatable` domain types (`ClientAccount`, `ClientLastMatch`, `ClientAuthSession` with redacted descriptions, `ClientQueueProgress`, `ClientTurnDeadline`, `ClientMatchBoard`, `ClientMatchEvent`, `ClientLinkState`, `ClientStopReason`, `ClientHTTPError`) plus internal wire mappers.
- `Sources/GameClient/LeagueClientTypes.swift`: Public `Sendable, Equatable` league and analytics types (`ClientBadgeTier`, `ClientSeasonBadge`, `ClientSeasonStandingEntry`, `ClientYourStanding`, `ClientLeaderboard`, `ClientHallOfFameStatus`, `ClientHallOfFameEntry`, `ClientHallOfFame`, `ClientMatchupMatrixCell`, `ClientBaseLoyaltyBucket`, `ClientPickSpeedBucket`, `ClientPopularPartCount`, `ClientMetaReports`) plus internal wire mappers.
- `Sources/GameClient/ElectionAndFriendClientTypes.swift`: Public `Sendable, Equatable` Party election and friend challenge types with internal wire mappers, `ClientFriendChallengePollResult`, and the named election error codes. Those codes are static values over `ClientHTTPErrorCode.unknown`, so screens that switch over every case show the server's message until they handle them.
- `Sources/GameClient/StatsClientTypes.swift`: Public `Sendable, Equatable` computer-offer, rematch-series, player stats, player profile, and moderation types (`ClientComputerStakeOption`, `ClientComputerOffer`, `ClientRematchStage`, `ClientRematchUnavailableReason`, `ClientRematchSeries`, `ClientRematchOffer`, `ClientRatingHistoryPoint`, `ClientYourStats`, `ClientPlayerProfile`, `ClientReportReason`) plus internal wire mappers.
- `Sources/GameClient/TurnDeadlineAnchor.swift`: `ClientClock` protocol, `SystemClientClock`, and `TurnDeadlineAnchor` anchoring `opensInMs` and `remainingMs` onto monotonic `ContinuousClock.Instant` values captured at frame arrival.
- `Sources/GameClient/ReconnectStateMachine.swift`: Pure synchronous `ReconnectStateMachine` (`reduce(event:) -> [ReconnectEffect]`) governing close codes `4001-4005`, full-jitter backoff (0.5s doubling to 8s cap), 60s match reconnect budget, background/foreground suspension, and the idle zero-socket invariant.
- `Sources/GameClient/WireStateAssembler.swift`: Lossless reconstruction of `GameCore.PlayerVisibleMatchState` from `WireMatchSetup`, `WireMatchProgress`, and `[WireTurnResult]`, plus incremental `TurnResolved` and `MatchFinished` updates.
- `Sources/GameClient/URLSessionTransports.swift`: Injectable `WebSocketTransport`, `WebSocketConnection`, `HTTPTransport`, and `TokenStoring` protocols alongside `URLSessionWebSocketTransport`, `URLSessionHTTPTransport`, and `InMemoryTokenStore`.
- `Sources/GameClient/AccountHTTPClient.swift`: Authenticated HTTP client for Sign in with Apple challenge/exchange, sign-out, account fetch, username updates, consent management, account deletion (including `deleteSuspendedAccount`), Content Pass & StoreKit verification (`fetchPassStatus`, `setActivePass`, `claimPassRewards`, `verifyPurchase`), league queries (`fetchLeaderboard`, `fetchHallOfFame`, `fetchMetaReports`), player stats/profiles (`fetchYourStats`, `fetchPlayerProfile`), UGC moderation (`reportPlayer`, `blockPlayer`, `unblockPlayer`, `fetchBlockedPlayers`), Party elections (`fetchElectionStandings`, `switchParty`), and friend challenges (`createFriendChallenge`, `fetchFriendChallengeStatus`, `acceptFriendChallenge`, `cancelFriendChallenge`). Wipes stored tokens on `401`.
- `Sources/GameClient/ServerEndpointConfiguration.swift`: Resolves the active HTTP and derived WebSocket (`/v1/ws`) server endpoints from launch overrides, `Info.plist` (`SURREALPOLITIK_SERVER_URL` via `xcconfig`), or the production default, refusing cleartext `http://` in Release builds.
- `Sources/GameClient/DebugTestSignInClient.swift`: Wholly enclosed in `#if DEBUG`; calls `POST /v1/auth/test-signin-local` for local simulator testing so Release builds contain zero copies of the route literal.
- `Sources/GameClient/GameClient.swift`: Actor owning at most one live WebSocket connection with a single sequential receive loop, arrival-time timestamp capture, client-initiated 10s ping / 5s pong liveness timer, per-connection sequence deduplication and gap-triggered `requestSnapshot`, and unacknowledged pick replay/miss handling.

## State

- `ReconnectStateMachine` is a pure synchronous value-type reducer owning connection lifecycle state (`idle`, `connecting`, `live`, `waiting`, `suspended`, `stopped`), desired mode (`none`, `queue`, `match`, `rematchWindow`), retry/4001 counters, and the 60-second match reconnect budget.
- `GameClient` is an `actor` that owns the single live `WebSocketConnection` (if any), `connectionID` generation counter, `WireStateAssembler`, pending pick state, and all child tasks (`receiveLoopTask`, `livenessTask`, `reconnectTimerTask`, `budgetTimerTask`, `accountFetchTask`).
- Retry and `4001` counters reset only on `.sessionConfirmed` (after receiving a real post-handshake server progress frame: `queueStatus`, `matchFound`, or `matchSnapshot`), never on TCP connect or bare `hello`.
- `GameClient.deinit` cancels every actor-owned task, closes any active transport, and finishes the `events` stream.

## Data

- `fetchFriendChallengeStatus` caches nothing: the caller keeps the `etag` and last snapshot, passes the tag as `ifNoneMatch`, and gets `.notModified` for a `304`.
- A match result recovered from `GET /v1/account` after a dropped socket has no `electionResult`, because `LastMatchSummary` does not carry one.
- Bearer session tokens are persisted behind the throwing `TokenStoring` protocol (with `InMemoryTokenStore` for tests). Storage errors surface explicitly as `ClientHTTPError.tokenStorageFailed` / `ClientStopReason.tokenStorageFailed` without wiping stored credentials.
- `ClientAuthSession` redacts `sessionToken` across `CustomStringConvertible`, `CustomDebugStringConvertible`, and `CustomReflectable` (`Mirror` / `dump`).
- `AccountHTTPClient` wipes the stored token on HTTP `401` only for authenticated requests whose token still matches the currently stored token, and clears the local token on `signOut()` even if the network request fails.
- `WireStateAssembler` projects wire frames into `GameCore.PlayerVisibleMatchState` without fabricating `.completed` or `.draw` for unknown wire values.

## Visibility Boundary

Every source file in `Sources/GameClient/` imports `GameWire` using `internal import GameWire`. No `GameWire` DTO or enum appears in any `public` API of `GameClient`, preventing `GameUI` from coupling to wire types. `Tests/GameClientTests/VisibilityBoundaryTests.swift` imports only `GameCore` and `GameClient` to verify this boundary at compile time.

## Transport Close-Code Spike Result

`Tests/GameClientTests/URLSessionCloseCodeSpikeTests.swift` spins up a local loopback RFC-6455 TCP WebSocket server using `Network` and `CryptoKit` (zero external dependencies) and tests both raw `URLSessionWebSocketTask` and the production `URLSessionWebSocketTransport` directly against close frames `4001` (`roomMoved`), `4002` (`serverDraining`), `4003` (`sessionReplaced`), `4004` (`unauthorized`), `4005` (`protocolError`), and HTTP `401` upgrade rejection.

Verified empirically:
- `URLSessionWebSocketTransport` coordinates `task.receive()` error handling with `URLSessionWebSocketDelegate` (`didCloseWith` / `didCompleteWithError`) so custom codes `4001-4005` and HTTP `401` upgrade rejections (mapped to `4004` `.unauthorized`) surface reliably.
- `URLSessionWebSocketConnection.sendPing()` uses a lock-guarded single-resume continuation with `withTaskCancellationHandler`, so a dead socket never hangs the pong timeout.

## Reconnect and Zero-Socket Invariants

- **Single socket / zero idle sockets:** `GameClient` owns at most one open WebSocket task (`openSocketCount <= 1`), advances its generation counter before every `await` in `openSocket()`, ignores stale drops while `.suspended`, and maintains `openSocketCount == 0` whenever `desired == .none` (after `matchFinished`, `queueLeft(requested: true)`, `leaveQueue()`, `quitMatch()`, `close()`, `4003`, `4004`, `4005`, `tokenStorageFailed`, or 60s reconnect budget exhaustion). Verified across 600 randomized event sequences in `ReconnectStateMachineTests`.
- **Single receive loop:** Each live connection runs one sequential `for await` loop over its `AsyncStream` and never spawns a `Task` per incoming message.
- **Liveness:** Because `URLSessionWebSocketTask` does not surface server pings, `GameClient` sends client pings every 10 seconds with a 5-second pong timeout on the injected `ClientClock`, closing the dead socket directly if the timeout fires.
