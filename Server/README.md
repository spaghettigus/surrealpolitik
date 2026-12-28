# Server

Vapor 4 + Postgres 17 backend. So far: the schema (`Sources/App/Migrations`), session-token
lookup (`Auth`), and durable match storage (`Store`).

## Running

The connection comes from `SURREALPOLITIK_DB_HOST`, `_PORT`, `_USER`, `_PASSWORD` and `_NAME`;
the defaults in `DatabaseSettings.swift` match the local development container.

    swift run Run migrate
    swift test

Tests drop and truncate tables, so they refuse a database whose name does not end in `_test`.

## Using the store

- Reduce through `MatchReducer` first, then write. Postgres keeps the rows; it never judges a turn.
- Build the room's `MatchState` from the profiles in `CreatedMatchRecord`, not from the ones sent to
  `createMatch`: only the scheduled categories are stored, and `MatchRebuilder` replays from those.
- `PostgresMatchStore` takes a closure, `{ app.db(.psql) }`, so operations spread across event loops.
- `InMemoryMatchStore` is the fake for actor tests. `StoreTests` runs each contract against both.
