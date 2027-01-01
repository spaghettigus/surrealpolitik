import Foundation
import GameCore
import StoreKit

/// Localized StoreKit 2 product metadata presented in `PassHubView` and `PassPurchaseSheet`.
public nonisolated struct StoreProductInfo: Equatable, Hashable, Sendable {
  public let id: String
  public let displayName: String
  public let displayPrice: String

  public init(id: String, displayName: String, displayPrice: String) {
    self.id = id
    self.displayName = displayName
    self.displayPrice = displayPrice
  }
}

/// Locally verified StoreKit 2 entitlement awaiting server JWS verification before `finish()`.
public nonisolated struct VerifiedStoreEntitlement: Sendable {
  public let productId: String
  public let signedJWS: String
  /// Must ONLY be called after the backend confirms `POST /v1/purchases/verify` succeeded
  /// or returned a permanent terminal state (`purchaseRevoked` / `purchaseBoundToAnotherAccount`).
  public let finish: @Sendable () async -> Void

  public init(
    productId: String,
    signedJWS: String,
    finish: @escaping @Sendable () async -> Void
  ) {
    self.productId = productId
    self.signedJWS = signedJWS
    self.finish = finish
  }
}

/// Result of a StoreKit 2 non-consumable purchase request.
public nonisolated enum StorePurchaseOutcome: Sendable {
  case verified(VerifiedStoreEntitlement)
  case pending
  case userCancelled
}

public nonisolated enum StorePurchaseError: Error, Equatable, Sendable {
  case productUnavailable(String)
  case unverifiedTransaction
  case storeFailed(String)
}

/// Testable StoreKit 2 boundary (`StoreKitPurchaseService` in production; `InMemoryPurchaseService` in tests).
public nonisolated protocol PurchaseServing: Sendable {
  func loadProducts(productIds: [String]) async -> [StoreProductInfo]
  func purchase(productId: String, appAccountToken: UUID?) async throws -> StorePurchaseOutcome
  func restoreEntitlements() async throws -> [VerifiedStoreEntitlement]
  func unfinishedEntitlements() async -> [VerifiedStoreEntitlement]
  func startTransactionUpdates(
    handler: @escaping @Sendable (VerifiedStoreEntitlement) async -> Void
  ) async
  func stopTransactionUpdates() async
}

