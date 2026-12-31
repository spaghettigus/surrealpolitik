import Foundation
import GameCore

/// Errors thrown by `CandidateProfileStoring` implementations when persisted payloads
/// are corrupted or fail to encode.
public nonisolated enum CandidateProfileError: Error, Equatable, Sendable {
  case corruptedLookData(accountKey: String)
  case corruptedProfileData(accountKey: String)
  case corruptedStageData(accountKey: String)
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
  func loadStageLook(accountKey: String) throws(CandidateProfileError) -> StageLook?
  func saveStageLook(_ stageLook: StageLook, accountKey: String) throws(CandidateProfileError)
  func loadPartyId(accountKey: String) -> String?
  func savePartyId(_ partyId: String, accountKey: String)
  func loadHasCompletedFirstTurn(accountKey: String) -> Bool
  func saveHasCompletedFirstTurn(_ completed: Bool, accountKey: String)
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

  public func loadStageLook(accountKey: String) throws(CandidateProfileError) -> StageLook? {
    let key = Self.stageLookKey(for: accountKey)
    guard defaults.object(forKey: key) != nil else { return nil }
    guard let data = defaults.data(forKey: key) else {
      throw .corruptedStageData(accountKey: accountKey)
    }
    do {
      return try decoder.decode(StageLook.self, from: data)
    } catch {
      throw .corruptedStageData(accountKey: accountKey)
    }
  }

  public func saveStageLook(
    _ stageLook: StageLook,
    accountKey: String
  ) throws(CandidateProfileError) {
    let data: Data
    do {
      data = try encoder.encode(stageLook)
    } catch {
      throw .encodingFailed
    }
    defaults.set(data, forKey: Self.stageLookKey(for: accountKey))
  }

  public func loadPartyId(accountKey: String) -> String? {
    defaults.string(forKey: Self.partyIdKey(for: accountKey))
  }

  public func savePartyId(_ partyId: String, accountKey: String) {
    defaults.set(partyId, forKey: Self.partyIdKey(for: accountKey))
  }

  public func loadHasCompletedFirstTurn(accountKey: String) -> Bool {
    defaults.bool(forKey: Self.firstTurnKey(for: accountKey))
  }

  public func saveHasCompletedFirstTurn(_ completed: Bool, accountKey: String) {
    defaults.set(completed, forKey: Self.firstTurnKey(for: accountKey))
  }

  public func clear(accountKey: String) {
    defaults.removeObject(forKey: Self.lookKey(for: accountKey))
    defaults.removeObject(forKey: "surrealpolitik.v2.profile.\(accountKey).look")
    defaults.removeObject(forKey: Self.profileKey(for: accountKey))
    defaults.removeObject(forKey: Self.stageLookKey(for: accountKey))
    defaults.removeObject(forKey: Self.partyIdKey(for: accountKey))
    defaults.removeObject(forKey: Self.firstTurnKey(for: accountKey))
  }

  public static func firstTurnKey(for accountKey: String) -> String {
    "surrealpolitik.v1.profile.\(accountKey).hasCompletedFirstTurn"
  }

  public static func partyIdKey(for accountKey: String) -> String {
    "surrealpolitik.v1.profile.\(accountKey).partyId"
  }

  public static func stageLookKey(for accountKey: String) -> String {
    "surrealpolitik.v1.profile.\(accountKey).stageLook"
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
  private var stageLooks: [String: StageLook] = [:]
  private var partyIds: [String: String] = [:]
  private var completedFirstTurn: [String: Bool] = [:]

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

  public func loadStageLook(accountKey: String) throws(CandidateProfileError) -> StageLook? {
    stageLooks[accountKey]
  }

  public func saveStageLook(
    _ stageLook: StageLook,
    accountKey: String
  ) throws(CandidateProfileError) {
    stageLooks[accountKey] = stageLook
  }

  public func loadPartyId(accountKey: String) -> String? {
    partyIds[accountKey]
  }

  public func savePartyId(_ partyId: String, accountKey: String) {
    partyIds[accountKey] = partyId
  }

  public func loadHasCompletedFirstTurn(accountKey: String) -> Bool {
    completedFirstTurn[accountKey] ?? false
  }

  public func saveHasCompletedFirstTurn(_ completed: Bool, accountKey: String) {
    completedFirstTurn[accountKey] = completed
  }

  public func clear(accountKey: String) {
    looks.removeValue(forKey: accountKey)
    profiles.removeValue(forKey: accountKey)
    stageLooks.removeValue(forKey: accountKey)
    partyIds.removeValue(forKey: accountKey)
    completedFirstTurn.removeValue(forKey: accountKey)
  }
}
