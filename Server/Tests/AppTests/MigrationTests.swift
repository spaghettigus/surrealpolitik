import Fluent
import FluentPostgresDriver
import Testing
import VaporTesting

@testable import App

private let tables = [
  "users", "user_sessions", "seasons", "matches", "match_players", "match_turns",
  "auth_nonces", "apple_revocations", "seasonal_hall_of_fame", "user_badges",
  "user_passes", "user_active_pass", "pass_match_credits", "purchase_transactions",
  "player_report_cards", "player_rating_history", "player_reports", "player_blocks",
  "season_party_affiliations", "season_party_switch_ledger", "party_vote_events",
  "player_season_party_totals", "party_season_anon_rollups", "party_election_snapshots",
  "seasonal_cabinet", "friend_challenges", "friend_pair_weekly_usage", "friend_user_weekly_usage",
  "user_suspensions",
]

private let user1 = "'00000000-0000-0000-0000-000000000001'"
private let user2 = "'00000000-0000-0000-0000-000000000002'"
private let match1 = "'00000000-0000-0000-0000-0000000000a1'"
private let match2 = "'00000000-0000-0000-0000-0000000000a2'"
private let nobody = "'00000000-0000-0000-0000-0000000000ff'"
private let hash = "decode(repeat('ab', 32), 'hex')"

private let revocation1 = "'00000000-0000-0000-0000-0000000000e1'"
private let revocation2 = "'00000000-0000-0000-0000-0000000000e2'"
private let ratingHist1 = "'00000000-0000-0000-0000-0000000000f1'"
private let ratingHist2 = "'00000000-0000-0000-0000-0000000000f2'"
private let report1 = "'00000000-0000-0000-0000-0000000000d1'"
private let report2 = "'00000000-0000-0000-0000-0000000000d2'"

/// Valid rows that every violation below starts from.
private let seed = [
  "INSERT INTO users (id, username, current_season_elo, lifetime_best_elo, look, created_at, updated_at, apple_sub) VALUES (\(user1), 'Ada', 1200, 1200, NULL, now(), now(), 'apple-sub-1')",
  "INSERT INTO users (id, username, current_season_elo, lifetime_best_elo, look, created_at, updated_at) VALUES (\(user2), NULL, 1200, 1200, '{}', now(), now())",
  "INSERT INTO user_sessions VALUES (\(user1), \(user1), \(hash), now(), now() + interval '1 day')",
  "INSERT INTO seasons VALUES ('2026-Q4', '2026-10-01Z', '2027-01-01Z')",
  match(match1), match(match2),
  player(match1, 1, user1, active: true),
  turn(match1, 0, resolved: false),
  "INSERT INTO auth_nonces (nonce_hash, expires_at) VALUES (\(hash), now() + interval '5 minutes')",
  "INSERT INTO apple_revocations (id, refresh_token_enc, token_key_version) VALUES (\(revocation1), decode('deadbeef', 'hex'), 1)",
  place(rank: 1, user: user2),
  badge(user: user1),
  "INSERT INTO user_passes (user_id, season_id, owns_pass, owns_completion, earned_points, purchased_at) VALUES (\(user1), '2027-s1', true, false, 100, now())",
  "INSERT INTO user_active_pass (user_id, active_season_id) VALUES (\(user1), '2027-s1')",
  "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(user1), \(match1), '2027-s1', 100)",
  "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-1', 'txn-1', \(user1), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now())",
  "INSERT INTO player_report_cards (user_id, accumulator, updated_at) VALUES (\(user1), '{}'::jsonb, now())",
  "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist1), \(user1), '2026-Q4', \(match1), 1216, 16, 1, now())",
  "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, details, created_at) VALUES (\(report1), \(user1), \(user2), 'cheating', 'test', now())",
  "INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at) VALUES (\(user1), \(user2), now())",
  "INSERT INTO season_party_affiliations (season_id, user_id, current_party_id) VALUES ('2026-Q4', \(user1), 'horned_up')",
  "INSERT INTO season_party_switch_ledger (season_id, user_id, had_prior_affiliation) VALUES ('2026-Q4', \(user1), true)",
  "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:seed:seat:1', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 122, true)",
  "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_net_votes, friend_net_votes, public_ge_matches, public_ge_wins, cross_party_wins_total, personal_elo_snapshot) VALUES ('2026-Q4', \(user1), 'horned_up', 200, 600, 10, 6, 8, 1350)",
  "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_votes_total, anon_voter_units, anon_cross_party_wins) VALUES ('2026-Q4', 'horned_up', 100, 4, 2)",
  "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('2026-Q4', 10, 3, '[]'::jsonb)",
  "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 1, \(user2), 'horned_up', 1350, 1200)",
  "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c1', 'BCDFGH', \(user1), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'open', now() + interval '15 minutes')",
  "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user1), \(user2), 1)",
  "INSERT INTO friend_user_weekly_usage (iso_week_start, user_id, completed_matches) VALUES ('2026-12-28', \(user1), 1)",
  "INSERT INTO user_suspensions (subject_hmac, reason) VALUES (\(hash), 'Initial ban')",
]

private func place(
  season: String = "'2026-Q4'", rank: Int, user: String, elo: String = "1200",
  look: String = "NULL", stageLook: String? = nil
) -> String {
  if let stageLook {
    return
      "INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look) VALUES (\(season), \(rank), \(user), \(elo), \(look), \(stageLook))"
  }
  return
    "INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look) VALUES (\(season), \(rank), \(user), \(elo), \(look))"
}

private func badge(
  user: String, season: String = "'2026-Q4'", name: String = "'season_champion'"
) -> String {
  "INSERT INTO user_badges VALUES (\(user), \(season), \(name), now())"
}

private func match(
  _ id: String, season: String = "'2026-Q4'", status: String = "'in_progress'",
  epoch: Int = 1, version: Int = 3, reveal: Int = 0, grace: Int = 0,
  outcome: String = "NULL", reason: String = "NULL", finished: String = "NULL",
  stageHostSeat: String = "NULL"
) -> String {
  """
  INSERT INTO matches (id, season_id, status, room_epoch, owner_instance, rules_version,
    rules, schedule, reveal_ms, grace_ms, outcome, end_reason, started_at, finished_at, stage_host_seat)
  VALUES (\(id), \(season), \(status), \(epoch), \(user1), \(version),
    '{"version":3}', '{}', \(reveal), \(grace), \(outcome), \(reason), now(), \(finished), \(stageHostSeat))
  """
}

private func player(
  _ match: String, _ seat: Int, _ user: String, active: Bool, bases: String = "'{}'",
  points: Int = 0, stageLook: String = "NULL"
) -> String {
  """
  INSERT INTO match_players (match_id, seat, user_id, is_active, bases, look,
    half_points, elo_before, elo_after, stage_look)
  VALUES (\(match), \(seat), \(user), \(active), \(bases), NULL,
    \(points), NULL, NULL, \(stageLook))
  """
}

private func turn(
  _ match: String, _ index: Int, resolved: Bool, deadline: String = "now() + interval '1 s'",
  moves: String = "NULL, NULL", latencies: String = "NULL, NULL", anchors: String? = nil
) -> String {
  let scores = resolved ? "0, 0, 0, 0, \(anchors ?? "0, 0")" : "NULL, NULL, NULL, NULL, NULL, NULL"
  return """
    INSERT INTO match_turns VALUES (\(match), \(index), false, 'c', NULL, 1, now(), \(deadline),
      \(moves), \(latencies), \(resolved ? "now()" : "NULL"), \(scores))
    """
}

struct Violation: Sendable, CustomTestStringConvertible {
  let constraint: String
  let state: String
  let statement: String
  /// Removes a second constraint that would otherwise be reported first.
  var setup: String?
  var testDescription: String { "\(constraint): \(statement.split(separator: "\n").joined())" }
}

private func check(_ constraint: String, _ statement: String) -> Violation {
  Violation(constraint: constraint, state: "23514", statement: statement)
}

private func unique(_ constraint: String, _ statement: String) -> Violation {
  Violation(constraint: constraint, state: "23505", statement: statement)
}

private func foreignKey(_ constraint: String, _ statement: String) -> Violation {
  Violation(constraint: constraint, state: "23503", statement: statement)
}

private let newUser = "'00000000-0000-0000-0000-000000000003'"
private let newHash = "decode(repeat('cd', 32), 'hex')"

private func user(_ name: String = "NULL", elo: Int = 1200, best: Int = 1200, look: String = "NULL")
  -> String
{
  "INSERT INTO users VALUES (\(newUser), \(name), \(elo), \(best), \(look), now(), now())"
}

private func session(
  id: String = newUser, user: String = user1, hash: String = newHash,
  expires: String = "now() + interval '1 day'"
) -> String {
  "INSERT INTO user_sessions VALUES (\(id), \(user), \(hash), now(), \(expires))"
}

private func season(_ id: String, _ start: String, _ end: String) -> String {
  "INSERT INTO seasons VALUES ('\(id)', '\(start)', '\(end)')"
}

private let finished = (status: "'finished'", outcome: "'draw'", reason: "'completed'", at: "now()")
private let other = "'00000000-0000-0000-0000-0000000000a3'"

