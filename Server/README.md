# Server

Vapor 4 + Postgres 18 backend for online matches. `ServerRuntime` owns and orders the parts:

- `Connections`: one `ClientConnectionHandler` per socket, reading its messages in one loop.
  `ConnectionTracker` keeps one live socket per user; `WebSocketLimitHandler` enforces size limits.
- `Matchmaking`: `MatchmakerActor` pairs queued players by rating.
- `Rooms`: one `MatchRoomActor` per live match, found through `RoomRegistry`.
- `Store`, `Migrations`, `Auth`: durable matches, the schema, and session-token lookup.
- `League`: Elo ratings, quarterly season rollover, dedicated `.reports` analytics store, single-flight `LeagueCache`, and leaderboard / Hall of Fame / meta report routes.

| Route | Answers |
|---|---|
| `POST /v1/auth/apple/challenge` | Issues a single-use Sign in with Apple nonce (5-minute TTL). Rate-limited per client IP (`429`). |
| `POST /v1/auth/apple` | Verifies the nonce and RS256 Apple identity token, exchanges the authorization code, encrypts the refresh token, and issues a 90-day sliding bearer session. Rate-limited per client IP (`429`). |
| `POST /v1/auth/apple/delete-suspended` | Public, rate-limited per IP. Verifies a fresh Sign in with Apple identity token for a suspended user and atomically scrubs/deletes their account while preserving the hashed subject ban (App Store Guideline 5.1.1(v)). |
| `POST /v1/auth/signout` | Authenticated. Revokes the bearer session and closes any live WebSocket for that user with `4004`. |
| `POST /v1/auth/sessions/revoke-all` | Authenticated. Revokes every active session for the user across all devices and closes live sockets (`4004`). |
| `GET /v1/account` | Authenticated. Returns `AccountProfile` (stage name, cooldown, Elo, consent version, `activeMatchId`, `lastMatch`, `badges`). |
| `PUT /v1/account/username` | Authenticated. Claims or updates the player's stage name (`409` on case-insensitive clash, `429` during 30-day cooldown). |
| `PUT /v1/account/bases` | Authenticated. Persists the player's 7-category political quiz bases server-side (`429` during 24-hour retake cooldown). |
| `PUT /v1/account/consent` | Authenticated. Records acceptance of the current `bases_consent_version`. |
| `DELETE /v1/account/consent` | Authenticated. Withdraws consent, evicts any queued ticket, clears `party_id`, `bases_json`, and finished match bases/party data, and clears active match bases/party data when the match finishes. |
| `DELETE /v1/account` | Authenticated. Evicts any queued ticket, forfeits any active match (`forfeitQuit`), atomically scrubs match seats (including `party_id`/`party_bases`), turn latency and Hall of Fame places, retains anonymized `player_reports` (with subject HMAC for repeat-offender moderation), deletes the user, sessions and badges, closes live sockets (`4004`), and revokes the Apple refresh token via the `apple_revocations` outbox (dead-lettered on exhaustion, never silently dropped; `204`, or `409 activeMatchInProgress` on race). |
| `PUT /v1/account/party` | Authenticated. Validates party qualification and anti-carpetbagger rules (grace switch, frontrunner embargo after Day 7, 14-day filing freeze), folds prior votes into `party_season_anon_rollups`, and activates the new party at 0 votes and 0 GE tenure. |
| `GET /v1/elections/standings` | Authenticated. Returns the 8-party 1,000.0 EV Electoral College race, dynamic `K2`/`K3` slate sizes, Cabinet leaders (gated at 10 active members per party, excluding masked parties from `totalActiveVoters`), and the caller's personal totals and switch eligibility over the dedicated `.reports` pool using a lazy `<= 15s` `pg_try_advisory_xact_lock` snapshot (frozen without recomputation for finalized seasons). |
| `POST /v1/challenges` | Authenticated, rate-limited (`5/min/user`). Issues a stateless 6-character vowel-free friend challenge (`15 min` TTL, zero open WebSockets), lets players pick any known party for that round only without touching seasonal party affiliation, scrubs `challenger_bases` on close, and returns starter weekly efficiency. |
| `GET /v1/challenges/:code` | Authenticated, rate-limited (`30/min/user`). Returns friend challenge status with strong `ETag` (`304 Not Modified` on `If-None-Match`); returns generic `404 challengeNotFound` on bidirectional `player_blocks`. |
| `POST /v1/challenges/:code/accept` | Authenticated, rate-limited (`30/min/user`). Atomically validates draining, blocks, expiry, queue cooldown, cosmetic ownership, active matches, and weekly `friend_pair_weekly_usage` / `friend_user_weekly_usage` in canonical lock order, creates a live `RuleSet.v6Online` custom friend match (Personal Elo only with weekly efficiency caps, `0` Campaign Votes, zero seasonal affiliation mutation), scrubs `challenger_bases`, and returns `matchId` and efficiency tier. |
| `DELETE /v1/challenges/:code` | Authenticated (challenger-only). Cancels an open friend challenge (`204`). |
| `GET /v1/leaderboard` | Authenticated. Returns current season top-100 ranked players and the caller's standing (cached 60 s via `LeagueCache` over the dedicated `.reports` pool; requires at least 3 public human matches plus up to 2 rated friend matches for 5-game qualification). |
| `GET /v1/hall-of-fame` | Authenticated. Returns the latest finalized (or currently closing) season's Hall of Fame and available seasons (cached 60 s). |
| `GET /v1/seasons/:seasonId/hall-of-fame` | Authenticated. Returns the requested `YYYY-QN` season's Hall of Fame (`400 invalidSeasonId`, `404 seasonNotFound`; cached 1 h when final, 60 s while closing). |
| `GET /v1/reports/meta` | Authenticated. Returns whole-count matchup matrix, base loyalty, pick speed, and popular parts reports for the current or `?season=YYYY-QN` season once at least 10 distinct players have finished human matches (excludes computer matches and auto-picked turns; `400 invalidSeasonId`; cached 1 h for available explicit seasons, 60 s otherwise). |
| `GET /v1/stats/me` | Authenticated. Returns the caller's `WireYourStatsResponse` (report card, detailed tendencies, rating history, computer season net gain & cap, and latest stage look). |
| `GET /v1/players/:userId/profile` | Authenticated. Returns `WirePlayerProfileResponse` (Elo, avatar & stage look, badges, scouting report card with tendencies gated at 10 completed human matches, and block status; `404 playerNotFound`). |
| `POST /v1/moderation/report` | Authenticated. Records a player moderation report (`400 cannotReportSelf`, `404 playerNotFound`, `409 reportAlreadySubmitted`). |
| `POST /v1/moderation/blocks` | Authenticated. Blocks a player idempotently (`204`, `400 cannotReportSelf`, `404 playerNotFound`). Blocked users are never paired and cannot start rematches. |
| `DELETE /v1/moderation/blocks/:userId` | Authenticated. Removes a player block (`204`). |
| `GET /v1/moderation/blocks` | Authenticated. Returns `BlockedPlayersResponse` (`blockedUserIds` and `blockedPlayers`). |
| `POST /v1/apple/notifications` | Public, rate-limited. Verifies Apple's signed RS256 Server-to-Server notification JWT against cached JWKS (`401` on invalid signature/aud/iss). Revokes all sessions and closes sockets (`4004`) on `consent-revoked`; forfeits, scrubs, and deletes the account without enqueuing `/auth/revoke` on `account-deleted`; returns `200` idempotently for unknown subjects or event types. |
| `GET /v1/passes` | Authenticated. Returns active Election Pass season, selected non-expiring active pass, `purchasesEnabled` flag, owned pass entitlements (claimed Free/Paid stage ledgers, Vault Special offer windows, daily Morning Edition bonus state), and `itemMastery` debate counts. |
| `PUT /v1/passes/active` | Authenticated. Switches which owned non-expiring Content Pass receives post-match points (`403 passNotOwned` on unowned historical pass, `400 invalidPassSeason` on unknown season). |
| `POST /v1/passes/:seasonId/claim` | Authenticated. Idempotently stamps an eligible Free or Paid stage (or `claimAll: true`) into `pass_claimed_rewards` (`403 passNotOwned`, `409 passClaimNotEligible`, `400 invalidPassSeason`). |
| `POST /v1/purchases/verify` | Authenticated, `64kb` body cap. Verifies a StoreKit 2 `x5c` ES256 JWS against pinned Apple Root CAs + Apple leaf/WWDR OID policy (`403 purchasesDisabled` while kill switch is off, `409 passNotOwned` / `purchaseBoundToAnotherAccount` / `purchaseRevoked`, `503` if verifier unconfigured). |
| `POST /v1/apple/appstore-notifications` | Public, dedicated proxy-aware rate limiter, `64kb` body cap. Verifies App Store Server Notifications V2 `x5c` JWS (`REFUND`, `REVOKE`, `REFUND_REVERSED`), enforces monotonic `signed_at`, persists unknown pre-verify revocations, and recomputes `user_passes` while preserving `earned_points` (`401` on bad signature, `503` on store/config error so Apple retries). |
| `POST /v1/auth/test-signin-local` | Debug builds only (`#if DEBUG`), non-production, and only when `SURREALPOLITIK_TEST_SIGNIN=1`. Issues a local test session. |
| `WS /v1/ws` | Upgrades a request with a valid `Authorization: Bearer` token. `401` without one, `503` while draining or when too many tokens are being looked up at once. Re-verifies session activity before sending `hello`. |
| `GET /.well-known/apple-app-site-association` | Zero-DB Universal Links manifest (`application/json`) binding `/c/*` to `com.surrealdente.surrealpolitik`. |
| `GET /c/:code` | Zero-DB 1920s Broadsheet HTML invite fallback page for Friend Challenge Universal Links (never leaks DB state). |
| `GET /healthz/live` | The process is up (`200 OK`; stays `200` during drain so Cloud Run never restarts an empty old revision into reclaiming a newer `deploy_generation`). |
| `GET /healthz/ready` | Postgres answers and the server is not draining (`503` while draining so traffic routes away and Cloud Run scales down cleanly). |
| `GET /healthz/startup` | Postgres answers, required schema (`M20` + `M21`) is applied, and the takeover listener is subscribed. Use it as the startup probe only. |

