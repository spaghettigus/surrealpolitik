# GameUI

SwiftUI screens, theme, avatars and sound for the iOS app. It holds no game rules: every rule
question goes to [`GameCore`](../GameCore/README.md).

## Where things are

| Folder | What it holds |
|---|---|
| `Flow/` | Start here. `SurrealpolitikRootView` picks the screen and overlays online modals; `MatchFlowModel` owns match and screen state; `AccountSessionModel` owns Sign in with Apple, stage name, consent, and deletion; `MatchDriving`, `LocalMatchDriver`, and `OnlineMatchDriver` decouple match execution from the UI model. |
| `Home/`, `Party/`, `Quiz/`, `Wardrobe/` | Launch splash (`BroadsheetLaunchSplashView`), lobby (`HomeView`), Party Headquarters (`PartyHomeView` with live Party Boss at `podium_caucus_desk.webp`, seasonal dossier, `BossApprovalStamp`, and Society Page chronicle, plus `PartyBossDispatchView`), blind 21-question `AlignmentQuizView` + `PartyRevealView`, and the 13-slot candidate + stage `CustomizerView` (`ArchivalColorWheel`, `WardrobePartThumbnail`, parametric `bodyBuild`, and Object Mastery badges). |
| `Pass/` | 20-stage non-expiring Election Pass hub (`PassHubView`, `PassViewModel`), `StoreKitPurchaseService` (`Transaction.updates` + verify-before-finish), and `PassPurchaseSheet` (`displayPrice`, legal links, Restore Purchases, and price retry). |
| `League/` | Quarterly League hub (`LeagueView`, `LeagueViewModel`, `LeagueDataFetching`): `ElectionTabView` (8-party 1,000-EV race and Cabinet), `StandingsTabView`, `YourStatsTabView`, `HallOfFameTabView`, `MetaReportsTabView`, `CandidateShowcaseSheet`, and `PlayerProfileSheet` (with Apple 1.2 Report/Block). |
| `Match/` | RuleSet v6 debate arena (`DebateView`) on the 5-plane `TheaterStageBackdrop`, `StageValanceBannerBar` (live 50/50 poll bar), two-step Turn Reveal choreography (with Reduce Motion collapse, VoiceOver pause, and hands-free auto-advance), `BrassPinwheelView` (fixed 5-slice Horseshoe dial with `-1%` shuttered Flip-Flops and rival brass bezel arc), `TopicRoadmapSheet`, `DebateRulesHelpSheet`, `RivalReportCardView`, and `MatchResultView` (Double Down `2x` -> REALPOLITIK `3x` rematch ladder). |
| `Online/` | Broadsheet modal cards (`EditorialModalCard`): `FriendChallengeSheet` (6-char codes, round-only party picker, conditional 304 polling), `MatchmakingQueueSheet` (30s Automaton fallback and rollover hold), `SignInSheet`, `StageNameSheet`, `ConsentSheet` (v3), `AccountSheet`, `ReportPlayerSheet`, `BlockedPlayersSheet`, and `OnlineDialogs`. |
| `Avatar/` | `AvatarView` (`.fullBody`/`.bossBust`/`.bossPortrait` via `AvatarFraming` and live `bodyBuild`), `RiveRigSchema`, and `RiveAvatarEngine`. |
| `Theme/` | `SurrealpolitikTheme` (3 WCAG AAA `>= 7.0:1` chromes and pinwheel styles), `BroadsheetFormChrome` (shared marquee headers, buttons, ballot/ledger rows, stamps, and sheet modifiers), `PartyCrestAsset` / `PartyCrestBadgeView` (8 wax-seal crests), and `TheaterStageView` (modular WebP stage/podiums via `StageArtAsset`, `StageEffectsView`, and Reduce-Motion-gated Canvas `StageGagOverlayView`). |
| `Services/` | `AudioCatalog` (`MusicTrack`, `BellPitchMapping`, 5-track `DebatePlaylistShuffleBag`), `AudioController` (interruptions, route changes, and `mediaServicesWereReset` recovery), `SoundEffectPlayer`, `CandidateProfileStore`, `KeychainTokenStore`, and `#if DEBUG` launch helpers. |
| `Resources/` | Unified `candidate.riv` (`1.44 MiB`, source in [`Assets/RiveSrc`](../../Assets/RiveSrc/README.md)), 3 modular WebP stage themes, 3 debate podiums + `podium_caucus_desk.webp`, `app_logo_stage_plate.webp`, 8 `party_crest_*.webp` emblems, 93 `PartThumbs`, cotton paper grain, and `Audio/` (9 `.m4a` music/stinger tracks, 24 SFX, 11 C-major bell tones). |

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
- Device persistence is split by sensitivity: the player's 13-slot look (`surrealpolitik.v3.profile.<account>.look`), modular stage look (`surrealpolitik.v1.profile.<account>.stageLook`), quiz bases (`surrealpolitik.v2.profile.<account>.baseProfile`), political party (`surrealpolitik.v1.profile.<account>.partyId` via `CandidateProfileStore`), and the independent music/SFX mute flags (`AudioController` / `ProceduralSoundPlayer`) live in `UserDefaults`, while online bearer session tokens and Apple user identifiers live in the Keychain via `KeychainTokenStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced to iCloud).
- Audio memory discipline: `AudioController` preloads short SFX and bell `.m4a` samples as `AVAudioPCMBuffer`s on demand, while music tracks and stingers are disk-streamed via `AVAudioPlayer` with at most one music player resident at a time (~1-2 MB RAM).
- A saved value that cannot be read throws a typed error. The model shows the player a notice and
  carries on with defaults. A look with an unknown part or emote is kept without silent mutation,
  renders valid slots live with safe per-slot defaults for the unrecognized slot(s), and shows an
  honest `"Update to see new gear"` badge.