private let violations: [Violation] = [
  unique("users_pkey", "INSERT INTO users VALUES (\(user1), NULL, 1, 1, NULL, now(), now())"),
  unique("users_username_lower_key", user("'aDA'")),
  check("users_current_season_elo_check", user(elo: -1)),
  check("users_lifetime_best_elo_check", user(best: -1)),
  check("users_look_check", user(look: "'[]'")),
  unique(
    "users_apple_sub_key",
    "INSERT INTO users (id, apple_sub, created_at, updated_at) VALUES (\(newUser), 'apple-sub-1', now(), now())"
  ),
  check(
    "users_apple_sub_shape",
    "INSERT INTO users (id, apple_sub, created_at, updated_at) VALUES (\(newUser), '', now(), now())"
  ),
  check(
    "users_apple_sub_shape",
    "INSERT INTO users (id, apple_sub, created_at, updated_at) VALUES (\(newUser), repeat('x', 256), now(), now())"
  ),
  check(
    "users_apple_token_shape",
    "INSERT INTO users (id, apple_refresh_token_enc, created_at, updated_at) VALUES (\(newUser), decode('abcd', 'hex'), now(), now())"
  ),
  check(
    "users_apple_token_shape",
    "INSERT INTO users (id, apple_token_key_version, created_at, updated_at) VALUES (\(newUser), 1, now(), now())"
  ),
  check("users_username_shape", user("'1bad'")),
  check("users_username_shape", user("'ab'")),
  check(
    "users_consent_shape",
    "INSERT INTO users (id, bases_consent_version, created_at, updated_at) VALUES (\(newUser), 1, now(), now())"
  ),
  check(
    "users_consent_shape",
    "INSERT INTO users (id, bases_consent_at, created_at, updated_at) VALUES (\(newUser), now(), now(), now())"
  ),

  unique("user_sessions_pkey", session(id: user1)),
  unique("user_sessions_token_hash_key", session(hash: hash)),
  check("user_sessions_token_hash_check", session(hash: "decode('abcd', 'hex')")),
  check("user_sessions_check", session(expires: "now() - interval '1 day'")),
  foreignKey("user_sessions_user_id_fkey", session(user: nobody)),

  unique("seasons_pkey", season("2026-Q4", "2030-01-01Z", "2030-04-01Z")),
  check("seasons_id_check", season("2030-Q5", "2030-01-01Z", "2030-04-01Z")),
  check("seasons_check", season("2030-Q1", "2030-04-01Z", "2030-04-01Z")),
  Violation(
    constraint: "seasons_no_overlap", state: "23P01",
    statement: season("2027-Q1", "2026-12-31Z", "2027-04-01Z")),

  unique("matches_pkey", match(match1)),
  foreignKey("matches_season_id_fkey", match(other, season: "'1999-Q1'")),
  // Any unknown status also breaks the finished shape, which Postgres checks first by name.
  Violation(
    constraint: "matches_status_check", state: "23514",
    statement: match(other, status: "'paused'"),
    setup: "ALTER TABLE matches DROP CONSTRAINT matches_finished_shape"),
  check("matches_room_epoch_check", match(other, epoch: 0)),
  check("matches_rules_version_ck", match(other, version: 2)),
  check("matches_reveal_ms_check", match(other, reveal: -1)),
  check("matches_grace_ms_check", match(other, grace: -1)),
  check(
    "matches_outcome_check",
    match(
      other, status: finished.status, outcome: "'p3_win'", reason: finished.reason,
      finished: finished.at)),
  check(
    "matches_end_reason_check",
    match(
      other, status: finished.status, outcome: finished.outcome, reason: "'boredom'",
      finished: finished.at)),
  check(
    "matches_finished_shape",
    match(other, status: finished.status, reason: finished.reason, finished: finished.at)),
  check("matches_finished_shape", match(other, outcome: finished.outcome)),
  // A `CHECK` that evaluates to NULL passes, so a missing reason needs its own test.
  check(
    "matches_finished_shape",
    match(other, status: finished.status, outcome: finished.outcome, finished: finished.at)),
  check("matches_finished_shape", match(other, status: finished.status, finished: finished.at)),
  check(
    "matches_finished_shape",
    match(
      other, status: finished.status, outcome: finished.outcome, reason: "'voided'",
      finished: finished.at)),
  check("matches_finished_shape", match(other, status: finished.status, reason: "'voided'")),
  check("matches_finished_shape", match(other, reason: "'voided'")),

  unique("match_players_pkey", player(match1, 1, user2, active: false)),
  check("match_players_seat_check", player(match1, 3, user2, active: false)),
  check("match_players_half_points_check", player(match1, 2, user2, active: false, points: -1)),
  foreignKey("match_players_match_id_fkey", player(other, 1, user2, active: false)),
  foreignKey("match_players_user_id_fkey", player(match1, 2, nobody, active: false)),
  unique("match_players_distinct_users", player(match1, 2, user1, active: false)),
  unique("match_players_one_active_per_user", player(match2, 1, user1, active: true)),
  check("match_players_active_shape", player(match1, 2, user2, active: true, bases: "NULL")),
  check("match_players_active_shape", player(match1, 2, "NULL", active: true)),

  unique("match_turns_pkey", turn(match1, 0, resolved: true)),
  foreignKey("match_turns_match_id_fkey", turn(other, 0, resolved: false)),
  check("match_turns_turn_index_check", turn(match1, -1, resolved: true)),
  check("match_turns_check", turn(match1, 1, resolved: true, deadline: "now()")),
  check("match_turns_p1_move_check", turn(match1, 1, resolved: true, moves: "5, NULL")),
  check("match_turns_p2_move_check", turn(match1, 1, resolved: true, moves: "NULL, -1")),
  check("match_turns_p1_latency_ms_check", turn(match1, 1, resolved: true, latencies: "-1, 0")),
  check("match_turns_p2_latency_ms_check", turn(match1, 1, resolved: true, latencies: "0, -1")),
  check("match_turns_p1_anchor_after_check", turn(match1, 1, resolved: true, anchors: "5, 0")),
  check("match_turns_p2_anchor_after_check", turn(match1, 1, resolved: true, anchors: "0, 5")),
  check("match_turns_resolved_shape", turn(match2, 0, resolved: false, moves: "1, 2")),
  check("match_turns_resolved_shape", turn(match1, 1, resolved: true, anchors: "0, NULL")),
  check(
    "match_turns_resolved_shape",
    "UPDATE match_turns SET p1_delta_half_points = 1 WHERE match_id = \(match1)"),
  unique("match_turns_one_open_per_match", turn(match1, 1, resolved: false)),

  unique(
    "auth_nonces_pkey",
    "INSERT INTO auth_nonces (nonce_hash, expires_at) VALUES (\(hash), now() + interval '5 minutes')"
  ),
  check(
    "auth_nonces_nonce_hash_check",
    "INSERT INTO auth_nonces (nonce_hash, expires_at) VALUES (decode('abcd', 'hex'), now() + interval '5 minutes')"
  ),

  unique(
    "apple_revocations_pkey",
    "INSERT INTO apple_revocations (id, refresh_token_enc, token_key_version) VALUES (\(revocation1), decode('beef', 'hex'), 1)"
  ),
  check(
    "apple_revocations_attempts_check",
    "INSERT INTO apple_revocations (id, refresh_token_enc, token_key_version, attempts) VALUES (\(revocation2), decode('beef', 'hex'), 1, -1)"
  ),

  unique("seasonal_hall_of_fame_pkey", place(rank: 1, user: user1)),
  unique("hall_one_rank_per_user", place(rank: 2, user: user2)),
  check("seasonal_hall_of_fame_rank_check", place(rank: 0, user: user1)),
  check("seasonal_hall_of_fame_rank_check", place(rank: 101, user: user1)),
  check("seasonal_hall_of_fame_final_elo_check", place(rank: 2, user: user1, elo: "-1")),
  check("seasonal_hall_of_fame_look_check", place(rank: 2, user: user1, look: "'[]'")),
  check(
    "seasonal_hall_of_fame_stage_look_check", place(rank: 2, user: user1, stageLook: "'[]'")),
  check("hall_scrubbed_shape", place(rank: 2, user: user1, elo: "NULL")),
  check("hall_scrubbed_shape", place(rank: 2, user: "NULL")),
  check("hall_scrubbed_shape", place(rank: 2, user: "NULL", elo: "NULL", look: "'{}'")),
  foreignKey(
    "seasonal_hall_of_fame_season_id_fkey",
    place(season: "'1999-Q1'", rank: 2, user: user1)),
  foreignKey("seasonal_hall_of_fame_user_id_fkey", place(rank: 2, user: nobody)),
  // Deleting a user without scrubbing their place first.
  foreignKey("seasonal_hall_of_fame_user_id_fkey", "DELETE FROM users WHERE id = \(user2)"),

  unique("user_badges_pkey", badge(user: user1, name: "'season_podium'")),
  check("user_badges_badge_check", badge(user: user2, name: "'season_winner'")),
  foreignKey("user_badges_user_id_fkey", badge(user: nobody)),
  foreignKey("user_badges_season_id_fkey", badge(user: user2, season: "'1999-Q1'")),

  // M13: Content Pass tables & expand-only stage columns
  check("matches_stage_host_seat_check", match(other, stageHostSeat: "3")),
  check(
    "match_players_stage_look_check", player(match1, 2, user2, active: false, stageLook: "'[]'")),

  unique(
    "user_passes_pkey",
    "INSERT INTO user_passes (user_id, season_id) VALUES (\(user1), '2027-s1')"
  ),
  foreignKey(
    "user_passes_user_id_fkey",
    "INSERT INTO user_passes (user_id, season_id) VALUES (\(nobody), '2027-s1')"
  ),
  check(
    "user_passes_season_id_check",
    "INSERT INTO user_passes (user_id, season_id) VALUES (\(user2), 's1')"
  ),
  check(
    "user_passes_earned_points_check",
    "INSERT INTO user_passes (user_id, season_id, earned_points) VALUES (\(user2), '2027-s1', -50)"
  ),
  check(
    "user_passes_completion_requires_pass",
    "INSERT INTO user_passes (user_id, season_id, owns_pass, owns_completion, completed_at) VALUES (\(user2), '2027-s1', false, true, now())"
  ),
  check(
    "user_passes_purchased_shape",
    "INSERT INTO user_passes (user_id, season_id, owns_pass, purchased_at) VALUES (\(user2), '2027-s1', true, NULL)"
  ),
  check(
    "user_passes_completed_shape",
    "INSERT INTO user_passes (user_id, season_id, owns_pass, owns_completion, purchased_at, completed_at) VALUES (\(user2), '2027-s1', true, true, now(), NULL)"
  ),

  unique(
    "user_active_pass_pkey",
    "INSERT INTO user_active_pass (user_id, active_season_id) VALUES (\(user1), '2027-s1')"
  ),
  foreignKey(
    "user_active_pass_user_id_fkey",
    "INSERT INTO user_active_pass (user_id, active_season_id) VALUES (\(nobody), '2027-s1')"
  ),
  check(
    "user_active_pass_season_id_check",
    "INSERT INTO user_active_pass (user_id, active_season_id) VALUES (\(user2), 'x')"
  ),

  unique(
    "pass_match_credits_pkey",
    "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(user1), \(match1), '2027-s1', 50)"
  ),
  foreignKey(
    "pass_match_credits_user_id_fkey",
    "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(nobody), \(match2), '2027-s1', 50)"
  ),
  foreignKey(
    "pass_match_credits_match_id_fkey",
    "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(user2), \(other), '2027-s1', 50)"
  ),
  check(
    "pass_match_credits_season_id_check",
    "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(user2), \(match2), 's1', 50)"
  ),
  check(
    "pass_match_credits_points_awarded_check",
    "INSERT INTO pass_match_credits (user_id, match_id, season_id, points_awarded) VALUES (\(user2), \(match2), '2027-s1', -1)"
  ),

  // M14: StoreKit 2 purchase_transactions ledger
  unique(
    "purchase_transactions_pkey",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-1', 'txn-dup', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now())"
  ),
  foreignKey(
    "purchase_transactions_user_id_fkey",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-fk', 'txn-fk', \(nobody), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_original_id_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('', 'txn-2', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_txn_id_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-2', '', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_product_id_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-3', 'txn-3', \(user2), 'ab', '2027-s1', 'pass', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_season_id_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-4', 'txn-4', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', 's1', 'pass', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_kind_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-5', 'txn-5', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'bundle', 'Production', 'active', now())"
  ),
  check(
    "purchase_transactions_environment_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-6', 'txn-6', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Staging', 'active', now())"
  ),
  check(
    "purchase_transactions_status_check",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at) VALUES ('orig-7', 'txn-7', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'pending', now())"
  ),
  check(
    "purchase_transactions_revoked_shape",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at, revoked_at) VALUES ('orig-8', 'txn-8', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'revoked', now(), NULL)"
  ),
  check(
    "purchase_transactions_revoked_shape",
    "INSERT INTO purchase_transactions (original_transaction_id, transaction_id, user_id, product_id, season_id, purchase_kind, environment, status, purchased_at, revoked_at) VALUES ('orig-9', 'txn-9', \(user2), 'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1', 'pass', 'Production', 'active', now(), now())"
  ),

  // M16: v4 rules, computer matches, fair-play counters
  check(
    "matches_series_game_ck",
    "INSERT INTO matches (id, season_id, status, room_epoch, owner_instance, rules_version, rules, schedule, reveal_ms, grace_ms, started_at, series_game) VALUES (\(other), '2026-Q4', 'in_progress', 1, \(user1), 4, '{\"version\":4}', '{}', 0, 0, now(), 4)"
  ),
  check(
    "matches_stakes_multiplier_ck",
    "INSERT INTO matches (id, season_id, status, room_epoch, owner_instance, rules_version, rules, schedule, reveal_ms, grace_ms, started_at, stakes_multiplier) VALUES (\(other), '2026-Q4', 'in_progress', 1, \(user1), 4, '{\"version\":4}', '{}', 0, 0, now(), 0)"
  ),
  check(
    "match_players_computer_difficulty_ck",
    "INSERT INTO match_players (match_id, seat, user_id, computer_difficulty, is_active, bases, half_points) VALUES (\(match1), 2, NULL, 'impossible', true, '{}', 0)"
  ),
  check(
    "match_players_human_xor_computer",
    "INSERT INTO match_players (match_id, seat, user_id, computer_difficulty, is_active, bases, half_points) VALUES (\(match1), 2, \(user2), 'hard', true, '{}', 0)"
  ),
  check(
    "users_season_human_matches_ck",
    "INSERT INTO users (id, season_human_matches, created_at, updated_at) VALUES (\(newUser), -1, now(), now())"
  ),
  check(
    "users_season_human_wins_ck",
    "INSERT INTO users (id, season_human_wins, created_at, updated_at) VALUES (\(newUser), -1, now(), now())"
  ),
  check(
    "users_lifetime_human_matches_ck",
    "INSERT INTO users (id, lifetime_human_matches, created_at, updated_at) VALUES (\(newUser), -1, now(), now())"
  ),
  check(
    "users_abandon_streak_ck",
    "INSERT INTO users (id, abandon_streak, created_at, updated_at) VALUES (\(newUser), -1, now(), now())"
  ),

  // M17: report cards, rating history, reports, blocks
  unique(
    "player_report_cards_pkey",
    "INSERT INTO player_report_cards (user_id, accumulator, updated_at) VALUES (\(user1), '{}'::jsonb, now())"
  ),
  foreignKey(
    "player_report_cards_user_id_fkey",
    "INSERT INTO player_report_cards (user_id, accumulator, updated_at) VALUES (\(nobody), '{}'::jsonb, now())"
  ),

  unique(
    "player_rating_history_pkey",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist1), \(user2), '2026-Q4', \(match1), 1200, 0, 1, now())"
  ),
  foreignKey(
    "player_rating_history_user_id_fkey",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist2), \(nobody), '2026-Q4', \(match1), 1200, 0, 1, now())"
  ),
  foreignKey(
    "player_rating_history_season_id_fkey",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist2), \(user1), '1999-Q1', \(match1), 1200, 0, 1, now())"
  ),
  foreignKey(
    "player_rating_history_match_id_fkey",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist2), \(user1), '2026-Q4', \(other), 1200, 0, 1, now())"
  ),
  check(
    "player_rating_history_rating_ck",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist2), \(user1), '2026-Q4', \(match1), -1, -10, 1, now())"
  ),
  check(
    "player_rating_history_stakes_ck",
    "INSERT INTO player_rating_history (id, user_id, season_id, match_id, rating_after, delta, stakes_multiplier, recorded_at) VALUES (\(ratingHist2), \(user1), '2026-Q4', \(match1), 1200, 10, 4, now())"
  ),

  unique(
    "player_reports_pkey",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report1), \(user2), \(user1), 'cheating', now())"
  ),
  foreignKey(
    "player_reports_reporter_user_id_fkey",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report2), \(nobody), \(user2), 'cheating', now())"
  ),
  foreignKey(
    "player_reports_reported_user_id_fkey",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report2), \(user1), \(nobody), 'cheating', now())"
  ),
  check(
    "player_reports_reason_ck",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report2), \(user1), \(user2), 'spam', now())"
  ),
  check(
    "player_reports_details_len_ck",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, details, created_at) VALUES (\(report2), \(user1), \(user2), 'abusive_behavior', repeat('x', 1001), now())"
  ),
  check(
    "player_reports_no_self",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report2), \(user1), \(user1), 'cheating', now())"
  ),
  unique(
    "player_reports_unique_pair_reason",
    "INSERT INTO player_reports (id, reporter_user_id, reported_user_id, reason, created_at) VALUES (\(report2), \(user1), \(user2), 'cheating', now())"
  ),

  unique(
    "player_blocks_pkey",
    "INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at) VALUES (\(user1), \(user2), now())"
  ),
  foreignKey(
    "player_blocks_blocker_user_id_fkey",
    "INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at) VALUES (\(nobody), \(user2), now())"
  ),
  foreignKey(
    "player_blocks_blocked_user_id_fkey",
    "INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at) VALUES (\(user1), \(nobody), now())"
  ),
  check(
    "player_blocks_no_self",
    "INSERT INTO player_blocks (blocker_user_id, blocked_user_id, created_at) VALUES (\(user1), \(user1), now())"
  ),

  // M18 political party constraints
  check(
    "match_players_party_bases_check",
    "INSERT INTO match_players (match_id, seat, user_id, is_active, bases, party_id, party_bases, half_points) VALUES (\(match1), 2, \(user2), true, '{}'::jsonb, 'taurine_thicknecks', '[]'::jsonb, 0)"
  ),
  // M19 constraints
  check("matches_origin_ck", "UPDATE matches SET match_origin = 3 WHERE id = \(match1)"),
  check(
    "matches_election_context_ck", "UPDATE matches SET election_context = 4 WHERE id = \(match1)"),
  check(
    "matches_series_vote_mult_bps_ck",
    "UPDATE matches SET series_vote_mult_bps = 12000 WHERE id = \(match1)"),
  check(
    "matches_friend_efficiency_bps_ck",
    "UPDATE matches SET friend_efficiency_bps = 10001 WHERE id = \(match1)"),
  check(
    "match_players_party_mult_rank_ck",
    "UPDATE match_players SET party_mult_rank_at_match = 9 WHERE match_id = \(match1) AND seat = 1"),
  check(
    "hall_cabinet_role_ck",
    "UPDATE seasonal_hall_of_fame SET cabinet_role = 3 WHERE season_id = '2026-Q4' AND rank = 1"),
  check(
    "hall_cabinet_score_ck",
    "UPDATE seasonal_hall_of_fame SET cabinet_score = -1 WHERE season_id = '2026-Q4' AND rank = 1"),
  unique(
    "season_party_affiliations_pkey",
    "INSERT INTO season_party_affiliations (season_id, user_id, current_party_id) VALUES ('2026-Q4', \(user1), 'bleached_brass')"
  ),
  foreignKey(
    "season_party_affiliations_season_id_fkey",
    "INSERT INTO season_party_affiliations (season_id, user_id, current_party_id) VALUES ('1999-Q1', \(user2), 'horned_up')"
  ),
  foreignKey(
    "season_party_affiliations_user_id_fkey",
    "INSERT INTO season_party_affiliations (season_id, user_id, current_party_id) VALUES ('2026-Q4', \(nobody), 'horned_up')"
  ),
  check(
    "spa_midseason_switches_ck",
    "INSERT INTO season_party_affiliations (season_id, user_id, current_party_id, midseason_switch_count) VALUES ('2026-Q4', \(user2), 'horned_up', 2)"
  ),
  unique(
    "party_vote_events_pkey",
    "INSERT INTO party_vote_events (event_id, idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) OVERRIDING SYSTEM VALUE VALUES (1, 'match:seed:user:dup_pk', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)"
  ),
  unique(
    "pve_idempotency_key_uq",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:seed:seat:1', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)"
  ),
  foreignKey(
    "party_vote_events_season_id_fkey",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:fk:season', '1999-Q1', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)"
  ),
  foreignKey(
    "party_vote_events_match_id_fkey",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:fk:match', '2026-Q4', \(other), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)"
  ),
  foreignKey(
    "party_vote_events_user_id_fkey",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:fk:user', '2026-Q4', \(match1), \(nobody), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)"
  ),
  check(
    "pve_winner_rank_ck",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:bad:wr', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 0, 2, 100, true)"
  ),
  check(
    "pve_loser_rank_ck",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:bad:lr', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 9, 100, true)"
  ),
  check(
    "pve_vote_delta_ck",
    "INSERT INTO party_vote_events (idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id, is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win) VALUES ('match:bad:delta', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 451, true)"
  ),
  unique(
    "season_party_switch_ledger_pkey",
    "INSERT INTO season_party_switch_ledger (season_id, user_id) VALUES ('2026-Q4', \(user1))"
  ),
  foreignKey(
    "season_party_switch_ledger_season_id_fkey",
    "INSERT INTO season_party_switch_ledger (season_id, user_id) VALUES ('1999-Q1', \(user2))"
  ),
  foreignKey(
    "season_party_switch_ledger_user_id_fkey",
    "INSERT INTO season_party_switch_ledger (season_id, user_id) VALUES ('2026-Q4', \(nobody))"
  ),
  check(
    "spsl_midseason_switches_ck",
    "INSERT INTO season_party_switch_ledger (season_id, user_id, midseason_switch_count) VALUES ('2026-Q4', \(user2), 2)"
  ),
  unique(
    "player_season_party_totals_pkey",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id) VALUES ('2026-Q4', \(user1), 'horned_up')"
  ),
  unique(
    "pspt_one_active_party_uq",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, is_active_affiliation) VALUES ('2026-Q4', \(user1), 'bleached_brass', true)"
  ),
  foreignKey(
    "player_season_party_totals_season_id_fkey",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id) VALUES ('1999-Q1', \(user2), 'horned_up')"
  ),
  foreignKey(
    "player_season_party_totals_user_id_fkey",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id) VALUES ('2026-Q4', \(nobody), 'horned_up')"
  ),
  check(
    "pspt_public_votes_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_net_votes) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  check(
    "pspt_friend_votes_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, friend_net_votes) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  check(
    "pspt_ge_matches_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_ge_matches) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  check(
    "pspt_ge_wins_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_ge_wins) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  check(
    "pspt_cp_wins_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, cross_party_wins_total) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  check(
    "pspt_elo_ck",
    "INSERT INTO player_season_party_totals (season_id, user_id, party_id, personal_elo_snapshot) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
  ),
  unique(
    "party_season_anon_rollups_pkey",
    "INSERT INTO party_season_anon_rollups (season_id, party_id) VALUES ('2026-Q4', 'horned_up')"
  ),
  foreignKey(
    "party_season_anon_rollups_season_id_fkey",
    "INSERT INTO party_season_anon_rollups (season_id, party_id) VALUES ('1999-Q1', 'horned_up')"
  ),
  check(
    "psar_votes_ck",
    "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_votes_total) VALUES ('2026-Q4', 'bleached_brass', -1)"
  ),
  check(
    "psar_units_ck",
    "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_voter_units) VALUES ('2026-Q4', 'bleached_brass', -1)"
  ),
  check(
    "psar_wins_ck",
    "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_cross_party_wins) VALUES ('2026-Q4', 'bleached_brass', -1)"
  ),
  unique(
    "party_election_snapshots_pkey",
    "INSERT INTO party_election_snapshots (snapshot_id, season_id, k2_slate_size, k3_slate_size, standings_json) OVERRIDING SYSTEM VALUE VALUES (1, '2026-Q4', 10, 3, '[]'::jsonb)"
  ),
  foreignKey(
    "party_election_snapshots_season_id_fkey",
    "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('1999-Q1', 10, 3, '[]'::jsonb)"
  ),
  check(
    "pes_k2_ck",
    "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('2026-Q4', 9, 3, '[]'::jsonb)"
  ),
  check(
    "pes_k3_ck",
    "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('2026-Q4', 10, 11, '[]'::jsonb)"
  ),
  unique(
    "seasonal_cabinet_pkey",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 1, \(user1), 'horned_up', 1300, 1200)"
  ),
  foreignKey(
    "seasonal_cabinet_season_id_fkey",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('1999-Q1', 1, \(user1), 'horned_up', 1300, 1200)"
  ),
  foreignKey(
    "seasonal_cabinet_user_id_fkey",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 2, \(nobody), 'horned_up', 1300, 1200)"
  ),
  check(
    "sc_role_ck",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 3, \(user1), 'horned_up', 1300, 1200)"
  ),
  check(
    "sc_score_ck",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 2, \(user1), 'horned_up', -1, 1200)"
  ),
  check(
    "sc_elo_ck",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 2, \(user1), 'horned_up', 1300, -1)"
  ),
  check(
    "sc_look_ck",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo, look) VALUES ('2026-Q4', 2, \(user1), 'horned_up', 1300, 1200, '[]'::jsonb)"
  ),
  check(
    "sc_stage_look_ck",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo, stage_look) VALUES ('2026-Q4', 2, \(user1), 'horned_up', 1300, 1200, '[]'::jsonb)"
  ),
  check(
    "sc_scrubbed_shape",
    "INSERT INTO seasonal_cabinet (season_id, cabinet_role, user_id, party_id, cabinet_score, final_elo) VALUES ('2026-Q4', 2, NULL, 'horned_up', 1300, NULL)"
  ),
  unique(
    "friend_challenges_pkey",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c1', 'CDFGHJ', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'open', now() + interval '15 minutes')"
  ),
  unique(
    "fc_open_code_uq",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'BCDFGH', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'open', now() + interval '15 minutes')"
  ),
  foreignKey(
    "friend_challenges_challenger_id_fkey",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(nobody), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'open', now() + interval '15 minutes')"
  ),
  foreignKey(
    "friend_challenges_redeemer_id_fkey",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, redeemer_id, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, \(nobody), 'accepted', now() + interval '15 minutes')"
  ),
  foreignKey(
    "friend_challenges_match_id_fkey",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, match_id, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, \(other), 'accepted', now() + interval '15 minutes')"
  ),
  check(
    "fc_eff_bps_ck",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, efficiency_bps, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, 10001, 'open', now() + interval '15 minutes')"
  ),
  check(
    "fc_status_ck",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(user2), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'bogus', now() + interval '15 minutes')"
  ),
  check(
    "fc_open_bases_ck",
    "INSERT INTO friend_challenges (challenge_id, code, challenger_id, challenger_bases, challenger_party_id, challenger_look, status, expires_at) VALUES ('00000000-0000-0000-0000-0000000000c2', 'CDFGHJ', \(user2), NULL, 'horned_up', '{}'::jsonb, 'open', now() + interval '15 minutes')"
  ),
  unique(
    "friend_pair_weekly_usage_pkey",
    "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user1), \(user2), 2)"
  ),
  foreignKey(
    "friend_pair_weekly_usage_user_low_id_fkey",
    "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', '00000000-0000-0000-0000-000000000000', \(user2), 1)"
  ),
  foreignKey(
    "friend_pair_weekly_usage_user_high_id_fkey",
    "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user1), \(nobody), 1)"
  ),
  check(
    "fpwu_completed_ck",
    "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user1), \(user2), -1)"
  ),
  check(
    "fpwu_user_order_ck",
    "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user2), \(user1), 1)"
  ),
  unique(
    "friend_user_weekly_usage_pkey",
    "INSERT INTO friend_user_weekly_usage (iso_week_start, user_id, completed_matches) VALUES ('2026-12-28', \(user1), 2)"
  ),
  foreignKey(
    "friend_user_weekly_usage_user_id_fkey",
    "INSERT INTO friend_user_weekly_usage (iso_week_start, user_id, completed_matches) VALUES ('2026-12-28', \(nobody), 1)"
  ),
  check(
    "fuwu_completed_ck",
    "INSERT INTO friend_user_weekly_usage (iso_week_start, user_id, completed_matches) VALUES ('2026-12-28', \(user2), -1)"
  ),
  // M20 pre-store security & reliability hardening constraints
  unique(
    "user_suspensions_pkey",
    "INSERT INTO user_suspensions (subject_hmac, reason) VALUES (\(hash), 'Duplicate ban')"
  ),
  check(
    "user_suspensions_hmac_len_ck",
    "INSERT INTO user_suspensions (subject_hmac, reason) VALUES (decode('abcd', 'hex'), 'Short hmac')"
  ),
  check(
    "user_suspensions_reason_len_ck",
    "INSERT INTO user_suspensions (subject_hmac, reason) VALUES (decode(repeat('cd', 32), 'hex'), '')"
  ),
  check(
    "user_suspensions_expires_after_ck",
    "INSERT INTO user_suspensions (subject_hmac, reason, suspended_at, expires_at) VALUES (decode(repeat('ef', 32), 'hex'), 'Past expiry', now(), now() - interval '1 hour')"
  ),
  check(
    "users_apple_sub_hmac_len_ck",
    "UPDATE users SET apple_sub_hmac = decode('abcd', 'hex') WHERE id = \(user1)"
  ),
  check(
    "users_bases_json_obj_ck",
    "UPDATE users SET bases_json = '[]'::jsonb WHERE id = \(user1)"
  ),
  check(
    "player_reports_subject_hmac_len_ck",
    "UPDATE player_reports SET reported_subject_hmac = decode('abcd', 'hex') WHERE id = \(report1)"
  ),
  check(
    "apple_revocations_dead_letter_reason_len_ck",
    "UPDATE apple_revocations SET dead_letter_reason = repeat('x', 501) WHERE id = \(revocation1)"
  ),
]

