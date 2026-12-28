import Fluent
import FluentPostgresDriver
import Foundation
import GameWire
import Testing
import Vapor
import VaporTesting

@testable import App

@Suite("UsernamePolicy")
struct UsernamePolicyTests {
  @Test("Accepts valid 3-16 char stage names and up to 6 consecutive digits")
  func acceptsValidNames() throws {
    for name in [
      "Ada", "A_1", "Baron_Von_1924", "SixDigits123456", "Abcdefghijklmnop",
      "Spicy", "Prickly", "Despicable",
    ] {
      try UsernamePolicy.validate(name)
    }
  }

  @Test("Rejects invalid shape")
  func rejectsInvalidShape() {
    for bad in ["", "ab", "Abcdefghijklmnopq", "1Ada", "_Ada", "Ada-1", "Ada 1", "Äda1"] {
      #expect(throws: UsernameValidationError.invalidShape) {
        try UsernamePolicy.validate(bad)
      }
    }
  }

  @Test("Refuses 7 or more consecutive digits as personal data guard, even across underscores")
  func refusesSevenConsecutiveDigits() {
    #expect(throws: UsernameValidationError.tooManyConsecutiveDigits) {
      try UsernamePolicy.validate("A1234567")
    }
    #expect(throws: UsernameValidationError.tooManyConsecutiveDigits) {
      try UsernamePolicy.validate("Tel5551234999")
    }
    #expect(throws: UsernameValidationError.tooManyConsecutiveDigits) {
      try UsernamePolicy.validate("A555_123_4567")
    }
  }

  @Test("Refuses reserved names in folded form")
  func refusesReservedFolded() {
    for reserved in [
      "g_u_3_5_t", "r4d1c4l", "Surr34lp0l1t1k", "SurrealDente",
      "f0rm3r_c4nd1d4t3", "A_d_m_1_n", "M0d3r470r", "C0mp_u_7_3_r",
      "L1b3r4l", "M0d3r4t3", "C0n53rv4t1v3", "R34ct10n4ry", "D3l3t3d",
      "S74ff", "Sy5t3m", "Supp0rt", "Off1c14l", "Opp0n3nt",
    ] {
      #expect(throws: UsernameValidationError.reserved, "Expected reserved for \(reserved)") {
        try UsernamePolicy.validate(reserved)
      }
    }
  }

  @Test("Refuses profanity in folded form")
  func refusesProfanityFolded() {
    for profane in ["f_u_c_k_3_r", "sh1thead", "b17ch", "a_5_5_h_0_l_3", "pr1ck", "sp1c"] {
      #expect(throws: UsernameValidationError.profane, "Expected profane for \(profane)") {
        try UsernamePolicy.validate(profane)
      }
    }
  }
}

extension PostgresSuite {
  @Suite("Username Routes on Postgres")
  struct PostgresUsernameRouteTests {
    @Test(
      "First claim is free, case clash returns 409, and 30-day cooldown returns 429 with retryAfter ceiling"
    )
    func claimClashAndCooldown() async throws {
      let settings = try DatabaseSettings.fromEnvironment(
        for: .testing, defaultName: "surrealpolitik_test")
      try #require(settings.name.hasSuffix("_test"))

      try await withApp(
        configure: { app in
          try settings.register(on: app)
          ServerMigrations.register(on: app)
          let store = PostgresMatchStore(database: { app.db(.psql) })
          try configure(app, store: store, clock: ContinuousClock(), startsBackgroundWork: false)
        },
        { app in
          try await migrateTestSchema(app)
          let sql = try #require(app.db(.psql) as? any SQLDatabase)
          try await sql.raw(
            "TRUNCATE users, seasons, matches, auth_nonces, apple_revocations CASCADE"
          ).run()

          let user1 = UUID()
          let user2 = UUID()
          let token1 = "user-1-token"
          let token2 = "user-2-token"
          for (user, token) in [(user1, token1), (user2, token2)] {
            try await sql.raw(
              "INSERT INTO users (id, created_at, updated_at) VALUES (\(bind: user), now(), now())"
            ).run()
            try await sql.raw(
              """
              INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
              VALUES (\(bind: UUID()), \(bind: user), \(bind: SessionTokenHasher.hash(token)),
                      now(), now() + interval '90 days')
              """
            ).run()
          }

          func putUsername(token: String, name: String) async throws -> TestingHTTPResponse {
            let data = try WireJSON.makeEncoder().encode(UpdateUsernameRequest(username: name))
            var captured: TestingHTTPResponse?
            try await app.testing().test(
              .PUT, "v1/account/username",
              beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                req.headers.contentType = .json
                req.body = .init(data: data)
              },
              afterResponse: { res async in
                captured = res
              })
            return try #require(captured)
          }

          // Reserved name -> 400 reservedUsername
          let reservedRes = try await putUsername(token: token1, name: "g_u_3_5_t")
          #expect(reservedRes.status == .badRequest)
          let reservedErr = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: reservedRes.body))
          #expect(reservedErr.code == .reservedUsername)

          // Profane name -> 400 reservedUsername (not misleading shape error)
          let profaneRes = try await putUsername(token: token1, name: "sh1thead")
          #expect(profaneRes.status == .badRequest)
          let profaneErr = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: profaneRes.body))
          #expect(profaneErr.code == .reservedUsername)

          // First claim is free -> 200
          let claimRes = try await putUsername(token: token1, name: "BaronAda")
          #expect(claimRes.status == .ok)
          let claimed = try WireJSON.makeDecoder().decode(
            AccountProfile.self, from: Data(buffer: claimRes.body))
          #expect(claimed.username == "BaronAda")
          #expect(claimed.usernameNextChangeAt != nil)

          // Case-insensitive clash by user2 -> 409 usernameTaken
          let clashRes = try await putUsername(token: token2, name: "baronada")
          #expect(clashRes.status == .conflict)
          let clashErr = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: clashRes.body))
          #expect(clashErr.code == .usernameTaken)

          // Immediate second change by user1 -> 429 usernameCooldown with retryAfter ceiling
          let cooldownRes = try await putUsername(token: token1, name: "CountessAda")
          #expect(cooldownRes.status == .tooManyRequests)
          let cooldownErr = try WireJSON.makeDecoder().decode(
            HTTPErrorResponse.self, from: Data(buffer: cooldownRes.body))
          #expect(cooldownErr.code == .usernameCooldown)
          let retryAfter = try #require(cooldownErr.retryAfter)
          // Roughly 30 days in the future and whole-second aligned.
          #expect(retryAfter.timeIntervalSinceNow > 29 * 86_400)
          #expect(retryAfter.timeIntervalSince1970.rounded() == retryAfter.timeIntervalSince1970)

          // Backdate username_changed_at by 31 days -> change succeeds!
          try await sql.raw(
            "UPDATE users SET username_changed_at = now() - interval '31 days' WHERE id = \(bind: user1)"
          ).run()
          let afterCooldownRes = try await putUsername(token: token1, name: "CountessAda")
          #expect(afterCooldownRes.status == .ok)
          let updated = try WireJSON.makeDecoder().decode(
            AccountProfile.self, from: Data(buffer: afterCooldownRes.body))
          #expect(updated.username == "CountessAda")
        })
    }
  }
}
