# Surrealpolitik: The Debate

[![ci](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/surrealpolitik/actions/workflows/ci.yml)

A native Swift 6 iPhone and iPad debate game set in a sunlit 1920s surrealist theater. Two full-body animated candidates debate across three political topics (9 turns): each turn both secretly pick from three active slices on a spinning five-ideology brass pinwheel, one defeats the other, and points scale with how close the pick is to each candidate's base for the active topic.

Currently plays complete offline matches against four computer strategies (Wildcard, Loyalist, Balanced, and a lookahead Strategist), with a 15-question Alignment Quiz, a live 4-species Rive Wardrobe customizer, and procedural 1920s sound effects.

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
- [`Packages/GameUI/`](Packages/GameUI/README.md): Injectable theater theme tokens, 5-wedge Brass Pinwheel, modal Debate Roadmap, Alignment Quiz, Wardrobe customizer, procedural PCM sound engine, Rive 6.32.1 avatar engine with four bundled `.riv` character rigs (`boar`, `octopus`, `vulture`, `elephant`), and SwiftUI screens.
- [`Assets/RiveSrc/`](Assets/RiveSrc/README.md): Rive RML sources for all four character rigs.
- [`App/`](App/README.md): Thin iOS 26+ Xcode app target and end-to-end UI tests.

## What comes next

- Online multiplayer server, matchmaking, and reconnectable match rooms
- Quarterly Elo league, leaderboards, and match history
