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

## 2. Integer half-points and the exact Nash balance table

All scores are stored and summed as exact integer half-points (`Int`) rather than `Double`. Dividing by 2 happens only at display time.

| Circular distance from own base | Win value (points) | Stored half-points |
|---|---|---|
| `0` (own base) | `2.0` (`2x`) | `4` |
| `1` or `4` mod 5 (adjacent) | `1.0` (`1x`) | `2` |
| `2` or `3` mod 5 (opposite) | `0.5` (`0.5x`) | `1` |
| Tie or loss | `0.0` | `0` |

Integer half-points eliminate floating-point rounding drift in totals, tie checks, sudden-death transitions, and minimax proofs.

Because each candidate scores more when winning near their own base, the circular gap between bases creates a small per-turn advantage. Define:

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

1. **Bases must lock before pairing in multiplayer.** Gaps `1` and `2` carry a real expected edge (`1/13` and `2/31` points per turn). If one player could see the opponent's base before picking their own, they could always counter-pick a favorable gap. Locking bases before matchmaking and revealing them together removes that advantage.
2. **Gap-0 optimal play ignores the `0.5x` options.** When both candidates share a base, neither optimal strategy ever puts weight on `moderate` or `conservative` (the two opposite, `0.5x` ideologies). That is a direct result of the `4 / 2 / 1` payoff weights, not a bug.

`NashBalanceTests` in `Packages/GameCore/Tests/GameCoreTests/NashBalanceTests.swift` verifies minimax optimality for all 25 `(yourBase, theirBase)` pairs with zero floating-point math. Using exact integer cross-multiplication (`weightedDiffSum * valDen >= valNum * yourSum` and `<= valNum * theirSum`), it proves that your optimal mix guarantees at least the table value against every pure opponent pick, and their optimal mix holds you to at most the table value against every pure pick of yours.

## 3. Why `GameCore` is separate

`Packages/GameCore` is an isolated Swift 6 package with zero external dependencies and no UI, server, or database imports:

- **Pure value types:** `Ideology`, `RuleSet`, `Scoring`, `MatchState`, `MatchEvent`, and `TurnResolution` are immutable value types (`struct`, `enum`) conforming to `Sendable` and `Codable`.
- **Deterministic synchronous reducer:** `MatchReducer.reduce(state:event:)` is a pure `state + event -> state` transition with no hidden side effects, making turn secrecy, ties, sudden death, and timeouts trivial to test exhaustively.
- **Injected clock and randomness:** `TurnTimer` accepts any Swift `Clock`, and `ComputerOpponent` accepts any `RandomNumberGenerator` (paired with `SeededRandomNumberGenerator`), so identical seeds replay identical matches.
- **Cross-platform (macOS and Linux):** Keeping `GameCore` free of Apple UI frameworks lets it compile and test on Linux today, so the iOS app and the future multiplayer server share one authoritative rules engine.