Messages are defined in `Packages/GameWire`; turns are judged by `Packages/GameCore`.

Sessions are stored as 32-byte SHA-256 digests in `user_sessions` and remain valid while
`revoked_at IS NULL AND expires_at > now()` and within the 180-day absolute cap (max 5 active sessions
per user; suspended Apple subjects are refused with `403 accountSuspended`). Sessions slide forward to
90 days when fewer than 89 days remain, clamped to the 180-day absolute cap.

## Running

The repository README shows how to start Postgres 18. From this directory:

    swift run Run migrate
    swift run Run serve
    swift run Run season-rollover
    swift run Run moderation --action list-reports
    swift test

Run `migrate` before `serve`: a serving boot needs the newest schema and fails without it. `serve`
listens on `--port` if given, else on `PORT` (1 to 65535, which Cloud Run sets), else on 8080.

| Variable | Default outside production |
|---|---|
| `PORT` | unset, so `8080` |
| `SURREALPOLITIK_DB_HOST` | `127.0.0.1` |
| `SURREALPOLITIK_DB_PORT` | `5439` |
| `SURREALPOLITIK_DB_USER` | `surrealpolitik` |
| `SURREALPOLITIK_DB_PASSWORD` | `surrealpolitik_local` |
| `SURREALPOLITIK_DB_NAME` | `surrealpolitik_dev`, or `surrealpolitik_test` under `swift test` |
| `SURREALPOLITIK_DB_TLS` | `disable` (`prefer` and `require` also work) |
| `SURREALPOLITIK_DB_SOCKET_PATH` | unset; when set, it replaces host, port and TLS |
| `SURREALPOLITIK_DB_POOL_SIZE` | `4` connections per event loop (1 to 64), in production too |
| `SURREALPOLITIK_DB_POOL_TIMEOUT_SECONDS` | `5` seconds to wait for a free one (1 to 60), in production too |
| `SURREALPOLITIK_APPLE_TEAM_ID` | `DEVTEAM000` (required outside development and testing) |
| `SURREALPOLITIK_APPLE_KEY_ID` | `DEVKEY0000` (required outside development and testing) |
| `SURREALPOLITIK_APPLE_PRIVATE_KEY` | ephemeral ES256 key (required PEM outside development and testing) |
| `SURREALPOLITIK_APPLE_BUNDLE_ID` | `com.surrealdente.surrealpolitik` (ignored outside development and testing) |
| `SURREALPOLITIK_APPLE_JWKS_URL` | `https://appleid.apple.com/auth/keys` (ignored outside development and testing) |
| `SURREALPOLITIK_APPLE_TOKEN_URL` | `https://appleid.apple.com/auth/token` (ignored outside development and testing) |
| `SURREALPOLITIK_APPLE_REVOKE_URL` | `https://appleid.apple.com/auth/revoke` (ignored outside development and testing) |
| `SURREALPOLITIK_APPLE_TOKEN_KEY` | deterministic dev key (required 32-byte base64 key outside development and testing) |
| `SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION` | `1` (active AES-256-GCM key version) |
| `SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS` | unset; comma-separated `version:base64` historical decryption keys for rotation |
| `SURREALPOLITIK_TEST_SIGNIN` | unset; set to `1` in Debug non-production builds to enable `/v1/auth/test-signin-local` |
| `SURREALPOLITIK_PURCHASES_ENABLED` | `false`; launch kill switch gating `POST /v1/purchases/verify` (leave `false` until Election Day 1; refund webhooks remain active whenever Apple Root CAs are configured) |
| `SURREALPOLITIK_APPLE_ROOT_CA_PEMS` | unset (fail-closed `UnconfiguredAppStoreJWSVerifier`; required concatenated PEM root cert(s), normally Apple Root CA G3, whenever `SURREALPOLITIK_PURCHASES_ENABLED=true` in `--env production`) |
| `SURREALPOLITIK_ALLOW_SANDBOX_IAP` | `true` (required during Apple App Review since Review tests production binaries against Sandbox; set `false` post-review to reject Sandbox receipts; production logs a warning whenever a Sandbox receipt is accepted) |
| `SURREALPOLITIK_SHARE_BASE_URL` | `https://api.surrealpolitik.surrealdente.com` (base HTTPS URL used for Friend Challenge Universal Links `/c/<code>`) |
| `SURREALPOLITIK_TRUSTED_PROXY_HOPS` | `1` (direct Cloud Run; set `2` behind External ALB + Cloud Run) |
| `SURREALPOLITIK_TRUST_LB_CLIENT_IP_HEADER` | `false` (set `1` behind External ALB injecting `X-Surreal-Client-IP`) |
| `SURREALPOLITIK_MODERATION_PEPPER` | required 32-byte base64 HMAC pepper in `--env production` (`user_suspensions` survive key rotation); dev/test defaults to HKDF-SHA256 from lowest-versioned Apple token key |

