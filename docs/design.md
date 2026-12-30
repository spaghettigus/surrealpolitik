# Design Notes

## 1. The rule that makes the circle fair

The five ideologies sit in a circle indexed `0` through `4`:

| Index | Ideology |
|---|---|
| `0` | `radical` |
| `1` | `liberal` |
| `2` | `moderate` |
| `3` | `conservative` |
| `4` | `reactionary` |

Matchups follow one modular rule: ideology `i` defeats `(i + 1) mod 5` and `(i + 3) mod 5`.

- `radical (0)` defeats `liberal (1)` and `conservative (3)`.
- `liberal (1)` defeats `moderate (2)` and `reactionary (4)`.
- `moderate (2)` defeats `conservative (3)` and `radical (0)`.
- `conservative (3)` defeats `reactionary (4)` and `liberal (1)`.
- `reactionary (4)` defeats `radical (0)` and `moderate (2)`.

The full 5x5 matchup table (`W` = row defeats column, `L` = row loses to column, `-` = same pick, no score):

| Pick | Radical | Liberal | Moderate | Conservative | Reactionary |
|---|---|---|---|---|---|
| **Radical** | - | W | L | W | L |
| **Liberal** | L | - | W | L | W |
| **Moderate** | W | L | - | W | L |
| **Conservative** | L | W | L | - | W |
| **Reactionary** | W | L | W | L | - |

Every distinct pair has exactly one winner, and every ideology wins 2 matchups and loses 2 matchups. There are no mutual wins and no deadlocks.

## 2. Spinning 3-option pinwheel and multi-category strategy

A standard v4 match spans all 5 topic categories with 3 visible questions each (15 standard turns, first to `12.0` points / 24 half-points wins immediately), followed by up to 3 sudden-death turns if tied.

- **Per-category bases:** Each candidate holds a separate 2x base for every topic category (`CategoryBaseProfile`), calibrated through the 15-question Alignment Quiz (3 dilemmas per category across all 5 ideologies) and saved per account.
- **3-active-option dial window:** Each seat maintains its own `currentAnchor: Ideology`, starting on Turn 1 at that seat's base for Topic 1. On any turn, only the 3 adjacent slices `[anchor - 1, anchor, anchor + 1]` (mod 5) are playable; the opposite 2 slices are locked. Submitting an out-of-window pick throws `MatchError.ideologyOutOfRange`.
- **Wheel rotation:** Choosing a slice spins your wheel so that pick becomes your next turn's `currentAnchor`. An auto-pick or missed turn leaves your anchor unchanged.
- **Lookahead planning:** Because all 5 topic categories, all 15 prompts, and both candidates' 2x bases are visible in the Debate Roadmap from Turn 1, players must balance winning the current turn against steering their anchor toward their 2x base before the next topic begins.
- **Rematch Ladder:** Completed human matches (and free offline Practice) unlock **Double Down (2× stakes)** with fresh non-repeating prompts, and a 1–1 tie unlocks **REALPOLITIK (3× winner-take-all)**.

## 3. Integer half-points and the exact Nash balance table

All scores are stored and summed as exact integer half-points (`Int`) rather than `Double`. Dividing by 2 happens only at display time.

| Circular distance from own base | Win value (points) | Stored half-points |
|---|---|---|
| `0` (own base) | `2.0` (`2x`) | `4` |
| `1` or `4` mod 5 (adjacent) | `1.0` (`1x`) | `2` |
| `2` or `3` mod 5 (opposite) | `0.5` (`0.5x`) | `1` |
| Tie or loss | `0.0` | `0` |

Integer half-points eliminate floating-point rounding drift in totals, tie checks, sudden-death transitions, and minimax proofs.

Because each candidate scores more when winning near their own base, the circular gap between bases creates a small per-turn advantage in unconstrained play. Define:

```text
gap = (theirBase - yourBase) mod 5
```

With your base fixed at `radical` (and all other bases obtained by rotating the circle), the exact zero-sum Nash equilibrium value (your expected points minus theirs per turn, in standard points) and exact rational mixed strategies are:

