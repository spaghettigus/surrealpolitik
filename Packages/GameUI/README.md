# GameUI

SwiftUI screens, theme, avatars and sound for the iOS app. It holds no game rules: every rule
question goes to [`GameCore`](../GameCore/README.md).

## Where things are

| Folder | What it holds |
|---|---|
| `Flow/` | Start here. `SurrealpolitikRootView` picks the screen and overlays online modals; `MatchFlowModel` owns match and screen state; `AccountSessionModel` owns Sign in with Apple, stage name, consent, and deletion; `MatchDriving`, `LocalMatchDriver`, and `OnlineMatchDriver` decouple match execution from the UI model. |
| `Home/`, `Quiz/`, `Wardrobe/` | One screen each: the lobby (with Play Online, Practice, Quiz, Wardrobe, and League entry), the Alignment Quiz, and the candidate customizer. |
| `League/` | Quarterly League hub: `LeagueDataFetching`, `LeagueViewModel`, `LeagueView` (with shared `RankSealBadge` and `SeasonBadgesShelfView`), `StandingsTabView`, `HallOfFameTabView`, and `MetaReportsTabView`. |
| `Match/` | The debate arena (`DebateView`), its pinwheel and roadmap sheet, and `MatchResultView` (with post-match Season Rating Elo delta plaque). |
| `Online/` | Fine Cotton Broadsheet online modals: `EditorialModalCard`, `MatchmakingQueueSheet` (including season-closing rollover hold notice), `SignInSheet`, `StageNameSheet`, `ConsentSheet`, `AccountSheet` (with earned Season Badges shelf), and confirmation/notice dialogs (`OnlineDialogs`, including R10 Hall of Fame notice on deletion). |
| `Avatar/` | `AvatarView`, the only way a screen draws a candidate, and the Rive engine behind it. |
| `Theme/` | `SurrealpolitikTheme` (Fine Cotton Broadsheet palette, typography, metrics, `DebateArenaMetrics`) and shared theater pieces: illustrated backdrop, floor, editorial paper sheets, floating pills, and error banner. |
| `Services/` | What touches the device: sound out, the saved profile, `KeychainTokenStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), and debug-only test launch support. Each is behind a protocol with a silent or in-memory stand-in. |
| `Resources/` | The four built `.riv` rigs (sources in [`Assets/RiveSrc`](../../Assets/RiveSrc/README.md)) and the five bundled Fine Cotton Broadsheet stage PNG assets (proscenium arch, left and right ink-engraved curtains, perspective floorboards, and cotton paper grain tile). |

A new screen gets its own folder. A file that two or more screens use goes in `Theme/` if it is
about how things look, or `Services/` if it stores or plays something.

## State

- `MatchFlowModel` owns match and screen state, `AccountSessionModel` owns Sign in with Apple session state, stage name claiming, consent, account deletion, and modal presentation, and `LeagueViewModel` owns seasonal Standings, Hall of Fame, and Meta Reports behind `LeagueDataFetching` (conformed by `AccountHTTPClient`, with `InMemoryLeagueDataFetcher` for tests). `SurrealpolitikRootView` holds all three in `@State` and hands them to child screens.
- Stored state on all three models is `private(set)`. A screen changes something by calling a method named for what the player did: `tapPinwheelSlice`, `advanceQuiz`, `closeCustomizer`, `requestPlayOnline`, `claimUsername`, `deleteAccount`.
- Match execution sits behind the `MatchDriving` protocol (`Flow/MatchDriving.swift`). Offline Practice matches run through `LocalMatchDriver`, and online matches run through `OnlineMatchDriver`, which bridges `GameClient`'s `AsyncStream<ClientMatchEvent>` in a single structured `Task` cancelled on `leave()`. `GameUI` links `GameClient` and never imports `GameWire`. Screens read `visibleState`, the match as this player may see it, never the raw state.
- Whatever can be worked out is a computed property (`playerPose`, `currentPrompt`,
  `errorMessage`), so there is no second copy to fall out of step.
- Which screen shows is state too: `screen` and `isShowingRoadmap`. There is no navigation stack.
- One-shot effects, such as a haptic or an avatar reaction, are `Int` counters that only go up.
  Views watch them with `sensoryFeedback` or `onChange`, so the same event twice in a row still
  fires.
- A view's own `@State` is for what only that view cares about: an entrance flag, or the
  `RiveAvatarController` it owns.
- Sound, the saved profile, the clock and the random seed are passed into the model's `init`.
  Tests run on stand-ins, and one seed replays one match exactly.
- A failure becomes a message on screen (`errorMessage`, shown by `SurrealErrorBanner`). Nothing
  is dropped with `try?`.

## Data

- `CandidateLook`, `CategoryBaseProfile`, `Ideology`, prompts and quiz questions are `GameCore`
  types. GameUI keeps no copies of them.
- Scores stay whole half-points all the way to the screen. `HalfPointFormatter` is the only place
  they become text.
- Device persistence is split by sensitivity: the player's look and quiz bases (`CandidateProfileStoring`, under `surrealpolitik.v2.profile.<account>.…`) and the mute switch (`ProceduralSoundPlayer`) live in `UserDefaults`, while online bearer session tokens and Apple user identifiers live in the Keychain via `KeychainTokenStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced to iCloud).
- A saved value that cannot be read throws a typed error. The model shows the player a notice and
  carries on with defaults. A look with an unknown part is kept and drawn as a marked fallback,
  never quietly replaced.
