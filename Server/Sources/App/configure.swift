import Fluent
import FluentPostgresDriver
import Vapor

/// Sets the server up on Postgres.
///
/// `startsBackgroundWork` must be `false` for one-off commands: `migrate` and `season-rollover` boot
/// the application too, and must not take over matches, or drain the serving instance, on the way.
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
  let store = PostgresMatchStore(
    database: { app.db(.psql) }, reportsDatabase: { app.db(.reports) })
  let reportStore = PostgresLeagueReportStore(database: { app.db(.reports) })
  let appleSignIn: AppleSignInService<ContinuousClock>?
  if startsBackgroundWork {
    let cipher = try AppleTokenCipher.fromEnvironment(for: app.environment)
    let appleConfig = try AppleSignInConfig.fromEnvironment(for: app.environment)
    appleSignIn = AppleSignInService(
      store: store, cipher: cipher, config: appleConfig, clock: ContinuousClock(),
      client: app.client, logger: app.logger)
  } else {
    appleSignIn = nil
  }
  return try configure(
    app, store: store, clock: ContinuousClock(),
    config: config, notifications: try settings.makePostgresConnectionConfiguration(),
    startsBackgroundWork: startsBackgroundWork,
    appleSignIn: appleSignIn,
    registerAuthRoutes: startsBackgroundWork,
    reportStore: reportStore,
    checkDatabase: { try await store.ping() })
}

/// Sets the server up on any store and clock.
@discardableResult
public func configure<C: Clock>(
  _ app: Application, store: any MatchStore, clock: C,
  config: ConnectionConfig = ConnectionConfig(),
  notifications: PostgresConnection.Configuration? = nil, startsBackgroundWork: Bool = true,
  appleSignIn: AppleSignInService<C>? = nil,
  appleRevoker: (any AppleTokenRevoking)? = nil,
  revocationOutbox: AppleRevocationOutbox<C>? = nil,
  registerAuthRoutes: Bool = true,
  authRateLimit: Int = AuthRateLimiter<C>.defaultLimit,
  authRateWindow: Duration = AuthRateLimiter<C>.defaultWindow,
  reportStore: (any LeagueReportStore)? = nil,
  leagueCache: LeagueCache<C>? = nil,
  onLeagueDataChanged: (@Sendable () async -> Void)? = nil,
  passConfig: PassFeatureConfig = .fromEnvironment(),
  appStoreVerifier: (any AppStoreJWSVerifying)? = nil,
  checkDatabase: @escaping @Sendable () async throws -> Void = {}
) throws -> ServerRuntime<C> where C.Duration == Duration {
  let resolvedAppleSignIn: AppleSignInService<C>?
  if let appleSignIn {
    resolvedAppleSignIn = appleSignIn
  } else if registerAuthRoutes {
    let cipher = try AppleTokenCipher.fromEnvironment(for: app.environment)
    let appleConfig = try AppleSignInConfig.fromEnvironment(for: app.environment)
    resolvedAppleSignIn = AppleSignInService(
      store: store, cipher: cipher, config: appleConfig, clock: clock,
      client: app.client, logger: app.logger)
  } else {
    resolvedAppleSignIn = nil
  }

  let resolvedRevocationOutbox: AppleRevocationOutbox<C>?
  if let revocationOutbox {
    resolvedRevocationOutbox = revocationOutbox
  } else if let resolvedAppleSignIn {
    let revoker =
      appleRevoker
      ?? HTTPAppleTokenRevoker(
        config: resolvedAppleSignIn.config, client: app.client, logger: app.logger)
    resolvedRevocationOutbox = AppleRevocationOutbox(
      store: store,
      cipher: resolvedAppleSignIn.cipher,
      mintClientSecret: { try await resolvedAppleSignIn.mintClientSecret() },
      revoker: revoker,
      clock: clock,
      logger: app.logger)
  } else {
    resolvedRevocationOutbox = nil
  }

  let resolvedLeagueCache =
    leagueCache
    ?? LeagueCache(store: reportStore ?? InMemoryLeagueReportStore(), clock: clock)
  let combinedOnLeagueDataChanged: @Sendable () async -> Void = {
    await resolvedLeagueCache.invalidateAll()
    if let onLeagueDataChanged {
      await onLeagueDataChanged()
    }
  }

  let runtime = ServerRuntime(
    store: store, clock: clock, config: config, notifications: notifications,
    startsBackgroundWork: startsBackgroundWork, logger: app.logger,
    revocationOutbox: resolvedRevocationOutbox,
    onLeagueDataChanged: combinedOnLeagueDataChanged)
  app.asyncCommands.use(
    SeasonRolloverCommand(
      service: SeasonRolloverService(
        store: store, logger: app.logger, onLeagueDataChanged: combinedOnLeagueDataChanged),
      clock: clock, config: config),
    as: "season-rollover")
  app.http.server.configuration.shutdownTimeout = .seconds(Int64(config.serverShutdownSeconds))
  // Registered after the database, so it shuts down first.
  app.lifecycle.use(runtime)
  let authRateLimiter = AuthRateLimiter(
    limit: authRateLimit, window: authRateWindow, clock: clock)
  let notificationRateLimiter = AuthRateLimiter(
    limit: max(120, authRateLimit), window: authRateWindow,
    maxGlobalRequestsPerWindow: 1_000, clock: clock)
  let appStoreNotificationRateLimiter = AuthRateLimiter(
    limit: max(120, authRateLimit), window: authRateWindow,
    maxGlobalRequestsPerWindow: 1_000, clock: clock)
  let reportRateLimiter = AuthRateLimiter(
    limit: 10, window: .seconds(3_600), maxGlobalRequestsPerWindow: 1_000, clock: clock)
  let challengeRateLimiter = AuthRateLimiter(
    limit: 5, window: .seconds(60), maxGlobalRequestsPerWindow: 1_000, clock: clock)
  let challengeLookupRateLimiter = AuthRateLimiter(
    limit: 30, window: .seconds(60), maxGlobalRequestsPerWindow: 1_000, clock: clock)
  let resolvedAppStoreVerifier =
    try appStoreVerifier
    ?? PassFeatureConfig.makeAppStoreVerifier(
      for: app.environment,
      purchasesEnabled: passConfig.purchasesEnabled
    )
  routes(
    app, runtime: runtime, appleSignIn: resolvedAppleSignIn,
    leagueCache: resolvedLeagueCache,
    passConfig: passConfig,
    appStoreVerifier: resolvedAppStoreVerifier,
    authRateLimiter: authRateLimiter,
    notificationRateLimiter: notificationRateLimiter,
    appStoreNotificationRateLimiter: appStoreNotificationRateLimiter,
    reportRateLimiter: reportRateLimiter,
    challengeRateLimiter: challengeRateLimiter,
    challengeLookupRateLimiter: challengeLookupRateLimiter,
    checkDatabase: checkDatabase)
  return runtime
}

