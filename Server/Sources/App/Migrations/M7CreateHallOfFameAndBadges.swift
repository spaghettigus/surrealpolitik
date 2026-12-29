/// Season results. Registered after M10, so it keeps its number without reordering older ones.
public struct M7CreateHallOfFameAndBadges: SQLMigration {
  public init() {}

  let table = "seasonal_hall_of_fame"

  // `seasonal_hall_of_fame.user_id` has no `ON DELETE` action on purpose: deleting a user without
  // scrubbing their place first fails with 23503.
  let statements = [
    """
    CREATE TABLE seasonal_hall_of_fame (
      season_id  text NOT NULL REFERENCES seasons(id),
      rank       integer NOT NULL CHECK (rank BETWEEN 1 AND 100),
      user_id    uuid REFERENCES users(id),
      final_elo  integer CHECK (final_elo >= 0),
      look       jsonb CHECK (look IS NULL OR jsonb_typeof(look) = 'object'),
      PRIMARY KEY (season_id, rank),
      CONSTRAINT hall_one_rank_per_user UNIQUE (season_id, user_id),
      CONSTRAINT hall_scrubbed_shape CHECK (
        (user_id IS NOT NULL AND final_elo IS NOT NULL) OR
        (user_id IS NULL AND final_elo IS NULL AND look IS NULL))
    )
    """,
    """
    CREATE INDEX hall_user_idx ON seasonal_hall_of_fame (user_id) WHERE user_id IS NOT NULL
    """,
    """
    CREATE TABLE user_badges (
      user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      season_id  text NOT NULL REFERENCES seasons(id),
      badge      text NOT NULL CHECK (badge IN ('season_champion','season_podium','season_top_ten')),
      awarded_at timestamptz NOT NULL,
      PRIMARY KEY (user_id, season_id)
    )
    """,
  ]

  var revertStatements: [String] {
    [
      """
      DO $$ BEGIN
        IF EXISTS (SELECT 1 FROM seasonal_hall_of_fame) THEN
          RAISE EXCEPTION 'M7 revert refused: season results cannot be rebuilt';
        END IF;
      END $$
      """,
      "DROP TABLE user_badges",
      "DROP TABLE seasonal_hall_of_fame",
    ]
  }
}
