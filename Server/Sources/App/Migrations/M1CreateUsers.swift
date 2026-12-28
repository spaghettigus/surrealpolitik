public struct M1CreateUsers: SQLMigration {
  public init() {}

  let table = "users"

  let statements = [
    """
    CREATE TABLE users (
      id                 uuid PRIMARY KEY,
      username           text,
      current_season_elo integer NOT NULL DEFAULT 1200 CHECK (current_season_elo >= 0),
      lifetime_best_elo  integer NOT NULL DEFAULT 1200 CHECK (lifetime_best_elo >= 0),
      look               jsonb CHECK (look IS NULL OR jsonb_typeof(look) = 'object'),
      created_at         timestamptz NOT NULL,
      updated_at         timestamptz NOT NULL
    )
    """,
    """
    CREATE UNIQUE INDEX users_username_lower_key ON users (lower(username)) WHERE username IS NOT NULL
    """,
  ]
}
