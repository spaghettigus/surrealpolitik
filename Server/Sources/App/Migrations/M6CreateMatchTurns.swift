public struct M6CreateMatchTurns: SQLMigration {
  public init() {}

  let table = "match_turns"

  let statements = [
    """
    CREATE TABLE match_turns (
      match_id             uuid NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
      turn_index           smallint NOT NULL CHECK (turn_index >= 0),
      is_sudden_death      boolean NOT NULL,
      category             text NOT NULL,
      prompt_id            text,
      opened_epoch         integer NOT NULL,
      opened_at            timestamptz NOT NULL,
      deadline_at          timestamptz NOT NULL CHECK (deadline_at > opened_at),
      p1_move              smallint CHECK (p1_move BETWEEN 0 AND 4),
      p2_move              smallint CHECK (p2_move BETWEEN 0 AND 4),
      p1_latency_ms        integer CHECK (p1_latency_ms >= 0),
      p2_latency_ms        integer CHECK (p2_latency_ms >= 0),
      resolved_at          timestamptz,
      p1_delta_half_points smallint,
      p2_delta_half_points smallint,
      p1_total_half_points integer,
      p2_total_half_points integer,
      p1_anchor_after      smallint CHECK (p1_anchor_after BETWEEN 0 AND 4),
      p2_anchor_after      smallint CHECK (p2_anchor_after BETWEEN 0 AND 4),
      PRIMARY KEY (match_id, turn_index),
      CONSTRAINT match_turns_resolved_shape CHECK (
        (resolved_at IS NULL
           AND num_nonnulls(p1_delta_half_points, p2_delta_half_points, p1_total_half_points,
                            p2_total_half_points, p1_anchor_after, p2_anchor_after) = 0
           AND num_nonnulls(p1_move, p2_move) <= 1)
        OR (resolved_at IS NOT NULL
           AND num_nulls(p1_delta_half_points, p2_delta_half_points, p1_total_half_points,
                         p2_total_half_points, p1_anchor_after, p2_anchor_after) = 0))
    )
    """,
    """
    CREATE UNIQUE INDEX match_turns_one_open_per_match ON match_turns (match_id) WHERE resolved_at IS NULL
    """,
    """
    CREATE INDEX match_turns_open_deadline_idx ON match_turns (deadline_at) WHERE resolved_at IS NULL
    """,
  ]
}
