/// Creates `player_report_cards`, `player_rating_history`, `player_reports`, and `player_blocks`.
public struct M17CreateReportCardsAndModeration: SQLMigration {
  public init() {}

  let table = "player_report_cards"

  let statements = [
    """
    CREATE TABLE player_report_cards (
      user_id     uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      accumulator jsonb NOT NULL,
      updated_at  timestamptz NOT NULL
    )
    """,
    """
    CREATE TABLE player_rating_history (
      id                uuid PRIMARY KEY,
      user_id           uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      season_id         text NOT NULL REFERENCES seasons(id),
      match_id          uuid NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
      rating_after      integer NOT NULL
        CONSTRAINT player_rating_history_rating_ck CHECK (rating_after >= 0),
      delta             integer NOT NULL,
      stakes_multiplier smallint NOT NULL DEFAULT 1
        CONSTRAINT player_rating_history_stakes_ck CHECK (stakes_multiplier BETWEEN 1 AND 3),
      recorded_at       timestamptz NOT NULL
    )
    """,
    """
    CREATE INDEX player_rating_history_user_idx ON player_rating_history (user_id, recorded_at DESC)
    """,
    """
    CREATE TABLE player_reports (
      id               uuid PRIMARY KEY,
      reporter_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
      reported_user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      reason           text NOT NULL
        CONSTRAINT player_reports_reason_ck CHECK (reason IN ('inappropriate_username','abusive_behavior','cheating')),
      details          text
        CONSTRAINT player_reports_details_len_ck CHECK (details IS NULL OR char_length(details) <= 1000),
      created_at       timestamptz NOT NULL,
      CONSTRAINT player_reports_no_self CHECK (reporter_user_id IS NULL OR reporter_user_id <> reported_user_id),
      CONSTRAINT player_reports_unique_pair_reason UNIQUE (reporter_user_id, reported_user_id, reason)
    )
    """,
    """
    CREATE TABLE player_blocks (
      blocker_user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      blocked_user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      created_at      timestamptz NOT NULL,
      PRIMARY KEY (blocker_user_id, blocked_user_id),
      CONSTRAINT player_blocks_no_self CHECK (blocker_user_id <> blocked_user_id)
    )
    """,
  ]

  let revertStatements = [
    "DROP TABLE IF EXISTS player_blocks",
    "DROP TABLE IF EXISTS player_reports",
    "DROP TABLE IF EXISTS player_rating_history",
    "DROP TABLE IF EXISTS player_report_cards",
  ]
}
