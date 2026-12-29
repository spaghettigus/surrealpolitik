import Foundation
import GameClient
import Security

/// Typed errors thrown by `KeychainTokenStore` when Keychain operations fail.
public nonisolated enum KeychainError: Error, Equatable, Sendable {
  case unexpectedStatus(OSStatus)
  case invalidUTF8Data
}

/// Device-only Keychain storage for bearer session tokens and Apple user identifiers.
///
/// Uses `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` so credentials are never
/// synced to iCloud and remain readable after first unlock.
public nonisolated struct KeychainTokenStore: TokenStoring, Sendable {
  private let service: String
  private let account: String

  public init(
    service: String = "com.surrealdente.surrealpolitik.auth",
    account: String = "session_bearer_token"
  ) {
    self.service = service
    self.account = account
  }

  public func loadToken() async throws -> String? {
    try loadValue()
  }

  public func saveToken(_ token: String) async throws {
    try saveValue(token)
  }

  public func clearToken() async throws {
    try clearValue()
  }

  // MARK: - Synchronous Keychain Helpers

  public func loadValue() throws(KeychainError) -> String? {
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account,
      kSecMatchLimit: kSecMatchLimitOne,
      kSecReturnData: true,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound {
      return nil
    }
    guard status == errSecSuccess else {
      throw .unexpectedStatus(status)
    }
    guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
      throw .invalidUTF8Data
    }
    return value
  }

  public func saveValue(_ value: String) throws(KeychainError) {
    let data = Data(value.utf8)
    let baseQuery: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account,
    ]
    let updateAttributes: [CFString: Any] = [
      kSecValueData: data,
      kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let updateStatus = SecItemUpdate(
      baseQuery as CFDictionary,
      updateAttributes as CFDictionary
    )
    if updateStatus == errSecSuccess {
      return
    }
    if updateStatus != errSecItemNotFound {
      throw .unexpectedStatus(updateStatus)
    }

    var addQuery = baseQuery
    addQuery[kSecValueData] = data
    addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
    guard addStatus == errSecSuccess else {
      throw .unexpectedStatus(addStatus)
    }
  }

  public func clearValue() throws(KeychainError) {
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account,
    ]
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw .unexpectedStatus(status)
    }
  }
}
