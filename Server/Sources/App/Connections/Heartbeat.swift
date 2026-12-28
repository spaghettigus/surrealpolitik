import Synchronization

/// Counts pings that no pong has answered yet. Pongs arrive on a socket's synchronous callback.
public final class PongTracker: Sendable {
  private let unanswered = Mutex(0)

  public init() {}

  /// Counts for nothing when no ping is waiting: RFC 6455 allows unsolicited pongs, and one must
  /// not vouch for a ping that has yet to be sent.
  public func pongReceived() {
    unanswered.withLock { $0 = 0 }
  }

  func pingSent() {
    unanswered.withLock { $0 += 1 }
  }

  var missed: Int { unanswered.withLock { $0 } }
}

/// How the server checks that a connection is alive.
public struct Heartbeat: Sendable {
  let ping: @Sendable () async -> Void
  let pongs: PongTracker

  public init(ping: @escaping @Sendable () async -> Void, pongs: PongTracker) {
    self.ping = ping
    self.pongs = pongs
  }

  /// Pings until `maxMissed` in a row go unanswered; `false` if cancelled first.
  func runUntilSilent<C: Clock>(
    every interval: Duration, maxMissed: Int, clock: C
  ) async -> Bool where C.Duration == Duration {
    while true {
      do { try await clock.sleep(for: interval) } catch { return false }
      if pongs.missed >= maxMissed { return true }
      // Counted first: the answer can arrive before `ping` returns.
      pongs.pingSent()
      await ping()
    }
  }
}
