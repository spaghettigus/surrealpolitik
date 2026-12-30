/// Expand-only migration adding political party affiliation and pruned per-match party bases
/// to `users`, `match_players`, and `seasonal_hall_of_fame` (scrubbed on consent withdrawal
/// and account deletion).
public struct M18AddPoliticalParties: SQLMigration {
  public init() {}

  let table = "users"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE match_players IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE users IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    """
    ALTER TABLE match_players
      ADD COLUMN party_id text,
      ADD COLUMN party_bases jsonb
        CONSTRAINT match_players_party_bases_check
        CHECK (party_bases IS NULL OR jsonb_typeof(party_bases) = 'object')
    """,
    """
    ALTER TABLE users
      ADD COLUMN party_id text
    """,
    """
    ALTER TABLE seasonal_hall_of_fame
      ADD COLUMN party_id text
        CONSTRAINT seasonal_hall_of_fame_party_scrubbed_check
        CHECK (user_id IS NOT NULL OR party_id IS NULL)
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE match_players IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE users IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    """
    ALTER TABLE match_players
      DROP COLUMN IF EXISTS party_bases,
      DROP COLUMN IF EXISTS party_id
    """,
    """
    ALTER TABLE users
      DROP COLUMN IF EXISTS party_id
    """,
    """
    ALTER TABLE seasonal_hall_of_fame
      DROP COLUMN IF EXISTS party_id
    """,
  ]
}
