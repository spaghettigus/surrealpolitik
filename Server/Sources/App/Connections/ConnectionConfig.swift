/// Tunable limits and pacing for the online runtime.
public struct ConnectionConfig: Sendable {
  /// Largest WebSocket message in bytes, whether sent as one frame or in fragments.
  public var maxFrameSize = 16_384
  /// Most frames one message may arrive in; empty ones never reach a size limit.
  public var maxFragments = 64
  /// Bytes a socket may have waiting to be written before its client counts as stuck.
  public var maxPendingOutboundBytes = 262_144
  /// How long a client has to answer a close frame before its socket is cut off.
  public var closeGracePeriod: Duration = .seconds(2)
  public var pingInterval: Duration = .seconds(10)
  public var maxMissedPongs = 2
  /// How long a socket may stay open. Cloud Run cuts a request off after 3600 seconds, so the server
  /// asks the client to reconnect first.
  public var maxSocketLifetime: Duration = .seconds(55 * 60)
  /// Messages one connection may send per `rateLimitWindow`.
  public var rateLimit = 30
  public var rateLimitWindow: Duration = .seconds(10)
  /// Delay before turn 0 opens.
  public var introMs = 6_000
  /// Delay before every later turn opens.
  public var revealMs = 4_000
  /// How long past the shown limit a pick still counts.
  public var graceMs = 750
  /// Delay before the open turn restarts after a takeover, so both players can reconnect.
  public var resumeWindowMs = 5_000
  public var orphanSlackSeconds = 30
  public var orphanSweepInterval: Duration = .seconds(30)
  /// Session lookups allowed to wait on the database at once; more are answered `503`.
  public var maxConcurrentSessionLookups = 16
  /// Limit on the whole shutdown drain. Cloud Run kills the process 10 seconds after `SIGTERM`, and
  /// Vapor's own `serverShutdownSeconds` come after this.
  public var drainDeadlineSeconds = 7
  public var serverShutdownSeconds = 2
  /// Seconds a drained instance with zero live connections stays liveness-healthy before
  /// `/healthz/live` returns `503` so Cloud Run replaces a wedged drained revision.
  public var drainedLivenessGraceSeconds = 60

  public init() {}
}
