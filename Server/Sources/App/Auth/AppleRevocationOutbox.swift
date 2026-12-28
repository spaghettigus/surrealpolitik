import Foundation
import Logging
import NIOCore
import Vapor

public enum AppleRevocationError: Error, Equatable, Sendable {
  case transportFailed
  case upstreamStatus(UInt)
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
      logger.warning("Apple /auth/revoke transport error: \(String(reflecting: error))")
      throw AppleRevocationError.transportFailed
    }

    // Apple returns HTTP 200 even when the token was already invalid or revoked.
    guard response.status == .ok else {
      logger.warning("Apple /auth/revoke returned HTTP \(response.status.code)")
      throw AppleRevocationError.upstreamStatus(response.status.code)
    }
  }
}

/// Drains `apple_revocations` rows on boot, on a 30-second interval, and inline after deletion.
public actor AppleRevocationOutbox<C: Clock> where C.Duration == Duration {
  public static var defaultSweepInterval: Duration { .seconds(30) }
  public static var initialBackoffSeconds: Int { 30 }
  public static var maxBackoffSeconds: Int { 3_600 }
  public static var maxAttempts: Int { 20 }

  private let store: any MatchStore
  private let cipher: AppleTokenCipher
  private let mintClientSecret: @Sendable () async throws -> String
  private let revoker: any AppleTokenRevoking
  private let clock: C
  private let sweepInterval: Duration
  private let logger: Logger

  private var loop: Task<Void, Never>?
  private var inFlightIds: Set<UUID> = []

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
    guard loop == nil else { return }
    loop = Task {
      while !Task.isCancelled {
        await processDueRevocations()
        do { try await clock.sleep(for: sweepInterval) } catch { return }
      }
    }
  }

  public func stop() async {
    loop?.cancel()
    await loop?.value
    loop = nil
  }

  public func processDueRevocations() async {
    let due: [AppleRevocationRecord]
    do {
      due = try await store.fetchDueAppleRevocations(limit: 50)
    } catch {
      logger.error("Failed to fetch due Apple revocations: \(String(reflecting: error))")
      return
    }

    for record in due where !Task.isCancelled {
      guard !inFlightIds.contains(record.id) else { continue }
      inFlightIds.insert(record.id)
      defer { inFlightIds.remove(record.id) }

      if record.attempts >= Self.maxAttempts {
        logger.warning(
          "Dropping Apple revocation \(record.id) after \(record.attempts) failed attempts")
        do {
          try await store.deleteAppleRevocation(id: record.id)
        } catch {
          logger.error(
            "Failed to drop exhausted Apple revocation \(record.id): \(String(reflecting: error))")
        }
        continue
      }

      do {
        let refreshToken = try cipher.decrypt(
          record.encryptedRefreshToken, keyVersion: record.tokenKeyVersion)
        let clientSecret = try await mintClientSecret()
        try await revoker.revokeRefreshToken(refreshToken, clientSecret: clientSecret)
        try await store.deleteAppleRevocation(id: record.id)
      } catch {
        let delay = Self.backoffSeconds(forAttempt: record.attempts)
        logger.warning(
          "Apple revocation \(record.id) failed on attempt \(record.attempts + 1); retrying in \(delay)s"
        )
        do {
          try await store.recordAppleRevocationFailure(
            id: record.id, nextAttemptDelaySeconds: delay)
        } catch {
          logger.error(
            "Failed to record retry backoff for Apple revocation \(record.id): \(String(reflecting: error))"
          )
        }
      }
    }
  }
}