/// Rebuilds the schema from the current migrations, so an edited statement is really exercised.
private func withFreshSchema(
  _ body: @Sendable (Application, any SQLDatabase) async throws -> Void
) async throws {
  try await withPostgres { app, sql in
    try await app.autoRevert()
    try await app.autoMigrate()
    try await body(app, sql)
  }
}

private func existing(_ sql: any SQLDatabase) async throws -> [String] {
  var found: [String] = []
  for table in tables {
    let row = try await sql.raw("SELECT to_regclass(\(bind: table)) IS NOT NULL AS found").first()
    if try #require(row).decode(column: "found", as: Bool.self) { found.append(table) }
  }
  return found
}

extension PostgresSuite {
  @Suite("Migrations M1-M10")
  struct MigrationTests {
    @Test("Up, down and up again")
    func roundTrip() async throws {
      try await withPostgres { app, sql in
        #expect(try await existing(sql) == tables)
        try await app.autoRevert()
        #expect(try await existing(sql).isEmpty)
        try await app.autoMigrate()
        #expect(try await existing(sql) == tables)
      }
    }

    @Test("The deploy generation sequence only moves forward, and reverts with the schema")
    func deploySequence() async throws {
      try await withFreshSchema { app, sql in
        func exists() async throws -> Bool {
          let row = try await sql.raw(
            "SELECT to_regclass('server_deploy_generation') IS NOT NULL AS found"
          ).first()
          return try #require(row).decode(column: "found", as: Bool.self)
        }
        func next() async throws -> Int64 {
          let row = try await sql.raw(
            "SELECT nextval('server_deploy_generation') AS generation"
          ).first()
          return try #require(row).decode(column: "generation", as: Int64.self)
        }
        #expect(try await exists())
        #expect(try await [next(), next(), next()] == [1, 2, 3])
        try await app.autoRevert()
        #expect(try await !exists())
        try await app.autoMigrate()
        #expect(try await next() == 1)
      }
    }

