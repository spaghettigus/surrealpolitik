import Synchronization

/// Remembers whether a pong arrived since the last check. Set from a socket's synchronous callback.
public final class PongFlag: Sendable {
  private let seen = Atomic(false)

  public init() {}

  public func mark() {
    seen.store(true, ordering: .relaxed)
  }

  func take() -> Bool {
    seen.exchange(false, ordering: .relaxed)
  }
}

/// How the server checks that a connection is alive.
public struct Heartbeat: Sendable {
  let ping: @Sendable () async -> Void
  let pongs: PongFlag

  public init(ping: @escaping @Sendable () async -> Void, pongs: PongFlag) {
    self.ping = ping
    self.pongs = pongs
  }

  /// Pings until `maxMissed` pongs in a row fail to arrive; `false` if cancelled first.
  func runUntilSilent<C: Clock>(
    every interval: Duration, maxMissed: Int, clock: C
  ) async -> Bool where C.Duration == Duration {
    var missed = 0
    var isAwaitingPong = false
    while true {
      do { try await clock.sleep(for: interval) } catch { return false }
      let answered = pongs.take()
      if isAwaitingPong {
        missed = answered ? 0 : missed + 1
        if missed >= maxMissed { return true }
      }
      await ping()
      isAwaitingPong = true
    }
  }
}
