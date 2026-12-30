/// Expand-only migration adding political party affiliation and pruned per-match party bases
/// to `users`, `match_players`, and `seasonal_hall_of_fame` (scrubbed on consent withdrawal
/// and account deletion).
public struct M18AddPoliticalParties: SQLMigration {
  public init() {}

  let table = "users"

  let statements = [
    """
    ALTER TABLE users
      ADD COLUMN party_id text
    """,
    """
    ALTER TABLE match_players
      ADD COLUMN party_id text,
      ADD COLUMN party_bases jsonb
    """,
    """
    ALTER TABLE seasonal_hall_of_fame
      ADD COLUMN party_id text
    """,
  ]

  let revertStatements = [
    """
    ALTER TABLE seasonal_hall_of_fame
      DROP COLUMN IF EXISTS party_id
    """,
    """
    ALTER TABLE match_players
      DROP COLUMN IF EXISTS party_bases,
      DROP COLUMN IF EXISTS party_id
    """,
    """
    ALTER TABLE users
      DROP COLUMN IF EXISTS party_id
    """,
  ]
}
