import Fluent
import FluentPostgresDriver
import Vapor

/// Postgres connection settings, read from `SURREALPOLITIK_DB_*`.
public struct DatabaseSettings: Sendable, Equatable {
  public var host: String
  public var port: Int
  public var user: String
  public var password: String
  public var name: String

  /// The defaults match the local development container; `defaultName` picks the database.
  public static func fromEnvironment(defaultName: String) -> DatabaseSettings {
    DatabaseSettings(
      host: Environment.get("SURREALPOLITIK_DB_HOST") ?? "127.0.0.1",
      port: Environment.get("SURREALPOLITIK_DB_PORT").flatMap(Int.init) ?? 5439,
      user: Environment.get("SURREALPOLITIK_DB_USER") ?? "surrealpolitik",
      password: Environment.get("SURREALPOLITIK_DB_PASSWORD") ?? "surrealpolitik_local",
      name: Environment.get("SURREALPOLITIK_DB_NAME") ?? defaultName
    )
  }

  /// TLS is off for the local container; production transport security is set up with deployment.
  public var postgresConfiguration: SQLPostgresConfiguration {
    SQLPostgresConfiguration(
      hostname: host,
      port: port,
      username: user,
      password: password,
      database: name,
      tls: .disable
    )
  }

  public func register(on app: Application) {
    app.databases.use(.postgres(configuration: postgresConfiguration), as: .psql)
  }
}
