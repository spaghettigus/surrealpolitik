# Server

Vapor 4 + Postgres 17 backend for online matches. `ServerRuntime` owns and orders the parts:

- `Connections`: one `ClientConnectionHandler` per socket, reading its messages in one loop.
- `Matchmaking`: `MatchmakerActor` pairs queued players by rating.
- `Rooms`: one `MatchRoomActor` per live match, found through `RoomRegistry`.
- `Store`, `Migrations`, `Auth`: durable matches, the schema, and session-token lookup.

Routes: `WS /v1/ws` (needs `Authorization: Bearer`), `GET /healthz/live`, `GET /healthz/ready`.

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

`--env production` has no defaults for credentials or host, and refuses TCP without TLS.

Tests drop and truncate tables, so they refuse a database whose name does not end in `_test`. Two
runs on one database disturb each other; give each its own `SURREALPOLITIK_DB_NAME`.

## Testing

Timers run on `TestClock`: advance the clock, never sleep. Most engine suites use
`InMemoryMatchStore`. `Gate5Tests` runs the assembled server on Postgres: scripted matches compared
with a local `MatchReducer` run, restart and handoff between two servers, and what the opponent can
see before a turn is revealed.

## How a match stays correct

- A room reduces and assigns its state before anything suspends. One outbox then commits each write
  before sending the messages that depend on it.
- One server owns a match at a time, by `room_epoch`. A refused or repeatedly failing write closes
  the room and its sockets with `4001`; reconnecting takes the match over and rebuilds it.
- `NOTIFY` only makes a superseded room stop sooner. The epoch fence is what keeps it from writing.
- The shown timer leaves out the grace period. While a turn has yet to open, `opensInMs` counts down
  and `remainingMs` stays at the full limit.
- Shutdown empties the queue (`4002`), commits and closes rooms (`4001`), then closes idle sockets
  (`4002`), all before Vapor stops the database pool.

## Using the store

- Reduce through `MatchReducer` first, then write. Postgres keeps the rows; it never judges a turn.
- Build the room's `MatchState` from the profiles in `CreatedMatchRecord`, not from the ones sent to
  `createMatch`: only the scheduled categories are stored, and `MatchRebuilder` replays from those.
- `PostgresMatchStore` takes a closure, `{ app.db(.psql) }`, so operations spread across event loops.
- `InMemoryMatchStore` is the fake for actor tests. `StoreTests` runs each contract against both.
