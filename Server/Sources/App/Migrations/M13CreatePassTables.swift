/// Adds Content Pass ownership/progress tables (`user_passes`, `user_active_pass`,
/// `pass_match_credits`) and expand-only stage columns (`matches.stage_host_seat`,
/// `match_players.stage_look`).
///
/// Reserved slot M13 leaves M11–M12 untouched for parallel deploy work.
public struct M13CreatePassTables: SQLMigration {
  public init() {}

  let table = "user_passes"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    // Acquire locks in canonical order (matches -> match_players -> users) so M13 never deadlocks
    // against live match-finish transactions during zero-downtime migration runs.
    "LOCK TABLE matches, match_players, users IN ACCESS EXCLUSIVE MODE",
    """
    CREATE TABLE user_passes (
      user_id         uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      season_id       text NOT NULL CHECK (char_length(season_id) BETWEEN 3 AND 32),
      owns_pass       boolean NOT NULL DEFAULT false,
      owns_completion boolean NOT NULL DEFAULT false,
      earned_points   integer NOT NULL DEFAULT 0 CHECK (earned_points >= 0),
      purchased_at    timestamptz,
      completed_at    timestamptz,
      updated_at      timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (user_id, season_id),
      CONSTRAINT user_passes_completion_requires_pass CHECK (NOT owns_completion OR owns_pass),
      CONSTRAINT user_passes_purchased_shape CHECK (NOT owns_pass OR purchased_at IS NOT NULL),
      CONSTRAINT user_passes_completed_shape CHECK (NOT owns_completion OR completed_at IS NOT NULL)
    )
    """,
    """
    CREATE TABLE user_active_pass (
      user_id          uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      active_season_id text NOT NULL CONSTRAINT user_active_pass_season_id_check CHECK (char_length(active_season_id) BETWEEN 3 AND 32),
      updated_at       timestamptz NOT NULL DEFAULT now()
    )
    """,
    """
    CREATE TABLE pass_match_credits (
      user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      match_id       uuid NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
      season_id      text NOT NULL CHECK (char_length(season_id) BETWEEN 3 AND 32),
      points_awarded integer NOT NULL CHECK (points_awarded >= 0),
      credited_at    timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (user_id, match_id)
    )
    """,
    """
    ALTER TABLE matches
      ADD COLUMN stage_host_seat smallint
      CONSTRAINT matches_stage_host_seat_check CHECK (stage_host_seat IS NULL OR stage_host_seat IN (1, 2))
    """,
    """
    ALTER TABLE match_players
      ADD COLUMN stage_look jsonb
      CONSTRAINT match_players_stage_look_check CHECK (stage_look IS NULL OR jsonb_typeof(stage_look) = 'object')
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE matches, match_players, users IN ACCESS EXCLUSIVE MODE",
    "ALTER TABLE match_players DROP COLUMN IF EXISTS stage_look",
    "ALTER TABLE matches DROP COLUMN IF EXISTS stage_host_seat",
    "DROP TABLE IF EXISTS pass_match_credits",
    "DROP TABLE IF EXISTS user_active_pass",
    "DROP TABLE IF EXISTS user_passes",
  ]
}
