# Design Notes

The iOS app and the Linux Vapor 4 server judge every debate through the same [`Packages/GameCore`](../Packages/GameCore/README.md) reducer. Scores, poll swings, Elo updates, Electoral College apportionment, and CFR+ strategy weights are pure `Int` arithmetic (half-points and basis points, with zero `Double` or `Float` types anywhere in `GameCore/Sources/`), so a match replayed from Turn 0 on either platform lands on the exact same state.

## 1. RuleSet v6: Three-Tier Horseshoe and 50/50 Poll Tug-of-War

Five ideologies sit on a fixed compass dial indexed `0` through `4`:

| Index | Ideology | Horseshoe Tier | Mirror-Nemesis |
|---|---|---|---|
| `0` | `radical` | `.extreme` | `reactionary` |
| `1` | `liberal` | `.mainstream` | `conservative` |
| `2` | `moderate` | `.moderate` | `nil` (none) |
| `3` | `conservative` | `.mainstream` | `liberal` |
| `4` | `reactionary` | `.extreme` | `radical` |

### Matchup Resolution (`horseshoeMatchup(against:)`)

- **Extremes (`radical`, `reactionary`) defeat Mainstream (`liberal`, `conservative`).**
- **Mainstream (`liberal`, `conservative`) defeat `moderate`.**
- **`moderate` defeats Extremes (`radical`, `reactionary`).**
- **Conviction Clash (`liberal` vs `conservative`, `radical` vs `reactionary`):** Same-tier opposites go to the candidate with the strictly higher net conviction modifier (`personal + party + flipFlop`); equal net modifiers deadlock (`0 / 0`).
- **Authentic Mirror (`pick1 == pick2`):** Identical picks award `+1%` (`2` half-points) to the candidate with the strictly higher net conviction modifier; equal net modifiers deadlock (`0 / 0`).

### Exact Integer Half-Point Poll Math

All scores are stored as exact `Int` half-points so RuleSet v6 poll shares (`0...200` = `0%...100%`) and legacy v3-v5 replays share one exact representation without floating-point drift.

- **Starting poll:** `100 / 100` half-points (`50% / 50%`). Strict zero-sum invariant: `p1HalfPoints + p2HalfPoints == 200`.
- **Base win swing:** `10` half-points (`5%`).
- **Personal stance modifier:** `+2` hp (`+1%`) on exact match with your arena stance; `-2` hp (`-1%`) on Mirror-Nemesis betrayal (`radical <-> reactionary`, `liberal <-> conservative`; `moderate` never betrays).
- **Political Party modifier:** `+2` hp (`+1%`) on exact match with your party's arena stance; `-2` hp (`-1%`) on Mirror-Nemesis betrayal.
- **Shuttered Flip-Flop tax:** Your 3 adjacent slices `[anchor - 1, anchor, anchor + 1]` (mod 5) play at zero tax. Picking either far shuttered slice is legal (`allowFlipFlop = true`), teleports `currentAnchor` there, and applies `-2` hp (`-1%`) to your net modifier and win swing (floored at `2` hp = `1%`; standard/clash swings span `2%` to `7%`).
- **Immediate finishes:** A match ends before Turn 15 on a **100% Landslide Sweep** (`200 / 0`) or **Mathematical Knockout** (`abs(p1HalfPoints - 100) > remainingStandardTurns * 14`). Tied after 15 turns triggers up to 3 sudden-death turns before a draw.

### Multi-Arena Schedule, Blind Quiz, and 8 Political Parties

Seven political arenas (`Taxes & Currency`, `Labor & Infrastructure`, `Speech & Culture`, `Power & Courts`, `Borders & Empire`, `Land & Industry`, `Health & Welfare`) back 119 authored prompts (17 per arena). Each match draws 5 of 7 arenas with 3 visible questions per arena (15 standard turns). Best-of-3 rematch games (`Double Down 2x` and `REALPOLITIK 3x`) prioritize the 2 arenas that sat out while excluding every prompt already played.

A blind 21-question satire quiz (3 questions per arena, deterministically shuffled answer order, zero ideology labels shown while answering) computes all 7 personal stances and unlocks qualifying parties from 8 mixed-ideology Political Parties (`Witches & Stitches`, `Taurine Thicknecks`, `Honest Hairplugs`, `Bleached Brass`, `Eyes Wide Shut`, `Prairie Pansies`, `Crypto Keepers`, `Horned Up`). Online matchmaking validates `PoliticalPartyCatalog.strictResolve(partyId:for:)` server-side so players cannot queue under an unqualified party. Custom Friend Challenges let players pick any known party for that round only without touching their seasonal affiliation and award `0` Electoral Votes.