`--env production` has no defaults for credentials or host, accepts TCP only with TLS `require`,
and fails closed if Apple credentials or the token encryption key are missing when serving.
Running `migrate` (`startsBackgroundWork: false`) does not require Apple runtime secrets.
The server logs its event-loop count and pool size when it starts.

Tests drop and truncate tables, so they refuse a database whose name does not end in `_test`. Two
runs on one database disturb each other; give each its own `SURREALPOLITIK_DB_NAME`. The first test
that needs Postgres rebuilds the schema, so an edited migration is always the one under test.

## Testing

Timers run on `TestClock`: advance the clock, never sleep. Most engine suites use
`InMemoryMatchStore`. `ServerLimitTests` drives the real HTTP server with a bare TCP client that
ignores close frames and stops reading. `Gate5Tests` runs the assembled server on Postgres: scripted matches compared
with a local `MatchReducer` run, restart and handoff between two servers, and what the opponent can
see before a turn is revealed. `DeployHandoffTests` boots a second server beside a busy one and
checks that the first hands everything over.

## How a match stays correct

- A room reduces and assigns its state before anything suspends. One outbox then commits each write
  before sending the messages that depend on it.
- One server owns a match at a time, by `room_epoch`. A refused or repeatedly failing write closes
  the room and its sockets with `4001`; reconnecting takes the match over and rebuilds it. A write
  that never reached Postgres is tried again after 100 ms and 400 ms.
