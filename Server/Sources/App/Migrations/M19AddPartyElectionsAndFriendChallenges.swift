/// Expand-only migration adding seasonal Party General Election tables, snapshot cache,
/// anti-carpetbagger affiliations, anonymous vote rollups, Cabinet Hall of Fame metadata,
/// and stateless six-character friend challenges.
public struct M19AddPartyElectionsAndFriendChallenges: SQLMigration {
  public init() {}

  let table = "party_election_snapshots"

  let statements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE seasons IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE matches IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE match_players IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE users IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    """
    ALTER TABLE seasons
      ADD COLUMN winning_party_id text
    """,
    """
    ALTER TABLE matches
      ADD COLUMN match_origin smallint NOT NULL DEFAULT 0
        CONSTRAINT matches_origin_ck CHECK (match_origin IN (0, 1, 2)),
      ADD COLUMN election_context smallint NOT NULL DEFAULT 1
        CONSTRAINT matches_election_context_ck CHECK (election_context IN (0, 1, 2, 3)),
      ADD COLUMN series_vote_mult_bps integer NOT NULL DEFAULT 10000
        CONSTRAINT matches_series_vote_mult_bps_ck CHECK (series_vote_mult_bps IN (0, 10000, 15000, 20000)),
      ADD COLUMN friend_efficiency_bps integer NOT NULL DEFAULT 10000
        CONSTRAINT matches_friend_efficiency_bps_ck CHECK (friend_efficiency_bps BETWEEN 0 AND 10000),
      ADD COLUMN standings_snapshot_id bigint,
      ADD COLUMN p1_joined_at timestamptz,
      ADD COLUMN p2_joined_at timestamptz
    """,
    """
    UPDATE matches
    SET match_origin = 2,
        election_context = 0,
        series_vote_mult_bps = 0
    WHERE is_computer_match = true
    """,
    """
    ALTER TABLE match_players
      ADD COLUMN party_mult_rank_at_match smallint
        CONSTRAINT match_players_party_mult_rank_ck CHECK (party_mult_rank_at_match IS NULL OR party_mult_rank_at_match BETWEEN 1 AND 8),
      ADD COLUMN party_votes_delta integer
    """,
    """
    ALTER TABLE seasonal_hall_of_fame
      ADD COLUMN cabinet_role smallint
        CONSTRAINT hall_cabinet_role_ck CHECK (cabinet_role IS NULL OR cabinet_role IN (1, 2)),
      ADD COLUMN cabinet_score integer
        CONSTRAINT hall_cabinet_score_ck CHECK (cabinet_score IS NULL OR cabinet_score >= 0)
    """,
    """
    CREATE TABLE season_party_affiliations (
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      current_party_id text NOT NULL,
      grace_switch_used boolean NOT NULL DEFAULT false,
      midseason_switch_count smallint NOT NULL DEFAULT 0
        CONSTRAINT spa_midseason_switches_ck CHECK (midseason_switch_count BETWEEN 0 AND 1),
      electoral_ineligible boolean NOT NULL DEFAULT false,
      affiliated_at timestamptz NOT NULL DEFAULT now(),
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (season_id, user_id)
    )
    """,
    """
    CREATE TABLE season_party_switch_ledger (
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      had_prior_affiliation boolean NOT NULL DEFAULT false,
      grace_switch_used boolean NOT NULL DEFAULT false,
      midseason_switch_count smallint NOT NULL DEFAULT 0
        CONSTRAINT spsl_midseason_switches_ck CHECK (midseason_switch_count BETWEEN 0 AND 1),
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (season_id, user_id)
    )
    """,
    """
    CREATE TABLE party_vote_events (
      event_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      idempotency_key text NOT NULL CONSTRAINT pve_idempotency_key_uq UNIQUE,
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      match_id uuid REFERENCES matches(id) ON DELETE CASCADE,
      user_id uuid REFERENCES users(id) ON DELETE SET NULL,
      party_id text NOT NULL,
      opponent_party_id text,
      is_friend_match boolean NOT NULL DEFAULT false,
      winner_mult_rank smallint NOT NULL
        CONSTRAINT pve_winner_rank_ck CHECK (winner_mult_rank BETWEEN 1 AND 8),
      loser_mult_rank smallint NOT NULL
        CONSTRAINT pve_loser_rank_ck CHECK (loser_mult_rank BETWEEN 1 AND 8),
      applied_vote_delta integer NOT NULL
        CONSTRAINT pve_vote_delta_ck CHECK (applied_vote_delta BETWEEN -100 AND 450),
      is_cross_party_win boolean NOT NULL DEFAULT false,
      anonymized_at timestamptz,
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """,
    """
    CREATE INDEX pve_season_user_idx
      ON party_vote_events (season_id, user_id)
      WHERE user_id IS NOT NULL
    """,
    """
    CREATE TABLE player_season_party_totals (
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      party_id text NOT NULL,
      is_active_affiliation boolean NOT NULL DEFAULT true,
      public_net_votes integer NOT NULL DEFAULT 0
        CONSTRAINT pspt_public_votes_ck CHECK (public_net_votes >= 0),
      friend_net_votes integer NOT NULL DEFAULT 0
        CONSTRAINT pspt_friend_votes_ck CHECK (friend_net_votes >= 0),
      effective_votes integer GENERATED ALWAYS AS (
        public_net_votes + LEAST(friend_net_votes, 400 + (public_net_votes / 2))
      ) STORED,
      public_ge_matches integer NOT NULL DEFAULT 0
        CONSTRAINT pspt_ge_matches_ck CHECK (public_ge_matches >= 0),
      public_ge_wins integer NOT NULL DEFAULT 0
        CONSTRAINT pspt_ge_wins_ck CHECK (public_ge_wins >= 0),
      cross_party_wins_total integer NOT NULL DEFAULT 0
        CONSTRAINT pspt_cp_wins_ck CHECK (cross_party_wins_total >= 0),
      personal_elo_snapshot integer NOT NULL DEFAULT 1200
        CONSTRAINT pspt_elo_ck CHECK (personal_elo_snapshot >= 0),
      cabinet_score integer GENERATED ALWAYS AS (
        personal_elo_snapshot + LEAST(200, public_net_votes / 25)
      ) STORED,
      first_ge_25_match_at timestamptz,
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (season_id, user_id, party_id)
    )
    """,
    """
    CREATE UNIQUE INDEX pspt_one_active_party_uq
      ON player_season_party_totals (season_id, user_id)
      WHERE is_active_affiliation = true
    """,
    """
    CREATE INDEX pspt_active_slates_idx
      ON player_season_party_totals (
        season_id, party_id, effective_votes DESC, cross_party_wins_total DESC, user_id ASC
      )
      INCLUDE (public_net_votes)
      WHERE is_active_affiliation = true
    """,
    """
    CREATE INDEX pspt_cabinet_race_idx
      ON player_season_party_totals (
        season_id, party_id, cabinet_score DESC, personal_elo_snapshot DESC, public_net_votes DESC
      )
      WHERE is_active_affiliation = true AND public_ge_matches >= 25
    """,
    """
    CREATE TABLE party_season_anon_rollups (
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      party_id text NOT NULL,
      anon_votes_total bigint NOT NULL DEFAULT 0
        CONSTRAINT psar_votes_ck CHECK (anon_votes_total >= 0),
      anon_voter_units bigint NOT NULL DEFAULT 0
        CONSTRAINT psar_units_ck CHECK (anon_voter_units >= 0),
      anon_cross_party_wins bigint NOT NULL DEFAULT 0
        CONSTRAINT psar_wins_ck CHECK (anon_cross_party_wins >= 0),
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (season_id, party_id)
    )
    """,
    """
    CREATE TABLE party_election_snapshots (
      snapshot_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      k2_slate_size smallint NOT NULL
        CONSTRAINT pes_k2_ck CHECK (k2_slate_size BETWEEN 10 AND 100),
      k3_slate_size smallint NOT NULL
        CONSTRAINT pes_k3_ck CHECK (k3_slate_size BETWEEN 3 AND 10),
      standings_json jsonb NOT NULL,
      computed_at timestamptz NOT NULL DEFAULT now()
    )
    """,
    """
    CREATE INDEX pes_latest_idx
      ON party_election_snapshots (season_id, snapshot_id DESC)
    """,
    """
    CREATE TABLE seasonal_cabinet (
      season_id text NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
      cabinet_role smallint NOT NULL
        CONSTRAINT sc_role_ck CHECK (cabinet_role IN (1, 2)),
      user_id uuid REFERENCES users(id),
      party_id text,
      cabinet_score integer
        CONSTRAINT sc_score_ck CHECK (cabinet_score IS NULL OR cabinet_score >= 0),
      final_elo integer
        CONSTRAINT sc_elo_ck CHECK (final_elo IS NULL OR final_elo >= 0),
      look jsonb
        CONSTRAINT sc_look_ck CHECK (look IS NULL OR jsonb_typeof(look) = 'object'),
      stage_look jsonb
        CONSTRAINT sc_stage_look_ck CHECK (stage_look IS NULL OR jsonb_typeof(stage_look) = 'object'),
      PRIMARY KEY (season_id, cabinet_role),
      CONSTRAINT sc_scrubbed_shape CHECK (
        (user_id IS NOT NULL AND final_elo IS NOT NULL) OR
        (user_id IS NULL AND final_elo IS NULL AND look IS NULL AND stage_look IS NULL
         AND party_id IS NULL AND cabinet_score IS NULL)
      )
    )
    """,
    """
    CREATE INDEX sc_user_idx
      ON seasonal_cabinet (user_id)
      WHERE user_id IS NOT NULL
    """,
    """
    CREATE TABLE friend_challenges (
      challenge_id uuid PRIMARY KEY,
      code char(6) NOT NULL,
      challenger_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      challenger_bases jsonb,
      challenger_party_id text NOT NULL,
      challenger_look jsonb NOT NULL,
      challenger_stage_look jsonb,
      redeemer_id uuid REFERENCES users(id) ON DELETE SET NULL,
      match_id uuid REFERENCES matches(id) ON DELETE SET NULL,
      efficiency_bps integer
        CONSTRAINT fc_eff_bps_ck CHECK (efficiency_bps IS NULL OR efficiency_bps BETWEEN 0 AND 10000),
      status text NOT NULL DEFAULT 'open'
        CONSTRAINT fc_status_ck CHECK (status IN ('open', 'accepted', 'cancelled', 'expired')),
      expires_at timestamptz NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now(),
      accepted_at timestamptz,
      CONSTRAINT fc_open_bases_ck CHECK (status <> 'open' OR challenger_bases IS NOT NULL)
    )
    """,
    """
    CREATE UNIQUE INDEX fc_open_code_uq
      ON friend_challenges (code)
      WHERE status = 'open'
    """,
    """
    CREATE TABLE friend_pair_weekly_usage (
      iso_week_start date NOT NULL,
      user_low_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      user_high_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      completed_matches integer NOT NULL DEFAULT 0
        CONSTRAINT fpwu_completed_ck CHECK (completed_matches >= 0),
      updated_at timestamptz NOT NULL DEFAULT now(),
      CONSTRAINT fpwu_user_order_ck CHECK (user_low_id < user_high_id),
      PRIMARY KEY (iso_week_start, user_low_id, user_high_id)
    )
    """,
    """
    CREATE INDEX fpwu_user_low_idx
      ON friend_pair_weekly_usage (iso_week_start, user_low_id)
    """,
    """
    CREATE INDEX fpwu_user_high_idx
      ON friend_pair_weekly_usage (iso_week_start, user_high_id)
    """,
    """
    CREATE TABLE friend_user_weekly_usage (
      iso_week_start date NOT NULL,
      user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      completed_matches integer NOT NULL DEFAULT 0
        CONSTRAINT fuwu_completed_ck CHECK (completed_matches >= 0),
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (iso_week_start, user_id)
    )
    """,
  ]

  let revertStatements = [
    "SET LOCAL lock_timeout = '2s'",
    "LOCK TABLE seasons IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE matches IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE match_players IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE users IN ACCESS EXCLUSIVE MODE",
    "LOCK TABLE seasonal_hall_of_fame IN ACCESS EXCLUSIVE MODE",
    "DROP TABLE IF EXISTS friend_user_weekly_usage",
    "DROP TABLE IF EXISTS friend_pair_weekly_usage",
    "DROP TABLE IF EXISTS friend_challenges",
    "DROP TABLE IF EXISTS seasonal_cabinet",
    "DROP TABLE IF EXISTS party_election_snapshots",
    "DROP TABLE IF EXISTS party_season_anon_rollups",
    "DROP TABLE IF EXISTS player_season_party_totals",
    "DROP TABLE IF EXISTS party_vote_events",
    "DROP TABLE IF EXISTS season_party_switch_ledger",
    "DROP TABLE IF EXISTS season_party_affiliations",
    """
    ALTER TABLE seasonal_hall_of_fame
      DROP COLUMN IF EXISTS cabinet_score,
      DROP COLUMN IF EXISTS cabinet_role
    """,
    """
    ALTER TABLE match_players
      DROP COLUMN IF EXISTS party_votes_delta,
      DROP COLUMN IF EXISTS party_mult_rank_at_match
    """,
    """
    ALTER TABLE matches
      DROP COLUMN IF EXISTS p2_joined_at,
      DROP COLUMN IF EXISTS p1_joined_at,
      DROP COLUMN IF EXISTS standings_snapshot_id,
      DROP COLUMN IF EXISTS friend_efficiency_bps,
      DROP COLUMN IF EXISTS series_vote_mult_bps,
      DROP COLUMN IF EXISTS election_context,
      DROP COLUMN IF EXISTS match_origin
    """,
    """
    ALTER TABLE seasons
      DROP COLUMN IF EXISTS winning_party_id
    """,
  ]
}