## 2. Equilibrium Math and Legacy Replay Preservation

- **Dual-Alignment CFR+ Solver (`ComputerOpponent.optimalDualWeights`):** Runs pure-integer 64-round alternating CFR+ over both RuleSet v5 cyclic payoffs and RuleSet v6 Horseshoe payoffs for any `(yourBase, yourPartyBase, theirBase, theirPartyBase)` quadruple. `Track3DPartiesAndV5ScoringTests` checks that worst-case exploitability on v5 stays `<= 250` milli-half-points across the 125-case `(myBase, oppBase, myParty)` slice (`oppParty == oppBase`), and `RuleSetV6HorseshoeAndPollTests` verifies v6 Horseshoe weight divergence and poll bounds.
- **Historical RuleSet Replay (`v3`, `v4`, `v5`):** `RuleSet` carries an explicit `version` (currently `6`). Legacy `Ideology.defeats(_:)` (`i` defeats `(i + 1) % 5` and `(i + 3) % 5`), v3/v4 distance half-points (`4 / 2 / 1`), and v5 First-to-15 dual scoring (`2 / 4 / 6` hp) stay intact so persisted matches always replay cleanly through `MatchReducer`.

For legacy v3/v4 distance scoring (`gap = (theirBase - yourBase) mod 5`), `NashBalanceTests` proves exact rational minimax optimality across all 25 `(yourBase, theirBase)` pairs with integer cross-multiplication:

| Gap | Value (points/turn) | Your optimal mix (`radical` to `reactionary`) | Their optimal mix (`radical` to `reactionary`) |
|---|---|---|---|
| `0` | `0` | `1, 1, 0, 0, 2` (over `4`) | `1, 1, 0, 0, 2` (over `4`) |
| `1` | `1/13` | `10, 7, 0, 0, 9` (over `26`) | `5, 2, 0, 0, 6` (over `13`) |
| `2` | `2/31` | `7, 12, 8, 0, 4` (over `31`) | `6, 9, 27, 20, 0` (over `62`) |
| `3` | `-2/31` | `27, 20, 0, 6, 9` (over `62`) | `8, 0, 4, 7, 12` (over `31`) |
| `4` | `-1/13` | `2, 0, 0, 6, 5` (over `13`) | `7, 0, 0, 9, 10` (over `26`) |

Because base matchups carry real asymmetry, stances and party selection lock before pairing and are revealed together only after both players are matched (pruned on the wire to the 5 drawn arenas).

## 3. Rating Ladder, Party Elections, and Anti-Abuse Guardrails

- **Active-Winner Rating Ladder (`RatingSystem`):** Starts at `1200`, floor `0`, quarterly compression halfway to `1200`, luck-bounded expected score `[22%, 78%]` (`[2_200, 7_800]` bps), early `< 5`-match calibration dampener (`>= +7`), and an active-winner seasonal bonus (`>= 10` human matches at `>= 55%` win rate).
- **30-Second Automaton Fallback:** After 30s in public queue, players can pick Easy (`+1/-4`), Medium (`+3/-5`), or Hard (`+6/-6`) computer matches. Five invariants hold strictly: smallest rated human win (`>= +7`) outranks Hard (`+6`), net computer gain caps at `+30`/season, offline Practice is unrated, computer matches are excluded from Standings / Hall of Fame / Badges / Meta Reports / Report Cards / Pass EXP, and the computer reads only `PlayerVisibleMatchState`.
- **8-Party General Election (`PartyElection`):** 1,000.0 Electoral Votes (`10,000` bps) allocated across 3 tiers with Hamilton apportionment, `25`-bps hysteresis on tie-breaking ranks, progressive voter units, anti-carpetbagger switch rules (grace switch, Day-7 frontrunner embargo, 14-day filing freeze), and anonymous rollup folding on party switches or account deletion so historical totals never drift.
- **Turn Timeouts and Fast-Forward:** Online turns run on a 20-second server clock with middle-slice (`currentAnchor`) auto-picks flagged `isAutoPick = true` (excluded from stats, Meta Reports, and Pass credit). Two consecutive auto-picks trigger fast-forward resolution when the opponent picks so an absent player cannot stall a debate, and finishing a match while consecutively absent counts as a forfeit loss (`forfeitMissedTurns`).

## 4. Wire Secrecy, Reconnect, and Server Fencing

