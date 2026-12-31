import Foundation
import GameCore
import JWT
import SwiftASN1
import Vapor
import X509

public enum PurchaseKind: String, Sendable, Equatable, Codable {
  case pass
  case completion
}

public enum AppStoreEnvironment: String, Sendable, Equatable, Codable {
  case production = "Production"
  case sandbox = "Sandbox"
  case xcode = "Xcode"
}

public struct VerifiedAppStoreTransaction: Sendable, Equatable {
  public let originalTransactionId: String
  public let transactionId: String
  public let bundleId: String
  public let productId: String
  public let environment: AppStoreEnvironment
  public let appAccountToken: UUID?
  public let purchaseDate: Date
  public let revocationDate: Date?
  public let signedDate: Date

  public init(
    originalTransactionId: String,
    transactionId: String,
    bundleId: String,
    productId: String,
    environment: AppStoreEnvironment,
    appAccountToken: UUID? = nil,
    purchaseDate: Date,
    revocationDate: Date? = nil,
    signedDate: Date? = nil
  ) {
    self.originalTransactionId = originalTransactionId
    self.transactionId = transactionId
    self.bundleId = bundleId
    self.productId = productId
    self.environment = environment
    self.appAccountToken = appAccountToken
    self.purchaseDate = purchaseDate
    self.revocationDate = revocationDate
    self.signedDate = signedDate ?? revocationDate ?? purchaseDate
  }
}

public struct VerifiedAppStoreNotification: Sendable, Equatable {
  public let notificationUUID: String
  public let notificationType: String
  public let subtype: String?
  public let signedTransactionInfo: String?

  public init(
    notificationUUID: String,
    notificationType: String,
    subtype: String? = nil,
    signedTransactionInfo: String? = nil
  ) {
    self.notificationUUID = notificationUUID
    self.notificationType = notificationType
    self.subtype = subtype
    self.signedTransactionInfo = signedTransactionInfo
  }
}

public enum AppStoreVerificationError: Error, Sendable, Equatable {
  case verifierNotConfigured
  case invalidSignature(String)
  case invalidBundleId(String)
  case disallowedEnvironment(String)
  case unknownProduct(String)
  case missingPayloadField(String)
}

/// Maps StoreKit 2 non-consumable product IDs to `(seasonId, PurchaseKind)`.
public enum AppStoreProductCatalog {
  public static func resolve(productId: String) -> (seasonId: String, kind: PurchaseKind)? {
    for season in PassCatalog.allSeasons {
      if season.passProductId == productId {
        return (season.id, .pass)
      }
      if season.completionProductId == productId {
        return (season.id, .completion)
      }
    }
    return nil
  }
}

public protocol AppStoreJWSVerifying: Sendable {
  func verifyTransaction(signedTransactionInfo: String) async throws -> VerifiedAppStoreTransaction
  func verifyNotification(signedPayload: String) async throws -> VerifiedAppStoreNotification
}

/// Enforces Apple's App Store Server Library certificate policy:
/// - Exact 3-certificate chain: `[leaf, intermediate, root]`
/// - Leaf carries the Apple App Store receipt-signer marker OID (`1.2.840.113635.100.6.11.1`)
/// - Intermediate carries the Apple WWDR marker OID (`1.2.840.113635.100.6.2.1`)
/// Prevents non-App-Store certificates chaining to an Apple Root CA from signing receipts.
struct AppleAppStoreOIDPolicy: VerifierPolicy, Sendable {
  static let leafOID: ASN1ObjectIdentifier = [1, 2, 840, 113635, 100, 6, 11, 1]
  static let intermediateOID: ASN1ObjectIdentifier = [1, 2, 840, 113635, 100, 6, 2, 1]

  var verifyingCriticalExtensions: [ASN1ObjectIdentifier] {
    [Self.leafOID, Self.intermediateOID]
  }

  mutating func chainMeetsPolicyRequirements(
    chain: UnverifiedCertificateChain
  ) async -> PolicyEvaluationResult {
    guard chain.count == 3 else {
      return .failsToMeetPolicy(
        reason: "App Store certificate chain must have exactly 3 certificates, got \(chain.count)")
    }
    let leaf = chain[0]
    let intermediate = chain[1]
    guard leaf.extensions[oid: Self.leafOID] != nil else {
      return .failsToMeetPolicy(
        reason: "Leaf certificate missing Apple App Store signer OID 1.2.840.113635.100.6.11.1")
    }
    guard intermediate.extensions[oid: Self.intermediateOID] != nil else {
      return .failsToMeetPolicy(
        reason: "Intermediate certificate missing Apple WWDR OID 1.2.840.113635.100.6.2.1")
    }
    return .meetsPolicy
  }
}

