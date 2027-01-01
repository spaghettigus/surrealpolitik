import Foundation
import Logging
import NIOCore
import Vapor

public enum AppleRevocationError: Error, Equatable, Sendable {
  case transportFailed
  case upstreamStatus(UInt)
  case configurationFailed(String)
}

/// Injectable client for Apple's `/auth/revoke` REST endpoint.
public protocol AppleTokenRevoking: Sendable {
  func revokeRefreshToken(_ refreshToken: String, clientSecret: String) async throws
}

/// Calls Apple's `POST /auth/revoke` endpoint with a 10-second timeout.
public struct HTTPAppleTokenRevoker: AppleTokenRevoking {
  private struct RevokeForm: Content {
    let clientId: String
    let clientSecret: String
    let token: String
    let tokenTypeHint: String

    private enum CodingKeys: String, CodingKey {
      case clientId = "client_id"
      case clientSecret = "client_secret"
      case token
      case tokenTypeHint = "token_type_hint"
    }
  }

  private struct RevokeErrorBody: Decodable {
    let error: String?
  }

  private let revokeURL: URI
  private let bundleId: String
  private let client: any Client
  private let timeout: TimeAmount
  private let logger: Logger

  public init(
    config: AppleSignInConfig,
    client: any Client,
    timeout: TimeAmount = AppleSignInService<ContinuousClock>.appleRequestTimeout,
    logger: Logger
  ) {
    self.revokeURL = config.revokeURL
    self.bundleId = config.bundleId
    self.client = client
    self.timeout = timeout
    self.logger = logger
  }

  public func revokeRefreshToken(_ refreshToken: String, clientSecret: String) async throws {
    let response: ClientResponse
    do {
      response = try await client.post(revokeURL) { req in
        req.timeout = timeout
        try req.content.encode(
          RevokeForm(
            clientId: bundleId,
            clientSecret: clientSecret,
            token: refreshToken,
            tokenTypeHint: "refresh_token"
          ),
          as: .urlEncodedForm
        )
      }
    } catch {
      logger.warning("Apple /auth/revoke transport error: \(String(reflecting: type(of: error)))")
      throw AppleRevocationError.transportFailed
    }

    // Apple returns HTTP 200 even when the token was already invalid or revoked.
    guard response.status == .ok else {
      if response.status == .badRequest,
        let body = try? response.content.decode(RevokeErrorBody.self),
        body.error == "invalid_client"
      {
        logger.error("Apple /auth/revoke rejected client credentials (invalid_client)")
        throw AppleRevocationError.configurationFailed("invalid_client")
      }
      logger.warning("Apple /auth/revoke returned HTTP \(response.status.code)")
      throw AppleRevocationError.upstreamStatus(response.status.code)
    }
  }
}

