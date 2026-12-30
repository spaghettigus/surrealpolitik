/// Adds expand-only `seasonal_hall_of_fame.stage_look` so Hall of Fame showcases preserve
/// each placed candidate's equipped debate stage & UI theme alongside their avatar look
/// (scrubbed to NULL on account deletion).
public struct M15AddHallOfFameStageLook: SQLMigration {
  public init() {}

  let table = "seasonal_hall_of_fame"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    """
    ALTER TABLE seasonal_hall_of_fame
      ADD COLUMN stage_look jsonb
      CONSTRAINT seasonal_hall_of_fame_stage_look_check CHECK (stage_look IS NULL OR jsonb_typeof(stage_look) = 'object')
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    "ALTER TABLE seasonal_hall_of_fame DROP COLUMN IF EXISTS stage_look",
  ]
}