- A match that cannot be rebuilt is voided: it ends without a result and both players are free. A
  match with a newer `rules_version` is left alone for the server that wrote it, so raise
  `RuleSet.currentVersion` whenever the shape of stored rules or schedules changes.
- A match message must carry the `matchId` it is about. Without it, or with another match's, the
  answer is `notInMatch`.
- `NOTIFY` only makes a superseded room stop sooner. The epoch fence is what keeps it from writing.
- The shown timer leaves out the grace period. While a turn has yet to open, `opensInMs` counts down
  and `remainingMs` stays at the full limit.
- A drain closes idle sockets (`4002`), then empties the queue (`4002`) and commits and closes
  rooms (`4001`) side by side. It starts once, on a newer deploy or on shutdown. Shutdown waits for
  it for 7 seconds, before Vapor stops the database pool; whatever is still waiting on Postgres then
  has its sockets closed anyway.

## Deploys

Cloud Run keeps an old revision's sockets open while the new one starts, so the server hands over
by itself:

- Each serving boot takes the next number from the `server_deploy_generation` sequence and sends
  `deploy|<generation>` on the room channel. `migrate`, `season-rollover`, `routes` and `--help`
  take none.
- A server that hears a higher number than its own drains: `/healthz/ready` and `/v1/ws` answer
  `503`, and clients reconnect to the new server, which takes their matches over.