/// Production cryptographic verifier backed by `JWTKit.X5CVerifier` + `AppleAppStoreOIDPolicy`:
/// - Strictly requires `alg == "ES256"` and `x5c.count == 3` in the JWS protected header
/// - Validates the 3-cert PKIX X.509 chain against pinned Apple Root CA certificates (e.g. G3)
///   plus Apple's leaf/WWDR OID markers and `signedDate` validity window
/// - Validates `bundleId` and environment policy (`Xcode` rejected in production; `Sandbox`
///   controlled via `allowSandboxEnvironment` so App Review succeeds and can be locked down post-review)
public struct X5CAppStoreJWSVerifier: AppStoreJWSVerifying {
  private let x5cVerifier: X5CVerifier
  private let expectedBundleId: String
  private let allowXcodeEnvironment: Bool
  private let allowSandboxEnvironment: Bool

  public init(
    rootCertificatePEMs: [String],
    expectedBundleId: String,
    allowXcodeEnvironment: Bool = false,
    allowSandboxEnvironment: Bool = true
  ) throws {
    self.x5cVerifier = try X5CVerifier(rootCertificates: rootCertificatePEMs)
    self.expectedBundleId = expectedBundleId
    self.allowXcodeEnvironment = allowXcodeEnvironment
    self.allowSandboxEnvironment = allowSandboxEnvironment
  }

  /// Parses one or more concatenated PEM certificates from an environment variable string.
  public static func splitPEMCertificates(_ combined: String) -> [String] {
    let beginMarker = "-----BEGIN CERTIFICATE-----"
    let endMarker = "-----END CERTIFICATE-----"
    var certs: [String] = []
    var searchStart = combined.startIndex
    while let startRange = combined.range(of: beginMarker, range: searchStart..<combined.endIndex),
      let endRange = combined.range(of: endMarker, range: startRange.upperBound..<combined.endIndex)
    {
      certs.append(String(combined[startRange.lowerBound..<endRange.upperBound]))
      searchStart = endRange.upperBound
    }
    return certs
  }

  public func verifyTransaction(
    signedTransactionInfo: String
  ) async throws -> VerifiedAppStoreTransaction {
    try Self.validateAppStoreJWSHeader(signedTransactionInfo)

    let decoded: AppleJWSTransactionPayload
    do {
      decoded = try await x5cVerifier.verifyJWS(
        Array(signedTransactionInfo.utf8),
        as: AppleJWSTransactionPayload.self,
        jsonDecoder: .defaultForJWT,
        validationTime: .signedDate,
        policy: { AppleAppStoreOIDPolicy() }
      )
    } catch {
      throw AppStoreVerificationError.invalidSignature(String(reflecting: error))
    }

    guard decoded.bundleId == expectedBundleId else {
      throw AppStoreVerificationError.invalidBundleId(decoded.bundleId)
    }
    guard let env = AppStoreEnvironment(rawValue: decoded.environment) else {
      throw AppStoreVerificationError.disallowedEnvironment(decoded.environment)
    }
    if env == .xcode && !allowXcodeEnvironment {
      throw AppStoreVerificationError.disallowedEnvironment(decoded.environment)
    }
    if env == .sandbox && !allowSandboxEnvironment {
      throw AppStoreVerificationError.disallowedEnvironment(decoded.environment)
    }

    let appToken = decoded.appAccountToken.flatMap(UUID.init(uuidString:))
    let purchaseDate = Date(timeIntervalSince1970: Double(decoded.purchaseDate) / 1_000.0)
    let revocationDate = decoded.revocationDate.map {
      Date(timeIntervalSince1970: Double($0) / 1_000.0)
    }

    return VerifiedAppStoreTransaction(
      originalTransactionId: decoded.originalTransactionId,
      transactionId: decoded.transactionId,
      bundleId: decoded.bundleId,
      productId: decoded.productId,
      environment: env,
      appAccountToken: appToken,
      purchaseDate: purchaseDate,
      revocationDate: revocationDate,
      signedDate: decoded.signedDate
    )
  }

