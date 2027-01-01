import Foundation
import GameClient
import GameCore
import Observation

/// Summary of one cosmetic, emote, or stage reward unlocked by a Content Pass tier.
public nonisolated struct PassRewardSummary: Equatable, Hashable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let category: String
  public let track: PassTrackKind
  public let isCapstone: Bool

  public init(
    id: String,
    title: String,
    category: String,
    track: PassTrackKind = .paid,
    isCapstone: Bool = false
  ) {
    self.id = id
    self.title = title
    self.category = category
    self.track = track
    self.isCapstone = isCapstone
  }
}

/// Visual tone for purchase sheet informational vs confirmed-unlock notices.
public nonisolated enum PurchaseNoticeStyle: Equatable, Sendable {
  case success
  case info
}

/// Async data boundary for Content Pass status, active pass switching, claiming, and verification.
public nonisolated protocol PassDataFetching: Sendable {
  func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus
  func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus
  func claimPassRewards(
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws(ClientHTTPError) -> ClientPassStatus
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

  public func claimPassRewards(
    seasonId: String,
    track: PassTrackKind?,
    level: Int?,
    claimAll: Bool
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    try await client.claimPassRewards(
      seasonId: seasonId, track: track, level: level, claimAll: claimAll)
  }

  public func verifyPurchase(
    signedTransactionInfo: String
  ) async throws(ClientHTTPError) -> ClientPassStatus {
    try await client.verifyPurchase(signedTransactionInfo: signedTransactionInfo)
  }
}

#if DEBUG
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
        entitlements: status.entitlements,
        itemMastery: status.itemMastery
      )
      return status
    }

    public func claimPassRewards(
      seasonId: String,
      track: PassTrackKind?,
      level: Int?,
      claimAll: Bool
    ) async throws(ClientHTTPError) -> ClientPassStatus {
      guard let season = PassCatalog.season(id: seasonId) else {
        throw .server(
          statusCode: 400, code: .invalidPassSeason, retryAfter: nil,
          message: "Unknown Content Pass season.")
      }
      var entitlements = status.entitlements
      var ent = entitlements[seasonId] ?? PassEntitlement(seasonId: seasonId)
      if claimAll {
        for pair in PassProgressEngine.claimableRewards(for: ent, in: season) {
          switch pair.track {
          case .free: ent.claimedFreeLevels.insert(pair.level)
          case .paid: ent.claimedPaidLevels.insert(pair.level)
          }
        }
      } else {
        guard let track, let level, level >= 1, level <= season.maxLevel else {
          throw .server(
            statusCode: 409, code: .passClaimNotEligible, retryAfter: nil,
            message: "This stage reward is not currently eligible to claim.")
        }
        if track == .paid && !ent.ownsPass {
          throw .server(
            statusCode: 403, code: .passNotOwned, retryAfter: nil,
            message: "Own the Election Pass to claim Paid Track rewards.")
        }
        let alreadyOwned =
          (track == .free && ent.claimedFreeLevels.contains(level))
          || (track == .paid && ent.ownsPass && ent.claimedPaidLevels.contains(level))
          || (ent.ownsPass && ent.ownsCompletion)
        if !alreadyOwned {
          guard
            PassProgressEngine.canClaim(track: track, level: level, entitlement: ent, in: season)
          else {
            throw .server(
              statusCode: 409, code: .passClaimNotEligible, retryAfter: nil,
              message: "This stage reward is not currently eligible to claim.")
          }
          switch track {
          case .free: ent.claimedFreeLevels.insert(level)
          case .paid: ent.claimedPaidLevels.insert(level)
          }
        }
      }
      entitlements[seasonId] = ent
      status = ClientPassStatus(
        activeSeasonId: status.activeSeasonId,
        selectedActivePassId: status.selectedActivePassId,
        purchasesEnabled: status.purchasesEnabled,
        entitlements: entitlements,
        itemMastery: status.itemMastery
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
      if signedTransactionInfo.contains("revoked") {
        throw .server(
          statusCode: 409,
          code: .purchaseRevoked,
          retryAfter: nil,
          message: "This App Store purchase has been refunded or revoked."
        )
      }
      if signedTransactionInfo.contains("other-account") {
        throw .server(
          statusCode: 409,
          code: .purchaseBoundToAnotherAccount,
          retryAfter: nil,
          message: "This App Store purchase is already linked to another account."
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
          earnedPoints: existing.earnedPoints,
          claimedFreeLevels: existing.claimedFreeLevels,
          claimedPaidLevels: existing.claimedPaidLevels,
          offerState: existing.offerState,
          specialOfferEndsAt: existing.specialOfferEndsAt,
          dailyBonusClaimedToday: existing.dailyBonusClaimedToday
        )
      } else if signedTransactionInfo.contains("pass") {
        entitlements[seasonId] = PassEntitlement(
          seasonId: seasonId,
          ownsPass: true,
          ownsCompletion: existing.ownsCompletion,
          earnedPoints: existing.earnedPoints,
          claimedFreeLevels: existing.claimedFreeLevels,
          claimedPaidLevels: existing.claimedPaidLevels,
          offerState: existing.offerState,
          specialOfferEndsAt: existing.specialOfferEndsAt,
          dailyBonusClaimedToday: existing.dailyBonusClaimedToday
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
        entitlements: entitlements,
        itemMastery: status.itemMastery
      )
      return status
    }
  }
#endif

/// `@MainActor @Observable` view model for the Election Pass Hub & non-expiring Pass Library.
@MainActor
@Observable
public final class PassViewModel {
  public private(set) var status: ClientPassStatus
  public private(set) var viewedSeasonId: String
  public private(set) var isLoading: Bool = false
  public private(set) var isSwitchingPass: Bool = false
  public private(set) var isClaiming: Bool = false
  public private(set) var isPurchasing: Bool = false
  public private(set) var isRestoring: Bool = false
  public private(set) var isShowingPurchaseSheet: Bool = false
  public private(set) var productsById: [String: StoreProductInfo] = [:]
  public private(set) var isLoadingProducts: Bool = false
  public private(set) var purchaseNotice: String?
  public private(set) var purchaseNoticeStyle: PurchaseNoticeStyle = .info
  public private(set) var lastClaimedToast: String?
  public private(set) var claimCeremonyHapticCount: Int = 0
  public private(set) var errorMessage: String?

  public var onEntitlementsChanged: (@MainActor ([String: PassEntitlement]) -> Void)?
  public var onItemMasteryChanged: (@MainActor ([String: Int]) -> Void)?
  public var onUnauthorized: (@MainActor () -> Void)?

  private let fetcher: any PassDataFetching
  private let purchaseService: any PurchaseServing
  private var isDebugStaged: Bool = false
  /// Bumped ONLY on account sign-out/switch so foreground refreshes triggered by Apple's
  /// StoreKit payment sheet never invalidate an active purchase or restore flow.
  private var sessionGeneration: UInt64 = 0
  /// Bumped by `refresh()` and `setActivePass()` (plus sign-out) to discard stale reads.
  private var refreshGeneration: UInt64 = 0
  /// Dedicated generation counter for `claimReward` / `claimAllRewards` so foreground `refresh()`
  /// or StoreKit transaction settlement can never strand `isClaiming = true`.
  private var claimGeneration: UInt64 = 0
  private var isDrainingUnfinished: Bool = false
  private var hasCompletedInitialRefresh: Bool = false
  private var pendingStoreUpdatesBeforeRefresh: [VerifiedStoreEntitlement] = []

  private static func defaultPurchaseService() -> any PurchaseServing {
    #if DEBUG
      return InMemoryPurchaseService()
    #else
      return StoreKitPurchaseService()
    #endif
  }

  public init(
    fetcher: any PassDataFetching,
    purchaseService: (any PurchaseServing)? = nil,
    initialStatus: ClientPassStatus = ClientPassStatus()
  ) {
    self.fetcher = fetcher
    self.purchaseService = purchaseService ?? Self.defaultPurchaseService()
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

  public var itemMastery: [String: Int] {
    status.itemMastery
  }

  public var totalClaimableCount: Int {
    PassProgressEngine.totalClaimableCount(entitlements: status.entitlements)
  }

  public func claimableCount(for seasonId: String) -> Int {
    guard let season = PassCatalog.season(id: seasonId) else { return 0 }
    return PassProgressEngine.claimableRewards(for: entitlement(for: seasonId), in: season).count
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
    onItemMasteryChanged?(newStatus.itemMastery)
  }

  public func dismissError() {
    errorMessage = nil
  }

  public func dismissClaimToast() {
    lastClaimedToast = nil
  }

  public func openPurchaseSheet() {
    purchaseNotice = nil
    errorMessage = nil
    isShowingPurchaseSheet = true
  }

  public func closePurchaseSheet() {
    guard !isPurchasing && !isRestoring else { return }
    isShowingPurchaseSheet = false
  }

  /// Clears all cached entitlements and invalidates any in-flight account requests on sign-out.
  public func resetOnSignOut() {
    sessionGeneration &+= 1
    refreshGeneration &+= 1
    claimGeneration &+= 1
    isLoading = false
    isSwitchingPass = false
    isClaiming = false
    isPurchasing = false
    isRestoring = false
    isShowingPurchaseSheet = false
    hasCompletedInitialRefresh = false
    pendingStoreUpdatesBeforeRefresh.removeAll()
    purchaseNotice = nil
    purchaseNoticeStyle = .info
    lastClaimedToast = nil
    errorMessage = nil
    applyStatus(ClientPassStatus())
  }

  public func startStoreUpdateListener() async {
    await purchaseService.startTransactionUpdates { [weak self] entitlement in
      await self?.handleStoreTransactionUpdate(entitlement)
    }
  }

  public func stopStoreUpdateListener() async {
    await purchaseService.stopTransactionUpdates()
  }

  public func loadStoreProducts() async {
    guard !isLoadingProducts else { return }
    isLoadingProducts = true
    defer { isLoadingProducts = false }
    let ids = PassCatalog.allSeasons.flatMap { [$0.passProductId, $0.completionProductId] }
    let loaded = await purchaseService.loadProducts(productIds: ids)
    var mapped = productsById
    for item in loaded {
      mapped[item.id] = item
    }
    productsById = mapped
  }

  public func purchasePass(seasonId: String, appAccountToken: UUID? = nil) async {
    guard !isPurchasing, !isRestoring else { return }
    guard status.purchasesEnabled else {
      errorMessage = "Content Pass purchases are not open yet."
      return
    }
    guard let appAccountToken else {
      errorMessage = "Sign in to your account before purchasing the Election Pass."
      return
    }
    guard let season = PassCatalog.season(id: seasonId) else {
      errorMessage = "That Content Pass season is not available."
      return
    }
    guard entitlement(for: seasonId).offerState.allowsPassPurchase else {
      errorMessage =
        "This season's Pass is currently in the Vault. Use Restore if you already own it."
      return
    }
    await executePurchase(
      productId: season.passProductId,
      appAccountToken: appAccountToken,
      successNotice: "Election Pass unlocked! Your Opening Night Package is ready in Wardrobe."
    )
  }

  public func purchaseCompletion(seasonId: String, appAccountToken: UUID? = nil) async {
    guard !isPurchasing, !isRestoring else { return }
    guard status.purchasesEnabled else {
      errorMessage = "Content Pass purchases are not open yet."
      return
    }
    guard let appAccountToken else {
      errorMessage = "Sign in to your account before purchasing Pass Completion."
      return
    }
    guard canOfferCompletion(for: seasonId), let season = PassCatalog.season(id: seasonId) else {
      errorMessage = "Own the Election Pass before unlocking Pass Completion."
      return
    }
    await executePurchase(
      productId: season.completionProductId,
      appAccountToken: appAccountToken,
      successNotice: "Pass Completion unlocked! All 20 stages and Midnight Grand Opera are yours."
    )
  }

  public func restorePurchases(isSignedIn: Bool = true) async {
    guard !isPurchasing, !isRestoring else { return }
    guard isSignedIn else {
      errorMessage = "Sign in with Apple first to restore purchases."
      purchaseNotice = nil
      return
    }
    let sessionGen = sessionGeneration
    isRestoring = true
    errorMessage = nil
    purchaseNotice = nil
    defer {
      isRestoring = false
    }

    let entitlements: [VerifiedStoreEntitlement]
    do {
      entitlements = try await purchaseService.restoreEntitlements()
    } catch {
      guard sessionGeneration == sessionGen else { return }
      errorMessage = "Could not sync App Store purchases right now. Please try again."
      return
    }

    guard sessionGeneration == sessionGen else { return }
    if entitlements.isEmpty {
      purchaseNoticeStyle = .info
      purchaseNotice = "No active App Store purchases found for this Apple Account."
      return
    }

    var verifiedCount = 0
    var itemErrors: [String] = []
    for item in entitlements {
      let settlement = await verifyAndSettle(item, sessionGen: sessionGen)
      switch settlement {
      case .verified:
        verifiedCount += 1
      case .revoked(let message), .boundToAnotherAccount(let message), .transientError(let message):
        itemErrors.append(message)
      case .missingSession(let message):
        errorMessage = message
        return
      case .unauthorized, .staleSession:
        return
      }
    }

    guard sessionGeneration == sessionGen else { return }
    if verifiedCount > 0 {
      purchaseNoticeStyle = .success
      purchaseNotice =
        verifiedCount == 1
        ? "1 App Store purchase restored."
        : "\(verifiedCount) App Store purchases restored."
    }
    if let firstError = itemErrors.first {
      errorMessage = firstError
    }
  }

  private func executePurchase(
    productId: String,
    appAccountToken: UUID?,
    successNotice: String
  ) async {
    let sessionGen = sessionGeneration
    isPurchasing = true
    errorMessage = nil
    purchaseNotice = nil
    defer {
      isPurchasing = false
    }

    let outcome: StorePurchaseOutcome
    do {
      outcome = try await purchaseService.purchase(
        productId: productId,
        appAccountToken: appAccountToken
      )
    } catch StorePurchaseError.productUnavailable {
      guard sessionGeneration == sessionGen else { return }
      errorMessage = "That product is not currently available on the App Store."
      return
    } catch StorePurchaseError.unverifiedTransaction {
      guard sessionGeneration == sessionGen else { return }
      errorMessage = "App Store could not verify that purchase on this device."
      return
    } catch {
      guard sessionGeneration == sessionGen else { return }
      errorMessage = "Purchase could not be completed. Please try again."
      return
    }

    guard sessionGeneration == sessionGen else { return }
    switch outcome {
    case .verified(let entitlement):
      let settlement = await verifyAndSettle(entitlement, sessionGen: sessionGen)
      guard sessionGeneration == sessionGen else { return }
      switch settlement {
      case .verified:
        purchaseNoticeStyle = .success
        purchaseNotice = successNotice
      case .revoked(let message), .boundToAnotherAccount(let message), .transientError(let message),
        .missingSession(let message):
        errorMessage = message
      case .unauthorized, .staleSession:
        break
      }
    case .pending:
      purchaseNoticeStyle = .info
      purchaseNotice =
        "Purchase is pending approval. Your Pass will unlock automatically once approved."
    case .userCancelled:
      break
    }
  }

  private enum SettlementResult {
    case verified
    case revoked(String)
    case boundToAnotherAccount(String)
    case transientError(String)
    case missingSession(String)
    case unauthorized
    case staleSession
  }

  /// Verifies a single StoreKit JWS on the server and enforces verify-before-finish rules:
  /// - Success: updates entitlements, then calls `finish()`.
  /// - `purchaseRevoked`: calls `finish()`, refreshes status so UI drops revoked entitlements.
  /// - `purchaseBoundToAnotherAccount`: calls `finish()` so relaunch stops looping (the true
  ///   owner can still recover finished non-consumables via Restore Purchases).
  /// - `passNotOwned`, 401, 403, 5xx, network errors, or stale session: NEVER calls `finish()`.
  private func verifyAndSettle(
    _ entitlement: VerifiedStoreEntitlement,
    sessionGen: UInt64
  ) async -> SettlementResult {
    do {
      let updated = try await fetcher.verifyPurchase(signedTransactionInfo: entitlement.signedJWS)
      guard sessionGeneration == sessionGen else { return .staleSession }
      // Supersede any older in-flight refresh() so a pre-grant response cannot hide this purchase.
      refreshGeneration &+= 1
      isLoading = false
      applyStatus(updated)
      await entitlement.finish()
      return .verified
    } catch .missingSessionToken {
      guard sessionGeneration == sessionGen else { return .staleSession }
      return .missingSession("Sign in with Apple first to restore purchases.")
    } catch let error where Self.isUnauthorized(error) {
      guard sessionGeneration == sessionGen else { return .staleSession }
      resetOnSignOut()
      onUnauthorized?()
      return .unauthorized
    } catch let error {
      guard sessionGeneration == sessionGen else { return .staleSession }
      if case .server(_, let code, _, _) = error {
        switch code {
        case .purchaseRevoked:
          await entitlement.finish()
          if let fresh = try? await fetcher.fetchPassStatus(), sessionGeneration == sessionGen {
            applyStatus(fresh)
          }
          return .revoked(Self.describe(error))
        case .purchaseBoundToAnotherAccount:
          await entitlement.finish()
          return .boundToAnotherAccount(Self.describe(error))
        default:
          break
        }
      }
      return .transientError(Self.describe(error))
    }
  }

  private func handleStoreTransactionUpdate(_ entitlement: VerifiedStoreEntitlement) async {
    let sessionGen = sessionGeneration
    guard !isPurchasing, !isRestoring else { return }
    if !status.purchasesEnabled {
      if !hasCompletedInitialRefresh {
        if !pendingStoreUpdatesBeforeRefresh.contains(where: {
          $0.signedJWS == entitlement.signedJWS
        }) {
          pendingStoreUpdatesBeforeRefresh.append(entitlement)
        }
      }
      return
    }
    let settlement = await verifyAndSettle(entitlement, sessionGen: sessionGen)
    guard sessionGeneration == sessionGen else { return }
    switch settlement {
    case .boundToAnotherAccount(let message), .revoked(let message):
      errorMessage = message
    case .verified, .transientError, .missingSession, .unauthorized, .staleSession:
      break
    }
  }

  /// Processes any StoreKit `Transaction.unfinished` entitlements that arrived while signed out,
  /// offline, or before purchases enabled. Runs safely after sign-in / refresh.
  public func drainUnfinishedTransactions() async {
    let sessionGen = sessionGeneration
    await drainUnfinishedTransactions(sessionGen: sessionGen)
  }

  private func drainUnfinishedTransactions(sessionGen: UInt64) async {
    guard !isDebugStaged, !isPurchasing, !isRestoring, !isDrainingUnfinished,
      status.purchasesEnabled, sessionGeneration == sessionGen
    else {
      return
    }
    isDrainingUnfinished = true
    defer { isDrainingUnfinished = false }

    let pending = await purchaseService.unfinishedEntitlements()
    guard sessionGeneration == sessionGen else { return }
    for item in pending {
      guard !isPurchasing, !isRestoring, sessionGeneration == sessionGen else { break }
      let result = await verifyAndSettle(item, sessionGen: sessionGen)
      switch result {
      case .boundToAnotherAccount(let message), .revoked(let message):
        errorMessage = message
      case .unauthorized, .missingSession, .staleSession:
        return
      case .verified, .transientError:
        break
      }
    }
  }

  public func refresh() async {
    guard !isDebugStaged, !isPurchasing, !isRestoring, !isClaiming, !isSwitchingPass else { return }
    refreshGeneration &+= 1
    let sessionGen = sessionGeneration
    let refreshGen = refreshGeneration
    isLoading = true
    errorMessage = nil
    defer {
      if refreshGeneration == refreshGen {
        isLoading = false
      }
    }
    do {
      let fresh = try await fetcher.fetchPassStatus()
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen,
        !isPurchasing, !isRestoring, !isClaiming
      else {
        return
      }
      applyStatus(fresh)
      hasCompletedInitialRefresh = true
      if fresh.purchasesEnabled {
        let queued = pendingStoreUpdatesBeforeRefresh
        pendingStoreUpdatesBeforeRefresh.removeAll()
        for item in queued {
          guard !isPurchasing, !isRestoring, sessionGeneration == sessionGen else { break }
          let result = await verifyAndSettle(item, sessionGen: sessionGen)
          switch result {
          case .boundToAnotherAccount(let message), .revoked(let message):
            errorMessage = message
          case .unauthorized, .missingSession, .staleSession:
            return
          case .verified, .transientError:
            break
          }
        }
        await drainUnfinishedTransactions(sessionGen: sessionGen)
      } else {
        pendingStoreUpdatesBeforeRefresh.removeAll()
      }
    } catch .missingSessionToken {
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      // Signed-out preview shows free catalog transparently without an error banner.
    } catch let error where Self.isUnauthorized(error) {
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      errorMessage = Self.describe(error)
    }
  }

  public func setActivePass(_ seasonId: String) async {
    guard !isPurchasing, !isRestoring, !isClaiming else { return }
    refreshGeneration &+= 1
    let sessionGen = sessionGeneration
    let refreshGen = refreshGeneration
    isSwitchingPass = true
    errorMessage = nil
    defer {
      if refreshGeneration == refreshGen {
        isSwitchingPass = false
      }
    }
    do {
      let updated = try await fetcher.setActivePass(seasonId: seasonId)
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      applyStatus(updated)
      viewedSeasonId = updated.selectedActivePassId
    } catch let error where Self.isUnauthorized(error) {
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard sessionGeneration == sessionGen, refreshGeneration == refreshGen else { return }
      errorMessage = Self.describe(error)
    }
  }

  public func claimReward(seasonId: String, track: PassTrackKind, level: Int) async {
    guard !isClaiming, !isPurchasing, !isRestoring, !isSwitchingPass else { return }
    claimGeneration &+= 1
    refreshGeneration &+= 1
    isLoading = false
    let sessionGen = sessionGeneration
    let claimGen = claimGeneration
    isClaiming = true
    errorMessage = nil
    defer {
      if claimGeneration == claimGen {
        isClaiming = false
      }
    }
    do {
      let updated = try await fetcher.claimPassRewards(
        seasonId: seasonId, track: track, level: level, claimAll: false)
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      refreshGeneration &+= 1
      applyStatus(updated)
      claimCeremonyHapticCount += 1
      let trackLabel = track == .free ? "Free" : "Paid"
      let titles = Self.rewards(forLevel: level, track: track, in: seasonId).map(\.title)
      if let first = titles.first {
        let extra = titles.count > 1 ? " +\(titles.count - 1) more" : ""
        lastClaimedToast = "Claimed \(first)\(extra)! Ready in Wardrobe."
      } else {
        lastClaimedToast = "Stage \(level) \(trackLabel) claimed! Ready in Wardrobe."
      }
    } catch let error where Self.isUnauthorized(error) {
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      errorMessage = Self.describe(error)
    }
  }

  public func claimAllRewards(seasonId: String) async {
    guard !isClaiming, !isPurchasing, !isRestoring, !isSwitchingPass else { return }
    guard claimableCount(for: seasonId) > 0 else { return }
    let beforeEnt = entitlement(for: seasonId)
    let beforeClaimed = beforeEnt.claimedFreeLevels.count + beforeEnt.claimedPaidLevels.count
    claimGeneration &+= 1
    refreshGeneration &+= 1
    isLoading = false
    let sessionGen = sessionGeneration
    let claimGen = claimGeneration
    isClaiming = true
    errorMessage = nil
    defer {
      if claimGeneration == claimGen {
        isClaiming = false
      }
    }
    do {
      let updated = try await fetcher.claimPassRewards(
        seasonId: seasonId, track: nil, level: nil, claimAll: true)
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      refreshGeneration &+= 1
      applyStatus(updated)
      let afterEnt = updated.entitlements[seasonId] ?? PassEntitlement(seasonId: seasonId)
      let afterClaimed = afterEnt.claimedFreeLevels.count + afterEnt.claimedPaidLevels.count
      let newlyClaimed = max(0, afterClaimed - beforeClaimed)
      if newlyClaimed > 0 {
        claimCeremonyHapticCount += 1
        let plural = newlyClaimed == 1 ? "reward" : "rewards"
        lastClaimedToast = "Stamped \(newlyClaimed) \(plural)! Try them on in Wardrobe."
      } else {
        errorMessage = "No rewards were eligible to claim. This season may have closed."
      }
    } catch let error where Self.isUnauthorized(error) {
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      resetOnSignOut()
      onUnauthorized?()
    } catch {
      guard sessionGeneration == sessionGen, claimGeneration == claimGen else { return }
      errorMessage = Self.describe(error)
    }
  }

  #if DEBUG
    public func applyDebugVisualStage(_ stage: String) {
      isDebugStaged = true
      let isPurchaseStage = stage == "pass-purchase"
      let isClaimStampStage = stage == "pass-claim-stamp"
      let season1 = PassEntitlement(
        seasonId: PassCatalog.season1Id,
        ownsPass: true,
        ownsCompletion: false,
        earnedPoints: isPurchaseStage ? 1_100 : 1_650,
        claimedFreeLevels: isClaimStampStage ? [1, 2, 3, 4, 5] : [1, 2],
        claimedPaidLevels: isClaimStampStage ? [1, 2, 3, 4, 5] : [1],
        offerState: .active,
        dailyBonusClaimedToday: isClaimStampStage
      )
      productsById = [
        PassCatalog.season1.passProductId: StoreProductInfo(
          id: PassCatalog.season1.passProductId,
          displayName: "\(PassCatalog.season1.title) Pass",
          displayPrice: PassCatalog.season1.passPriceDisplay
        ),
        PassCatalog.season1.completionProductId: StoreProductInfo(
          id: PassCatalog.season1.completionProductId,
          displayName: "\(PassCatalog.season1.title) Completion",
          displayPrice: PassCatalog.season1.completionPriceDisplay
        ),
      ]
      applyStatus(
        ClientPassStatus(
          activeSeasonId: PassCatalog.season1Id,
          selectedActivePassId: PassCatalog.season1Id,
          purchasesEnabled: true,
          entitlements: [PassCatalog.season1Id: season1],
          itemMastery: [
            "head:boar": 15,
            "hat:press_fedora": 9,
            "outfit:morning_coat": 4,
            "stage:standard_broadsheet": 10,
          ]
        ))
      lastClaimedToast =
        isClaimStampStage
        ? "Stamped Parlor Emerald Speakeasy +3 more! Ready in Wardrobe." : nil
      isShowingPurchaseSheet = isPurchaseStage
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

  public static func rewards(
    forLevel level: Int,
    track: PassTrackKind? = nil,
    in seasonId: String
  ) -> [PassRewardSummary] {
    let isCapstone =
      level == (PassCatalog.season(id: seasonId)?.maxLevel ?? PassCatalog.season1.maxLevel)
    var rewards: [PassRewardSummary] = []

    func matchedTrack(for unlock: CosmeticUnlock) -> PassTrackKind? {
      guard unlock.seasonId == seasonId, unlock.level == level else { return nil }
      let resolved: PassTrackKind
      switch unlock.kind {
      case CosmeticUnlock.Kind.passFreeLevel:
        resolved = .free
      case CosmeticUnlock.Kind.passPaidLevel, CosmeticUnlock.Kind.passLevel:
        resolved = .paid
      default:
        return nil
      }
      if let track, track != resolved { return nil }
      return resolved
    }

    for theme in StageCatalog.allThemes {
      if let t = matchedTrack(for: theme.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.theme.\(theme.id)",
            title: theme.displayName,
            category: "Theater Stage",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for podium in StageCatalog.allPodiums {
      if let t = matchedTrack(for: podium.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.podium.\(podium.id)",
            title: podium.displayName,
            category: "Personal Podium",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for lighting in StageCatalog.allLighting {
      if let t = matchedTrack(for: lighting.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.lighting.\(lighting.id)",
            title: lighting.displayName,
            category: "Stage Lighting",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for chrome in StageCatalog.allChromes {
      if let t = matchedTrack(for: chrome.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.chrome.\(chrome.id)",
            title: chrome.displayName,
            category: "UI Chrome",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for pinwheel in StageCatalog.allPinwheels {
      if let t = matchedTrack(for: pinwheel.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.pinwheel.\(pinwheel.id)",
            title: pinwheel.displayName,
            category: "Pinwheel Finish",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for signStyle in StageCatalog.allSignStyles {
      if let t = matchedTrack(for: signStyle.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "stage.signStyle.\(signStyle.id)",
            title: signStyle.displayName,
            category: "Debate Sign",
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for item in CosmeticCatalog.allItems {
      if let t = matchedTrack(for: item.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "item.\(item.slot.rawValue).\(item.id)",
            title: item.displayName,
            category: slotLabel(item.slot),
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    for emote in CosmeticCatalog.allEmotes {
      if let t = matchedTrack(for: emote.unlock) {
        rewards.append(
          PassRewardSummary(
            id: "emote.\(emote.slot.rawValue).\(emote.id)",
            title: emote.displayName,
            category: emoteSlotLabel(emote.slot),
            track: t,
            isCapstone: isCapstone
          ))
      }
    }
    return rewards
  }

  private static func slotLabel(_ slot: CandidatePartSlot) -> String {
    slot.displayName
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
      case .invalidPurchaseReceipt:
        return message ?? "Could not verify your App Store purchase receipt."
      case .purchaseBoundToAnotherAccount:
        return message ?? "This App Store purchase is already linked to another account."
      case .purchaseRevoked:
        return message ?? "This App Store purchase was refunded or revoked."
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