/// Production StoreKit 2 service implementing Guideline 3.1.1 non-consumables, `appAccountToken`,
/// launch-owned `Transaction.updates`, `Transaction.unfinished` replay, `AppStore.sync()` restore,
/// and verify-before-finish.
public actor StoreKitPurchaseService: PurchaseServing {
  private var updatesTask: Task<Void, Never>?

  public init() {}

  deinit {
    updatesTask?.cancel()
  }

  public func loadProducts(productIds: [String]) async -> [StoreProductInfo] {
    do {
      let products = try await Product.products(for: productIds)
      return products.map {
        StoreProductInfo(id: $0.id, displayName: $0.displayName, displayPrice: $0.displayPrice)
      }
    } catch {
      return []
    }
  }

  public func purchase(
    productId: String,
    appAccountToken: UUID?
  ) async throws -> StorePurchaseOutcome {
    let products: [Product]
    do {
      products = try await Product.products(for: [productId])
    } catch {
      throw StorePurchaseError.storeFailed(error.localizedDescription)
    }
    guard let product = products.first(where: { $0.id == productId }) else {
      throw StorePurchaseError.productUnavailable(productId)
    }

    var options: Set<Product.PurchaseOption> = []
    if let appAccountToken {
      options.insert(.appAccountToken(appAccountToken))
    }

    let result: Product.PurchaseResult
    do {
      result = try await product.purchase(options: options)
    } catch {
      throw StorePurchaseError.storeFailed(error.localizedDescription)
    }

    switch result {
    case .success(let verification):
      let entitlement = try Self.makeVerifiedEntitlement(from: verification)
      return .verified(entitlement)
    case .pending:
      return .pending
    case .userCancelled:
      return .userCancelled
    @unknown default:
      return .userCancelled
    }
  }

  public func restoreEntitlements() async throws -> [VerifiedStoreEntitlement] {
    do {
      try await AppStore.sync()
    } catch {
      throw StorePurchaseError.storeFailed(error.localizedDescription)
    }

    var active: [VerifiedStoreEntitlement] = []
    for await verification in Transaction.currentEntitlements {
      guard case .verified(let transaction) = verification,
        transaction.revocationDate == nil
      else {
        continue
      }
      active.append(
        VerifiedStoreEntitlement(
          productId: transaction.productID,
          signedJWS: verification.jwsRepresentation,
          finish: { await transaction.finish() }
        )
      )
    }

    // Always verify base $2.99 Pass products before $9.99 Completion products on Restore
    // so server Pass-before-Completion enforcement succeeds deterministically in one pass.
    return Self.sortedPassBeforeCompletion(active)
  }

  public func unfinishedEntitlements() async -> [VerifiedStoreEntitlement] {
    var pending: [VerifiedStoreEntitlement] = []
    for await verification in Transaction.unfinished {
      guard case .verified(let transaction) = verification else {
        continue
      }
      pending.append(
        VerifiedStoreEntitlement(
          productId: transaction.productID,
          signedJWS: verification.jwsRepresentation,
          finish: { await transaction.finish() }
        )
      )
    }
    return Self.sortedPassBeforeCompletion(pending)
  }

  public func startTransactionUpdates(
    handler: @escaping @Sendable (VerifiedStoreEntitlement) async -> Void
  ) async {
    updatesTask?.cancel()
    updatesTask = Task {
      for await verification in Transaction.updates {
        guard !Task.isCancelled else { break }
        guard case .verified(let transaction) = verification else { continue }
        let entitlement = VerifiedStoreEntitlement(
          productId: transaction.productID,
          signedJWS: verification.jwsRepresentation,
          finish: { await transaction.finish() }
        )
        await handler(entitlement)
      }
    }
  }

  public func stopTransactionUpdates() async {
    updatesTask?.cancel()
    updatesTask = nil
  }

  private static func makeVerifiedEntitlement(
    from verification: VerificationResult<Transaction>
  ) throws -> VerifiedStoreEntitlement {
    switch verification {
    case .verified(let transaction):
      return VerifiedStoreEntitlement(
        productId: transaction.productID,
        signedJWS: verification.jwsRepresentation,
        finish: { await transaction.finish() }
      )
    case .unverified:
      throw StorePurchaseError.unverifiedTransaction
    }
  }

  public nonisolated static func sortedPassBeforeCompletion(
    _ entitlements: [VerifiedStoreEntitlement]
  ) -> [VerifiedStoreEntitlement] {
    entitlements.sorted { lhs, rhs in
      let lhsIsCompletion = lhs.productId.hasSuffix(".complete")
      let rhsIsCompletion = rhs.productId.hasSuffix(".complete")
      if lhsIsCompletion != rhsIsCompletion {
        return !lhsIsCompletion
      }
      return lhs.productId < rhs.productId
    }
  }
}

