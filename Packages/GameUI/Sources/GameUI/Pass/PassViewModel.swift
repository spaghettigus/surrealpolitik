import Foundation
import GameClient
import GameCore
import Observation

/// Summary of one cosmetic, emote, or stage reward unlocked by a Content Pass tier.
public nonisolated struct PassRewardSummary: Equatable, Hashable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let category: String
  public let isCapstone: Bool

  public init(id: String, title: String, category: String, isCapstone: Bool = false) {
    self.id = id
    self.title = title
    self.category = category
    self.isCapstone = isCapstone
  }
}

/// Async data boundary for Content Pass status, active pass switching, and purchase verification.
public nonisolated protocol PassDataFetching: Sendable {
  func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus
  func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus
  func verifyPurchase(
    signedTransactionInfo: String
  ) async throws(ClientHTTPError) -> ClientPassStatus
}

/// Live HTTP implementation backed by `AccountHTTPClient`.
public struct HTTPPassDataFetcher: PassDataFetching {
  private let client: AccountHTTPClient

  public init(client: AccountHTTPClient) {
    self.client = client
  }

  public func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
    try await client.fetchPassStatus()
  }

  public func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
    try await client.setActivePass(seasonId: seasonId)
  }

  public func verifyPurchase(
    signedTransactionInfo: String
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    try await client.verifyPurchase(signedTransactionInfo: signedTransactionInfo)
  }
}

/// Deterministic in-memory pass store for SwiftUI previews, offline mode, and unit tests.
public actor InMemoryPassDataFetcher: PassDataFetching {
  private var status: ClientPassStatus

  public init(status: ClientPassStatus = ClientPassStatus()) {
    self.status = status
  }

  public func setStatus(_ newStatus: ClientPassStatus) {
    status = newStatus
  }

  public func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
    status
  }

  public func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
    let ownsTarget = status.entitlements[seasonId]?.ownsPass == true
    guard seasonId == status.activeSeasonId || ownsTarget else {
      throw .server(
        statusCode: 403,
        code: .passNotOwned,
        retryAfter: nil,
        message: "You can only switch to a past Content Pass you own."
      )
    }
    status = ClientPassStatus(
      activeSeasonId: status.activeSeasonId,
      selectedActivePassId: seasonId,
      purchasesEnabled: status.purchasesEnabled,
      entitlements: status.entitlements
    )
    return status
  }

  public func verifyPurchase(
    signedTransactionInfo: String
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    guard status.purchasesEnabled else {
      throw .server(
        statusCode: 403,
        code: .purchasesDisabled,
        retryAfter: nil,
        message: "Content Pass purchases are not enabled yet."
      )
    }
    let seasonId = PassCatalog.season1Id
    var entitlements = status.entitlements
    let existing = entitlements[seasonId] ?? PassEntitlement(seasonId: seasonId)
    if signedTransactionInfo.contains("complete") {
      guard existing.ownsPass else {
        throw .server(
          statusCode: 409,
          code: .passNotOwned,
          retryAfter: nil,
          message: "Purchase the Election Pass before buying Pass Completion."
        )
      }
      entitlements[seasonId] = PassEntitlement(
        seasonId: seasonId,
        ownsPass: true,
        ownsCompletion: true,
        earnedPoints: existing.earnedPoints
      )
    } else if signedTransactionInfo.contains("pass") {
      entitlements[seasonId] = PassEntitlement(
        seasonId: seasonId,
        ownsPass: true,
        ownsCompletion: existing.ownsCompletion,
        earnedPoints: existing.earnedPoints
      )
    } else {
      throw .server(
        statusCode: 400,
        code: .invalidPurchaseReceipt,
        retryAfter: nil,
        message: "Could not verify purchase receipt."
      )
    }
    status = ClientPassStatus(
      activeSeasonId: status.activeSeasonId,
      selectedActivePassId: status.selectedActivePassId,
      purchasesEnabled: status.purchasesEnabled,
      entitlements: entitlements
    )
    return status
  }
}

/// `@MainActor @Observable` view model for the Election Pass Hub & non-expiring Pass Library.
@MainActor
@Observable
public final class PassViewModel {
  public private(set) var status: ClientPassStatus
  public private(set) var viewedSeasonId: String
  public private(set) var isLoading: Bool = false
  public private(set) var isSwitchingPass: Bool = false
  public private(set) var errorMessage: String?

  public var onEntitlementsChanged: (@MainActor ([String: PassEntitlement]) -> Void)?
  public var onUnauthorized: (@MainActor () -> Void)?

