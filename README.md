# Surrealpolitik: The Debate

[![ci](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml)

A native Swift 6 iPhone and iPad debate game set in a Fine Cotton Broadsheet 1920s surrealist theater. Two full-body animated candidates debate across three political topics (9 turns): each turn both secretly pick from three active slices on a spinning five-ideology pinwheel, one defeats the other, and points scale with how close the pick is to each candidate's base for the active topic.

Plays both offline against four computer strategies (Wildcard, Loyalist, Balanced, and a lookahead Strategist) and online against other players with Sign in with Apple, stage names, consent controls, in-app account deletion, live matchmaking, automatic reconnect, quarterly Elo seasons, Top 100 Standings, Hall of Fame podiums, earned season badges, and anonymous seasonal Meta Reports. Includes a 15-question Alignment Quiz, a live 4-species Rive Wardrobe customizer, and procedural 1920s sound effects.

![Surrealpolitik: The Debate match screen on iPhone](docs/debate-preview.png)

## How to run it

Requirements: Xcode 27 (Swift 6.4.4, pinned in `.swift-version`) and an iOS Simulator runtime (minimum deployment target iOS 26.0).

Run the rules, wire format, and client networking tests:

```bash
swift test --package-path Packages/GameCore
swift test --package-path Packages/GameWire
swift test --package-path Packages/GameClient
```

Open and play in Xcode:

```bash
open App/Surrealpolitik.xcodeproj
```

Pick any iPhone or iPad simulator and press Run. For running on a physical device or pointing Release/TestFlight builds at a custom server URL (such as a `*.run.app` or staging URL), create an ignored `App/Config/Local.xcconfig` containing:

```xcconfig
DEVELOPMENT_TEAM = <YOUR_TEAM_ID>
// Optional override (escape // with /$()/ so xcconfig does not parse a comment):
SURREALPOLITIK_SERVER_URL = https:/$()/<service-url-host>
```

Run the app unit and UI tests from the command line:

```bash
xcodebuild test \
  -project App/Surrealpolitik.xcodeproj \
  -scheme Surrealpolitik \
  -destination "platform=iOS Simulator,name=<Your Simulator Name>" \
  CODE_SIGNING_ALLOWED=NO
```

## How to run the server

The server and its tests need Postgres 17. This starts one with the settings the server expects when no variables are set:

```bash
docker run -d --name surrealpolitik-pg17 -p 127.0.0.1:5439:5432 \
  -e POSTGRES_USER=surrealpolitik -e POSTGRES_PASSWORD=surrealpolitik_local \
  -e POSTGRES_DB=surrealpolitik_dev postgres:17
docker exec surrealpolitik-pg17 createdb -U surrealpolitik surrealpolitik_test
```

Then test it, create the tables, and start it:

```bash
swift test --package-path Server
swift run --package-path Server Run migrate
swift run --package-path Server Run serve
```

To use another database, set `SURREALPOLITIK_DB_HOST`, `SURREALPOLITIK_DB_PORT`, `SURREALPOLITIK_DB_USER`, `SURREALPOLITIK_DB_PASSWORD` and `SURREALPOLITIK_DB_NAME`. The tests empty their database, so its name must end in `_test`. See [Server/README.md](Server/README.md) for Sign in with Apple, account deletion, and production environment settings.

## How scoring and the spinning pinwheel work

Five ideologies sit in a circle: `Radical`, `Liberal`, `Moderate`, `Conservative`, and `Reactionary`. Every ideology defeats 2 others and loses to 2 others; matching picks score 0 for both candidates.

Each turn only 3 adjacent slices are active on your brass pinwheel (centered on your current anchor: step left, hold, or step right). Picking a slice spins the wheel to that ideology for the next turn, unlocking one locked stance and locking the opposite one.

Each debate draws 3 topic categories with 3 visible questions per category (9 standard turns), and each candidate holds a separate 2x base per category set by the Alignment Quiz. When your pick defeats your opponent's pick, points depend on circular distance from your base for the active topic:

- **Own base** (distance 0): `2.0` points (`4` half-points)
- **Adjacent** (distance 1): `1.0` point (`2` half-points)
- **Opposite** (distance 2): `0.5` points (`1` half-point)

All scores are stored and summed as exact integer half-points (`4`, `2`, `1`, `0`) to avoid floating-point drift. If tied after 9 turns, play continues for up to 3 sudden-death turns before ending in a draw.

See [docs/design.md](docs/design.md) for the exact matchup rule, the spinning pinwheel rules, the Nash balance table, and the engine architecture.

## Repository layout

Each folder has a README that says what lives there and how it handles state, data and layout. Read it before changing that folder.

- [`Packages/GameCore/`](Packages/GameCore/README.md): Pure synchronous Swift 6 game rules, spinning 3-choice pinwheel window, multi-category topic schedules, Alignment Quiz scoring, match reducer, and seeded computer opponents. Zero external dependencies; builds and tests on macOS and Linux.
- [`Packages/GameWire/`](Packages/GameWire/README.md): The messages the app and server exchange over HTTP and WebSocket, and the rules for what each player may see. Builds and tests on macOS and Linux.
- [`Packages/GameClient/`](Packages/GameClient/README.md): Online networking, Sign in with Apple and account HTTP client, reconnect state machine, arrival-anchored turn deadlines, and wire-to-`GameCore` state assembly.
- [`Server/`](Server/README.md): Vapor 4 and Postgres 17 match server: Sign in with Apple, account deletion with Apple revocation outbox and S2S notifications, matchmaking by rating, server-run turn timers, quarterly Elo seasons, Hall of Fame, badges, and dedicated-pool Meta Reports. Builds and tests on macOS and Linux.
- [`Packages/GameUI/`](Packages/GameUI/README.md): Injectable Fine Cotton Broadsheet theme tokens, illustrated theater stage, 5-wedge pinwheel, modal Debate Roadmap, online sign-in/account/queue sheets, quarterly League hub (Standings, Hall of Fame, Meta Reports), Alignment Quiz, Wardrobe customizer, procedural PCM sound engine, Rive 6.32.1 avatar engine with four bundled `.riv` character rigs (`boar`, `octopus`, `vulture`, `elephant`), and SwiftUI screens.
- [`Assets/RiveSrc/`](Assets/RiveSrc/README.md): Rive RML sources for all four character rigs.
- [`App/`](App/README.md): Thin iOS 26+ Xcode app target and end-to-end UI tests.
- [`infra/`](infra/README.md): Terraform configuration for Google Cloud Run Gen2, Cloud SQL (PostgreSQL 17), quarterly Cloud Scheduler season-rollover jobs, Artifact Registry, and Secret Manager containers with zero secrets in state.

## What comes next

- App Store release preparation and submission
