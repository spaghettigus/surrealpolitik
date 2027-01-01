import Crypto
import Foundation
import Vapor

public enum AppleTokenCipherError: Error, Equatable, Sendable {
  case missingKeyInProduction
  case missingModerationPepperInProduction
  case invalidKeyMaterial(String)
  case unknownKeyVersion(Int16)
  case encryptionFailed
  case decryptionFailed
}

/// Encrypts and decrypts Apple refresh tokens with AES-256-GCM and explicit key versioning.
public struct AppleTokenCipher: Sendable {
  public let activeKeyVersion: Int16
  private let keys: [Int16: SymmetricKey]
  private let moderationHMACKey: SymmetricKey

  /// Deterministic non-production key used when `SURREALPOLITIK_APPLE_TOKEN_KEY` is unset.
  private static let devKeyBytes = Data(
    SHA256.hash(data: Data("surrealpolitik-dev-apple-token-key-v1".utf8)))

  public init(
    keys: [Int16: SymmetricKey],
    activeKeyVersion: Int16 = 1,
    moderationPepper: Data? = nil
  ) throws {
    guard let active = keys[activeKeyVersion] else {
      throw AppleTokenCipherError.unknownKeyVersion(activeKeyVersion)
    }
    guard active.bitCount == 256 else {
      throw AppleTokenCipherError.invalidKeyMaterial("active key must be 256 bits")
    }
    for (version, key) in keys where key.bitCount != 256 {
      throw AppleTokenCipherError.invalidKeyMaterial("key version \(version) must be 256 bits")
    }
    self.keys = keys
    self.activeKeyVersion = activeKeyVersion
    if let moderationPepper, !moderationPepper.isEmpty {
      self.moderationHMACKey = SymmetricKey(data: SHA256.hash(data: moderationPepper))
    } else {
      // Derive from the lowest key version so adding rotated versions to `PREVIOUS_KEYS`
      // keeps suspension HMACs stable across Apple token encryption key rotations.
      let stableVersion = keys.keys.min() ?? activeKeyVersion
      let baseKey = keys[stableVersion] ?? active
      self.moderationHMACKey = HKDF<SHA256>.deriveKey(
        inputKeyMaterial: baseKey,
        info: Data("surrealpolitik.moderation.subject-hmac.v1".utf8),
        outputByteCount: 32
      )
    }
  }

  public init(keyData: Data, keyVersion: Int16 = 1, moderationPepper: Data? = nil) throws {
    guard keyData.count == 32 else {
      throw AppleTokenCipherError.invalidKeyMaterial("key must be exactly 32 bytes")
    }
    try self.init(
      keys: [keyVersion: SymmetricKey(data: keyData)],
      activeKeyVersion: keyVersion,
      moderationPepper: moderationPepper
    )
  }

  public static func fromEnvironment(
    for environment: Environment,
    get: (String) -> String? = { Environment.get($0) }
  ) throws -> AppleTokenCipher {
    let version: Int16
    if let rawVersion = get("SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION")?.trimmingCharacters(
      in: .whitespacesAndNewlines), !rawVersion.isEmpty
    {
      guard let parsed = Int16(rawVersion), parsed > 0 else {
        throw AppleTokenCipherError.invalidKeyMaterial(
          "SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION must be a positive Int16")
      }
      version = parsed
    } else {
      version = 1
    }

    var keyring: [Int16: SymmetricKey] = [:]
    if let rawKey = get("SURREALPOLITIK_APPLE_TOKEN_KEY")?.trimmingCharacters(
      in: .whitespacesAndNewlines), !rawKey.isEmpty
    {
      guard let decoded = Data(base64Encoded: rawKey), decoded.count == 32 else {
        throw AppleTokenCipherError.invalidKeyMaterial(
          "SURREALPOLITIK_APPLE_TOKEN_KEY must be base64 for 32 bytes")
      }
      keyring[version] = SymmetricKey(data: decoded)
    } else if environment == .development || environment == .testing {
      keyring[version] = SymmetricKey(data: devKeyBytes)
    } else {
      throw AppleTokenCipherError.missingKeyInProduction
    }

    if let rawPrevious = get("SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS")?.trimmingCharacters(
      in: .whitespacesAndNewlines), !rawPrevious.isEmpty
    {
      for entry in rawPrevious.split(separator: ",", omittingEmptySubsequences: false) {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
          throw AppleTokenCipherError.invalidKeyMaterial(
            "SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS contains an empty entry")
        }
        let parts = trimmed.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
          let prevVersion = Int16(parts[0].trimmingCharacters(in: .whitespacesAndNewlines)),
          prevVersion > 0
        else {
          throw AppleTokenCipherError.invalidKeyMaterial(
            "SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS entries must be version:base64")
        }
        guard keyring[prevVersion] == nil else {
          throw AppleTokenCipherError.invalidKeyMaterial(
            "Duplicate key version \(prevVersion) in SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS")
        }
        let b64 = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decoded = Data(base64Encoded: b64), decoded.count == 32 else {
          throw AppleTokenCipherError.invalidKeyMaterial(
            "Key version \(prevVersion) in SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS must be base64 for 32 bytes"
          )
        }
        keyring[prevVersion] = SymmetricKey(data: decoded)
      }
    }