- A notice sent while `LISTEN` was down is lost, so each new subscription reads the sequence.

Do not ship the first revision with the season pairing gate across a quarter boundary: a revision
without the gate would still start matches in a season waiting to be reset.

A drained server never serves again, which has two consequences:

- Run at most one instance. A second one, from autoscaling or a tagged revision without traffic,
  drains the first.
- The number is taken at boot, before the new server has passed its startup probe. If that revision
  then fails, redeploy or restart the old one.

## Seasons

A season is a UTC calendar quarter, and a match counts in the one it started in. Closing one
(`runSeasonRollover`) is a single transaction: it ranks up to 100 players with at least 5 rated
matches into the Hall of Fame, badges the top ten, halves every rating's distance from 1200 and
stamps `reset_completed_at`. It waits for the season's last match, and running it again changes
nothing.

Until it has run, no match starts. The queue keeps its players, sends
`hold: seasonRollingOver` and tries again every 5 seconds.

Three things run it:

- `Run season-rollover --env production`, a scheduled Cloud Run Job on the same image. It needs the
  database settings only, claims no deploy generation, plays out abandoned matches itself, and
  exits non-zero if matches are still running after 18 minutes, so give the task 20.
- A refused pairing on the serving instance.
- Every serving boot, in case the schedule was missed.

