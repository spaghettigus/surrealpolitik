public struct M2CreateUserSessions: SQLMigration {
  public init() {}

  let table = "user_sessions"

  let statements = [
    """
    CREATE TABLE user_sessions (
      id         uuid PRIMARY KEY,
      user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      token_hash bytea NOT NULL UNIQUE CHECK (octet_length(token_hash) = 32),  -- SHA-256 of opaque token
      created_at timestamptz NOT NULL,
      expires_at timestamptz NOT NULL CHECK (expires_at > created_at),
      revoked_at timestamptz
    )
    """,
    """
    CREATE INDEX user_sessions_user_idx ON user_sessions (user_id)
    """,
  ]
}
