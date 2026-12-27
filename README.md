# Surrealpolitik: The Debate

[![ci](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml)

A native Swift 6 iPhone and iPad debate game set in a 1920s engraved-newsprint world. Two candidates secretly pick from five ideologies each turn; one defeats the other, and winning points scale with how close your pick is to your declared base. Currently plays complete offline matches against three computer strategies (Wildcard, Loyalist, and an exact Nash-equilibrium Strategist).

![Surrealpolitik: The Debate match screen on iPhone](docs/debate-preview.png)

## How to run it

Requirements: Xcode 27 (Swift 6.4.4, pinned in `.swift-version`) and an iOS Simulator runtime (minimum deployment target iOS 26.0).

Run the pure rules tests on macOS or Linux:

```bash
swift test --package-path Packages/GameCore
```

Open and play in Xcode:

```bash
open App/Surrealpolitik.xcodeproj
```

Pick any iPhone or iPad simulator and press Run. For running on a physical device, create an ignored `App/Config/Local.xcconfig` containing:

```xcconfig
DEVELOPMENT_TEAM = <YOUR_TEAM_ID>
```

Run the app unit and UI tests from the command line:

```bash
xcodebuild test \
  -project App/Surrealpolitik.xcodeproj \
  -scheme Surrealpolitik \
  -destination "platform=iOS Simulator,name=<Your Simulator Name>" \
  CODE_SIGNING_ALLOWED=NO
```

## How scoring works

Five ideologies sit in a circle: `Radical`, `Liberal`, `Moderate`, `Conservative`, and `Reactionary`. Every ideology defeats 2 others and loses to 2 others; matching picks score 0 for both candidates.

When your pick defeats your opponent's pick, points depend on how close your pick is to your declared base:

- **Own base** (distance 0): `2.0` points (`4` half-points)
- **Adjacent** (distance 1): `1.0` point (`2` half-points)
- **Opposite** (distance 2): `0.5` points (`1` half-point)

All scores are stored and summed as exact integer half-points (`4`, `2`, `1`, `0`) to avoid floating-point drift. A match lasts 5 standard turns; if tied, play continues for up to 3 sudden-death turns before ending in a draw.

See [docs/design.md](docs/design.md) for the exact matchup rule, the Nash balance table, and the engine architecture.

## Repository layout

- `Packages/GameCore/`: Pure synchronous Swift 6 game rules, scoring, match reducer, and seeded computer opponents. Zero external dependencies; builds and tests on macOS and Linux.
- `Packages/GameUI/`: Newsprint design tokens, interactive ideology compass, stand-in candidate view, and SwiftUI screens.
- `App/`: Thin iOS 26+ Xcode app target and end-to-end UI tests.

## What comes next

- Animated Rive candidate customizer and audio
- Online multiplayer server and matchmaking
- Quarterly Elo league and match history