- Views never touch `UserDefaults`, `Bundle` or the file system directly. Rigs load through
  `RiveAvatarLoader` once per species, and broadsheet stage PNGs load through `BroadsheetArtAsset`.
- The names and numbers inside saved values (part names, category names, ideology numbers) are
  data on people's devices. Add new ones; do not rename or renumber.

## Layout

Every screen shares the Fine Cotton Broadsheet theater:

1. `TheaterStageBackdrop` fills the screen edge to edge.
2. Standard lobby, quiz, wardrobe, result, and league screens stack a top floating pill row, a stage area taking the remaining height, and a cotton-paper bottom sheet.
3. `DebateView` layers a fixed full-height stage (`StageFloorBand` + full-body `AvatarView` pair sized cleanly to their 680:880 artboard aspect ratio) behind a floating frosted translucent vellum overlay tray driven by `theme.debateArena` (`DebateArenaMetrics`), so candidates stay stationary between active turns and reveals while their lower bodies and floorboards show softly through the tray.
4. Notices and reveal effects are overlays. They take no layout room, so nothing under them moves.

- Colours, corner radii and the 44-point tap target come from
  `@Environment(\.surrealpolitikTheme)`. Text uses a `typography` token where one fits and a
  system text style otherwise, so it always follows Dynamic Type. A font sized in points is right
  only for a glyph drawn as scenery or to fit a shape, such as the pinwheel labels, which scale
  with the dial.
- There are two size switches. `horizontalSizeClass == .regular` is iPad: content is capped at
  `metrics.regularMaxWidth` and centred. `height < 700 || width < 380` is a small phone. Both are
  worked out at the top of each screen's `body`; keep the five copies the same.
- A screen does not scroll as a whole. Only a list inside a sheet scrolls (quiz answers, turn
  history, the roadmap), while its heading and buttons stay put.
- Since a screen cannot scroll, each region caps Dynamic Type with `dynamicTypeSize(...)`, and a
  one-line label carries `lineLimit` with a `minimumScaleFactor`.
- Motion reads `accessibilityReduceMotion` and passes `nil` to `.animation` when it is on.

## Avatars

Each `AvatarView` owns one `RiveAvatarController`, created once and never inside `body`. A new
accessory, tint or pose updates the loaded rig in place; only a new species loads another rig.
The view pauses its rig when it is off screen or the app is in the background. How the rigs are
bound is in [docs/design.md](../../docs/design.md).

## Running and testing

GameUI builds for iOS only, so the app scheme builds and tests it (see the
[root README](../../README.md)). Tests use Swift Testing with `InMemoryCandidateProfileStore`,
`SilentSoundPlayer`, a fixed seed and a hand-set clock, so nothing sleeps, plays sound or writes
to the device.

Three launch arguments make a run repeatable:

- `--surrealpolitik-seed <number>` fixes the random seed.
- `--surrealpolitik-arena-preset <frosted|sheer|belowDial>` (debug builds only) selects a `DebateArenaMetrics` preset for the debate stage overlay tray.
- `--surrealpolitik-stage <name>` (debug builds only) opens straight on `home`, `quiz`,
  `customizer`, `debate`, `focus`, `reveal-win`, `reveal-tie`, `roadmap`, `result`,
  `online-home`, `online-signin`, `online-username`, `online-consent`, `online-account`,
  `online-account-badges`, `online-delete-confirm`, `online-delete-receipt`,
  `online-session-moved`, `online-queue`, `online-queue-closing`, `online-debate`,
  `online-reconnecting`, `online-forfeit-confirm`, `online-result-forfeit`,
  `online-result-elo`, `league-standings`, `league-unranked`, `league-hall`,
  `league-hall-closing`, `league-matrix`, `league-loyalty`, `league-parts`, or
  `league-privacy-gate`.
