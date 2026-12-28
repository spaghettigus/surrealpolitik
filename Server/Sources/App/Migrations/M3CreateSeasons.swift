public struct M3CreateSeasons: SQLMigration {
  public init() {}

  let table = "seasons"

  let statements = [
    """
    CREATE TABLE seasons (
      id                 text PRIMARY KEY CHECK (id ~ '^[0-9]{4}-Q[1-4]$'),
      starts_at          timestamptz NOT NULL,
      ends_at            timestamptz NOT NULL CHECK (ends_at > starts_at),
      reset_completed_at timestamptz,
      CONSTRAINT seasons_no_overlap EXCLUDE USING gist (tstzrange(starts_at, ends_at, '[)') WITH &&)
    )
    """
  ]
}