| Gap | Value (points/turn) | Your optimal mix (`radical` to `reactionary`) | Their optimal mix (`radical` to `reactionary`) |
|---|---|---|---|
| `0` | `0` | `1, 1, 0, 0, 2` (over `4`) | `1, 1, 0, 0, 2` (over `4`) |
| `1` | `1/13` | `10, 7, 0, 0, 9` (over `26`) | `5, 2, 0, 0, 6` (over `13`) |
| `2` | `2/31` | `7, 12, 8, 0, 4` (over `31`) | `6, 9, 27, 20, 0` (over `62`) |
| `3` | `-2/31` | `27, 20, 0, 6, 9` (over `62`; mirror of gap `2`) | `8, 0, 4, 7, 12` (over `31`) |
| `4` | `-1/13` | `2, 0, 0, 6, 5` (over `13`; mirror of gap `1`) | `7, 0, 0, 9, 10` (over `26`) |

Two consequences follow directly from this table:

1. **Bases must lock before pairing in multiplayer.** Gaps `1` and `2` carry a real expected edge (`1/13` and `2/31` points per turn). Locking category bases before matchmaking and revealing them together prevents counter-picking.
2. **Every 3-slice dial window carries strictly positive Nash weight.** `NashBalanceTests` verifies minimax optimality for all 25 `(yourBase, theirBase)` pairs with exact integer cross-multiplication and confirms that restricting optimal weights to any 3-slice anchor window always retains positive total weight across all 125 `(yourBase, theirBase, anchor)` triples.

## 4. Architecture and Rive character rigs

- **`Packages/GameCore`:** Pure Swift 6 value types (`Ideology`, `RuleSet` with explicit `version` and millisecond timer storage, `TopicSchedule`, `CategoryBaseProfile`, `AlignmentQuiz`, `CandidateLook` with 9 mix-and-match slots + `CosmeticCatalog` + `unknownParts` validation, `MatchState`, `MatchReducer`, `ComputerOpponent`). Zero external dependencies; builds and tests on macOS and Linux so the app and multiplayer server share one authoritative engine.
- **`Packages/GameUI`:** `@MainActor` SwiftUI screens using an injectable `SurrealpolitikTheme`, isolated behind `AvatarView` and `RiveAvatarEngine` (`RiveRuntime 6.32.1`). All four base species (split across 9 live slots) plus Pass #1 specialty items live inside one unified composite `candidate.riv` rig cached once on a shared `Worker` (`CandidateVM` Data Binding contract: `pose`, `head`, `arms`, `legs`, `body`, `outfit`, `hair`, `hat`, `glasses`, `lapel`, `accessoryTint`, `mirrored`, `reduceMotion`, `shout`, `winFlourish`, `loseWince`). Swapping any slot, silk color, pose, or reaction mutates the active `ViewModelInstance` in place with zero player rebuilds. `CandidateLook` surfaces a visible `"UNKNOWN PART"` fallback for any unrecognized part name.

## 5. Multiplayer, Elo seasons, meta reports, and deployment

- **`Packages/GameWire` & `Packages/GameClient`:** Versioned HTTP and WebSocket DTOs (`GameWire`, `currentConsentVersion = 2` disclosing 5-of-5 topics and 10-match Rival Report Cards) are imported internally by `GameClient`, which exposes public client types so `GameUI` never imports `GameWire`. `GameClient` owns Sign in with Apple auth, account management, reconnect state machine, arrival-anchored turn deadlines, 30s Clockwork Automaton queue fallback, rematch windows, personal stats, rival profiles, and Apple Guideline 1.2 report/block endpoints.
- **`Packages/GameUI` Debate Stagecraft:** `DebateView` integrates the top HUD into `PlaybillMarqueeHeader`, uncovers the modular proscenium arch and tucked wing curtains below it, suspends the player's equipped 1920s Debate Sign (`hanging_sign`, `expanding_curtain`, or `marquee_banner`) during active turns, and seats the Brass Pinwheel on a flat-beveled Orchestra-Pit Apron Deck beneath stationary candidates and podiums.
- **`Server/`:** Vapor 4 + Postgres 17 server running authoritative turn timers, rating-bracket matchmaking, Elo ratings (K=32, floor 0, 0 change on double forfeit), quarterly UTC season rollover with queue hold, Top 100 seasonal Standings (minimum 5 rated matches), archived Hall of Fame podiums with `Former Candidate` preservation on account deletion, highest-tier seasonal badges, and signed-in Meta Reports (5x5 matchup matrix, base loyalty, 17-bucket pick speed, and popular wardrobe parts gated at 10 distinct players) isolated on a dedicated 1-connection `.reports` pool.
- **`infra/`:** Terraform (`~> 1.11` / `google ~> 7.22`) provisioning Cloud Run Gen2 and Cloud SQL Postgres 17 with zero secret values in Terraform state.
