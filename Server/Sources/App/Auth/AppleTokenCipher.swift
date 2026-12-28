import Crypto
import Foundation
import Vapor

public enum AppleTokenCipherError: Error, Equatable, Sendable {
  case missingKeyInProduction
  case invalidKeyMaterial(String)
  case unknownKeyVersion(Int16)
  case encryptionFailed
  case decryptionFailed
}

/// Encrypts and decrypts Apple refresh tokens with AES-256-GCM and explicit key versioning.
public struct AppleTokenCipher: Sendable {
  public let activeKeyVersion: Int16
  private let keys: [Int16: SymmetricKey]

  /// Deterministic non-production key used when `SURREALPOLITIK_APPLE_TOKEN_KEY` is unset.
  private static let devKeyBytes = Data(
    SHA256.hash(data: Data("surrealpolitik-dev-apple-token-key-v1".utf8)))

  public init(keys: [Int16: SymmetricKey], activeKeyVersion: Int16 = 1) throws {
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
  }

  public init(keyData: Data, keyVersion: Int16 = 1) throws {
    guard keyData.count == 32 else {
      throw AppleTokenCipherError.invalidKeyMaterial("key must be exactly 32 bytes")
    }
    try self.init(keys: [keyVersion: SymmetricKey(data: keyData)], activeKeyVersion: keyVersion)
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

    if let rawKey = get("SURREALPOLITIK_APPLE_TOKEN_KEY")?.trimmingCharacters(
      in: .whitespacesAndNewlines), !rawKey.isEmpty
    {
      guard let decoded = Data(base64Encoded: rawKey), decoded.count == 32 else {
        throw AppleTokenCipherError.invalidKeyMaterial(
          "SURREALPOLITIK_APPLE_TOKEN_KEY must be base64 for 32 bytes")
      }
      return try AppleTokenCipher(keyData: decoded, keyVersion: version)
    }

    if environment == .production {
      throw AppleTokenCipherError.missingKeyInProduction
    }
    return try AppleTokenCipher(keyData: devKeyBytes, keyVersion: version)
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