    let moderationPepper: Data?
    if let rawPepper = get("SURREALPOLITIK_MODERATION_PEPPER")?.trimmingCharacters(
      in: .whitespacesAndNewlines), !rawPepper.isEmpty
    {
      guard rawPepper.utf8.count >= 16 else {
        throw AppleTokenCipherError.invalidKeyMaterial(
          "SURREALPOLITIK_MODERATION_PEPPER must be at least 16 bytes")
      }
      moderationPepper = Data(rawPepper.utf8)
    } else if environment == .development || environment == .testing {
      moderationPepper = nil
    } else {
      throw AppleTokenCipherError.missingModerationPepperInProduction
    }

    return try AppleTokenCipher(
      keys: keyring, activeKeyVersion: version, moderationPepper: moderationPepper)
  }

  /// Standalone subject-HMAC helper for jobs (`moderation`) that receive `SURREALPOLITIK_MODERATION_PEPPER`
  /// without Apple Sign-In private keys or refresh-token encryption keys.
  public static func subjectHMACFunctionFromEnvironment(
    for environment: Environment,
    get: (String) -> String? = { Environment.get($0) }
  ) -> (@Sendable (String) -> Data)? {
    if let rawPepper = get("SURREALPOLITIK_MODERATION_PEPPER")?.trimmingCharacters(
      in: .whitespacesAndNewlines), rawPepper.utf8.count >= 16
    {
      let key = SymmetricKey(data: SHA256.hash(data: Data(rawPepper.utf8)))
      return { appleSub in
        Data(HMAC<SHA256>.authenticationCode(for: Data(appleSub.utf8), using: key))
      }
    }
    if let cipher = try? fromEnvironment(for: environment, get: get) {
      return { cipher.subjectHMAC(for: $0) }
    }
    return nil
  }

  /// Computes a deterministic 32-byte keyed HMAC-SHA256 for an Apple `sub`, used for
  /// suspension checks and anonymized moderation reports that survive account deletion.
  public func subjectHMAC(for appleSub: String) -> Data {
    let mac = HMAC<SHA256>.authenticationCode(
      for: Data(appleSub.utf8), using: moderationHMACKey)
    return Data(mac)
  }

  public func encrypt(_ plaintext: String) throws -> (ciphertext: Data, keyVersion: Int16) {
    guard let key = keys[activeKeyVersion] else {
      throw AppleTokenCipherError.unknownKeyVersion(activeKeyVersion)
    }
    let sealedBox: AES.GCM.SealedBox
    do {
      sealedBox = try AES.GCM.seal(Data(plaintext.utf8), using: key)
    } catch {
      throw AppleTokenCipherError.encryptionFailed
    }
    guard let combined = sealedBox.combined else {
      throw AppleTokenCipherError.encryptionFailed
    }
    return (combined, activeKeyVersion)
  }

  public func decrypt(_ ciphertext: Data, keyVersion: Int16) throws -> String {
    guard let key = keys[keyVersion] else {
      throw AppleTokenCipherError.unknownKeyVersion(keyVersion)
    }
    let data: Data
    do {
      let box = try AES.GCM.SealedBox(combined: ciphertext)
      data = try AES.GCM.open(box, using: key)
    } catch {
      throw AppleTokenCipherError.decryptionFailed
    }
    guard let plaintext = String(data: data, encoding: .utf8) else {
      throw AppleTokenCipherError.decryptionFailed
    }
    return plaintext
  }
}