#if DEBUG
  /// Deterministic in-memory StoreKit fake for SwiftUI previews and automated tests.
  public actor InMemoryPurchaseService: PurchaseServing {
    public enum Mode: Sendable {
      case succeed
      case pending
      case cancel
      case fail(String)
    }

    public private(set) var finishedProductIds: [String] = []
    public private(set) var syncCallCount: Int = 0
    public private(set) var lastAppAccountToken: UUID?

    private var mode: Mode = .succeed
    private var restoredProducts: [(productId: String, signedJWS: String)] = []
    private var unfinishedQueue: [(id: UUID, productId: String, signedJWS: String)] = []
    private var updateHandler: (@Sendable (VerifiedStoreEntitlement) async -> Void)?
    private var purchaseHook: (@Sendable () async -> Void)?
    private var restoreHook: (@Sendable () async -> Void)?

    public init() {}

    public func setMode(_ newMode: Mode) {
      mode = newMode
    }

    public func setPurchaseHook(_ hook: (@Sendable () async -> Void)?) {
      purchaseHook = hook
    }

    public func setRestoreHook(_ hook: (@Sendable () async -> Void)?) {
      restoreHook = hook
    }

    public func setRestoredProducts(_ products: [(productId: String, signedJWS: String)]) {
      restoredProducts = products
    }

    public func enqueueUnfinished(productId: String, signedJWS: String) {
      unfinishedQueue.append((UUID(), productId, signedJWS))
    }

    public func loadProducts(productIds: [String]) async -> [StoreProductInfo] {
      productIds.compactMap { pid in
        for season in PassCatalog.allSeasons {
          if season.passProductId == pid {
            return StoreProductInfo(
              id: pid, displayName: "\(season.title) Pass", displayPrice: season.passPriceDisplay)
          }
          if season.completionProductId == pid {
            return StoreProductInfo(
              id: pid, displayName: "\(season.title) Completion",
              displayPrice: season.completionPriceDisplay)
          }
        }
        return nil
      }
    }

    public func purchase(
      productId: String,
      appAccountToken: UUID?
    ) async throws -> StorePurchaseOutcome {
      lastAppAccountToken = appAccountToken
      if let purchaseHook {
        await purchaseHook()
      }
      switch mode {
      case .succeed:
        let jws =
          productId.hasSuffix(".complete")
          ? "stub-complete-jws:\(productId)" : "stub-pass-jws:\(productId)"
        return .verified(
          VerifiedStoreEntitlement(
            productId: productId,
            signedJWS: jws,
            finish: { [weak self] in
              await self?.recordFinished(productId, entryId: nil)
            }
          )
        )
      case .pending:
        return .pending
      case .cancel:
        return .userCancelled
      case .fail(let message):
        throw StorePurchaseError.storeFailed(message)
      }
    }

    public func restoreEntitlements() async throws -> [VerifiedStoreEntitlement] {
      syncCallCount += 1
      if let restoreHook {
        await restoreHook()
      }
      let raw = restoredProducts.map { item in
        VerifiedStoreEntitlement(
          productId: item.productId,
          signedJWS: item.signedJWS,
          finish: { [weak self] in
            await self?.recordFinished(item.productId, entryId: nil)
          }
        )
      }
      return StoreKitPurchaseService.sortedPassBeforeCompletion(raw)
    }

    public func unfinishedEntitlements() async -> [VerifiedStoreEntitlement] {
      let raw = unfinishedQueue.map { entry in
        VerifiedStoreEntitlement(
          productId: entry.productId,
          signedJWS: entry.signedJWS,
          finish: { [weak self] in
            await self?.recordFinished(entry.productId, entryId: entry.id)
          }
        )
      }
      return StoreKitPurchaseService.sortedPassBeforeCompletion(raw)
    }

    public func startTransactionUpdates(
      handler: @escaping @Sendable (VerifiedStoreEntitlement) async -> Void
    ) async {
      updateHandler = handler
    }

    public func stopTransactionUpdates() async {
      updateHandler = nil
    }

    public func emitTransactionUpdate(productId: String, signedJWS: String) async {
      let entryId = UUID()
      unfinishedQueue.append((entryId, productId, signedJWS))
      guard let updateHandler else { return }
      let ent = VerifiedStoreEntitlement(
        productId: productId,
        signedJWS: signedJWS,
        finish: { [weak self] in
          await self?.recordFinished(productId, entryId: entryId)
        }
      )
      await updateHandler(ent)
    }

    private func recordFinished(_ productId: String, entryId: UUID?) {
      finishedProductIds.append(productId)
      if let entryId {
        unfinishedQueue.removeAll { $0.id == entryId }
      }
    }
  }
#endif