  private let fetcher: any PassDataFetching
  private var isDebugStaged: Bool = false
  private var requestGeneration: UInt64 = 0

  public init(
    fetcher: any PassDataFetching = InMemoryPassDataFetcher(),
    initialStatus: ClientPassStatus = ClientPassStatus()
  ) {
    self.fetcher = fetcher
    self.status = initialStatus
    self.viewedSeasonId = initialStatus.selectedActivePassId
  }

  /// Catalog definition for the currently viewed season, or `nil` when an older app views
  /// an owned future Pass season not yet in its local catalog.
  public var activeSeasonDefinition: PassSeasonDefinition? {
    PassCatalog.season(id: viewedSeasonId)
  }

  /// All Pass seasons displayed in the Pass Library (known catalog seasons + any owned prior seasons).
  public var librarySeasonIds: [String] {
    var ids = PassCatalog.allSeasons.map(\.id)
    for (seasonId, ent) in status.entitlements where ent.ownsPass && !ids.contains(seasonId) {
      ids.append(seasonId)
    }
    return ids
  }

  public func entitlement(for seasonId: String) -> PassEntitlement {
    status.entitlements[seasonId] ?? PassEntitlement(seasonId: seasonId)
  }

  public func effectiveLevel(for seasonId: String) -> Int {
    guard let season = PassCatalog.season(id: seasonId) else { return 0 }
    return PassProgressEngine.effectiveLevel(for: entitlement(for: seasonId), in: season)
  }

  public func earnedLevel(for seasonId: String) -> Int {
    guard let season = PassCatalog.season(id: seasonId) else { return 0 }
    return PassProgressEngine.reachedLevel(
      forPoints: entitlement(for: seasonId).earnedPoints, in: season)
  }

  public func canOfferCompletion(for seasonId: String) -> Bool {
    PassProgressEngine.canOfferCompletion(for: seasonId, entitlements: status.entitlements)
  }

  public func isViewingActivePass(_ seasonId: String) -> Bool {
    status.selectedActivePassId == seasonId
  }

  public func selectViewedSeason(_ seasonId: String) {
    viewedSeasonId = seasonId
  }

  public func applyStatus(_ newStatus: ClientPassStatus) {
    status = newStatus
    if !librarySeasonIds.contains(viewedSeasonId) {
      viewedSeasonId = newStatus.selectedActivePassId
    }
    onEntitlementsChanged?(newStatus.entitlements)
  }

  public func dismissError() {
    errorMessage = nil
  }

  /// Clears all cached entitlements and invalidates any in-flight network requests on sign-out.
  public func resetOnSignOut() {
    requestGeneration &+= 1
    isLoading = false
    isSwitchingPass = false
    errorMessage = nil
    applyStatus(ClientPassStatus())
  }

  public func refresh() async {
    guard !isDebugStaged else { return }
    requestGeneration &+= 1
    let gen = requestGeneration
    isLoading = true
    errorMessage = nil
    defer {
      if requestGeneration == gen {
        isLoading = false
      }
    }
    do {
      let fresh = try await fetcher.fetchPassStatus()
      guard requestGeneration == gen else { return }
      applyStatus(fresh)
    } catch .missingSessionToken {
      guard requestGeneration == gen else { return }
      // Signed-out preview shows free catalog transparently without an error banner.
    } catch let error where Self.isUnauthorized(error) {
      guard requestGeneration == gen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard requestGeneration == gen else { return }
      errorMessage = Self.describe(error)
    }
  }

  public func setActivePass(_ seasonId: String) async {
    requestGeneration &+= 1
    let gen = requestGeneration
    isSwitchingPass = true
    errorMessage = nil
    defer {
      if requestGeneration == gen {
        isSwitchingPass = false
      }
    }
    do {
      let updated = try await fetcher.setActivePass(seasonId: seasonId)
      guard requestGeneration == gen else { return }
      applyStatus(updated)
      viewedSeasonId = updated.selectedActivePassId
    } catch let error where Self.isUnauthorized(error) {
      guard requestGeneration == gen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard requestGeneration == gen else { return }
      errorMessage = Self.describe(error)
    }
  }

  #if DEBUG
    public func applyDebugVisualStage(_ stage: String) {
      isDebugStaged = true
      let season1 = PassEntitlement(
        seasonId: PassCatalog.season1Id,
        ownsPass: stage == "pass-hub",
        ownsCompletion: false,
        earnedPoints: stage == "pass-hub" ? 3_800 : 1_200
      )
      applyStatus(
        ClientPassStatus(
          activeSeasonId: PassCatalog.season1Id,
          selectedActivePassId: PassCatalog.season1Id,
          purchasesEnabled: true,
          entitlements: [PassCatalog.season1Id: season1]
        ))
    }
  #endif