  public func verifyNotification(
    signedPayload: String
  ) async throws -> VerifiedAppStoreNotification {
    try Self.validateAppStoreJWSHeader(signedPayload)

    let decoded: AppleJWSNotificationPayload
    do {
      decoded = try await x5cVerifier.verifyJWS(
        Array(signedPayload.utf8),
        as: AppleJWSNotificationPayload.self,
        jsonDecoder: .defaultForJWT,
        validationTime: .signedDate,
        policy: { AppleAppStoreOIDPolicy() }
      )
    } catch {
      throw AppStoreVerificationError.invalidSignature(String(reflecting: error))
    }

    if let dataBundleId = decoded.data?.bundleId, dataBundleId != expectedBundleId {
      throw AppStoreVerificationError.invalidBundleId(dataBundleId)
    }
    if let rawEnv = decoded.data?.environment {
      guard let env = AppStoreEnvironment(rawValue: rawEnv) else {
        throw AppStoreVerificationError.disallowedEnvironment(rawEnv)
      }
      if env == .xcode && !allowXcodeEnvironment {
        throw AppStoreVerificationError.disallowedEnvironment(rawEnv)
      }
      if env == .sandbox && !allowSandboxEnvironment {
        throw AppStoreVerificationError.disallowedEnvironment(rawEnv)
      }
    }

    return VerifiedAppStoreNotification(
      notificationUUID: decoded.notificationUUID,
      notificationType: decoded.notificationType,
      subtype: decoded.subtype,
      signedTransactionInfo: decoded.data?.signedTransactionInfo
    )
  }

  private struct ProtectedHeader: Decodable {
    let alg: String?
    let x5c: [String]?
  }

  private static func validateAppStoreJWSHeader(_ token: String) throws {
    let segments = token.split(separator: ".", omittingEmptySubsequences: false)
    guard segments.count == 3 else {
      throw AppStoreVerificationError.invalidSignature(
        "JWS must have exactly 3 dot-separated segments")
    }
    guard let headerData = decodeBase64URL(String(segments[0])) else {
      throw AppStoreVerificationError.invalidSignature("Invalid base64url JWS protected header")
    }
    let header: ProtectedHeader
    do {
      header = try JSONDecoder().decode(ProtectedHeader.self, from: headerData)
    } catch {
      throw AppStoreVerificationError.invalidSignature("Malformed JSON JWS protected header")
    }
    guard header.alg == "ES256" else {
      throw AppStoreVerificationError.invalidSignature(
        "Unsupported JWS alg '\(header.alg ?? "nil")'; expected ES256")
    }
    guard let x5c = header.x5c, x5c.count == 3 else {
      throw AppStoreVerificationError.invalidSignature(
        "Expected exactly 3 x5c certificates, got \(header.x5c?.count ?? 0)")
    }
  }

  private static func decodeBase64URL(_ input: String) -> Data? {
    var base64 =
      input
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    let remainder = base64.count % 4
    if remainder != 0 {
      base64.append(String(repeating: "=", count: 4 - remainder))
    }
    return Data(base64Encoded: base64)
  }
}

/// Fail-closed default verifier used when `SURREALPOLITIK_APPLE_ROOT_CA_PEMS` is not configured.
public struct UnconfiguredAppStoreJWSVerifier: AppStoreJWSVerifying {
  public init() {}

  public func verifyTransaction(
    signedTransactionInfo: String
  ) async throws -> VerifiedAppStoreTransaction {
    throw AppStoreVerificationError.verifierNotConfigured
  }

  public func verifyNotification(
    signedPayload: String
  ) async throws -> VerifiedAppStoreNotification {
    throw AppStoreVerificationError.verifierNotConfigured
  }
}

// MARK: - Apple JWS Wire Payloads (StoreKit 2 & App Store Server Notifications V2)

struct AppleJWSTransactionPayload: JWTPayload, ValidationTimePayload {
  let originalTransactionId: String
  let transactionId: String
  let bundleId: String
  let productId: String
  let environment: String
  let appAccountToken: String?
  let purchaseDate: Int64
  let revocationDate: Int64?
  let signedDateMs: Int64

  enum CodingKeys: String, CodingKey {
    case originalTransactionId
    case transactionId
    case bundleId
    case productId
    case environment
    case appAccountToken
    case purchaseDate
    case revocationDate
    case signedDateMs = "signedDate"
  }

  var signedDate: Date {
    Date(timeIntervalSince1970: Double(signedDateMs) / 1_000.0)
  }

  func verify(using algorithm: some JWTAlgorithm) async throws {}
}

struct AppleJWSNotificationData: Codable, Sendable {
  let bundleId: String?
  let environment: String?
  let signedTransactionInfo: String?
}

struct AppleJWSNotificationPayload: JWTPayload, ValidationTimePayload {
  let notificationType: String
  let subtype: String?
  let notificationUUID: String
  let data: AppleJWSNotificationData?
  let signedDateMs: Int64

  enum CodingKeys: String, CodingKey {
    case notificationType
    case subtype
    case notificationUUID
    case data
    case signedDateMs = "signedDate"
  }

  var signedDate: Date {
    Date(timeIntervalSince1970: Double(signedDateMs) / 1_000.0)
  }

  func verify(using algorithm: some JWTAlgorithm) async throws {}
}
