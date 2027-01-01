# GameCore

The rules of the game as plain Swift values: the ideology circle, scoring, the match reducer, the
topic schedule, the Alignment Quiz and the computer opponents. The library imports nothing, not
even Foundation, and has no clock or randomness of its own. It builds on macOS and Linux so the
app and the server run the same rules.

## Where things are

The package is small and stays flat. Files group like this:

| Files | What they hold |
|---|---|
| `Ideology`, `Scoring`, `RuleSet` | The circle, who defeats whom, the three-slice dial window, win values and every tunable number. |
| `MatchState`, `MatchEvent`, `MatchReducer` | A match, what can happen to it (moves, timeouts, forfeits), and the one function that applies it. |
| `TopicCategory`, `PoliticalParty`, `PartyBossCatalog`, `PartyChronicleEngine`, `Prompts`, `DebatePromptsExpansion`, `DebateResponses`, `AlignmentQuiz` | Seven political categories, per-category bases, the 8 satirical 1920s political parties & qualification engine, the 8 Ballyhoo Party Bosses (`Chappelle Groans` through `Sabrinta Carpetbags`) with Rive-ready `CandidateLook` casts and 10 Rival Grudge / Awkward Friends matchup banners, the deterministic Society Page seasonal chronicle & Boss Approval Stamp engine, the turn schedule (5-of-7 with sitting-out priority), 119 written prompts (17 per category) with multi-variant loyalty & dual-alignment rebuttals and reveal punchlines, and the 21-question blind quiz. |
| `PartyElection`, `FriendMatchPolicy` | Seasonal Party General Election (10,000-bps 3-tier Electoral College with Hamilton apportionment, 25-bps `multiplierRank` hysteresis, progressive voter units, underdog/frontrunner awards, Bo3 `+450` cap, Cabinet Score & tie-breakers, anti-carpetbagger switch rules, and 4-phase cross-party matchmaker) plus 5-layer friend match guardrails and 27-character vowel-free invite codes. Tunable numbers live in `PartyElectionConfig` and `FriendMatchConfig`. |
| `ComputerOpponent` | The four computer strategies and the seeded random generator. |
| `RatingSystem`, `RematchSeries`, `PlayerStats` | Pure integer/basis-point handicap rating & 30s computer fallback stakes, Double Down (2×) / REALPOLITIK (3×) Best-of-3 rematch ladder, and O(1) incremental player stats & 10-match privacy-gated report cards. |
| `CandidateLook`, `CosmeticCatalog`, `TintGamut`, `StageCatalog`, `PassCatalog`, `ObjectMastery` | Extensible 13-slot mix-and-match look (6 shared head domes, 8 ears, 5 1920s editorial eyes, 9 noses/Full Beak, 6 standalone mouths + 8 body/wearable slots including `white_gloves` and 14 Wave 2B/2C animated cutouts, parametric `bodyBuild` `lanky`/`classic`/`stout`, 19 15-bone emotes, 8 1-tap `CandidateArchetypePreset`s, `unhingedRandom`, backward-compatible species-default head sub-slot inheritance, per-item 3 curated `CosmeticColorPreset`s + dual Base/Shading custom ink), integer `TintGamut` editorial + harmonized shading + WCAG AAA (`>= 7.0:1`) curtain guardrails, modular `StageLook`, 20-stage Dual-Track Election Pass (`20,000 EXP`, explicit Free/Paid claiming, Morning Edition daily & Bo3 series bonuses, Vault Special offer states), 4-tier Printing Press `ObjectMastery` (`0/3/8/15` wearables, `10` Stage Curtain Ink), and honest validation. |

Why the rules are fair, with the exact balance table, is in
[docs/design.md](../../docs/design.md).

## State

- A match is a `MatchState` value. The only way to change one is
  `MatchReducer.reduce(state:event:)`, which returns the next state and, when a turn resolves, a
  `TurnResolution`. The fields that change are `internal(set)`, so code outside this package
  cannot edit a match.
- The reducer is synchronous. It throws `MatchError` for a move it refuses (finished match,
  repeated move, wrong turn, locked slice) and never repairs one.
- Hand a player `state.visibleState(for: seat)`, not the state. It reads as "you" and "opponent"
  and says only whether the opponent has picked, never what.
- Time and randomness arrive as arguments (`clock:`, `using: &rng`). The same seed replays the
  same match.

## Data

- Every type is `Codable`, `Hashable` and `Sendable`. They are saved on devices and sent to the
  server as they are.
- Scores are whole half-points (`Int`). RuleSet v6 uses the 3-tier Horseshoe (`Extremes > Mainstream > Moderate > Extremes`), Conviction Clashes (`Lib vs Con`, `Rad vs Rea`), `+1%` Authentic Mirror tie-breakers, Mirror-Nemesis betrayal, `-1%` Flip-Flop on shuttered slices, and a `50% / 50%` poll tug-of-war (`100 / 100` half-points, `200 = 100%`, base `5%` = `10` hp, personal `+-1%` = `+-2` hp, party `+-1%` = `+-2` hp, `100%` sweep or mathematical knockout). Legacy v5 dual scoring (`2 / 4 / 6` hp, First to 15) and v3/v4 distance scoring (`4 / 2 / 1`) remain supported for replays. No `Double` appears anywhere in the package.
- Tunable numbers live in `RuleSet`, never as literals in the reducer. `RuleSet` carries a
  `version`; raise `currentVersion` when a rule or default changes, so saved and sent rule sets
  can be told apart.
  Election and friend-match numbers live in their own two configs, not in `RuleSet`.
- Raw values and ids are data: ideology numbers, category names, part names, prompt and quiz ids.
  Add new ones. Never rename or renumber one that has shipped.
- `CandidateLook` keeps part names as strings and reports the ones it does not know through
  `unknownParts`. Nothing swaps an unknown part for a default.

## Adding to it

- A rule: add a field with a default to `RuleSet`, read it in `Scoring` or the reducer, and write
  the test that fails without it.
- Prompts or quiz questions: add rows to the tables in `Prompts` or `AlignmentQuiz` with new ids.
- Anything that needs UI, storage, a network or the current time belongs in another package.

## Testing

```bash
swift test --package-path Packages/GameCore
```

Tests use Swift Testing, one suite per area. `NashBalanceTests` proves the balance table in the
design notes with exact integer arithmetic; if a scoring change breaks it, the design changed.