    @Test("Every constraint and unique index has a violation below")
    func completeness() async throws {
      try await withFreshSchema { _, sql in
        let names = try await sql.raw(
          """
          SELECT c.conname::text AS name FROM pg_constraint c
          WHERE c.conrelid = ANY (\(bind: tables)::regclass[]) AND c.contype IN ('c','f','p','u','x')
          UNION
          SELECT i.indexrelid::regclass::text FROM pg_index i
          WHERE i.indrelid = ANY (\(bind: tables)::regclass[]) AND i.indisunique
          """
        ).all().map { try $0.decode(column: "name", as: String.self) }
        #expect(Set(names) == Set(violations.map(\.constraint)))
      }
    }

    @Test("Postgres rejects each violation", arguments: violations)
    func rejects(_ violation: Violation) async throws {
      try await withFreshSchema { _, sql in
        for statement in seed + [violation.setup].compactMap(\.self) {
          try await sql.raw("\(unsafeRaw: statement)").run()
        }
        let error = await #expect(throws: PSQLError.self) {
          try await sql.raw("\(unsafeRaw: violation.statement)").run()
        }
        #expect(error?.serverInfo?[.sqlState] == violation.state)
        #expect(error?.serverInfo?[.constraintName] == violation.constraint)
      }
    }

    @Test("A match may end in any scored way, or voided without an outcome")
    func acceptedEndings() async throws {
      try await withFreshSchema { _, sql in
        try await sql.raw("\(unsafeRaw: seed[3])").run()
        let scored = ["completed", "forfeit_quit", "forfeit_missed_turns", "double_forfeit"]
        for (index, reason) in (scored + ["voided"]).enumerated() {
          let ended = match(
            "'00000000-0000-0000-0000-0000000000b\(index)'", status: finished.status,
            outcome: reason == "voided" ? "NULL" : finished.outcome, reason: "'\(reason)'",
            finished: finished.at)
          try await sql.raw("\(unsafeRaw: ended)").run()
        }
        let row = try await sql.raw("SELECT count(*) AS n FROM matches").first()
        #expect(try #require(row).decode(column: "n", as: Int.self) == 5)
      }
    }

