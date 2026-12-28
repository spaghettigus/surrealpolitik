public struct M5CreateMatchPlayers: SQLMigration {
  public init() {}

  let table = "match_players"

  let statements = [
    """
    CREATE TABLE match_players (
      match_id    uuid NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
      seat        smallint NOT NULL CHECK (seat IN (1, 2)),
      user_id     uuid REFERENCES users(id) ON DELETE SET NULL,
      is_active   boolean NOT NULL,
      bases       jsonb,                 -- scheduled categories only
      look        jsonb,
      half_points integer NOT NULL DEFAULT 0 CHECK (half_points >= 0),
      elo_before  integer,               -- rating used for pairing
      elo_after   integer,               -- Phase 8
      PRIMARY KEY (match_id, seat),
      CONSTRAINT match_players_distinct_users UNIQUE (match_id, user_id),
      CONSTRAINT match_players_active_shape CHECK (NOT is_active OR (user_id IS NOT NULL AND bases IS NOT NULL))
    )
    """,
    """
    CREATE UNIQUE INDEX match_players_one_active_per_user ON match_players (user_id) WHERE is_active
    """,
    """
    CREATE INDEX match_players_user_idx ON match_players (user_id, match_id)
    """,
  ]
}
