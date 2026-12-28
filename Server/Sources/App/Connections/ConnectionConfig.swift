/// Tunable limits and pacing for the online runtime.
public struct ConnectionConfig: Sendable {
  /// Largest WebSocket message in bytes, whether sent as one frame or in fragments.
  public var maxFrameSize = 16_384
  public var pingInterval: Duration = .seconds(10)
  public var maxMissedPongs = 2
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

  public init() {}
}
