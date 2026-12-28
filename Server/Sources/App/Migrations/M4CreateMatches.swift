public struct M4CreateMatches: SQLMigration {
  public init() {}

  let table = "matches"

  let statements = [
    """
    CREATE TABLE matches (
      id             uuid PRIMARY KEY,
      season_id      text NOT NULL REFERENCES seasons(id),
      status         text NOT NULL CHECK (status IN ('in_progress','finished')),
      room_epoch     integer NOT NULL DEFAULT 1 CHECK (room_epoch >= 1),
      owner_instance uuid NOT NULL,
      rules_version  integer NOT NULL,
      rules          jsonb NOT NULL,     -- GameCore.RuleSet, millisecond limit
      schedule       jsonb NOT NULL,     -- GameCore.TopicSchedule, all prompts
      reveal_ms      integer NOT NULL CHECK (reveal_ms >= 0),
      grace_ms       integer NOT NULL CHECK (grace_ms >= 0),
      outcome        text CHECK (outcome IN ('p1_win','p2_win','draw')),
      end_reason     text CHECK (end_reason IN ('completed','forfeit_quit','forfeit_missed_turns','double_forfeit','voided')),
      started_at     timestamptz NOT NULL,
      finished_at    timestamptz,
      CONSTRAINT matches_rules_version_ck CHECK ((rules->>'version')::integer = rules_version),
      CONSTRAINT matches_finished_shape CHECK (
        (status = 'in_progress' AND outcome IS NULL AND end_reason IS NULL AND finished_at IS NULL) OR
        (status = 'finished' AND outcome IS NOT NULL AND end_reason IS NOT NULL
           AND end_reason IN ('completed','forfeit_quit','forfeit_missed_turns','double_forfeit')
           AND finished_at IS NOT NULL) OR
        -- Ended by the store because it could not be rebuilt. No result, so never rated.
        (status = 'finished' AND outcome IS NULL AND end_reason IS NOT NULL
           AND end_reason = 'voided' AND finished_at IS NOT NULL))
    )
    """,
    """
    CREATE INDEX matches_in_progress_season_idx ON matches (season_id) WHERE status = 'in_progress'
    """,
    """
    CREATE INDEX matches_season_finished_idx ON matches (season_id, finished_at)
    """,
  ]
}
