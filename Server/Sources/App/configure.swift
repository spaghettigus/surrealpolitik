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
  let loops = app.eventLoopGroup.makeIterator().reduce(0) { count, _ in count + 1 }
  app.logger.notice(
    """
    Postgres pool: \(loops) event loops with up to \(settings.poolSizePerEventLoop) connections \
    each, waiting at most \(settings.poolTimeoutSeconds) s for one
    """)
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
  app.http.server.configuration.shutdownTimeout = .seconds(Int64(config.serverShutdownSeconds))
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

  @Sendable func databaseStatus(_ request: Request) async -> HTTPStatus {
    do {
      try await checkDatabase()
      return .ok
    } catch {
      request.logger.error("Database is not ready: \(String(reflecting: error))")
      return .serviceUnavailable
    }
  }

  // Ignores `LISTEN`: a brief loss only delays a handoff, and must not take the one server that is
  // running out of traffic.
  app.get("healthz", "ready") { request async -> HTTPStatus in
    runtime.isDraining ? .serviceUnavailable : await databaseStatus(request)
  }

  app.get("healthz", "startup") { request async -> HTTPStatus in
    runtime.isListening ? await databaseStatus(request) : .serviceUnavailable
  }

  let sessions = BearerSessionAuthenticator(
    sessions: SessionAuthenticator(store: runtime.store),
    lookups: SessionLookupLimiter(limit: runtime.config.maxConcurrentSessionLookups))
  app.grouped(sessions).get("v1", "ws") { request async throws -> Response in
    // Refused here, not in Vapor's `shouldUpgrade`: a failure there never reaches the client as an
    // HTTP status.
    guard !runtime.isDraining else { throw Abort(.serviceUnavailable) }
    let user = try request.auth.require(AuthenticatedUser.self)
    let response = Response(status: .switchingProtocols)
    response.upgrader = BoundedWebSocketUpgrader(config: runtime.config) {
      runtime.accept($0, user: user)
    }
    return response
  }
}
