# GameUI

SwiftUI screens, theme, avatars and sound for the iOS app. It holds no game rules: every rule
question goes to [`GameCore`](../GameCore/README.md).

## Where things are

| Folder | What it holds |
|---|---|
| `Flow/` | Start here. `SurrealpolitikRootView` picks the screen and overlays online modals; `MatchFlowModel` owns match and screen state; `AccountSessionModel` owns Sign in with Apple, stage name, consent, and deletion; `MatchDriving`, `LocalMatchDriver`, and `OnlineMatchDriver` decouple match execution from the UI model. |
| `Home/`, `Party/`, `Quiz/`, `Wardrobe/` | The brief 1920s Front-Page Broadsheet Masthead launch splash (`BroadsheetLaunchSplashView`, auto-turning the page into Home or instant tap-to-skip), the lobby (`HomeView`, with `THE SPECTACLE · SURREALPOLITIK` masthead nameplate, first-launch `TAKE PARTY QUIZ` callout transitioning into the active political party pill with `PartyCrestBadgeView` opening Party HQ, centered `Debate Online` primary CTA, balanced `Practice` | `Friend` row, and 3-tile utility dock (`Wardrobe`, `Pass` with corner-mark unclaimed reward count, `Election`)), Party Headquarters (`PartyHomeView` featuring the party's live Rive Boss at `podium_caucus_desk.webp`, tappable 4-beat speech bubble, Personal Season Party Dossier + `BossApprovalStamp`, dynamic Society Page Seasonal Chronicle, and Backroom Dossier; plus reusable `PartyBossDispatchView` telegrams on Party Reveal, Match Result, and Pass Claim), the blind 21-question Alignment Quiz (`AlignmentQuizView`) + post-quiz `PartyRevealView`, and the clean 2-state 13-slot modular candidate + stage customizer (`CustomizerView`, `ArchivalColorWheel`, `WardrobePartThumbnail` with Parametric Body Builds `Lanky`/`Classic`/`Stout` and Printing Press Object Mastery badges). |
| `Pass/` | Semi-annual 20-stage Dual-Track Election Pass hub & StoreKit 2 purchasing: `PassViewModel` (explicit claiming, Morning Edition daily bonus, Vault Special offer states, `itemMastery` sync), `PassHubView` (non-expiring Pass Library + 20-stage `FREE | PAID 2×` Gazette Ledger, wax-seal `CLAIM` / `CLAIM ALL` ceremony + non-blocking `"EQUIP"` toast, Ballyhoo milestone banners, perforated daily coupon), `StoreKitPurchaseService` (`PurchaseServing`, launch-owned `Transaction.updates`, `Transaction.unfinished` drain, `AppStore.sync()`, verify-before-finish), and `PassPurchaseSheet` (`displayPrice`-only localized pricing, Terms/Privacy links, and Restore Purchases). |
| `League/` | Quarterly League hub: `LeagueDataFetching`, `DebugLeagueFixtures` (`#if DEBUG` staging fixtures), `LeagueViewModel`, `LeagueView` (with calm paper Gazette backdrop on compact phones, bounded theater wings on iPad, shared `RankSealBadge` and `SeasonBadgesShelfView`), `ElectionTabView` (1,000.0 EV Electoral College race across all 8 parties, 3-tier breakdown, adaptive K2/K3 slates, President & VP Cabinet leaders, `< 10` privacy mask, and 2-sentence explainer), `StandingsTabView`, `YourStatsTabView` (record summary, rating sparkline, skill vs. luck, topic & base breakdowns, play tendencies), `HallOfFameTabView` (including Winning Coalition & Cabinet plaque), `MetaReportsTabView`, `CandidateShowcaseSheet`, and `PlayerProfileSheet` (2-segment Stage & Report Card dossier + Apple 1.2 Report/Block). |
| `Match/` | The v6 15-turn / 50%-50% Live Poll Tug-of-War (100% Sweep or Mathematical Knockout, 5 of 7 arenas) debate arena (`DebateView`) on a unified 5-plane `TheaterStageBackdrop` (`showBoardFloor: true, floorHeight`, curtains clipped dead-flush at the wooden floor horizon, foreground podiums) above the Orchestra-Pit Apron Deck (`DebateCurtainChrome`), with hanging `StageValanceBannerBar` (top-left `FORFEIT` / `LEAVE`, top-right party-colored live `YOU 50% | 50% OPP` poll bar), suspended 1920s sign, two-beat Turn Reveal choreography (Beat 1 opening speaker clipping + `REBUT ->` skip -> Beat 2 counter rebuttal clipping, rule verdict, poll swing, `"EXTRA!"` milestone stinger, v9.2/v9.3 Rive reaction trigger counters, v10 Wave 1 `StageGagOverlayView` Canvas gags, and hands-free 2.8s/3.4s auto-advance with brass progress hairline, early tap-to-advance, online `opensAt` sync, VoiceOver pause, and `0ms` Beat 1 collapse under Reduce Motion), Turn 1 in-context micro-coach, `ElectionContextSplashCard`, `PartyVotesResultPlaque`, `BrassPinwheelView` (Fixed 5-Slice Horseshoe Compass Dial with tactile cast confirmation ring, equally-spaced inline `+N | +N` You/Rival scores, tappable shuttered Flip-Flop wedges at `-1%` tax, and engraved brass bezel enamel inlay marking the rival's 3-slice window), bottom Debate Schedule + stationary key + `?` Rules Help (`DebateRulesHelpSheet` with visual 3-tier Horseshoe combat triangle) bar (`TopicRoadmapSheet`), `RivalReportCardView`, and `MatchResultView` (unified 5-plane stage + `StageValanceBannerBar`, `"EXTRA!"` milestone banner, Double Down 2× -> REALPOLITIK 3× rematch ladder, Season Rating Elo delta plaque, and Party Votes plaque). |
| `Online/` | 1920s broadsheet/letterpress online modals: `EditorialModalCard`, `FriendChallengeSheet` (stateless 6-character code issue/redeem, custom match round-only 8-party picker without altering seasonal party, Personal Rating only / 0 Campaign Votes, iOS ShareLink, foreground-only conditional `If-None-Match` 304 polling, and weekly stakes tier banner), `MatchmakingQueueSheet` (including 30s Clockwork Automaton fallback with Wait / Automaton / Cancel choices & season-closing rollover hold), `SignInSheet`, `StageNameSheet`, `ConsentSheet` (Consent v3 covering 5-of-7 drawn topics, political party affiliation & Rival Report Cards), `AccountSheet` (with inline Political Party crest, earned Season Badges & Blocked Players entry), `ReportPlayerSheet` (Apple 1.2 with single-select radio rows), `BlockedPlayersSheet`, and confirmation/notice dialogs (`OnlineDialogs`, including R10 Hall of Fame notice on deletion). |
| `Avatar/` | `AvatarView` (the only way a screen draws a candidate, supporting `.fullBody`/`.bossBust`/`.bossPortrait` framing via `AvatarFraming` and live parametric `bodyBuild` `"lanky"`/`"classic"`/`"stout"`), `RiveRigSchema` (declarative slot/emote/species/gaze/build Data Binding schema), and `RiveAvatarEngine` behind it. |
| `Theme/` | `SurrealpolitikTheme` (`resolve(for: StageLook)` combining 3 strict WCAG AAA `>= 7.0:1` UI/UX Chrome palettes with 4-role intentional 1920s print tokens, lifted-selected interactive control tokens, 3 independent `PinwheelStyle` finishes, customizable AAA `DebateCurtainPalette`, `DebateArenaMetrics`, typography, and metrics including `modalCompactWidth`, `modalStandardWidth`, and `modalPadding`), `BroadsheetFormChrome` (single canonical Front-Page Gazette chrome system: `PlaybillMarqueeHeader`, `PlaybillMarqueeTitle`, `MarqueeBackButton`, `PaperGrainOverlay`, `EditorialActionRow`, `GazetteCornerDiamonds`, `GazetteHeaderControlBackground`, `GazetteLiftedTabBackground`, `GazetteLiftedTileBackground`, `GazetteStampBadge`, `GazetteStatusStamp`, `BroadsheetCardBackground`, `GazetteMastheadStrip`, `BroadsheetDoubleRule`, `BroadsheetButtonLabel` (deep velvet red `.primary` framed in bright marquee gold + gleaming gold `.escalation` framed in velvet red for rematch stakes), `BroadsheetPressButtonStyle`, `BroadsheetInkStampBadge`, `BroadsheetOdometerText`, `BroadsheetStagedPassXPBar`, `BroadsheetRematchEscalationBanner`, `GazetteClippingCard`, `BroadsheetExtraStingerBanner`, `BroadsheetBallotRow` with `.checkbox`/`.radio`, `BroadsheetLedgerRow`, `BroadsheetLedgerActionLabel`, `GazetteDottedLeader`, `BroadsheetInputFrame`, `gazettePaperSheet`, and `gazetteFloatingBadge`), `PartyCrestAsset` + `PartyCrestBadgeView` (8 bespoke hand-inked 1920s Party Wax-Seal Crests with bounded `NSCache` & SF Symbol fallback), and shared theater pieces (`TheaterStageView`): modular WebP stage backdrop & hand-inked podiums via `StageArtAsset` (`NSCache` + async `prewarm`), custom AAA curtain dye tinting, reusable `StageSignBannerView` (`hanging_sign`, `expanding_curtain`, `marquee_banner`), flickering apron footlights & gaslight glow in `StageEffectsView` (15 Hz periodic cadence plus optional `reactionAccent` apron pulse), pure SwiftUI Canvas living debate stage gags (`StageGagKind` + `StagePodiumAccentSpec` + `StageGagOverlayView` for Conviction Clash gavel + podium paper-flutter & woodcut ink-puff bursts, Poll Sweep `"EXTRA!"` scraps + twin podium bursts, Flip-Flop tomato splat, and Authentic Mirror glint, 100% Reduce-Motion gated & halted off-screen), floor, and Gazette `SurrealErrorBanner`. |
| `Services/` | What touches the device: `AudioCatalog` (`MusicTrack`, `BellPitchMapping`, and no-repeat `DebatePlaylistShuffleBag`), `AudioController` (menu bed, shuffle-bag debate soundtrack, game-over `mastheadCelebration` intro, and key-matched selection + correct/incorrect/deadlock bell sequences), `SoundEffectPlayer`, the saved profile, `KeychainTokenStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), and debug-only test launch support. Each is behind a protocol with a silent or in-memory stand-in. |
| `Resources/` | One unified composite `candidate.riv` rig (source in [`Assets/RiveSrc`](../../Assets/RiveSrc/README.md)), modular WebP theater stage backdrops (`Standard Broadsheet`, `Parlor Emerald Speakeasy`, `Midnight Grand Opera`), 3 sculpted debate podium overlays plus the Party HQ caucus desk prop (`podium_caucus_desk.webp`, `<= 80 KB`) and the Launch Splash woodcut brand plate (`app_logo_stage_plate.webp`, `<= 85 KB`) loaded via `StageArtAsset`, 8 hand-inked 1920s Party Wax-Seal Emblems (`party_crest_*.webp`, `<= 20 KB` each) loaded via `PartyCrestAsset`, the cotton paper grain tile, and `Audio/` (9 mastered `.m4a` music tracks/stinger, 24 SFX, and 11 C-major bell tones). |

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
- Audio memory discipline: `AudioController` preloads short SFX and bell `.m4a` samples as `AVAudioPCMBuffer`s on demand, while music tracks and stingers are disk-streamed via `AVAudioPlayer` with at most one music player resident at a time (~1–2 MB RAM).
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
  `league-hall-closing`, `league-matrix`, `league-loyalty`, `league-parts`,
  `league-privacy-gate`, `customizer-unhinged`, `customizer-pass1`, `customizer-emotes`,
  `customizer-stage-opera`, `debate-opera`, `debate-mix`, `debate-v4-stakes`,
  `debate-rival-card`, `debate-flipflop`, `home-opera`, `result-opera`, `online-queue-computer`,
  `online-result-rematch`, `league-showcase`, `league-stats`, `league-player-profile`,
  `league-election`, `online-report-player`, `online-blocked-players`, `online-friend-challenge`,
  `debate-general-election`, `debate-party-primary`, `debate-same-party`, `debate-help`,
  `title-splash`, `home-first-launch`, `debate-first-turn`, `reveal-beat1`,
  `reveal-beat2-sweep`, `reveal-beat2-clash`, `result-election`, `result-pass-unlock`,
  `result-pass-info`, `result-rematch-hint`, `home-practice-setup`, `debate-realpolitik-flash`,
  `quiz-party-stamped`, `online-debate-locked`, `pass-hub`, or `pass-purchase`.