/// Drains `apple_revocations` rows on boot, on a 30-second interval, and inline after deletion.
public actor AppleRevocationOutbox<C: Clock> where C.Duration == Duration {
  public static var defaultSweepInterval: Duration { .seconds(30) }
  public static var initialBackoffSeconds: Int { 30 }
  public static var configErrorBackoffSeconds: Int { 300 }
  public static var maxBackoffSeconds: Int { 3_600 }
  public static var claimLeaseSeconds: Int { 60 }
  public static var claimBatchSize: Int { 5 }
  public static var maxAttempts: Int { 20 }
  public static var stopWaitDeadline: Duration { .seconds(2) }

  private let store: any MatchStore
  private let cipher: AppleTokenCipher
  private let mintClientSecret: @Sendable () async throws -> String
  private let revoker: any AppleTokenRevoking
  private let clock: C
  private let sweepInterval: Duration
  private let logger: Logger

  private var loop: Task<Void, Never>?
  private var isStopped = false

  public init(
    store: any MatchStore,
    cipher: AppleTokenCipher,
    mintClientSecret: @escaping @Sendable () async throws -> String,
    revoker: any AppleTokenRevoking,
    clock: C,
    sweepInterval: Duration = defaultSweepInterval,
    logger: Logger
  ) {
    self.store = store
    self.cipher = cipher
    self.mintClientSecret = mintClientSecret
    self.revoker = revoker
    self.clock = clock
    self.sweepInterval = sweepInterval
    self.logger = logger
  }

  public static func backoffSeconds(forAttempt attempt: Int) -> Int {
    let clampedShift = min(max(0, attempt), 10)
    return min(maxBackoffSeconds, initialBackoffSeconds * (1 << clampedShift))
  }

  public func start() {
    guard loop == nil, !isStopped else { return }
    loop = Task {
      while !Task.isCancelled {
        await processDueRevocations()
        do { try await clock.sleep(for: sweepInterval) } catch { return }
      }
    }
  }

  /// Stops periodic and inline sweeps quickly so an in-flight `/auth/revoke` call cannot stall
  /// server shutdown past its drain deadline. Unrevoked rows remain durable in Postgres.
  public func stop() async {
    isStopped = true
    guard let activeLoop = loop else { return }
    loop = nil
    activeLoop.cancel()

    let (done, signal) = AsyncStream.makeStream(of: Bool.self)
    Task {
      await activeLoop.value
      signal.yield(true)
    }
    let timer = Task { [clock] in
      do { try await clock.sleep(for: Self.stopWaitDeadline) } catch { return }
      signal.yield(false)
    }
    var iterator = done.makeAsyncIterator()
    _ = await iterator.next()
    timer.cancel()
  }

  /// Attempts to claim and revoke a single newly-enqueued row inline during `DELETE /v1/account`,
  /// bounded to one `/auth/revoke` call so the request never blocks behind a backlog.
  public func processRevocation(id: UUID) async {
    guard !isStopped, !Task.isCancelled else { return }
    let record: AppleRevocationRecord?
    do {
      record = try await store.claimAppleRevocation(id: id, leaseSeconds: Self.claimLeaseSeconds)
    } catch {
      logger.error("Failed to claim Apple revocation \(id): \(String(reflecting: type(of: error)))")
      return
    }
    guard let record else { return }
    await processClaimed(record)
  }

  /// Atomically claims a batch of due revocation rows and attempts each one.
  public func processDueRevocations() async {
    guard !isStopped, !Task.isCancelled else { return }
    let due: [AppleRevocationRecord]
    do {
      due = try await store.claimDueAppleRevocations(
        limit: Self.claimBatchSize, leaseSeconds: Self.claimLeaseSeconds)
    } catch {
      logger.error(
        "Failed to claim due Apple revocations: \(String(reflecting: type(of: error)))")
      return
    }

    for record in due where !isStopped && !Task.isCancelled {
      await processClaimed(record)
    }
  }

  private func processClaimed(_ record: AppleRevocationRecord) async {
    if record.attempts >= Self.maxAttempts {
      let reason = "Reached max attempts (\(record.attempts)) before claim"
      logger.error(
        "DEAD_LETTER_APPLE_REVOCATION id=\(record.id) attempts=\(record.attempts) reason=\(reason)")
      do {
        try await store.deadLetterAppleRevocation(id: record.id, reason: reason)
      } catch {
        logger.error(
          "Failed to dead-letter exhausted Apple revocation \(record.id): \(String(reflecting: type(of: error)))"
        )
      }
      return
    }

    let refreshToken: String
    let clientSecret: String
    do {
      refreshToken = try cipher.decrypt(
        record.encryptedRefreshToken, keyVersion: record.tokenKeyVersion)
      clientSecret = try await mintClientSecret()
    } catch {
      // Missing previous key or client-secret misconfiguration must not burn retry attempts.
      let delay = max(
        Self.configErrorBackoffSeconds, Self.backoffSeconds(forAttempt: record.attempts))
      logger.error(
        "Apple revocation \(record.id) deferred by configuration/cipher error (\(String(reflecting: type(of: error)))); retrying in \(delay)s without incrementing attempts"
      )
      await scheduleRetry(id: record.id, delay: delay, incrementAttempts: false)
      return
    }

    do {
      try await revoker.revokeRefreshToken(refreshToken, clientSecret: clientSecret)
      try await store.deleteAppleRevocation(id: record.id)
    } catch AppleRevocationError.configurationFailed(let reason) {
      let delay = max(
        Self.configErrorBackoffSeconds, Self.backoffSeconds(forAttempt: record.attempts))
      logger.error(
        "Apple revocation \(record.id) deferred by configuration error (\(reason)); retrying in \(delay)s without incrementing attempts"
      )
      await scheduleRetry(id: record.id, delay: delay, incrementAttempts: false)
    } catch {
      let nextAttemptCount = record.attempts + 1
      if nextAttemptCount >= Self.maxAttempts {
        let reason = String(reflecting: type(of: error))
        logger.error(
          "DEAD_LETTER_APPLE_REVOCATION id=\(record.id) attempts=\(nextAttemptCount) reason=\(reason)"
        )
        do {
          try await store.deadLetterAppleRevocation(id: record.id, reason: reason)
        } catch {
          logger.error(
            "Failed to dead-letter exhausted Apple revocation \(record.id): \(String(reflecting: type(of: error)))"
          )
        }
        return
      }
      let delay = Self.backoffSeconds(forAttempt: record.attempts)
      logger.warning(
        "Apple revocation \(record.id) failed on attempt \(nextAttemptCount) (\(String(reflecting: type(of: error)))); retrying in \(delay)s"
      )
      await scheduleRetry(id: record.id, delay: delay, incrementAttempts: true)
    }
  }

  private func scheduleRetry(id: UUID, delay: Int, incrementAttempts: Bool) async {
    do {
      try await store.recordAppleRevocationFailure(
        id: id, nextAttemptDelaySeconds: delay, incrementAttempts: incrementAttempts)
    } catch {
      logger.error(
        "Failed to record retry backoff for Apple revocation \(id): \(String(reflecting: type(of: error)))"
      )
    }
  }
}