  // MARK: - Catalog-Derived Reward Lists (Single Source of Truth)

  public static func instantPackageRewards(for seasonId: String) -> [PassRewardSummary] {
    var rewards: [PassRewardSummary] = []
    for item in CosmeticCatalog.allItems
    where item.unlock == .passInstant(seasonId: seasonId) {
      rewards.append(
        PassRewardSummary(
          id: "item.\(item.slot.rawValue).\(item.id)",
          title: item.displayName,
          category: slotLabel(item.slot)
        ))
    }
    for emote in CosmeticCatalog.allEmotes
    where emote.unlock == .passInstant(seasonId: seasonId) {
      rewards.append(
        PassRewardSummary(
          id: "emote.\(emote.slot.rawValue).\(emote.id)",
          title: emote.displayName,
          category: emoteSlotLabel(emote.slot)
        ))
    }
    return rewards
  }

  public static func rewards(forLevel level: Int, in seasonId: String) -> [PassRewardSummary] {
    let target = CosmeticUnlock.passLevel(seasonId: seasonId, level: level)
    let isCapstone = level == PassCatalog.season1.maxLevel
    var rewards: [PassRewardSummary] = []

    for theme in StageCatalog.allThemes where theme.unlock == target {
      rewards.append(
        PassRewardSummary(
          id: "stage.theme.\(theme.id)",
          title: theme.displayName,
          category: "Theater Stage",
          isCapstone: isCapstone
        ))
    }
    for podium in StageCatalog.allPodiums where podium.unlock == target {
      rewards.append(
        PassRewardSummary(
          id: "stage.podium.\(podium.id)",
          title: podium.displayName,
          category: "Personal Podium",
          isCapstone: isCapstone
        ))
    }
    for lighting in StageCatalog.allLighting where lighting.unlock == target {
      rewards.append(
        PassRewardSummary(
          id: "stage.lighting.\(lighting.id)",
          title: lighting.displayName,
          category: "Stage Lighting",
          isCapstone: isCapstone
        ))
    }
    for item in CosmeticCatalog.allItems where item.unlock == target {
      rewards.append(
        PassRewardSummary(
          id: "item.\(item.slot.rawValue).\(item.id)",
          title: item.displayName,
          category: slotLabel(item.slot),
          isCapstone: isCapstone
        ))
    }
    for emote in CosmeticCatalog.allEmotes where emote.unlock == target {
      rewards.append(
        PassRewardSummary(
          id: "emote.\(emote.slot.rawValue).\(emote.id)",
          title: emote.displayName,
          category: emoteSlotLabel(emote.slot),
          isCapstone: isCapstone
        ))
    }
    return rewards
  }

  private static func slotLabel(_ slot: CandidatePartSlot) -> String {
    switch slot {
    case .head: "Head"
    case .arms: "Arms"
    case .legs: "Bottom"
    case .body: "Neck"
    case .outfit: "Top"
    case .hair: "Hair"
    case .hat: "Hat"
    case .glasses: "Glasses"
    case .lapel: "Lapel"
    case .silkColor: "Silk"
    }
  }

  private static func emoteSlotLabel(_ slot: CandidateEmoteSlot) -> String {
    switch slot {
    case .celebration: "Celebration"
    case .reaction: "Reaction"
    case .dance: "Dance"
    }
  }

  private static func isUnauthorized(_ error: ClientHTTPError) -> Bool {
    if case .server(let status, let code, _, _) = error {
      return status == 401 || code == .unauthorized || code == .invalidToken
    }
    return false
  }

  private static func describe(_ error: ClientHTTPError) -> String {
    switch error {
    case .server(_, let code, _, let message):
      switch code {
      case .passNotOwned:
        return message ?? "Purchase that Content Pass before switching to it."
      case .invalidPassSeason:
        return message ?? "That Content Pass season is not available."
      case .purchasesDisabled:
        return message ?? "Content Pass purchases are not open yet."
      case .unauthorized, .invalidToken:
        return "Sign in again to sync your Content Pass progress."
      default:
        return message ?? "Could not update your Content Pass right now."
      }
    case .missingSessionToken:
      return "Sign in to sync your Content Pass."
    default:
      return "Could not reach the server. Your saved progress is safe."
    }
  }
}