    @Test("The deletes the schema allows cascade or null out")
    func deletes() async throws {
      try await withPostgres { _, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        func count(_ query: String) async throws -> Int {
          let row = try await sql.raw("SELECT count(*) AS n FROM \(unsafeRaw: query)").first()
          return try #require(row).decode(column: "n", as: Int.self)
        }
        try await sql.raw("UPDATE match_players SET is_active = false").run()
        try await sql.raw("DELETE FROM users WHERE id = \(unsafeRaw: user1)").run()
        #expect(try await count("user_sessions") == 0)
        #expect(try await count("match_players WHERE user_id IS NULL") == 1)
        #expect(try await count("user_badges") == 0)
        #expect(try await count("user_passes") == 0)
        #expect(try await count("user_active_pass") == 0)
        #expect(try await count("pass_match_credits") == 0)
        // Deleting a user detaches purchase_transactions (ON DELETE SET NULL) so Restore can rebind.
        #expect(try await count("purchase_transactions WHERE user_id IS NULL") == 1)
        try await sql.raw("DELETE FROM matches").run()
        #expect(try await count("match_players") == 0)
        #expect(try await count("match_turns") == 0)
      }
    }

    @Test("M7 reverts while the Hall of Fame is empty, and refuses once it is not")
    func m7Revert() async throws {
      try await withFreshSchema { app, sql in
        let m7 = M7CreateHallOfFameAndBadges()
        func present() async throws -> [String] {
          try await existing(sql).filter { ["seasonal_hall_of_fame", "user_badges"].contains($0) }
        }
        try await m7.revert(on: app.db(.psql))
        #expect(try await present().isEmpty)
        try await m7.prepare(on: app.db(.psql))
        #expect(try await present() == ["seasonal_hall_of_fame", "user_badges"])

        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        let error = await #expect(throws: PSQLError.self) {
          try await m7.revert(on: app.db(.psql))
        }
        #expect(error?.serverInfo?[.sqlState] == "P0001")
        #expect(error?.serverInfo?[.message]?.contains("M7 revert refused") == true)
        #expect(try await present() == ["seasonal_hall_of_fame", "user_badges"])
        let row = try await sql.raw("SELECT count(*) AS n FROM seasonal_hall_of_fame").first()
        #expect(try #require(row).decode(column: "n", as: Int.self) == 1)
        // Left empty, so the next schema rebuild can revert it.
        try await sql.raw("TRUNCATE seasonal_hall_of_fame").run()
      }
    }

    @Test("Reverting M8 preserves the users table and its rows, and re-migrates cleanly")
    func m8RevertPreservesUsers() async throws {
      try await withFreshSchema { app, sql in
        try await sql.raw(
          """
          INSERT INTO users (id, username, current_season_elo, lifetime_best_elo,
                             apple_sub, bases_consent_version, bases_consent_at,
                             created_at, updated_at)
          VALUES (\(unsafeRaw: user1), 'Ada', 1350, 1400, 'sub-keep', 1, now(), now(), now())
          """
        ).run()

        let m8 = M8AlterUsersForAuth()
        try await m8.revert(on: app.db(.psql))

        // `users` table and row must survive M8 revert!
        let survived = try await sql.raw(
          "SELECT username, current_season_elo FROM users WHERE id = \(unsafeRaw: user1)"
        ).first()
        #expect(try #require(survived).decode(column: "username", as: String.self) == "Ada")
        #expect(try #require(survived).decode(column: "current_season_elo", as: Int.self) == 1350)

        // Added M8 columns and index must be gone.
        let remainingColumns = try await sql.raw(
          """
          SELECT count(*) AS n FROM information_schema.columns
          WHERE table_name = 'users'
            AND column_name IN ('apple_sub', 'apple_refresh_token_enc', 'apple_token_key_version',
                                'username_changed_at', 'bases_consent_version', 'bases_consent_at')
          """
        ).first()
        #expect(try #require(remainingColumns).decode(column: "n", as: Int.self) == 0)

        let indexExists = try await sql.raw(
          "SELECT to_regclass('users_apple_sub_key') IS NOT NULL AS found"
        ).first()
        #expect(try #require(indexExists).decode(column: "found", as: Bool.self) == false)

        // Re-running M8 prepare restores the columns and constraints cleanly.
        try await m8.prepare(on: app.db(.psql))
        let restoredColumns = try await sql.raw(
          """
          SELECT count(*) AS n FROM information_schema.columns
          WHERE table_name = 'users'
            AND column_name IN ('apple_sub', 'apple_refresh_token_enc', 'apple_token_key_version',
                                'username_changed_at', 'bases_consent_version', 'bases_consent_at')
          """
        ).first()
        #expect(try #require(restoredColumns).decode(column: "n", as: Int.self) == 6)
      }
    }

    @Test("Reverting M13 preserves matches and match_players rows, and re-migrates cleanly")
    func m13RevertPreservesMatches() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }

        let m13 = M13CreatePassTables()
        try await m13.revert(on: app.db(.psql))

        let matchesCount = try await sql.raw("SELECT count(*) AS n FROM matches").first()
        #expect(try #require(matchesCount).decode(column: "n", as: Int.self) == 2)
        let playersCount = try await sql.raw("SELECT count(*) AS n FROM match_players").first()
        #expect(try #require(playersCount).decode(column: "n", as: Int.self) == 1)

        for dropped in ["user_passes", "user_active_pass", "pass_match_credits"] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: dropped)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == false)
        }

        try await m13.prepare(on: app.db(.psql))
        for restored in ["user_passes", "user_active_pass", "pass_match_credits"] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: restored)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == true)
        }
      }
    }

    @Test("M14 reverts while purchase_transactions is empty, and refuses once rows exist")
    func m14RevertRefusesNonEmptyLedger() async throws {
      try await withFreshSchema { app, sql in
        let m14 = M14CreatePurchaseTransactions()
        try await m14.revert(on: app.db(.psql))
        let dropped = try await sql.raw(
          "SELECT to_regclass('purchase_transactions') IS NOT NULL AS found"
        ).first()
        #expect(try #require(dropped).decode(column: "found", as: Bool.self) == false)

        try await m14.prepare(on: app.db(.psql))
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        try await sql.raw(
          """
          INSERT INTO purchase_transactions (
            original_transaction_id, transaction_id, user_id, product_id, season_id,
            purchase_kind, environment, status, purchased_at, signed_at
          )
          VALUES (
            'orig-keep', 'txn-keep', \(unsafeRaw: user1),
            'com.surrealdente.surrealpolitik.pass.2027s1', '2027-s1',
            'pass', 'Production', 'active', now(), now()
          )
          """
        ).run()

        let error = await #expect(throws: PSQLError.self) {
          try await m14.revert(on: app.db(.psql))
        }
        #expect(error?.serverInfo?[.sqlState] == "P0001")
        #expect(error?.serverInfo?[.message]?.contains("M14 revert refused") == true)
        try await sql.raw("TRUNCATE purchase_transactions").run()
      }
    }

    @Test("M15 enforces seasonal_hall_of_fame_stage_look_check and reverts only its added column")
    func m15StageLookConstraintAndRevert() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        let badError = await #expect(throws: PSQLError.self) {
          try await sql.raw(
            """
            INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look)
            VALUES ('2026-Q4', 2, \(unsafeRaw: user1), 1400, '{}'::jsonb, '[]'::jsonb)
            """
          ).run()
        }
        #expect(badError?.serverInfo?[.sqlState] == "23514")
        #expect(badError?.serverInfo?[.constraintName] == "seasonal_hall_of_fame_stage_look_check")

        // Valid object succeeds
        try await sql.raw(
          """
          INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look)
          VALUES ('2026-Q4', 2, \(unsafeRaw: user1), 1400, '{}'::jsonb, '{"themeId":"midnight_grand_opera"}'::jsonb)
          """
        ).run()

        // Revert removes ONLY stage_look while keeping all other columns and Hall of Fame rows intact
        let m15 = M15AddHallOfFameStageLook()
        try await m15.revert(on: app.db(.psql))
        let remaining = try await sql.raw("SELECT count(*) AS n FROM seasonal_hall_of_fame").first()
        #expect(try #require(remaining).decode(column: "n", as: Int.self) == 2)
        let columnsAfterRevert = try await sql.raw(
          """
          SELECT column_name::text AS name
          FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'seasonal_hall_of_fame'
          """
        ).all().map { try $0.decode(column: "name", as: String.self) }
        #expect(!columnsAfterRevert.contains("stage_look"))
        #expect(
          Set(columnsAfterRevert)
            == Set([
              "season_id", "rank", "user_id", "final_elo", "look", "party_id", "cabinet_role",
              "cabinet_score",
            ])
        )

        try await m15.prepare(on: app.db(.psql))
      }
    }

    @Test(
      "M16 refuses revert while computer seats exist, reverts cleanly once removed, and backfills lifetime_human_matches"
    )
    func m16RevertPreservesTables() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        let m16 = M16AddV4RulesComputerAndFairPlay()

        // Active computer seat blocks M16 revert
        try await sql.raw(
          """
          INSERT INTO match_players (match_id, seat, user_id, computer_difficulty, is_active, bases, half_points)
          VALUES (\(unsafeRaw: match1), 2, NULL, 'hard', true, '{}'::jsonb, 0)
          """
        ).run()
        let activeRevertErr = await #expect(throws: PSQLError.self) {
          try await m16.revert(on: app.db(.psql))
        }
        #expect(activeRevertErr?.serverInfo?[.sqlState] == "P0001")
        #expect(activeRevertErr?.serverInfo?[.message]?.contains("M16 revert refused") == true)

        // Finished computer seat ALSO blocks M16 revert
        try await sql.raw(
          "UPDATE match_players SET is_active = false WHERE match_id = \(unsafeRaw: match1) AND seat = 2"
        ).run()
        let finishedRevertErr = await #expect(throws: PSQLError.self) {
          try await m16.revert(on: app.db(.psql))
        }
        #expect(finishedRevertErr?.serverInfo?[.sqlState] == "P0001")
        #expect(finishedRevertErr?.serverInfo?[.message]?.contains("M16 revert refused") == true)

        // Delete computer seat, then revert succeeds while preserving tables & rows
        try await sql.raw(
          "DELETE FROM match_players WHERE match_id = \(unsafeRaw: match1) AND seat = 2"
        ).run()
        try await m16.revert(on: app.db(.psql))

        let matchesCount = try await sql.raw("SELECT count(*) AS n FROM matches").first()
        #expect(try #require(matchesCount).decode(column: "n", as: Int.self) == 2)
        let usersCount = try await sql.raw("SELECT count(*) AS n FROM users").first()
        #expect(try #require(usersCount).decode(column: "n", as: Int.self) == 2)

        let idxExists = try await sql.raw(
          "SELECT to_regclass('matches_series_idx') IS NOT NULL AS found"
        ).first()
        #expect(try #require(idxExists).decode(column: "found", as: Bool.self) == false)

        // Insert a pre-existing finished human match before re-applying M16 to verify backfill
        try await sql.raw(
          """
          UPDATE matches SET status = 'finished', outcome = 'p1_win', end_reason = 'completed', finished_at = now()
          WHERE id = \(unsafeRaw: match2)
          """
        ).run()
        try await sql.raw(
          """
          INSERT INTO match_players (match_id, seat, user_id, is_active, bases, half_points)
          VALUES (\(unsafeRaw: match2), 1, \(unsafeRaw: user1), false, '{}'::jsonb, 12),
                 (\(unsafeRaw: match2), 2, \(unsafeRaw: user2), false, '{}'::jsonb, 4)
          """
        ).run()

        try await m16.prepare(on: app.db(.psql))
        let idxRestored = try await sql.raw(
          "SELECT to_regclass('matches_series_idx') IS NOT NULL AS found"
        ).first()
        #expect(try #require(idxRestored).decode(column: "found", as: Bool.self) == true)

        let backfilled1 = try await sql.raw(
          "SELECT lifetime_human_matches FROM users WHERE id = \(unsafeRaw: user1)"
        ).first()
        #expect(
          try #require(backfilled1).decode(column: "lifetime_human_matches", as: Int.self) == 1)
        let backfilled2 = try await sql.raw(
          "SELECT lifetime_human_matches FROM users WHERE id = \(unsafeRaw: user2)"
        ).first()
        #expect(
          try #require(backfilled2).decode(column: "lifetime_human_matches", as: Int.self) == 1)
      }
    }

    @Test("M17 reverts only its 4 tables and re-migrates cleanly")
    func m17RevertAndRemigrate() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }
        let m17 = M17CreateReportCardsAndModeration()
        try await m17.revert(on: app.db(.psql))

        for dropped in [
          "player_report_cards", "player_rating_history", "player_reports", "player_blocks",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: dropped)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == false)
        }
        let usersCount = try await sql.raw("SELECT count(*) AS n FROM users").first()
        #expect(try #require(usersCount).decode(column: "n", as: Int.self) == 2)

        try await m17.prepare(on: app.db(.psql))
        for restored in [
          "player_report_cards", "player_rating_history", "player_reports", "player_blocks",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: restored)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == true)
        }
      }
    }

    @Test("M18 enforces party CHECK constraints, reverts only its added columns, and re-migrates")
    func m18PartyConstraintsAndRevert() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }

        // Non-object party_bases JSON is rejected by match_players_party_bases_check
        let badPartyBasesErr = await #expect(throws: PSQLError.self) {
          try await sql.raw(
            """
            INSERT INTO match_players (match_id, seat, user_id, is_active, bases, party_id, party_bases, half_points)
            VALUES (\(unsafeRaw: match1), 2, \(unsafeRaw: user2), true, '{}'::jsonb, 'taurine_thicknecks', '[]'::jsonb, 0)
            """
          ).run()
        }
        #expect(badPartyBasesErr?.serverInfo?[.sqlState] == "23514")
        #expect(
          badPartyBasesErr?.serverInfo?[.constraintName] == "match_players_party_bases_check")

        // Valid object party_bases succeeds
        try await sql.raw(
          """
          INSERT INTO match_players (match_id, seat, user_id, is_active, bases, party_id, party_bases, half_points)
          VALUES (\(unsafeRaw: match1), 2, \(unsafeRaw: user2), true, '{}'::jsonb, 'taurine_thicknecks', '{"bases":{}}'::jsonb, 0)
          """
        ).run()

        // Rollback-safe expand-only guarantee: an older revision's deleteAccount (which clears
        // user_id/final_elo/look/stage_look without knowing about party_id) must NOT fail with 23514.
        try await sql.raw(
          """
          INSERT INTO seasonal_hall_of_fame (season_id, rank, user_id, final_elo, look, stage_look, party_id)
          VALUES ('2026-Q4', 3, NULL, NULL, NULL, NULL, 'taurine_thicknecks')
          """
        ).run()
        try await sql.raw(
          "DELETE FROM seasonal_hall_of_fame WHERE season_id = '2026-Q4' AND rank = 3"
        ).run()

        // Revert removes ONLY the party columns while keeping tables and rows intact
        let m18 = M18AddPoliticalParties()
        try await m18.revert(on: app.db(.psql))

        let usersCount = try await sql.raw("SELECT count(*) AS n FROM users").first()
        #expect(try #require(usersCount).decode(column: "n", as: Int.self) == 2)
        let playersCount = try await sql.raw("SELECT count(*) AS n FROM match_players").first()
        #expect(try #require(playersCount).decode(column: "n", as: Int.self) == 2)
        let hofCount = try await sql.raw("SELECT count(*) AS n FROM seasonal_hall_of_fame").first()
        #expect(try #require(hofCount).decode(column: "n", as: Int.self) == 1)

        let mpCols = try await sql.raw(
          """
          SELECT column_name::text AS name
          FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'match_players'
          """
        ).all().map { try $0.decode(column: "name", as: String.self) }
        #expect(!mpCols.contains("party_id"))
        #expect(!mpCols.contains("party_bases"))

        // Re-migrate cleanly and confirm columns & constraints are back
        try await m18.prepare(on: app.db(.psql))
        let mpColsRestored = try await sql.raw(
          """
          SELECT column_name::text AS name
          FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'match_players'
          """
        ).all().map { try $0.decode(column: "name", as: String.self) }
        #expect(mpColsRestored.contains("party_id"))
        #expect(mpColsRestored.contains("party_bases"))
      }
    }

    @Test(
      "M19 enforces every election and friend constraint, generated columns, revert, and re-apply")
    func m19ElectionAndFriendConstraintsAndRevert() async throws {
      try await withFreshSchema { app, sql in
        for statement in seed { try await sql.raw("\(unsafeRaw: statement)").run() }

        let challenge2 = "'00000000-0000-0000-0000-0000000000c2'"

        // Seed rows already include valid M19 rows; verify generated columns on player_season_party_totals.
        let genRow = try #require(
          try await sql.raw(
            """
            SELECT effective_votes, cabinet_score
            FROM player_season_party_totals
            WHERE season_id = '2026-Q4' AND user_id = \(unsafeRaw: user1) AND party_id = 'horned_up'
            """
          ).first()
        )
        // 200 + LEAST(600, 400 + 200/2) = 200 + 500 = 700
        #expect(try genRow.decode(column: "effective_votes", as: Int.self) == 700)
        // 1350 + LEAST(200, 200/25) = 1358
        #expect(try genRow.decode(column: "cabinet_score", as: Int.self) == 1358)

        let m19Violations: [Violation] = [
          check(
            "matches_origin_ck",
            "UPDATE matches SET match_origin = 3 WHERE id = \(match1)"),
          check(
            "matches_election_context_ck",
            "UPDATE matches SET election_context = 4 WHERE id = \(match1)"),
          check(
            "matches_series_vote_mult_bps_ck",
            "UPDATE matches SET series_vote_mult_bps = 12000 WHERE id = \(match1)"),
          check(
            "matches_friend_efficiency_bps_ck",
            "UPDATE matches SET friend_efficiency_bps = 10001 WHERE id = \(match1)"),
          check(
            "match_players_party_mult_rank_ck",
            "UPDATE match_players SET party_mult_rank_at_match = 9 WHERE match_id = \(match1) AND seat = 1"
          ),
          check(
            "hall_cabinet_role_ck",
            "UPDATE seasonal_hall_of_fame SET cabinet_role = 3 WHERE season_id = '2026-Q4' AND rank = 1"
          ),
          check(
            "hall_cabinet_score_ck",
            "UPDATE seasonal_hall_of_fame SET cabinet_score = -1 WHERE season_id = '2026-Q4' AND rank = 1"
          ),
          check(
            "spa_midseason_switches_ck",
            """
            INSERT INTO season_party_affiliations (season_id, user_id, current_party_id, midseason_switch_count)
            VALUES ('2026-Q4', \(user1), 'horned_up', 2)
            """),
          unique(
            "pve_idempotency_key_uq",
            """
            INSERT INTO party_vote_events (
              idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id,
              is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win
            )
            VALUES ('match:seed:seat:1', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 100, true)
            """),
          check(
            "pve_winner_rank_ck",
            """
            INSERT INTO party_vote_events (
              idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id,
              is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win
            )
            VALUES ('match:bad:wr', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 0, 2, 100, true)
            """),
          check(
            "pve_loser_rank_ck",
            """
            INSERT INTO party_vote_events (
              idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id,
              is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win
            )
            VALUES ('match:bad:lr', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 9, 100, true)
            """),
          check(
            "pve_vote_delta_ck",
            """
            INSERT INTO party_vote_events (
              idempotency_key, season_id, match_id, user_id, party_id, opponent_party_id,
              is_friend_match, winner_mult_rank, loser_mult_rank, applied_vote_delta, is_cross_party_win
            )
            VALUES ('match:bad:delta', '2026-Q4', \(match1), \(user1), 'horned_up', 'bleached_brass', false, 5, 2, 451, true)
            """),
          unique(
            "pspt_one_active_party_uq",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, is_active_affiliation) VALUES ('2026-Q4', \(user1), 'bleached_brass', true)"
          ),
          check(
            "pspt_public_votes_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_net_votes) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "pspt_friend_votes_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, friend_net_votes) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "pspt_ge_matches_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_ge_matches) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "pspt_ge_wins_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, public_ge_wins) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "pspt_cp_wins_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, cross_party_wins_total) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "pspt_elo_ck",
            "INSERT INTO player_season_party_totals (season_id, user_id, party_id, personal_elo_snapshot) VALUES ('2026-Q4', \(user2), 'horned_up', -1)"
          ),
          check(
            "psar_votes_ck",
            "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_votes_total) VALUES ('2026-Q4', 'horned_up', -1)"
          ),
          check(
            "psar_units_ck",
            "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_voter_units) VALUES ('2026-Q4', 'horned_up', -1)"
          ),
          check(
            "psar_wins_ck",
            "INSERT INTO party_season_anon_rollups (season_id, party_id, anon_cross_party_wins) VALUES ('2026-Q4', 'horned_up', -1)"
          ),
          check(
            "pes_k2_ck",
            "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('2026-Q4', 9, 3, '[]'::jsonb)"
          ),
          check(
            "pes_k3_ck",
            "INSERT INTO party_election_snapshots (season_id, k2_slate_size, k3_slate_size, standings_json) VALUES ('2026-Q4', 10, 11, '[]'::jsonb)"
          ),
          check(
            "fc_eff_bps_ck",
            """
            INSERT INTO friend_challenges (
              challenge_id, code, challenger_id, challenger_bases, challenger_party_id,
              challenger_look, efficiency_bps, status, expires_at
            )
            VALUES (\(challenge2), 'CDFGHJ', \(user1), '{}'::jsonb, 'horned_up', '{}'::jsonb, 10001, 'open', now() + interval '15 minutes')
            """),
          check(
            "fc_status_ck",
            """
            INSERT INTO friend_challenges (
              challenge_id, code, challenger_id, challenger_bases, challenger_party_id,
              challenger_look, status, expires_at
            )
            VALUES (\(challenge2), 'CDFGHJ', \(user1), '{}'::jsonb, 'horned_up', '{}'::jsonb, 'bogus', now() + interval '15 minutes')
            """),
          unique(
            "fc_open_code_uq",
            """
            INSERT INTO friend_challenges (
              challenge_id, code, challenger_id, challenger_bases, challenger_party_id,
              challenger_look, status, expires_at
            )
            VALUES (\(challenge2), 'BCDFGH', \(user2), '{}'::jsonb, 'bleached_brass', '{}'::jsonb, 'open', now() + interval '15 minutes')
            """),
          check(
            "fpwu_completed_ck",
            "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user1), \(user2), -1)"
          ),
          check(
            "fpwu_user_order_ck",
            "INSERT INTO friend_pair_weekly_usage (iso_week_start, user_low_id, user_high_id, completed_matches) VALUES ('2026-12-28', \(user2), \(user1), 1)"
          ),
        ]

        for violation in m19Violations {
          let err = await #expect(throws: PSQLError.self, "\(violation.testDescription)") {
            try await sql.raw("\(unsafeRaw: violation.statement)").run()
          }
          #expect(err?.serverInfo?[.sqlState] == violation.state, "\(violation.testDescription)")
          #expect(
            err?.serverInfo?[.constraintName] == violation.constraint,
            "\(violation.testDescription)")
        }

        // Revert removes ONLY M19 tables and columns while keeping existing tables & rows intact
        let m19 = M19AddPartyElectionsAndFriendChallenges()
        try await m19.revert(on: app.db(.psql))

        for dropped in [
          "season_party_affiliations", "season_party_switch_ledger", "party_vote_events",
          "player_season_party_totals", "party_season_anon_rollups", "party_election_snapshots",
          "seasonal_cabinet", "friend_challenges", "friend_pair_weekly_usage",
          "friend_user_weekly_usage",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: dropped)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == false)
        }
        let matchesCount = try await sql.raw("SELECT count(*) AS n FROM matches").first()
        #expect(try #require(matchesCount).decode(column: "n", as: Int.self) == 2)
        let hofCount = try await sql.raw("SELECT count(*) AS n FROM seasonal_hall_of_fame").first()
        #expect(try #require(hofCount).decode(column: "n", as: Int.self) == 1)

        // Re-apply cleanly
        try await m19.prepare(on: app.db(.psql))
        for restored in [
          "season_party_affiliations", "season_party_switch_ledger", "party_vote_events",
          "player_season_party_totals", "party_season_anon_rollups", "party_election_snapshots",
          "seasonal_cabinet", "friend_challenges", "friend_pair_weekly_usage",
          "friend_user_weekly_usage",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: restored)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == true)
        }
      }
    }

    @Test("M20 pre-store security constraints and safe revert")
    func m20ConstraintsAndSafeRevert() async throws {
      try await withPostgres { app, sql in
        for statement in seed {
          try await sql.raw("\(unsafeRaw: statement)").run()
        }

        let m20 = M20PreStoreSecurityAndHardening()
        // 1. Refuse revert when ONLY user_suspensions rows exist (zero anonymized player_reports).
        await #expect(throws: PSQLError.self) {
          try await m20.revert(on: app.db(.psql))
        }
        try await sql.raw("TRUNCATE user_suspensions").run()

        // 2. Verify player_reports supports nullable reported_user_id and refuse revert when ONLY
        //    anonymized player_reports exist (zero user_suspensions).
        try await sql.raw(
          """
          UPDATE player_reports
          SET reported_user_id = NULL, reported_subject_hmac = \(unsafeRaw: hash), anonymized_at = now()
          WHERE id = \(unsafeRaw: report1)
          """
        ).run()
        await #expect(throws: PSQLError.self) {
          try await m20.revert(on: app.db(.psql))
        }
        try await sql.raw("DELETE FROM player_reports WHERE reported_user_id IS NULL").run()

        // Once explicitly cleared, safe revert removes ONLY M20 additions without dropping users or player_reports.
        try await m20.revert(on: app.db(.psql))
        let suspExists = try await sql.raw(
          "SELECT to_regclass('public.user_suspensions') IS NOT NULL AS found"
        ).first()
        #expect(try #require(suspExists).decode(column: "found", as: Bool.self) == false)
        let usersCount = try await sql.raw("SELECT count(*) AS n FROM users").first()
        #expect(try #require(usersCount).decode(column: "n", as: Int.self) == 2)

        // Re-apply cleanly.
        try await m20.prepare(on: app.db(.psql))
        let suspRestored = try await sql.raw(
          "SELECT to_regclass('public.user_suspensions') IS NOT NULL AS found"
        ).first()
        #expect(try #require(suspRestored).decode(column: "found", as: Bool.self) == true)
      }
    }

    @Test(
      "M21 dual-track pass claims, daily bonus, offer windows, mastery constraints & safe revert")
    func m21ConstraintsAndSafeRevert() async throws {
      try await withPostgres { app, sql in
        for statement in seed {
          try await sql.raw("\(unsafeRaw: statement)").run()
        }

        // Seed valid rows across all 4 M21 tables
        try await sql.raw(
          "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(unsafeRaw: user1), '2027-s1', 'free', 1)"
        ).run()
        try await sql.raw(
          "INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points) VALUES (\(unsafeRaw: user1), '2027-s1', '2027-01-01', 50)"
        ).run()
        try await sql.raw(
          "INSERT INTO pass_season_offers (season_id, offer_state) VALUES ('2027-s1', 'active')"
        ).run()
        try await sql.raw(
          "INSERT INTO user_item_mastery (user_id, item_key, debates_count) VALUES (\(unsafeRaw: user1), 'hat:press_fedora', 3)"
        ).run()

        let m21Violations: [Violation] = [
          unique(
            "pass_claimed_rewards_pkey",
            "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(user1), '2027-s1', 'free', 1)"
          ),
          foreignKey(
            "pass_claimed_rewards_user_id_fkey",
            "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(nobody), '2027-s1', 'free', 1)"
          ),
          check(
            "pass_claimed_rewards_season_id_ck",
            "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(user2), 's1', 'free', 1)"
          ),
          check(
            "pass_claimed_rewards_track_ck",
            "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(user2), '2027-s1', 'vip', 1)"
          ),
          check(
            "pass_claimed_rewards_level_ck",
            "INSERT INTO pass_claimed_rewards (user_id, season_id, track, level) VALUES (\(user2), '2027-s1', 'free', 0)"
          ),
          unique(
            "pass_daily_bonus_dates_pkey",
            "INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points) VALUES (\(user1), '2027-s2', '2027-01-01', 100)"
          ),
          foreignKey(
            "pass_daily_bonus_dates_user_id_fkey",
            "INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points) VALUES (\(nobody), '2027-s1', '2027-01-01', 50)"
          ),
          check(
            "pass_daily_bonus_season_id_ck",
            "INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points) VALUES (\(user2), 'x', '2027-01-01', 50)"
          ),
          check(
            "pass_daily_bonus_points_ck",
            "INSERT INTO pass_daily_bonus_dates (user_id, season_id, bonus_date, awarded_points) VALUES (\(user2), '2027-s1', '2027-01-02', 0)"
          ),
          unique(
            "pass_season_offers_pkey",
            "INSERT INTO pass_season_offers (season_id, offer_state) VALUES ('2027-s1', 'vault_closed')"
          ),
          check(
            "pass_season_offers_season_id_ck",
            "INSERT INTO pass_season_offers (season_id, offer_state) VALUES ('x', 'active')"
          ),
          check(
            "pass_season_offers_state_ck",
            "INSERT INTO pass_season_offers (season_id, offer_state) VALUES ('2027-s2', 'bogus')"
          ),
          check(
            "pass_season_offers_window_ck",
            "INSERT INTO pass_season_offers (season_id, offer_state, special_starts_at, special_ends_at) VALUES ('2027-s2', 'special_reoffer', now(), now())"
          ),
          unique(
            "user_item_mastery_pkey",
            "INSERT INTO user_item_mastery (user_id, item_key, debates_count) VALUES (\(user1), 'hat:press_fedora', 5)"
          ),
          foreignKey(
            "user_item_mastery_user_id_fkey",
            "INSERT INTO user_item_mastery (user_id, item_key, debates_count) VALUES (\(nobody), 'hat:press_fedora', 1)"
          ),
          check(
            "user_item_mastery_key_ck",
            "INSERT INTO user_item_mastery (user_id, item_key, debates_count) VALUES (\(user2), 'ab', 1)"
          ),
          check(
            "user_item_mastery_count_ck",
            "INSERT INTO user_item_mastery (user_id, item_key, debates_count) VALUES (\(user2), 'hat:bowler', -1)"
          ),
        ]

        for violation in m21Violations {
          let err = await #expect(throws: PSQLError.self, "\(violation.testDescription)") {
            try await sql.raw("\(unsafeRaw: violation.statement)").run()
          }
          #expect(err?.serverInfo?[.sqlState] == violation.state, "\(violation.testDescription)")
          #expect(
            err?.serverInfo?[.constraintName] == violation.constraint,
            "\(violation.testDescription)")
        }

        // Guarded revert refuses while ANY of the 4 M21 tables holds rows
        let m21 = M21PassClaimsAndMastery()
        await #expect(throws: PSQLError.self) {
          try await m21.revert(on: app.db(.psql))
        }
        try await sql.raw("TRUNCATE pass_claimed_rewards").run()
        await #expect(throws: PSQLError.self) {
          try await m21.revert(on: app.db(.psql))
        }
        try await sql.raw("TRUNCATE pass_daily_bonus_dates").run()
        await #expect(throws: PSQLError.self) {
          try await m21.revert(on: app.db(.psql))
        }
        try await sql.raw("TRUNCATE pass_season_offers").run()
        await #expect(throws: PSQLError.self) {
          try await m21.revert(on: app.db(.psql))
        }
        try await sql.raw("TRUNCATE user_item_mastery").run()

        // Once explicitly cleared, safe revert drops ONLY M21 tables without touching user_passes
        try await m21.revert(on: app.db(.psql))
        for dropped in [
          "pass_claimed_rewards", "pass_daily_bonus_dates", "pass_season_offers",
          "user_item_mastery",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: dropped)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == false)
        }
        let usersCount = try await sql.raw("SELECT count(*) AS n FROM users").first()
        #expect(try #require(usersCount).decode(column: "n", as: Int.self) == 2)

        // Re-apply cleanly
        try await m21.prepare(on: app.db(.psql))
        for restored in [
          "pass_claimed_rewards", "pass_daily_bonus_dates", "pass_season_offers",
          "user_item_mastery",
        ] {
          let row = try await sql.raw(
            "SELECT to_regclass(\(bind: restored)) IS NOT NULL AS found"
          ).first()
          #expect(try #require(row).decode(column: "found", as: Bool.self) == true)
        }
      }
    }
  }
}
