import Foundation
import GameCore

/// Errors thrown by `CandidateProfileStoring` implementations when persisted payloads
/// are corrupted or fail to encode.
public nonisolated enum CandidateProfileError: Error, Equatable, Sendable {
  case corruptedLookData(accountKey: String)
  case corruptedProfileData(accountKey: String)
  case encodingFailed
}

/// Canonical account key constants for local profile storage.
public nonisolated enum ProfileAccountKey {
  public static let guest = "guest"
}

/// Account-keyed persistence boundary for a player's V2 `CandidateLook` and per-category
/// `CategoryBaseProfile` derived from the Alignment Quiz.
public protocol CandidateProfileStoring: AnyObject {
  func loadLook(accountKey: String) throws(CandidateProfileError) -> CandidateLook?
  func saveLook(_ look: CandidateLook, accountKey: String) throws(CandidateProfileError)
  func loadBaseProfile(accountKey: String) throws(CandidateProfileError) -> CategoryBaseProfile?
  func saveBaseProfile(
    _ profile: CategoryBaseProfile,
    accountKey: String
  ) throws(CandidateProfileError)
  func clear(accountKey: String)
}

/// `UserDefaults`-backed account-keyed store throwing explicitly on corrupted payloads.
public final class UserDefaultsCandidateProfileStore: CandidateProfileStoring {
  private let defaults: UserDefaults
  private let encoder = JSONEncoder()
  private let decoder = JSONDecoder()

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public func loadLook(accountKey: String) throws(CandidateProfileError) -> CandidateLook? {
    let key = Self.lookKey(for: accountKey)
    guard defaults.object(forKey: key) != nil else { return nil }
    guard let data = defaults.data(forKey: key) else {
      throw .corruptedLookData(accountKey: accountKey)
    }
    do {
      return try decoder.decode(CandidateLook.self, from: data)
    } catch {
      throw .corruptedLookData(accountKey: accountKey)
    }
  }

  public func saveLook(_ look: CandidateLook, accountKey: String) throws(CandidateProfileError) {
    let data: Data
    do {
      data = try encoder.encode(look)
    } catch {
      throw .encodingFailed
    }
    defaults.set(data, forKey: Self.lookKey(for: accountKey))
  }

  public func loadBaseProfile(
    accountKey: String
  ) throws(CandidateProfileError) -> CategoryBaseProfile? {
    let key = Self.profileKey(for: accountKey)
    guard defaults.object(forKey: key) != nil else { return nil }
    guard let data = defaults.data(forKey: key) else {
      throw .corruptedProfileData(accountKey: accountKey)
    }
    do {
      return try decoder.decode(CategoryBaseProfile.self, from: data)
    } catch {
      throw .corruptedProfileData(accountKey: accountKey)
    }
  }

  public func saveBaseProfile(
    _ profile: CategoryBaseProfile,
    accountKey: String
  ) throws(CandidateProfileError) {
    let data: Data
    do {
      data = try encoder.encode(profile)
    } catch {
      throw .encodingFailed
    }
    defaults.set(data, forKey: Self.profileKey(for: accountKey))
  }

  public func clear(accountKey: String) {
    defaults.removeObject(forKey: Self.lookKey(for: accountKey))
    defaults.removeObject(forKey: "surrealpolitik.v2.profile.\(accountKey).look")
    defaults.removeObject(forKey: Self.profileKey(for: accountKey))
  }

  /// V3 look key for the 9-slot mix-and-match `CandidateLook` shape.
  /// Legacy v2 look payloads under `surrealpolitik.v2.profile.<account>.look` are left unused
  /// so pre-launch dev installs start cleanly on defaults without throwing corrupt-look errors.
  public static func lookKey(for accountKey: String) -> String {
    "surrealpolitik.v3.profile.\(accountKey).look"
  }

  public static func profileKey(for accountKey: String) -> String {
    "surrealpolitik.v2.profile.\(accountKey).baseProfile"
  }
}

/// Deterministic in-memory store for SwiftUI previews and unit tests.
public final class InMemoryCandidateProfileStore: CandidateProfileStoring {
  private var looks: [String: CandidateLook] = [:]
  private var profiles: [String: CategoryBaseProfile] = [:]

  public init() {}

  public func loadLook(accountKey: String) throws(CandidateProfileError) -> CandidateLook? {
    looks[accountKey]
  }

  public func saveLook(_ look: CandidateLook, accountKey: String) throws(CandidateProfileError) {
    looks[accountKey] = look
  }

  public func loadBaseProfile(
    accountKey: String
  ) throws(CandidateProfileError) -> CategoryBaseProfile? {
    profiles[accountKey]
  }

  public func saveBaseProfile(
    _ profile: CategoryBaseProfile,
    accountKey: String
  ) throws(CandidateProfileError) {
    profiles[accountKey] = profile
  }

  public func clear(accountKey: String) {
    looks.removeValue(forKey: accountKey)
    profiles.removeValue(forKey: accountKey)
  }
}
