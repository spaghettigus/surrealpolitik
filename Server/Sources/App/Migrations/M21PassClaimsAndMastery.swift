/// Expand-only Dual-Track 20-Stage Election Pass & Printing Press Object Mastery migration:
/// - `pass_claimed_rewards`: durable per-(user, season, track, level) ledger of explicitly claimed
///   Free and Paid stage unlocks. `claimed_via_pass` distinguishes Free claims reopened post-season
///   via a Paid Pass (gated on live `owns_pass`) from in-season Free claims (owned forever).
/// - `pass_daily_bonus_dates`: once-per-UTC-day per-player Morning Edition first-debate EXP guard.
/// - `pass_season_offers`: server-driven offer state (`active`, `vault_closed`, `special_reoffer`)
///   enabling Vault Special re-offers of past seasons without shipping a client update.
/// - `user_item_mastery`: compact per-(user, item_key) completed human debate counters powering
///   the 4-tier Printing Press Object Mastery ladder (`0/3/8/15` wearables, `10` Stage Curtain Ink).
public struct M21PassClaimsAndMastery: SQLMigration {
  public init() {}

  let table = "pass_claimed_rewards"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    """
    CREATE TABLE pass_claimed_rewards (
      user_id          uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      season_id        text NOT NULL
        CONSTRAINT pass_claimed_rewards_season_id_ck CHECK (char_length(season_id) BETWEEN 3 AND 32),
      track            text NOT NULL
        CONSTRAINT pass_claimed_rewards_track_ck CHECK (track IN ('free', 'paid')),
      level            smallint NOT NULL
        CONSTRAINT pass_claimed_rewards_level_ck CHECK (level BETWEEN 1 AND 100),
      claimed_via_pass boolean NOT NULL DEFAULT false,
      claimed_at       timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (user_id, season_id, track, level)
    )
    """,
    """
    CREATE TABLE pass_daily_bonus_dates (
      user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      season_id      text NOT NULL
        CONSTRAINT pass_daily_bonus_season_id_ck CHECK (char_length(season_id) BETWEEN 3 AND 32),
      bonus_date     date NOT NULL,
      awarded_points integer NOT NULL
        CONSTRAINT pass_daily_bonus_points_ck CHECK (awarded_points > 0),
      awarded_at     timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (user_id, bonus_date)
    )
    """,
    """
    CREATE TABLE pass_season_offers (
      season_id         text PRIMARY KEY
        CONSTRAINT pass_season_offers_season_id_ck CHECK (char_length(season_id) BETWEEN 3 AND 32),
      offer_state       text NOT NULL DEFAULT 'active'
        CONSTRAINT pass_season_offers_state_ck CHECK (offer_state IN ('active', 'vault_closed', 'special_reoffer')),
      special_starts_at timestamptz,
      special_ends_at   timestamptz,
      updated_at        timestamptz NOT NULL DEFAULT now(),
      CONSTRAINT pass_season_offers_window_ck CHECK (
        (offer_state <> 'special_reoffer')
        OR (special_starts_at IS NOT NULL AND special_ends_at IS NOT NULL AND special_ends_at > special_starts_at)
      )
    )
    """,
    """
    CREATE TABLE user_item_mastery (
      user_id       uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      item_key      text NOT NULL
        CONSTRAINT user_item_mastery_key_ck CHECK (char_length(item_key) BETWEEN 3 AND 96),
      debates_count integer NOT NULL DEFAULT 0
        CONSTRAINT user_item_mastery_count_ck CHECK (debates_count >= 0),
      updated_at    timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (user_id, item_key)
    )
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE pass_claimed_rewards, pass_daily_bonus_dates, pass_season_offers, user_item_mastery IN ACCESS EXCLUSIVE MODE",
    """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM pass_claimed_rewards) THEN
        RAISE EXCEPTION 'Refusing to revert M21 while pass_claimed_rewards contains rows';
      END IF;
      IF EXISTS (SELECT 1 FROM pass_daily_bonus_dates) THEN
        RAISE EXCEPTION 'Refusing to revert M21 while pass_daily_bonus_dates contains rows';
      END IF;
      IF EXISTS (SELECT 1 FROM pass_season_offers) THEN
        RAISE EXCEPTION 'Refusing to revert M21 while pass_season_offers contains rows';
      END IF;
      IF EXISTS (SELECT 1 FROM user_item_mastery) THEN
        RAISE EXCEPTION 'Refusing to revert M21 while user_item_mastery contains rows';
      END IF;
    END $$
    """,
    "DROP TABLE IF EXISTS user_item_mastery",
    "DROP TABLE IF EXISTS pass_season_offers",
    "DROP TABLE IF EXISTS pass_daily_bonus_dates",
    "DROP TABLE IF EXISTS pass_claimed_rewards",
  ]
}
