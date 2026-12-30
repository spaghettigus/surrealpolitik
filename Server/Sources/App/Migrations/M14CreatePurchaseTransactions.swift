/// Adds `purchase_transactions` for server-verified StoreKit 2 non-consumable receipts
/// ($2.99 Content Pass and optional $9.99 Pass Completion) and App Store Server Notifications V2
/// refund/revocation/reversal tracking.
///
/// `user_id` uses `ON DELETE SET NULL` so deleting an account removes PII while preserving
/// the anonymous transaction ledger; restoring purchases on a new account cleanly rebinds an
/// active unowned transaction without allowing cross-account sharing.
public struct M14CreatePurchaseTransactions: SQLMigration {
  public init() {}

  let table = "purchase_transactions"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE users, user_passes IN ACCESS EXCLUSIVE MODE",
    """
    CREATE TABLE purchase_transactions (
      original_transaction_id text PRIMARY KEY
        CONSTRAINT purchase_transactions_original_id_check CHECK (char_length(original_transaction_id) BETWEEN 1 AND 128),
      transaction_id          text NOT NULL
        CONSTRAINT purchase_transactions_txn_id_check CHECK (char_length(transaction_id) BETWEEN 1 AND 128),
      user_id                 uuid REFERENCES users(id) ON DELETE SET NULL,
      product_id              text NOT NULL
        CONSTRAINT purchase_transactions_product_id_check CHECK (char_length(product_id) BETWEEN 3 AND 128),
      season_id               text NOT NULL
        CONSTRAINT purchase_transactions_season_id_check CHECK (char_length(season_id) BETWEEN 3 AND 32),
      purchase_kind           text NOT NULL
        CONSTRAINT purchase_transactions_kind_check CHECK (purchase_kind IN ('pass', 'completion')),
      environment             text NOT NULL
        CONSTRAINT purchase_transactions_environment_check CHECK (environment IN ('Production', 'Sandbox', 'Xcode')),
      status                  text NOT NULL
        CONSTRAINT purchase_transactions_status_check CHECK (status IN ('active', 'revoked')),
      app_account_token       uuid,
      purchased_at            timestamptz NOT NULL,
      revoked_at              timestamptz,
      signed_at               timestamptz NOT NULL DEFAULT now(),
      updated_at              timestamptz NOT NULL DEFAULT now(),
      CONSTRAINT purchase_transactions_revoked_shape CHECK (
        (status <> 'active' OR revoked_at IS NULL) AND
        (status <> 'revoked' OR revoked_at IS NOT NULL)
      )
    )
    """,
    """
    CREATE INDEX purchase_transactions_user_season_idx
      ON purchase_transactions (user_id, season_id)
      WHERE user_id IS NOT NULL
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE users, purchase_transactions, user_passes IN ACCESS EXCLUSIVE MODE",
    """
    DO $$ BEGIN
      IF EXISTS (SELECT 1 FROM purchase_transactions) THEN
        RAISE EXCEPTION 'M14 revert refused: purchase_transactions ledger cannot be rebuilt';
      END IF;
    END $$
    """,
    "DROP TABLE IF EXISTS purchase_transactions",
  ]
}