A Hall of Fame row has no stored name. Rollover snapshots each placed candidate's `look`,
5-slot `stage_look` (`M15AddHallOfFameStageLook`), and `party_id` (`M18AddPoliticalParties`), and
crowns the season's `winning_party_id` plus its `#1 President` and `#2 Vice President` (`M19AddPartyElectionsAndFriendChallenges`)
so League showcases display their debate stage, party crest, and Cabinet office. Deleting an account
folds active party totals into `party_season_anon_rollups` (0 bps Tier 1 drift), anonymizes
`party_vote_events`, empties its Hall of Fame row's player, rating, `look`, `stage_look`, `party_id`,
`cabinet_role`, and `cabinet_score`, and keeps the rank. The foreign key has no `ON DELETE`, so a
deletion that forgets this fails.

## Lock order

Every transaction that locks rows in more than one of these takes them in this order, so writers
cannot deadlock:

`seasons` -> `matches` -> `match_turns` (by match and turn) -> `users` (by id) ->
`season_party_affiliations` / `player_season_party_totals` (by `user_id ASC`) ->
`player_report_cards` -> `player_rating_history` -> `purchase_transactions` ->
`user_passes` -> `user_active_pass` -> `seasonal_hall_of_fame` -> `friend_challenges` / `friend_pair_weekly_usage`

## Sockets

- One live socket per user. A new one closes the last with `4003`.
- A message over 16 KiB, or in more than 64 fragments, closes the socket with `4005`.
- A client that stops reading is dropped once 256 KiB is waiting for it.
- A client that does not answer a close frame within 2 seconds is cut off.
- A socket is closed with `4001` after 55 minutes, ahead of Cloud Run's 3600-second request timeout,
  so the client reconnects at once.

The numbers are in `ConnectionConfig`.

## Docker and Cloud Build

`Dockerfile` builds from the repository root, so that `GameCore` and `GameWire` are in the context:

    docker build -f Server/Dockerfile .

The build stage compiles a Release `Run` with a static Swift standard library and fails if the debug
sign-in route is in the binary. The runtime stage is `ubuntu:noble`, runs as the unprivileged
`surrealpolitik` user and serves in production on port 8080. Its `CMD` passes `--port`, so `PORT`
has no effect in the image: keep the Cloud Run container port at 8080. Migrate with the same image
and the arguments `migrate --env production --yes`.

`cloudbuild.yaml` builds, smoke-tests and pushes the image. It takes `_IMAGE`, `_CACHE` and, for a
build submitted by hand, `COMMIT_SHA`:

    gcloud builds submit . --config Server/cloudbuild.yaml \
      --substitutions=_IMAGE=<image>,_CACHE=<cache-image>,COMMIT_SHA=$(git rev-parse HEAD)

## Using the store

- Reduce through `MatchReducer` first, then write. Postgres keeps the rows; it never judges a turn.
- Build the room's `MatchState` from the profiles in `CreatedMatchRecord`, not from the ones sent to
  `createMatch`: only the scheduled categories are stored, and `MatchRebuilder` replays from those.
- `PostgresMatchStore` takes a closure, `{ app.db(.psql) }`, so operations spread across event loops (split across `PostgresMatchStore.swift`, `PostgresMatchStore+Elections.swift`, and `PostgresMatchStore+Pass.swift`).
- `PostgresLeagueReportStore` runs exclusively on `{ app.db(.reports) }` (1 connection per event loop) inside a `REPEATABLE READ, READ ONLY` transaction with `statement_timeout = '5s'` and `max_parallel_workers_per_gather = 0`, fronted by `LeagueCache` (60 s TTL for leaderboard, latest/closing Hall of Fame, and latest/unavailable meta reports; 3,600 s TTL for finalized explicit-season Hall of Fame and available explicit-season meta reports; invalidated on account deletion, username change, consent withdrawal, and season rollover).
- `InMemoryMatchStore` lives in `Tests/AppTests/Support/` (excluded from the production server binary) and is the fake for actor tests. `StoreTests` runs each contract against both.
