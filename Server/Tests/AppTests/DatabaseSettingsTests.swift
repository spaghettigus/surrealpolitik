import Testing
import Vapor

@testable import App

@Suite("DatabaseSettings")
struct DatabaseSettingsTests {
  @Test("Development defaults match local Postgres 17 container")
  func developmentDefaults() throws {
    let settings = try DatabaseSettings.fromEnvironment(
      for: .development,
      defaultName: "surrealpolitik_dev",
      lookup: { _ in nil }
    )
    #expect(settings.endpoint == .tcp(host: "127.0.0.1", port: 5439, tls: .disable))
    #expect(settings.user == "surrealpolitik")
    #expect(settings.password == "surrealpolitik_local")
    #expect(settings.name == "surrealpolitik_dev")
  }

  @Test("Malformed port throws invalidPort instead of falling back")
  func invalidPortRejected() {
    let env: [String: String] = ["SURREALPOLITIK_DB_PORT": "5432 "]
    #expect(throws: DatabaseSettingsError.invalidPort("5432 ")) {
      try DatabaseSettings.fromEnvironment(
        for: .development,
        defaultName: "surrealpolitik_dev",
        lookup: { env[$0] }
      )
    }

    let zeroEnv: [String: String] = ["SURREALPOLITIK_DB_PORT": "0"]
    #expect(throws: DatabaseSettingsError.invalidPort("0")) {
      try DatabaseSettings.fromEnvironment(
        for: .testing,
        defaultName: "surrealpolitik_test",
        lookup: { zeroEnv[$0] }
      )
    }
  }

  @Test("Production requires explicit credentials, host or socket, and TLS on TCP")
  func productionGuards() throws {
    #expect(throws: DatabaseSettingsError.missingRequiredVariable("SURREALPOLITIK_DB_USER")) {
      try DatabaseSettings.fromEnvironment(
        for: .production,
        defaultName: "surrealpolitik_dev",
        lookup: { _ in nil }
      )
    }

    let baseProd: [String: String] = [
      "SURREALPOLITIK_DB_USER": "app",
      "SURREALPOLITIK_DB_PASSWORD": "secret",
      "SURREALPOLITIK_DB_NAME": "surrealpolitik",
      "SURREALPOLITIK_DB_HOST": "db.internal",
    ]

    let secure = try DatabaseSettings.fromEnvironment(
      for: .production,
      defaultName: "ignored",
      lookup: { baseProd[$0] }
    )
    #expect(secure.endpoint == .tcp(host: "db.internal", port: 5432, tls: .require))
    _ = try secure.makePostgresConfiguration()

    var insecure = baseProd
    insecure["SURREALPOLITIK_DB_TLS"] = "disable"
    #expect(throws: DatabaseSettingsError.insecureProductionConfiguration) {
      try DatabaseSettings.fromEnvironment(
        for: .production,
        defaultName: "ignored",
        lookup: { insecure[$0] }
      )
    }

    let socketProd: [String: String] = [
      "SURREALPOLITIK_DB_USER": "app",
      "SURREALPOLITIK_DB_PASSWORD": "secret",
      "SURREALPOLITIK_DB_NAME": "surrealpolitik",
      "SURREALPOLITIK_DB_SOCKET_PATH": "/cloudsql/proj:us-central1:db/.s.PGSQL.5432",
    ]
    let viaSocket = try DatabaseSettings.fromEnvironment(
      for: .production,
      defaultName: "ignored",
      lookup: { socketProd[$0] }
    )
    #expect(
      viaSocket.endpoint
        == .unixDomainSocket(path: "/cloudsql/proj:us-central1:db/.s.PGSQL.5432"))
    _ = try viaSocket.makePostgresConfiguration()
  }
}
