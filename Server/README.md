# Server

Vapor 4 + Postgres 17 backend for online matches. `ServerRuntime` owns and orders the parts:

- `Connections`: one `ClientConnectionHandler` per socket, reading its messages in one loop.
- `Matchmaking`: `MatchmakerActor` pairs queued players by rating.
- `Rooms`: one `MatchRoomActor` per live match, found through `RoomRegistry`.
- `Store`, `Migrations`, `Auth`: durable matches, the schema, and session-token lookup.

Routes: `WS /v1/ws` (needs `Authorization: Bearer`), `GET /healthz/live`, `GET /healthz/ready`.

## Running

The connection comes from `SURREALPOLITIK_DB_HOST`, `_PORT`, `_USER`, `_PASSWORD` and `_NAME`;
the defaults in `DatabaseSettings.swift` match the local development container.

    swift run Run migrate
    swift run Run serve
    swift test

Tests drop and truncate tables, so they refuse a database whose name does not end in `_test`.

Engine tests run on `TestClock` and `InMemoryMatchStore`: advance the clock, never sleep.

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
