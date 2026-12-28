# Server

Vapor 4 + Postgres 17 backend for online matches. `ServerRuntime` owns and orders the parts:

- `Connections`: one `ClientConnectionHandler` per socket, reading its messages in one loop.
  `ConnectionTracker` keeps one live socket per user; `WebSocketLimitHandler` enforces size limits.
- `Matchmaking`: `MatchmakerActor` pairs queued players by rating.
- `Rooms`: one `MatchRoomActor` per live match, found through `RoomRegistry`.
- `Store`, `Migrations`, `Auth`: durable matches, the schema, and session-token lookup.

| Route | Answers |
|---|---|
| `WS /v1/ws` | Upgrades a request with a valid `Authorization: Bearer` token. `401` without one, `503` while draining or when too many tokens are being looked up at once. |
| `GET /healthz/live` | The process is up. |
| `GET /healthz/ready` | Postgres answers and the server is not draining. |
| `GET /healthz/startup` | Postgres answers and the takeover listener is subscribed. Use it as the startup probe only. |

Messages are defined in `Packages/GameWire`; turns are judged by `Packages/GameCore`.

There is no sign-in yet. A request is accepted when the SHA-256 digest of its bearer token is in
`user_sessions`, unexpired and unrevoked, and nothing in the server creates those rows.

## Running

The repository README shows how to start Postgres 17. From this directory:

    swift run Run migrate
    swift run Run serve
    swift test

| Variable | Default outside production |
|---|---|
| `SURREALPOLITIK_DB_HOST` | `127.0.0.1` |
| `SURREALPOLITIK_DB_PORT` | `5439` |
| `SURREALPOLITIK_DB_USER` | `surrealpolitik` |
| `SURREALPOLITIK_DB_PASSWORD` | `surrealpolitik_local` |
| `SURREALPOLITIK_DB_NAME` | `surrealpolitik_dev`, or `surrealpolitik_test` under `swift test` |
| `SURREALPOLITIK_DB_TLS` | `disable` (`prefer` and `require` also work) |
| `SURREALPOLITIK_DB_SOCKET_PATH` | unset; when set, it replaces host, port and TLS |
| `SURREALPOLITIK_DB_POOL_SIZE` | `4` connections per event loop (1 to 64), in production too |
| `SURREALPOLITIK_DB_POOL_TIMEOUT_SECONDS` | `5` seconds to wait for a free one (1 to 60), in production too |

`--env production` has no defaults for credentials or host, and accepts TCP only with TLS
`require`. The server logs its event-loop count and pool size when it starts.

Tests drop and truncate tables, so they refuse a database whose name does not end in `_test`. Two
runs on one database disturb each other; give each its own `SURREALPOLITIK_DB_NAME`. The first test
that needs Postgres rebuilds the schema, so an edited migration is always the one under test.

## Testing

Timers run on `TestClock`: advance the clock, never sleep. Most engine suites use
`InMemoryMatchStore`. `ServerLimitTests` drives the real HTTP server with a bare TCP client that
ignores close frames and stops reading. `Gate5Tests` runs the assembled server on Postgres: scripted matches compared
with a local `MatchReducer` run, restart and handoff between two servers, and what the opponent can
see before a turn is revealed.

## How a match stays correct

- A room reduces and assigns its state before anything suspends. One outbox then commits each write
  before sending the messages that depend on it.
- One server owns a match at a time, by `room_epoch`. A refused or repeatedly failing write closes
  the room and its sockets with `4001`; reconnecting takes the match over and rebuilds it. A write
  that never reached Postgres is tried again after 100 ms and 400 ms.
- A match that cannot be rebuilt is voided: it ends without a result and both players are free. A
  match with a newer `rules_version` is left alone for the server that wrote it, so raise
  `RuleSet.currentVersion` whenever the shape of stored rules or schedules changes.
- A match message must carry the `matchId` it is about. Without it, or with another match's, the
  answer is `notInMatch`.
- `NOTIFY` only makes a superseded room stop sooner. The epoch fence is what keeps it from writing.
- The shown timer leaves out the grace period. While a turn has yet to open, `opensInMs` counts down
  and `remainingMs` stays at the full limit.
- Shutdown closes idle sockets (`4002`), then empties the queue (`4002`) and commits and closes
  rooms (`4001`) side by side, before Vapor stops the database pool. It has 7 seconds; whatever is
  still waiting on Postgres then has its sockets closed anyway.

## Sockets

- One live socket per user. A new one closes the last with `4003`.
- A message over 16 KiB, or in more than 64 fragments, closes the socket with `4005`.
- A client that stops reading is dropped once 256 KiB is waiting for it.
- A client that does not answer a close frame within 2 seconds is cut off.

The numbers are in `ConnectionConfig`.

## Using the store

- Reduce through `MatchReducer` first, then write. Postgres keeps the rows; it never judges a turn.
- Build the room's `MatchState` from the profiles in `CreatedMatchRecord`, not from the ones sent to
  `createMatch`: only the scheduled categories are stored, and `MatchRebuilder` replays from those.
- `PostgresMatchStore` takes a closure, `{ app.db(.psql) }`, so operations spread across event loops.
- `InMemoryMatchStore` is the fake for actor tests. `StoreTests` runs each contract against both.
