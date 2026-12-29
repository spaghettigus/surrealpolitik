import Fluent

public struct M8AlterUsersForAuth: SQLMigration {
  public init() {}

  let table = "users"

  let statements = [
    """
    ALTER TABLE users
      ADD COLUMN apple_sub text,
      ADD COLUMN apple_refresh_token_enc bytea,
      ADD COLUMN apple_token_key_version smallint,
      ADD COLUMN username_changed_at timestamptz,
      ADD COLUMN bases_consent_version smallint,
      ADD COLUMN bases_consent_at timestamptz,
      ADD CONSTRAINT users_apple_sub_shape
        CHECK (apple_sub IS NULL OR char_length(apple_sub) BETWEEN 1 AND 255),
      ADD CONSTRAINT users_apple_token_shape
        CHECK ((apple_refresh_token_enc IS NULL) = (apple_token_key_version IS NULL)),
      ADD CONSTRAINT users_username_shape
        CHECK (username IS NULL OR username ~ '^[A-Za-z][A-Za-z0-9_]{2,15}$'),
      ADD CONSTRAINT users_consent_shape
        CHECK ((bases_consent_version IS NULL) = (bases_consent_at IS NULL))
    """,
    """
    CREATE UNIQUE INDEX users_apple_sub_key ON users (apple_sub) WHERE apple_sub IS NOT NULL
    """,
  ]

  public func revert(on database: any Database) async throws {
    try await run(
      [
        "DROP INDEX IF EXISTS users_apple_sub_key",
        """
        ALTER TABLE users
          DROP CONSTRAINT IF EXISTS users_apple_sub_shape,
          DROP CONSTRAINT IF EXISTS users_apple_token_shape,
          DROP CONSTRAINT IF EXISTS users_username_shape,
          DROP CONSTRAINT IF EXISTS users_consent_shape,
          DROP COLUMN IF EXISTS apple_sub,
          DROP COLUMN IF EXISTS apple_refresh_token_enc,
          DROP COLUMN IF EXISTS apple_token_key_version,
          DROP COLUMN IF EXISTS username_changed_at,
          DROP COLUMN IF EXISTS bases_consent_version,
          DROP COLUMN IF EXISTS bases_consent_at
        """,
      ],
      on: database
    )
  }
}