private func routes<C: Clock>(
  _ app: Application, runtime: ServerRuntime<C>,
  appleSignIn: AppleSignInService<C>?,
  leagueCache: LeagueCache<C>,
  passConfig: PassFeatureConfig,
  appStoreVerifier: any AppStoreJWSVerifying,
  authRateLimiter: AuthRateLimiter<C>,
  notificationRateLimiter: AuthRateLimiter<C>,
  appStoreNotificationRateLimiter: AuthRateLimiter<C>,
  reportRateLimiter: AuthRateLimiter<C>,
  challengeRateLimiter: AuthRateLimiter<C>,
  challengeLookupRateLimiter: AuthRateLimiter<C>,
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

  if let appleSignIn {
    let accountDeletion = AccountDeletionService(
      store: runtime.store,
      matchmaker: runtime.matchmaker,
      registry: runtime.registry,
      rematchCoordinator: runtime.rematchCoordinator,
      connections: runtime.connections,
      revocationOutbox: runtime.revocationOutbox,
      logger: app.logger,
      onLeagueDataChanged: runtime.onLeagueDataChanged)
    AuthRoutes.register(
      on: app, runtime: runtime, sessions: sessions, appleSignIn: appleSignIn,
      accountDeletion: accountDeletion, rateLimiter: authRateLimiter,
      notificationRateLimiter: notificationRateLimiter)
  }
  LeagueRoutes.register(on: app, sessions: sessions, cache: leagueCache)
  ElectionAndChallengeRoutes.register(
    on: app,
    sessions: sessions,
    runtime: runtime,
    challengeRateLimiter: challengeRateLimiter,
    challengeLookupRateLimiter: challengeLookupRateLimiter,
    onLeagueDataChanged: runtime.onLeagueDataChanged ?? {}
  )
  StatsAndModerationRoutes.register(
    on: app, sessions: sessions, store: runtime.store,
    reportRateLimiter: reportRateLimiter,
    rematchCoordinator: runtime.rematchCoordinator)
  PassRoutes.register(
    on: app,
    sessions: sessions,
    store: runtime.store,
    config: passConfig,
    appStoreVerifier: appStoreVerifier,
    notificationRateLimiter: appStoreNotificationRateLimiter
  )
  #if DEBUG
    DebugTestSignIn.register(on: app, store: runtime.store)
  #endif
}
