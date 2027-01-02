# Surrealpolitik: The Debate

[![ci](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml)

A native Swift 6 iPhone and iPad political debate game set in a 1920s hand-inked broadsheet theater. Two candidates step up to opposing podiums across 5 drawn political arenas (15 turns). Each turn both sides pick one of five ideologies in secret, their picks resolve through a three-tier Horseshoe rule, and the live poll shifts from 50% / 50% until one side sweeps 100%, clinches a mathematical knockout, or leads after Turn 15.

The app plays offline against four computer strategies and online against other players with Sign in with Apple, stage names, consent controls, in-app account deletion, live WebSocket matchmaking, automatic reconnect, quarterly Elo seasons, an 8-party 1,000-EV Electoral College race, 6-character Friend Challenges with Universal Links, a 20-stage non-expiring Election Pass verified with StoreKit 2 `x5c` JWS chains, and anonymous Meta Reports.

The rules, wire protocol, and Vapor 4 server all run on the same pure Swift 6 `GameCore` package across macOS and Linux.

Dillon Augustus Simmons, Ed.D. My research is on [ORCID](https://orcid.org/0009-0002-3390-6581).

![Surrealpolitik: The Debate live match screen on iPhone](docs/debate-preview.png)

## Where to start

1. [The game rules, CFR+ balance proofs, and architecture](docs/design.md): why the three-tier Horseshoe replaced the earlier circular rule, how the 50/50 poll and Flip-Flop tax work, and how the server keeps matches honest.
2. [`Packages/GameCore/`](Packages/GameCore/README.md): the pure synchronous Swift 6 engine (zero imports, zero `Double` or `Float` types, builds identically on macOS and Linux).
3. [`Packages/GameWire/`](Packages/GameWire/README.md) and [`Packages/GameClient/`](Packages/GameClient/README.md): versioned HTTP/WebSocket payloads, seat-relative projection that makes leaking an opponent's pending pick unrepresentable, and the single-socket reconnect state machine.
4. [`Server/`](Server/README.md): Vapor 4 and PostgreSQL 18 match, auth, Elo, party election, StoreKit verification, and isolated analytics server.
5. [`Packages/GameUI/`](Packages/GameUI/README.md) and [`Assets/RiveSrc/`](Assets/RiveSrc/README.md): SwiftUI theater stage, 1920s Front-Page Gazette chrome, mastered soundtrack and key-matched bell engine, and the single unified `1.44 MiB` Rive puppet rig (`candidate.riv`).
6. [`infra/`](infra/README.md): Terraform for Google Cloud Run Gen2, Cloud SQL PostgreSQL 18, Cloud Scheduler quarterly rollovers, and Secret Manager containers with zero secret values in state.

## What changed after testing

Building a turn-based multiplayer game with live WebSockets, animated rigs, and real rankings exposed assumptions that broke under test. Each change is pinned by a regression test.

| What broke or fell short | What changed | How the tests pin it |
|---|---|---|
| A rotating 3-choice pinwheel and modulo `i+1, i+3` circle left players feeling trapped when the active arena shifted and made matchups hard to read at a glance. | RuleSet v6 switched to a fixed 5-slice Horseshoe compass (`Extremes > Mainstream > Moderate > Extremes`), a 50%/50% poll tug-of-war, Conviction Clashes, `+1%` Authentic Mirror, and legal `-1%` Flip-Flops on shuttered slices. | `GameCoreTests` verifies every Horseshoe matchup, knockout bound, and pure-integer CFR+ equilibrium exploitability (`<= 250` milli-half-points across all 125 symmetry classes). |
| Holding live match state only in server memory meant a Cloud Run deploy or second instance could split-brain writes or drop active turns. | Every match write opens a Postgres transaction with `SELECT 1 FROM matches WHERE id=$1 AND room_epoch=$2 AND status='in_progress' FOR UPDATE`, and `MatchRebuilder` replays persisted turns from Turn 0 treating stored totals as checksums. | `DeployHandoffTests` boots a second server beside a busy one over Postgres 18 and proves active matches drain, hand over, increment `room_epoch`, and finish with exact state parity. |
| `URLSessionWebSocketTask` hides server pings and mishandles custom RFC-6455 close codes unless delegate callbacks and receive errors are coordinated. | `GameClient` runs client-initiated 10s pings with 5s pong timeouts, enforces `openSocketCount == 0` whenever idle, and coordinates delegate close events across `4001` through `4005` and HTTP `401`. | `URLSessionCloseCodeSpikeTests` opens a real local loopback RFC-6455 server (`Network` + `CryptoKit`), and `ReconnectStateMachineTests` checks the zero-socket invariant across 600 randomized event sequences. |
| Four separate species `.riv` files rebuilt the Rive player on every swap, and bone-skinned limbs clipped on extreme emotes while back-seat text mirrored backward. | Consolidated everything into one `1.44 MiB` `candidate.riv` (41 mounted artboards, 13 wearable slots / 100 items, 19 emotes, `lanky`/`classic`/`stout` builds, 42 rigid brass split-pin limb segments, 0 skinned meshes) with `V10RansomUnmirrorLayer` counter-flipping. | `RiveAvatarAndStoreTests` binds every catalog item, pose, emote, and build with `playerCreationCount == 1`, and automated Metal CLI checks verify 0px state-machine round-trips, `0.0000%` Reduce Motion drift, and artboard headroom. |
| Running analytics queries on the transactional connection pool risked stalling live turn timers under load. | Isolated standings, Hall of Fame, and Meta Reports onto a dedicated 1-connection `.reports` pool inside `REPEATABLE READ, READ ONLY` transactions with `statement_timeout = '5s'` behind single-flight `LeagueCache`. | `LeagueReportTests` and `PreStoreSecurityTests` exercise pool isolation, 10-player privacy gates, and cache invalidation on deletion, username change, consent withdrawal, and rollover. |

## How I know it works

Every package and the iOS app run under Swift `6.4.4` with warnings treated as errors (`-warnings-as-errors`) and zero `@unchecked Sendable` in `Server/`.

| Suite | Scope | Platform |
|---|---|---|
| `GameCoreTests` (179 tests, 32 suites) | RuleSet v6 Horseshoe & poll math, legacy v3-v5 replay, CFR+ & exact Nash balance, 21-question quiz, 8 parties, Party Elections, Friend Challenges, Elo ladder, Pass & Object Mastery | macOS and Linux |
| `GameWireTests` (58 tests, 7 suites) | Exact JSON golden fixtures, forward-compatible `.unknown` decoding, secret redaction, seat-relative secrecy guarantees | macOS and Linux |
| `GameClientTests` (96 tests, 12 suites) | Reconnect state machine, 600-sequence zero-socket proof, real loopback WebSocket `4001-4005` & `401` spike, HTTP auth/league/election/pass endpoints | macOS (and iOS via app) |
| `Server` `AppTests` (307 tests, 48 suites) | 19 expand-only SQL migrations + constraint violation tests, room epoch fencing, live two-server deploy handoff, Apple S2S & StoreKit 2 `x5c` JWS crypto, quarterly rollover, account deletion | macOS and Linux + Postgres 18 |
| `GameUITests` (183 tests, 17 suites) | Flow models, two-step reveal choreography, live `candidate.riv` zero-rebuild binding, Wardrobe mixer/badges, Pass & StoreKit lifecycle, AudioController & WCAG AAA contrast | iOS Simulator |
| `SurrealpolitikUITests` (6 E2E tests) | Full quiz completion, Wardrobe species/accessories/poses, debate playtests, and League tabs | iOS Simulator (3 CI shards) |

## How to run it

Requirements: Xcode 27 (Swift `6.4.4`, pinned in `.swift-version`), an iOS Simulator runtime (minimum deployment target iOS 26.0), and Docker for PostgreSQL 18 if running the server locally.

### Packages and iOS app

Run the rules, wire format, and networking tests:

```bash
swift test --package-path Packages/GameCore
swift test --package-path Packages/GameWire
swift test --package-path Packages/GameClient
```

Open and run the iOS app in Xcode:

```bash
open App/Surrealpolitik.xcodeproj
```

Pick any iPhone or iPad simulator and press Run. Offline Practice, the 21-question Alignment Quiz, Party HQ, the 13-slot Wardrobe, and the Election Pass browser all run locally without a server.

For a physical device or pointing Release/TestFlight builds at a deployed server URL, create an ignored `App/Config/Local.xcconfig`:

```xcconfig
DEVELOPMENT_TEAM = <YOUR_TEAM_ID>
// Optional override (escape // with /$()/ so xcconfig does not parse a comment):
SURREALPOLITIK_SERVER_URL = https:/$()/<service-url-host>
```

Run the iOS unit and UI test suites from the command line:

```bash
xcodebuild test \
  -project App/Surrealpolitik.xcodeproj \
  -scheme Surrealpolitik \
  -destination "platform=iOS Simulator,name=<Your Simulator Name>" \
  CODE_SIGNING_ALLOWED=NO
```

### Match server (PostgreSQL 18)

Start a local PostgreSQL 18 container on port `5439` with the defaults `Server` expects:

```bash
docker run -d --name surrealpolitik-pg18 -p 127.0.0.1:5439:5432 \
  -e POSTGRES_USER=surrealpolitik -e POSTGRES_PASSWORD=surrealpolitik_local \
  -e POSTGRES_DB=surrealpolitik_dev postgres:18
docker exec surrealpolitik-pg18 createdb -U surrealpolitik surrealpolitik_test
```

Run the server tests, apply migrations, and start the HTTP/WebSocket server:

```bash
swift test --package-path Server
swift run --package-path Server Run migrate
swift run --package-path Server Run serve
```

To test the exact Linux container toolchain used in production:

```bash
docker exec surrealpolitik-pg18 createdb -U surrealpolitik surrealpolitik_linux_test
docker run --rm --network host -v "$PWD:/work:ro" -w /work/Server \
  -e SURREALPOLITIK_DB_NAME=surrealpolitik_linux_test \
  swift:6.4.4-noble \
  swift test --scratch-path /tmp/linux-build
```

The test suites truncate their database and refuse any `SURREALPOLITIK_DB_NAME` that does not end in `_test`. See [Server/README.md](Server/README.md) for Sign in with Apple, StoreKit 2 `x5c` root CA configuration, account deletion, and production environment guards.

## Core gameplay in brief

Five ideologies sit on a fixed compass dial: `Radical`, `Liberal`, `Moderate`, `Conservative`, and `Reactionary`.

- **Three-tier Horseshoe:** Extremes (`Radical`, `Reactionary`) defeat Mainstream (`Liberal`, `Conservative`). Mainstream defeats `Moderate`. `Moderate` defeats Extremes.
- **Conviction Clashes & Authentic Mirrors:** Same-tier opposites (`Liberal` vs `Conservative`, `Radical` vs `Reactionary`) and identical picks resolve by higher net conviction modifier (Personal base match `+1%`, Political Party match `+1%`, Mirror-Nemesis betrayal `-1%`, Flip-Flop `-1%`).
- **Live 50% / 50% Poll:** Every match draws 5 of 7 political arenas (3 visible questions per arena, 15 standard turns, up to 3 sudden-death turns on tie). Each turn win transfers `2%` to `7%` (`1%` on Authentic Mirror) from loser to winner. Reaching `100%` or an insurmountable mathematical lead ends the debate immediately.
- **Shuttered Flip-Flops:** Your 3 adjacent slices around your current anchor play at zero tax; either far shuttered slice is legal at a `-1%` Flip-Flop penalty and teleports your anchor there.
- **8 Political Parties & General Elections:** A blind 21-question satire quiz computes your 7-arena compass and unlocks qualifying mixed-ideology parties (each with a live Rive Party Boss, Party HQ dossier, and Society Page chronicle) competing for 1,000.0 Electoral Votes each season.

Full rules, equilibrium math, and system boundaries are in [docs/design.md](docs/design.md).

## Repository layout

Each directory carries a `README.md` documenting its file map, state ownership, data invariants, and test commands.

- [`Packages/GameCore/`](Packages/GameCore/README.md): Pure Swift 6 game rules (`RuleSet` v6 + legacy v3-v5 replay), 119 debate prompts, 21-question blind quiz, 8 Political Parties & Ballyhoo Bosses, Electoral College & Friend Match policies, Rating ladder, Election Pass & Object Mastery catalogs, and seeded computer opponents.
- [`Packages/GameWire/`](Packages/GameWire/README.md): Versioned WebSocket & HTTP DTOs (`protocolVersion = 3`, `currentConsentVersion = 3`), seat-relative projection, and golden JSON fixtures.
- [`Packages/GameClient/`](Packages/GameClient/README.md): `internal import GameWire` boundary exposing public client types, Sign in with Apple & account/league/election/pass HTTP client, arrival-anchored deadlines, and single-socket reconnect state machine.
- [`Server/`](Server/README.md): Vapor 4 + PostgreSQL 18 match engine, `room_epoch` row-lock fencing, `MatchRebuilder` replay checksums, `LISTEN`/`NOTIFY` deploy handoff, quarterly season rollover, StoreKit 2 `x5c` JWS verifier, Apple S2S webhooks, and `.reports` analytics store.
- [`Packages/GameUI/`](Packages/GameUI/README.md): `@MainActor` SwiftUI screens, injectable WCAG AAA 1920s Gazette themes, 5-plane modular theater stage & podiums, two-step reveal choreography, 13-slot Wardrobe + Printing Press Object Mastery, Party HQ, Election Pass hub, mastered soundtrack/SFX/bell `AudioController`, and Rive 6.32.1 `AvatarView`.
- [`Assets/RiveSrc/`](Assets/RiveSrc/README.md): Deterministic Python/RML compiler pipeline for the unified `1.44 MiB` `candidate.riv` rig (41 artboards, 42 rigid split-pin limb segments, 0 skinned meshes) and live-Metal thumbnail generator.
- [`App/`](App/README.md): Thin iOS 26+ Xcode app shell (`SurrealpolitikApp`) and end-to-end `SurrealpolitikUITests`.
- [`infra/`](infra/README.md): Terraform (`~> 1.11` / `google ~> 7.22`) for Google Cloud Run Gen2, Cloud SQL PostgreSQL 18, Cloud Scheduler rollovers, Artifact Registry, and Secret Manager containers.
