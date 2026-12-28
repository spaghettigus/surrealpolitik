import Fluent
import FluentPostgresDriver
import Vapor

/// Sets the server up on Postgres.
///
/// `startsBackgroundWork` must be `false` for one-off commands: `migrate` boots the application too,
/// and must not take over matches on its way.
@discardableResult
public func configure(
  _ app: Application, database settings: DatabaseSettings,
  config: ConnectionConfig = ConnectionConfig(), startsBackgroundWork: Bool = true
) throws -> ServerRuntime<ContinuousClock> {
  try settings.register(on: app)
  ServerMigrations.register(on: app)
  let store = PostgresMatchStore(database: { app.db(.psql) })
  return configure(
    app, store: store, clock: ContinuousClock(),
    config: config, notifications: try settings.makePostgresConnectionConfiguration(),
    startsBackgroundWork: startsBackgroundWork,
    checkDatabase: { try await store.ping() })
}

/// Sets the server up on any store and clock.
@discardableResult
public func configure<C: Clock>(
  _ app: Application, store: any MatchStore, clock: C,
  config: ConnectionConfig = ConnectionConfig(),
  notifications: PostgresConnection.Configuration? = nil, startsBackgroundWork: Bool = true,
  checkDatabase: @escaping @Sendable () async throws -> Void = {}
) -> ServerRuntime<C> where C.Duration == Duration {
  let runtime = ServerRuntime(
    store: store, clock: clock, config: config, notifications: notifications,
    startsBackgroundWork: startsBackgroundWork, logger: app.logger)
  // Registered after the database, so it shuts down first.
  app.lifecycle.use(runtime)
  routes(app, runtime: runtime, checkDatabase: checkDatabase)
  return runtime
}

private func routes<C: Clock>(
  _ app: Application, runtime: ServerRuntime<C>,
  checkDatabase: @escaping @Sendable () async throws -> Void
) where C.Duration == Duration {
  app.get("healthz", "live") { _ in HTTPStatus.ok }

  app.get("healthz", "ready") { request async -> HTTPStatus in
    guard !runtime.isDraining else { return .serviceUnavailable }
    do {
      try await checkDatabase()
      return .ok
    } catch {
      request.logger.error("Database is not ready: \(String(reflecting: error))")
      return .serviceUnavailable
    }
  }

  let sessions = BearerSessionAuthenticator(sessions: SessionAuthenticator(store: runtime.store))
  app.grouped(sessions).get("v1", "ws") { request async throws -> Response in
    // Refused here, not in Vapor's `shouldUpgrade`: a failure there never reaches the client as an
    // HTTP status.
    guard !runtime.isDraining else { throw Abort(.serviceUnavailable) }
    let user = try request.auth.require(AuthenticatedUser.self)
    let response = Response(status: .switchingProtocols)
    response.upgrader = BoundedWebSocketUpgrader(maxMessageSize: runtime.config.maxFrameSize) {
      runtime.accept($0, user: user)
    }
    return response
  }
}
