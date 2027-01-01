/// Expand-only pre-store security & reliability hardening migration:
/// - `user_suspensions` (keyed by HMAC-SHA256 of Apple `sub` so bans survive account deletion)
/// - `users.apple_sub_hmac`, `users.bases_json`, `users.bases_updated_at`
/// - Anonymized `player_reports` retention (`reported_user_id` nullable + `ON DELETE SET NULL`)
/// - `user_sessions.absolute_expires_at` + active/expiry indexes
/// - `apple_revocations.dead_lettered_at` / `dead_letter_reason`
/// - Partial scrub indexes on `match_players`, `seasonal_hall_of_fame`, and `seasonal_cabinet`
public struct M20PreStoreSecurityAndHardening: SQLMigration {
  public init() {}

  let table = "user_suspensions"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    // Canonical lock order: users first, then dependent tables, then match_players.
    "LOCK TABLE users IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE user_sessions IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE player_reports IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE apple_revocations IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE match_players IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_cabinet IN ACCESS EXCLUSIVE MODE",
    """
    CREATE TABLE user_suspensions (
      subject_hmac bytea PRIMARY KEY
        CONSTRAINT user_suspensions_hmac_len_ck CHECK (octet_length(subject_hmac) = 32),
      reason       text NOT NULL
        CONSTRAINT user_suspensions_reason_len_ck CHECK (char_length(reason) BETWEEN 1 AND 500),
      suspended_at timestamptz NOT NULL DEFAULT now(),
      expires_at   timestamptz,
      lifted_at    timestamptz,
      CONSTRAINT user_suspensions_expires_after_ck CHECK (expires_at IS NULL OR expires_at > suspended_at)
    )
    """,
    """
    ALTER TABLE users
      ADD COLUMN apple_sub_hmac bytea
        CONSTRAINT users_apple_sub_hmac_len_ck CHECK (apple_sub_hmac IS NULL OR octet_length(apple_sub_hmac) = 32),
      ADD COLUMN bases_json jsonb
        CONSTRAINT users_bases_json_obj_ck CHECK (bases_json IS NULL OR jsonb_typeof(bases_json) = 'object'),
      ADD COLUMN bases_updated_at timestamptz
    """,
    """
    CREATE INDEX users_apple_sub_hmac_idx
      ON users (apple_sub_hmac)
      WHERE apple_sub_hmac IS NOT NULL
    """,
    """
    ALTER TABLE player_reports
      ALTER COLUMN reported_user_id DROP NOT NULL,
      DROP CONSTRAINT player_reports_reported_user_id_fkey,
      ADD CONSTRAINT player_reports_reported_user_id_fkey
        FOREIGN KEY (reported_user_id) REFERENCES users(id) ON DELETE SET NULL,
      ADD COLUMN reported_subject_hmac bytea
        CONSTRAINT player_reports_subject_hmac_len_ck CHECK (reported_subject_hmac IS NULL OR octet_length(reported_subject_hmac) = 32),
      ADD COLUMN reported_username_snapshot text,
      ADD COLUMN anonymized_at timestamptz
    """,
    """
    CREATE INDEX player_reports_subject_hmac_idx
      ON player_reports (reported_subject_hmac)
      WHERE reported_subject_hmac IS NOT NULL
    """,
    """
    ALTER TABLE user_sessions
      ADD COLUMN absolute_expires_at timestamptz
    """,
    """
    CREATE INDEX user_sessions_user_active_idx
      ON user_sessions (user_id, created_at DESC)
      WHERE revoked_at IS NULL
    """,
    """
    CREATE INDEX user_sessions_expires_at_idx
      ON user_sessions (expires_at)
    """,
    """
    ALTER TABLE apple_revocations
      ADD COLUMN dead_lettered_at timestamptz,
      ADD COLUMN dead_letter_reason text
        CONSTRAINT apple_revocations_dead_letter_reason_len_ck CHECK (dead_letter_reason IS NULL OR char_length(dead_letter_reason) <= 500)
    """,
    """
    CREATE INDEX apple_revocations_dead_letter_idx
      ON apple_revocations (dead_lettered_at)
      WHERE dead_lettered_at IS NOT NULL
    """,
    """
    CREATE INDEX match_players_anon_scrub_idx
      ON match_players (match_id)
      WHERE user_id IS NULL
        AND computer_difficulty IS NULL
        AND is_active = false
        AND (stage_look IS NOT NULL OR party_id IS NOT NULL OR party_bases IS NOT NULL
             OR party_mult_rank_at_match IS NOT NULL OR party_votes_delta IS NOT NULL)
    """,
    """
    CREATE INDEX hall_anon_scrub_idx
      ON seasonal_hall_of_fame (season_id, rank)
      WHERE user_id IS NULL
        AND (stage_look IS NOT NULL OR party_id IS NOT NULL
             OR cabinet_role IS NOT NULL OR cabinet_score IS NOT NULL)
    """,
    """
    CREATE INDEX cabinet_anon_scrub_idx
      ON seasonal_cabinet (season_id, cabinet_role)
      WHERE user_id IS NULL
        AND (final_elo IS NOT NULL OR look IS NOT NULL OR stage_look IS NOT NULL
             OR party_id IS NOT NULL OR cabinet_score IS NOT NULL)
    """,
  ]

  let revertStatements = [
    "DROP INDEX IF EXISTS cabinet_anon_scrub_idx",
    "DROP INDEX IF EXISTS hall_anon_scrub_idx",
    "DROP INDEX IF EXISTS match_players_anon_scrub_idx",
    "DROP INDEX IF EXISTS apple_revocations_dead_letter_idx",
    """
    ALTER TABLE apple_revocations
      DROP CONSTRAINT IF EXISTS apple_revocations_dead_letter_reason_len_ck,
      DROP COLUMN IF EXISTS dead_letter_reason,
      DROP COLUMN IF EXISTS dead_lettered_at
    """,
    "DROP INDEX IF EXISTS user_sessions_expires_at_idx",
    "DROP INDEX IF EXISTS user_sessions_user_active_idx",
    """
    ALTER TABLE user_sessions
      DROP COLUMN IF EXISTS absolute_expires_at
    """,
    "DROP INDEX IF EXISTS player_reports_subject_hmac_idx",
    """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM user_suspensions) THEN
        RAISE EXCEPTION 'Refusing to revert M20 while user_suspensions contains rows';
      END IF;
      IF EXISTS (SELECT 1 FROM player_reports WHERE reported_user_id IS NULL) THEN
        RAISE EXCEPTION 'Refusing to revert M20 while anonymized player_reports rows exist';
      END IF;
    END $$
    """,
    """
    ALTER TABLE player_reports
      DROP CONSTRAINT IF EXISTS player_reports_subject_hmac_len_ck,
      DROP COLUMN IF EXISTS anonymized_at,
      DROP COLUMN IF EXISTS reported_username_snapshot,
      DROP COLUMN IF EXISTS reported_subject_hmac,
      DROP CONSTRAINT IF EXISTS player_reports_reported_user_id_fkey,
      ALTER COLUMN reported_user_id SET NOT NULL,
      ADD CONSTRAINT player_reports_reported_user_id_fkey
        FOREIGN KEY (reported_user_id) REFERENCES users(id) ON DELETE CASCADE
    """,
    "DROP INDEX IF EXISTS users_apple_sub_hmac_idx",
    """
    ALTER TABLE users
      DROP CONSTRAINT IF EXISTS users_bases_json_obj_ck,
      DROP CONSTRAINT IF EXISTS users_apple_sub_hmac_len_ck,
      DROP COLUMN IF EXISTS bases_updated_at,
      DROP COLUMN IF EXISTS bases_json,
      DROP COLUMN IF EXISTS apple_sub_hmac
    """,
    "DROP TABLE IF EXISTS user_suspensions",
  ]
}
