import Fluent
import FluentPostgresDriver
import NIOSSL
import Vapor

public enum DatabaseSettingsError: Error, Equatable, Sendable {
  case missingRequiredVariable(String)
  case invalidPort(String)
  case invalidTLSMode(String)
  case insecureProductionConfiguration
}

public enum DatabaseTLSMode: String, Sendable, Equatable {
  case disable
  case prefer
  case require
}

public enum DatabaseEndpoint: Sendable, Equatable {
  case tcp(host: String, port: Int, tls: DatabaseTLSMode)
  case unixDomainSocket(path: String)
}

/// Postgres connection settings, read from `SURREALPOLITIK_DB_*`.
public struct DatabaseSettings: Sendable, Equatable {
  public var endpoint: DatabaseEndpoint
  public var user: String
  public var password: String
  public var name: String

  public init(endpoint: DatabaseEndpoint, user: String, password: String, name: String) {
    self.endpoint = endpoint
    self.user = user
    self.password = password
    self.name = name
  }

  /// Reads database configuration from the environment.
  /// Production requires explicit credentials and either a Unix domain socket (such as Cloud SQL)
  /// or TCP with TLS enabled. Non-production defaults match the local Postgres 17 container.
  public static func fromEnvironment(
    for environment: Environment,
    defaultName: String,
    lookup: (String) -> String? = Environment.get
  ) throws(DatabaseSettingsError) -> DatabaseSettings {
    let isProduction = environment == .production

    func nonEmpty(_ key: String) -> String? {
      guard let raw = lookup(key), !raw.isEmpty else { return nil }
      return raw
    }

    let user: String
    let password: String
    let name: String
    if isProduction {
      guard let u = nonEmpty("SURREALPOLITIK_DB_USER") else {
        throw .missingRequiredVariable("SURREALPOLITIK_DB_USER")
      }
      guard let p = nonEmpty("SURREALPOLITIK_DB_PASSWORD") else {
        throw .missingRequiredVariable("SURREALPOLITIK_DB_PASSWORD")
      }
      guard let n = nonEmpty("SURREALPOLITIK_DB_NAME") else {
        throw .missingRequiredVariable("SURREALPOLITIK_DB_NAME")
      }
      user = u
      password = p
      name = n
    } else {
      user = nonEmpty("SURREALPOLITIK_DB_USER") ?? "surrealpolitik"
      password = nonEmpty("SURREALPOLITIK_DB_PASSWORD") ?? "surrealpolitik_local"
      name = nonEmpty("SURREALPOLITIK_DB_NAME") ?? defaultName
    }

    if let socketPath = nonEmpty("SURREALPOLITIK_DB_SOCKET_PATH") {
      return DatabaseSettings(
        endpoint: .unixDomainSocket(path: socketPath),
        user: user,
        password: password,
        name: name
      )
    }

    let host: String
    if isProduction {
      guard let h = nonEmpty("SURREALPOLITIK_DB_HOST") else {
        throw .missingRequiredVariable("SURREALPOLITIK_DB_HOST")
      }
      host = h
    } else {
      host = nonEmpty("SURREALPOLITIK_DB_HOST") ?? "127.0.0.1"
    }

    let port: Int
    if let rawPort = lookup("SURREALPOLITIK_DB_PORT") {
      guard let parsed = Int(rawPort), (1...65_535).contains(parsed) else {
        throw .invalidPort(rawPort)
      }
      port = parsed
    } else {
      port = isProduction ? 5432 : 5439
    }

    let tls: DatabaseTLSMode
    if let rawTLS = nonEmpty("SURREALPOLITIK_DB_TLS") {
      guard let parsed = DatabaseTLSMode(rawValue: rawTLS.lowercased()) else {
        throw .invalidTLSMode(rawTLS)
      }
      tls = parsed
    } else {
      tls = isProduction ? .require : .disable
    }

    if isProduction && tls == .disable {
      throw .insecureProductionConfiguration
    }

    return DatabaseSettings(
      endpoint: .tcp(host: host, port: port, tls: tls),
      user: user,
      password: password,
      name: name
    )
  }

  public func makePostgresConnectionConfiguration() throws -> PostgresConnection.Configuration {
    switch endpoint {
    case .unixDomainSocket(let path):
      return PostgresConnection.Configuration(
        unixSocketPath: path,
        username: user,
        password: password,
        database: name
      )
    case .tcp(let host, let port, let tlsMode):
      let tls: PostgresConnection.Configuration.TLS
      switch tlsMode {
      case .disable:
        tls = .disable
      case .prefer:
        tls = .prefer(try NIOSSLContext(configuration: .makeClientConfiguration()))
      case .require:
        tls = .require(try NIOSSLContext(configuration: .makeClientConfiguration()))
      }
      return PostgresConnection.Configuration(
        host: host,
        port: port,
        username: user,
        password: password,
        database: name,
        tls: tls
      )
    }
  }

  public func makePostgresConfiguration() throws -> SQLPostgresConfiguration {
    SQLPostgresConfiguration(coreConfiguration: try makePostgresConnectionConfiguration())
  }

  public func register(on app: Application) throws {
    app.databases.use(.postgres(configuration: try makePostgresConfiguration()), as: .psql)
  }
}
