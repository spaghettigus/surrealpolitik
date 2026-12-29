import Fluent

public struct M9CreateAuthNoncesAndRevocations: SQLMigration {
  public init() {}

  let table = "auth_nonces"

  let statements = [
    """
    CREATE TABLE auth_nonces (
      nonce_hash bytea PRIMARY KEY CHECK (octet_length(nonce_hash) = 32),
      expires_at timestamptz NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """,
    """
    CREATE INDEX auth_nonces_expires_at_idx ON auth_nonces (expires_at)
    """,
    """
    CREATE TABLE apple_revocations (
      id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      refresh_token_enc bytea NOT NULL,
      token_key_version smallint NOT NULL,
      attempts          integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
      next_attempt_at   timestamptz NOT NULL DEFAULT now(),
      created_at        timestamptz NOT NULL DEFAULT now()
    )
    """,
    """
    CREATE INDEX apple_revocations_next_attempt_at_idx ON apple_revocations (next_attempt_at)
    """,
  ]

  public func revert(on database: any Database) async throws {
    try await run(
      [
        "DROP TABLE IF EXISTS apple_revocations",
        "DROP TABLE IF EXISTS auth_nonces",
      ],
      on: database
    )
  }
}