- Views never touch `UserDefaults`, `Bundle` or the file system directly. The unified rig loads
  through `RiveAvatarLoader` once per process, and modular stage & podium WebPs load through
  `StageArtAsset` (bounded `NSCache` + async `prewarm`).
- The names and numbers inside saved values (part names, category names, ideology numbers) are
  data on people's devices. Add new ones; do not rename or renumber.

## Layout

Every screen shares the Fine Cotton Broadsheet theater:

1. `TheaterStageBackdrop` fills the screen edge to edge.
2. Standard lobby, quiz, wardrobe, result, and league screens stack a top floating pill row, a stage area taking the remaining height, and a cotton-paper bottom sheet.
3. `DebateView`, `HomeView`, and `MatchResultView` render a unified 5-plane theater stage box (`TheaterStageBackdrop(showBoardFloor: true, floorHeight: ...)` with curtains clipping dead-flush at the floorboard horizon, full-body `AvatarView`s, and foreground `StagePodiumView`s) directly above the active bottom deck, expanding cleanly on Turn Reveal with a raised wooden apron beneath the reveal quote bubble.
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

Each `AvatarView` owns one `RiveAvatarController`, created once and never inside `body`. Because
all 6 head domes, 13 wearable slots (100 items), parametric body builds (`lanky`/`classic`/`stout`),
per-element custom color tinting (`TintGamut`), Season 1 items, and customizable
Celebrations/Reactions/Dances live inside one unified `1.44 MiB` (`< 5 MB` cap) `candidate.riv`,
swapping any slot, build, color, emote, or pose mutates the retained `ViewModelInstance` in place
with zero player rebuilds. The view pauses its rig when it is off screen or the app is in the
background. How the rig is bound is in [docs/design.md](../../docs/design.md).

## Running and testing

GameUI builds for iOS only, so the app scheme builds and tests it (see the
[root README](../../README.md)). Tests use Swift Testing with `InMemoryCandidateProfileStore`,
`SilentSoundPlayer`, a fixed seed and a hand-set clock, so nothing sleeps, plays sound or writes
to the device.

Launch arguments make UI test and visual-review runs repeatable (`#if DEBUG` flags are stripped from Release binaries):

- `--surrealpolitik-seed <number>` fixes the random seed.
- `--surrealpolitik-stage <name>` opens directly on a staged screen (full enum defined in `Flow/MatchFlowModel.swift`, `DebugLaunchStage`).
- `--surrealpolitik-arena-preset <frosted|sheer|belowDial>` selects a `DebateArenaMetrics` overlay tray preset.
- `--surrealpolitik-server-url <url>` and `--surrealpolitik-test-user <handle>` point debug runs at a local server (`Services/DebugTestLaunchSupport.swift`).
- Wardrobe preview flags (`--surrealpolitik-wardrobe-*`, `--surrealpolitik-open-mixer`, `--surrealpolitik-stage-gag`) live in `Wardrobe/CustomizerView.swift`.
