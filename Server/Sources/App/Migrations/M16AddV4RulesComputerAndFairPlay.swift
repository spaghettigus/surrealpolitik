/// Expand-only migration adding v4 rules auto-pick flags, Best-of-3 series/stakes metadata,
/// server-hosted computer match columns, and fair-play cooldown & handicap counters.
public struct M16AddV4RulesComputerAndFairPlay: SQLMigration {
  public init() {}

  let table = "matches"

  let statements = [
    """
    ALTER TABLE matches
      ADD COLUMN series_id uuid,
      ADD COLUMN series_game smallint NOT NULL DEFAULT 1
        CONSTRAINT matches_series_game_ck CHECK (series_game BETWEEN 1 AND 3),
      ADD COLUMN stakes_multiplier smallint NOT NULL DEFAULT 1
        CONSTRAINT matches_stakes_multiplier_ck CHECK (stakes_multiplier BETWEEN 1 AND 3),
      ADD COLUMN is_computer_match boolean NOT NULL DEFAULT false
    """,
    """
    CREATE INDEX matches_series_idx ON matches (series_id) WHERE series_id IS NOT NULL
    """,
    """
    ALTER TABLE match_players
      ADD COLUMN computer_difficulty text
        CONSTRAINT match_players_computer_difficulty_ck CHECK (computer_difficulty IN ('easy','medium','hard')),
      DROP CONSTRAINT match_players_active_shape,
      ADD CONSTRAINT match_players_active_shape CHECK (
        NOT is_active OR ((user_id IS NOT NULL OR computer_difficulty IS NOT NULL) AND bases IS NOT NULL)
      ),
      ADD CONSTRAINT match_players_human_xor_computer CHECK (
        NOT (user_id IS NOT NULL AND computer_difficulty IS NOT NULL)
      )
    """,
    """
    ALTER TABLE match_turns
      ADD COLUMN p1_is_auto_pick boolean NOT NULL DEFAULT false,
      ADD COLUMN p2_is_auto_pick boolean NOT NULL DEFAULT false
    """,
    """
    ALTER TABLE users
      ADD COLUMN season_computer_net_gain integer NOT NULL DEFAULT 0,
      ADD COLUMN season_human_matches integer NOT NULL DEFAULT 0
        CONSTRAINT users_season_human_matches_ck CHECK (season_human_matches >= 0),
      ADD COLUMN season_human_wins integer NOT NULL DEFAULT 0
        CONSTRAINT users_season_human_wins_ck CHECK (season_human_wins >= 0),
      ADD COLUMN lifetime_human_matches integer NOT NULL DEFAULT 0
        CONSTRAINT users_lifetime_human_matches_ck CHECK (lifetime_human_matches >= 0),
      ADD COLUMN abandon_streak smallint NOT NULL DEFAULT 0
        CONSTRAINT users_abandon_streak_ck CHECK (abandon_streak >= 0),
      ADD COLUMN queue_cooldown_until timestamptz
    """,
    """
    UPDATE users u
    SET lifetime_human_matches = sub.cnt
    FROM (
      SELECT mp.user_id, count(*)::integer AS cnt
      FROM match_players mp
      JOIN matches m ON m.id = mp.match_id
      WHERE m.status = 'finished'
        AND m.end_reason <> 'double_forfeit'
        AND m.end_reason IS DISTINCT FROM 'voided'
        AND mp.user_id IS NOT NULL
      GROUP BY mp.user_id
    ) sub
    WHERE u.id = sub.user_id
    """,
  ]

  let revertStatements = [
    """
    DO $$ BEGIN
      IF EXISTS (SELECT 1 FROM match_players WHERE computer_difficulty IS NOT NULL) THEN
        RAISE EXCEPTION 'M16 revert refused: computer seats exist';
      END IF;
    END $$;
    """,
    """
    ALTER TABLE users
      DROP COLUMN IF EXISTS queue_cooldown_until,
      DROP COLUMN IF EXISTS abandon_streak,
      DROP COLUMN IF EXISTS lifetime_human_matches,
      DROP COLUMN IF EXISTS season_human_wins,
      DROP COLUMN IF EXISTS season_human_matches,
      DROP COLUMN IF EXISTS season_computer_net_gain
    """,
    """
    ALTER TABLE match_turns
      DROP COLUMN IF EXISTS p2_is_auto_pick,
      DROP COLUMN IF EXISTS p1_is_auto_pick
    """,
    """
    ALTER TABLE match_players
      DROP CONSTRAINT IF EXISTS match_players_human_xor_computer,
      DROP CONSTRAINT IF EXISTS match_players_active_shape,
      ADD CONSTRAINT match_players_active_shape CHECK (NOT is_active OR (user_id IS NOT NULL AND bases IS NOT NULL)),
      DROP COLUMN IF EXISTS computer_difficulty
    """,
    "DROP INDEX IF EXISTS matches_series_idx",
    """
    ALTER TABLE matches
      DROP COLUMN IF EXISTS is_computer_match,
      DROP COLUMN IF EXISTS stakes_multiplier,
      DROP COLUMN IF EXISTS series_game,
      DROP COLUMN IF EXISTS series_id
    """,
  ]
}
