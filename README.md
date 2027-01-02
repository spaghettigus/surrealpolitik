# Surrealpolitik: The Debate

[![ci](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml)

Two 1920s cartoon politicians step up to opposing podiums and argue fifteen absurd questions ("Will you pave Grand Boulevard in springs to cut commute hours?") until one sweeps the poll or knocks the other out mathematically.

Every turn, both candidates secretly pick one of five ideologies on a brass compass dial. Extremes shout down Mainstream, Mainstream outflanks Moderate, and Moderate makes Extremes look unhinged. Betray your voters or your Party Boss and your swing shrinks; vault across the shuttered half of the dial and you eat a `-1%` Flip-Flop tax (plus a thrown tomato).

Before queuing online, a blind 21-question satire quiz computes your stances across seven arenas and unlocks the parties willing to claim you: **Taurine Thicknecks**, **Honest Hairplugs**, **Bleached Brass**, **Eyes Wide Shut**, and four worse coalitions fighting over a quarterly 1,000-vote Electoral College.

It is a native iPhone and iPad app (`Swift 6.4.4`, SwiftUI, Rive, StoreKit 2) backed by a Vapor 4 and PostgreSQL 18 server on Cloud Run. The app and the Linux server judge every turn through the exact same `GameCore` package, with zero `Double` or `Float` types anywhere in the rules.

Dillon Augustus Simmons, Ed.D. My research is on [ORCID](https://orcid.org/0009-0002-3390-6581).

<p align="center">
  <img src="docs/debate-preview.png" width="380" alt="A top-hatted boar with lobster claws debates a bowler-hatted vulture on a 1920s broadsheet stage over a five-slice Horseshoe compass dial">
</p>

Rules math, equilibrium proofs, and server architecture live in [docs/design.md](docs/design.md).

## What broke, and what replaced it

| What went wrong | The fix | Proof |
|---|---|---|
| An earlier rotating 3-slice wheel and modulo `i+1, i+3` circle trapped players when arenas changed, and nobody could read matchups at a glance. | Fixed 5-slice Horseshoe dial (`Extremes > Mainstream > Moderate > Extremes`), 50/50 poll tug-of-war, Conviction Clashes, and legal `-1%` Flip-Flops on shuttered wedges. | `RuleSetV6HorseshoeAndPollTests` (matchups, clamps, knockouts, v6 CFR+ weights) plus `NashBalanceTests` and v5 CFR+ exploitability checks. |
| Keeping live matches only in server memory meant a deploy could split-brain writes or drop a turn mid-flight. | Every write locks `matches` on `(id, room_epoch, status='in_progress') FOR UPDATE`; takeover bumps `room_epoch` and replays turns from Turn 0 against stored checksums. | `DeployHandoffTests` boots a second server beside a busy one on Postgres 18 and hands live matches across without losing a move. |
| `URLSessionWebSocketTask` swallows server pings and drops custom RFC-6455 close codes when `receive()` races the delegate. | Client-sent 10s pings with 5s pong deadlines, delegate-coordinated `4001-4005` and HTTP `401` handling, and `openSocketCount == 0` whenever idle. | `URLSessionCloseCodeSpikeTests` over a real local RFC-6455 socket plus 600 random sequences in `ReconnectStateMachineTests`. |
| Four species `.riv` files rebuilt the Rive player on every swap, skinned limbs tore on big emotes, and left-seat signs read backward. | One `1.44 MiB` `candidate.riv` (6 heads, 13 slots / 100 items, 42 brass split-pin limb segments, 0 skinned meshes) mutated in place, with counter-flipped stage text. | `RiveAvatarAndStoreTests` (`playerCreationCount == 1` across every item, build, and emote) and `0.0000%` Reduce Motion pixel drift. |
| Leaderboard and meta-report scans shared the match pool and could stall 20-second turn clocks. | Dedicated 1-connection `.reports` pool running `REPEATABLE READ, READ ONLY` queries (`statement_timeout = '5s'`) behind single-flight `LeagueCache`. | `LeagueReportTests` and `PreStoreSecurityTests` (pool isolation, 10-player privacy floor, cache invalidation on delete and rollover). |

## How I know it works

Every target compiles in Swift `6.4.4` with warnings treated as errors (`-warnings-as-errors`) and zero `@unchecked Sendable` in `Server/` or `Sources/GameClient/`.

| Suite | Scope | Platform |
|---|---|---|
| `GameCoreTests` (179 tests, 32 suites) | RuleSet v6 Horseshoe and poll math, legacy v3-v5 replay, exact Nash and v5 CFR+ bounds, 21-question quiz, 8 parties, Electoral College, Friend Challenges, Elo ladder, Pass and Object Mastery | macOS and Linux |
| `GameWireTests` (58 tests, 7 suites) | Golden JSON fixtures, forward-compatible `.unknown` decoding, secret redaction, seat-relative secrecy | macOS and Linux |
| `GameClientTests` (96 tests, 12 suites) | Reconnect state machine, 600-sequence zero-socket proof, local loopback RFC-6455 `4001-4005` and `401` spike, HTTP endpoints | macOS (and iOS via app) |
| `Server` `AppTests` (307 tests, 48 suites) | 19 expand-only SQL migrations and constraint violations, room epoch fencing, live two-server deploy handoff, Apple S2S and StoreKit 2 `x5c` JWS crypto, rollover, account deletion | macOS and Linux + Postgres 18 |
| `GameUITests` (183 tests, 17 suites) | Flow models, two-step reveal choreography, live `candidate.riv` zero-rebuild binding, Wardrobe mixer and badges, Pass and StoreKit lifecycle, `AudioController`, WCAG AAA contrast | iOS Simulator |
| `SurrealpolitikUITests` (6 E2E tests) | Quiz, Wardrobe, Party HQ, full debate playtests, and League tabs (5 run across 3 CI shards) | iOS Simulator |

## How to run it

Needs Xcode 27 (`Swift 6.4.4`, pinned in `.swift-version`), an iOS Simulator runtime (minimum target iOS 26.0), and Docker if you want to run PostgreSQL 18 for the server.

### App and Swift packages

```bash
swift test --package-path Packages/GameCore
swift test --package-path Packages/GameWire
swift test --package-path Packages/GameClient
open App/Surrealpolitik.xcodeproj
```

Pick any iPhone or iPad simulator and press Run. Offline Practice, the 21-question quiz, Party HQ, the 13-slot Wardrobe, and the Election Pass browser all work locally with no server.

For a physical device or a custom server URL, add an ignored `App/Config/Local.xcconfig`:

```xcconfig
DEVELOPMENT_TEAM = <YOUR_TEAM_ID>
// Escape // with /$()/ so xcconfig does not treat it as a comment:
SURREALPOLITIK_SERVER_URL = https:/$()/<service-url-host>
```

Run the iOS unit and UI suites from the command line:

```bash
xcodebuild test \
  -project App/Surrealpolitik.xcodeproj \
  -scheme Surrealpolitik \
  -destination "platform=iOS Simulator,name=<Your Simulator Name>" \
  CODE_SIGNING_ALLOWED=NO
```

### Match server (PostgreSQL 18)

Start a local Postgres 18 container on port `5439`:

```bash
docker run -d --name surrealpolitik-pg18 -p 127.0.0.1:5439:5432 \
  -e POSTGRES_USER=surrealpolitik -e POSTGRES_PASSWORD=surrealpolitik_local \
  -e POSTGRES_DB=surrealpolitik_dev postgres:18
docker exec surrealpolitik-pg18 createdb -U surrealpolitik surrealpolitik_test
```

Test, migrate, and serve:

```bash
swift test --package-path Server
swift run --package-path Server Run migrate
swift run --package-path Server Run serve
```

Or test inside the exact Linux toolchain used in production:

```bash
docker exec surrealpolitik-pg18 createdb -U surrealpolitik surrealpolitik_linux_test
docker run --rm --network host -v "$PWD:/work:ro" -w /work/Server \
  -e SURREALPOLITIK_DB_NAME=surrealpolitik_linux_test \
  swift:6.4.4-noble \
  swift test --scratch-path /tmp/linux-build
```

Server tests truncate their database and refuse any `SURREALPOLITIK_DB_NAME` that does not end in `_test`.

## Where things are

Every folder carries a `README.md` with its file map, state rules, and invariants.

| Directory | What it holds |
|---|---|
| [`Packages/GameCore/`](Packages/GameCore/README.md) | Pure Swift 6 rules (`RuleSet` v6 + v3-v5 replay), 119 prompts, 21-question quiz, 8 parties and bosses, Electoral College, Elo, Pass and Object Mastery |
| [`Packages/GameWire/`](Packages/GameWire/README.md) | Versioned WebSocket and HTTP DTOs (`protocolVersion = 3`, `currentConsentVersion = 3`), seat-relative projection, golden fixtures |
| [`Packages/GameClient/`](Packages/GameClient/README.md) | `internal import GameWire` client boundary, auth/league/election/pass HTTP client, arrival-anchored deadlines, single-socket reconnect |
| [`Server/`](Server/README.md) | Vapor 4 + Postgres 18 match engine, `room_epoch` fencing, `MatchRebuilder`, `LISTEN`/`NOTIFY` handoff, StoreKit 2 `x5c` verifier, `.reports` pool |
| [`Packages/GameUI/`](Packages/GameUI/README.md) | `@MainActor` SwiftUI screens, WCAG AAA 1920s Gazette themes, 5-plane stage, Wardrobe, Party HQ, Pass hub, `AudioController`, Rive `AvatarView` |
| [`Assets/RiveSrc/`](Assets/RiveSrc/README.md) | Deterministic Python/RML rig compiler for `candidate.riv` (`1.44 MiB`, 41 artboards, 0 skinned meshes) and live-Metal thumbnail generator |
| [`App/`](App/README.md) | Thin iOS 26+ Xcode app shell (`SurrealpolitikApp`) and end-to-end `SurrealpolitikUITests` |
| [`infra/`](infra/README.md) | Terraform (`~> 1.11` / `google ~> 7.22`) for Cloud Run Gen2, Cloud SQL Postgres 18, Cloud Scheduler rollovers, and Secret Manager containers |