- **Strict Package Boundary:** `Packages/GameWire` defines versioned HTTP and WebSocket payloads (`protocolVersion = 3`, `currentConsentVersion = 3`). Every file in `Packages/GameClient` imports it with `internal import GameWire` and exposes public domain types so `Packages/GameUI` never couples to wire DTOs.
- **Unrepresentable Pending Picks:** `WireProjector` projects `MatchState` per seat ("you" and "opponent") and emits only `opponentHasLocked: Bool` until both players submit and `TurnResolution` commits.
- **Single-Socket Reconnect (`GameClient`):** `ReconnectStateMachine` is a pure synchronous reducer enforcing `openSocketCount == 0` in idle states, full-jitter exponential backoff (`0.5s` to `8s`) within a 60-second match budget, arrival-anchored `ContinuousClock` deadlines, and client-initiated `10s` ping / `5s` pong liveness.
- **Epoch Fencing and Replay Checksums (`Server`):** PostgreSQL 18 is the truth; room actors are caches. Every match write runs `SELECT 1 FROM matches WHERE id=$1 AND room_epoch=$2 AND status='in_progress' FOR UPDATE` inside the same transaction. Zero rows fences out the stale room (`4001` close), and takeover bumps `room_epoch` and replays persisted turns through `MatchRebuilder` from Turn 0 (treating stored totals and deltas as checksums).
- **Zero-Downtime Deploys:** Serving boots claim a monotonic `server_deploy_generation` and publish `deploy|<gen>` over a dedicated `PostgresConnection.listen` channel. Older revisions answer `503` on `/healthz/ready` and `/v1/ws`, flush outboxes, close active sockets (`4001`), and hand clients over cleanly.
- **Isolated Analytics and StoreKit Verification:** Standings, Electoral College snapshots, Hall of Fame, and Meta Reports run on a dedicated 1-connection `.reports` pool (`REPEATABLE READ, READ ONLY`, `statement_timeout = '5s'`, single-flight `LeagueCache`). Non-expiring Election Pass purchases verify StoreKit 2 `x5c` ES256 JWS chains against pinned Apple Root CA G3 certificates and handle App Store Server Notifications V2 refunds and revocations idempotently.

## 5. Unified Rive Rig, Stagecraft, and Audio

- **Unified Composite `candidate.riv` (`1.44 MiB`, `RiveRuntime 6.32.1`):** All 6 head domes (`boar`, `vulture`, `octopus`, `elephant`, `human`, `equine`), 13 wearable slots (100 items, including free `"none"` options for `body`, `ears`, `nose`, `hair`, `hat`, `glasses`, `lapel`), 19 15-bone emotes, 8 Party Boss signature gags, and parametric body builds (`lanky`, `classic`, `stout`) live inside one cached `candidate.riv` binary (`41` mounted artboards, `42` rigid split-pin limb segments, `0` skinned meshes, `13.63 MiB` / `14.29 MB` decoded RGBA VRAM). Every wardrobe, build, or emote change mutates the retained `ViewModelInstance` in place with zero player rebuilds.
- **Deterministic Rig Compilation:** `Assets/RiveSrc/candidate/build_modular_rig.py` compiles byte-identical RML verified on double-compile, with `0.0000%` Reduce Motion pixel drift, canonical eye-bridge alignment across all 6 head domes, and `V10RansomUnmirrorLayer` counter-flipping so prop text reads left-to-right on both seats.
- **Stagecraft and Audio (`GameUI`):** Screens share a 5-plane modular WebP theater (`Standard Broadsheet`, `Parlor Emerald Speakeasy`, `Midnight Grand Opera`) with WCAG AAA (`>= 7.0:1`) palette tokens and Reduce-Motion-gated SwiftUI Canvas stage gags. `AudioController` disk-streams 9 `.m4a` music assets via `AVAudioPlayer` (~1-2 MB RAM: a 5-track no-repeat debate shuffle-bag plus dedicated menu, queue, game-over, and stinger cues), mixes 24 SFX and 11 key-matched varispeed bell tones via `AVAudioEngine`, and recovers from `AVAudioSession` interruptions, route changes, and `mediaServicesWereReset`.
- **Infrastructure (`infra/`):** Terraform (`~> 1.11` / `google ~> 7.22`) provisions Cloud Run Gen2 (`max_instance_count = 1`), Cloud SQL PostgreSQL 18 over Unix domain sockets, quarterly Cloud Scheduler rollover jobs, Artifact Registry, and Secret Manager containers with zero secret values in Terraform configuration or state.
