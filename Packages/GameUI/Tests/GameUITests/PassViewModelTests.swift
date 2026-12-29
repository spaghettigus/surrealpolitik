import Foundation
import GameClient
import GameCore
import GameUI
import Testing

@MainActor
@Suite("PassViewModel & Pass Library")
struct PassViewModelTests {
  @Test("PassViewModel syncs entitlements, computes levels, and switches non-expiring passes")
  func passLibraryAndEntitlementSync() async {
    let initial = ClientPassStatus(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: false,
      entitlements: [
        PassCatalog.season1Id: PassEntitlement(
          seasonId: PassCatalog.season1Id,
          ownsPass: true,
          ownsCompletion: false,
          earnedPoints: 2_600
        ),
        "2026-s2": PassEntitlement(
          seasonId: "2026-s2",
          ownsPass: true,
          ownsCompletion: false,
          earnedPoints: 4_500
        ),
      ]
    )
    let fetcher = InMemoryPassDataFetcher(status: initial)
    let vm = PassViewModel(fetcher: fetcher)
    var syncedEntitlements: [String: PassEntitlement] = [:]
    vm.onEntitlementsChanged = { syncedEntitlements = $0 }

    await vm.refresh()
    #expect(vm.effectiveLevel(for: PassCatalog.season1Id) == 4)
    #expect(vm.canOfferCompletion(for: PassCatalog.season1Id) == true)
    #expect(vm.librarySeasonIds.contains("2026-s2"))
    #expect(syncedEntitlements[PassCatalog.season1Id]?.ownsPass == true)

    // Switch active pass to owned non-expiring historical pass "2026-s2"
    await vm.setActivePass("2026-s2")
    #expect(vm.status.selectedActivePassId == "2026-s2")
    #expect(vm.isViewingActivePass("2026-s2"))
    #expect(vm.errorMessage == nil)

    // Trying to switch to an unowned unknown pass surfaces explicit error
    await vm.setActivePass("1999-s1")
    #expect(vm.errorMessage != nil)
    #expect(vm.status.selectedActivePassId == "2026-s2")
  }

  @Test(
    "Catalog-derived reward lists include Instant Package and Level 11 Midnight Grand Opera Capstone"
  )
  func catalogDerivedRewardsIncludeInstantAndCapstone() {
    let instant = PassViewModel.instantPackageRewards(for: PassCatalog.season1Id)
    #expect(instant.contains { $0.title == "Gilded Campaign Fez" })
    #expect(instant.contains { $0.title == "Dramatic Opera Swoon" })

    let capstone = PassViewModel.rewards(forLevel: 11, in: PassCatalog.season1Id)
    #expect(capstone.contains { $0.title == "Midnight Grand Opera" && $0.isCapstone })
    #expect(capstone.contains { $0.title == "Gilded Footlights" && $0.isCapstone })
  }

  @Test(
    "resetOnSignOut discards stale in-flight refresh, 401 invokes onUnauthorized, and unknown season returns nil definition"
  )
  func generationGuardUnauthorizedAndUnknownSeason() async {
    actor ControlledPassFetcher: PassDataFetching {
      var mode: String = "delay"
      var continuation: CheckedContinuation<ClientPassStatus, Never>?

      func setMode(_ newMode: String) { mode = newMode }
      func release(_ status: ClientPassStatus) {
        continuation?.resume(returning: status)
        continuation = nil
      }

      func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
        if mode == "unauthorized" {
          throw .server(statusCode: 401, code: .unauthorized, retryAfter: nil, message: "Expired")
        }
        return await withCheckedContinuation { cont in
          continuation = cont
        }
      }

      func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus(selectedActivePassId: seasonId)
      }

      func verifyPurchase(
        signedTransactionInfo: String
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus()
      }
    }

    let fetcher = ControlledPassFetcher()
    let vm = PassViewModel(fetcher: fetcher)

    // Start refresh, sign out mid-flight, then resolve the stale response -> must be ignored!
    let task = Task { await vm.refresh() }
    await Task.yield()
    vm.resetOnSignOut()
    await fetcher.release(
      ClientPassStatus(
        entitlements: [
          PassCatalog.season1Id: PassEntitlement(seasonId: PassCatalog.season1Id, ownsPass: true)
        ]
      )
    )
    await task.value
    #expect(vm.entitlement(for: PassCatalog.season1Id).ownsPass == false)

    // Unknown season ID does NOT fall back to Season 1 definition
    vm.selectViewedSeason("2028-s2")
    #expect(vm.activeSeasonDefinition == nil)

    // 401 triggers onUnauthorized cleanly
    await fetcher.setMode("unauthorized")
    var unauthorizedFired = false
    vm.onUnauthorized = { unauthorizedFired = true }
    await vm.refresh()
    #expect(unauthorizedFired)
  }

  @Test(
    "StoreKit purchase flow verifies on server BEFORE calling finish(), supports $9.99 Completion, Restore ordering, and Transaction.updates"
  )
  func storeKitVerifyBeforeFinishAndRestoreFlow() async {
    let initial = ClientPassStatus(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: true,
      entitlements: [:]
    )
    let fetcher = InMemoryPassDataFetcher(status: initial)
    let store = InMemoryPurchaseService()
    let vm = PassViewModel(fetcher: fetcher, purchaseService: store, initialStatus: initial)
    let accountToken = UUID()

    // 1. Purchase $2.99 Pass -> verifies with server, updates entitlement, finishes StoreKit tx, success style
    await vm.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: accountToken)
    #expect(vm.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(vm.entitlement(for: PassCatalog.season1Id).ownsCompletion == false)
    #expect(await store.lastAppAccountToken == accountToken)
    #expect(await store.finishedProductIds == [PassCatalog.season1.passProductId])
    #expect(vm.purchaseNotice != nil)
    #expect(vm.purchaseNoticeStyle == .success)

    // 2. Purchase $9.99 Completion -> succeeds now that Pass is owned
    await vm.purchaseCompletion(seasonId: PassCatalog.season1Id, appAccountToken: accountToken)
    #expect(vm.entitlement(for: PassCatalog.season1Id).ownsCompletion == true)
    #expect(vm.effectiveLevel(for: PassCatalog.season1Id) == 11)
    #expect(
      await store.finishedProductIds
        == [PassCatalog.season1.passProductId, PassCatalog.season1.completionProductId]
    )

    // 3. Server verification failure (403 purchasesDisabled) MUST NOT call transaction.finish()
    let disabledFetcher = InMemoryPassDataFetcher(
      status: ClientPassStatus(purchasesEnabled: false)
    )
    let failStore = InMemoryPurchaseService()
    let failVM = PassViewModel(fetcher: disabledFetcher, purchaseService: failStore)
    failVM.applyStatus(ClientPassStatus(purchasesEnabled: true))
    await failVM.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: accountToken)
    #expect(failVM.errorMessage != nil)
    #expect(await failStore.finishedProductIds.isEmpty)

    // N2: Missing appAccountToken refuses to purchase and leaves StoreKit untouched
    let noTokenStore = InMemoryPurchaseService()
    let noTokenVM = PassViewModel(
      fetcher: InMemoryPassDataFetcher(status: initial),
      purchaseService: noTokenStore,
      initialStatus: initial
    )
    await noTokenVM.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: nil)
    #expect(noTokenVM.errorMessage != nil)
    #expect(await noTokenStore.finishedProductIds.isEmpty)

    // 4. Restore Purchases calls AppStore.sync() and sorts $2.99 Pass BEFORE $9.99 Completion!
    let restoreFetcher = InMemoryPassDataFetcher(
      status: ClientPassStatus(purchasesEnabled: true)
    )
    let restoreStore = InMemoryPurchaseService()
    await restoreStore.setRestoredProducts([
      (PassCatalog.season1.completionProductId, "stub-complete-jws"),
      (PassCatalog.season1.passProductId, "stub-pass-jws"),
    ])
    let restoreVM = PassViewModel(
      fetcher: restoreFetcher,
      purchaseService: restoreStore,
      initialStatus: ClientPassStatus(purchasesEnabled: true)
    )
    await restoreVM.restorePurchases()
    #expect(await restoreStore.syncCallCount == 1)
    #expect(restoreVM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(restoreVM.entitlement(for: PassCatalog.season1Id).ownsCompletion == true)
    #expect(restoreVM.purchaseNoticeStyle == .success)
    #expect(
      await restoreStore.finishedProductIds
        == [PassCatalog.season1.passProductId, PassCatalog.season1.completionProductId]
    )

    // 5. Empty restore & pending purchase use neutral `.info` banner style (m8)
    let emptyStore = InMemoryPurchaseService()
    let emptyVM = PassViewModel(
      fetcher: InMemoryPassDataFetcher(status: initial),
      purchaseService: emptyStore,
      initialStatus: initial
    )
    await emptyVM.restorePurchases()
    #expect(emptyVM.purchaseNotice != nil)
    #expect(emptyVM.purchaseNoticeStyle == .info)

    await emptyStore.setMode(.pending)
    await emptyVM.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: accountToken)
    #expect(emptyVM.purchaseNotice != nil)
    #expect(emptyVM.purchaseNoticeStyle == .info)
  }

  @Test(
    "Checkpoint C regressions: foreground refresh during purchase/restore, account switch during update, signed-out update drained on sign-in, N1 stale refresh vs grant, and partly failed restore"
  )
  func checkpointCClientRegressions() async {
    let initial = ClientPassStatus(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: true,
      entitlements: [:]
    )
    let accountToken = UUID()

    // C1: Foreground `refresh()` firing while Apple's payment sheet is open MUST NOT drop the receipt or lock `isPurchasing`!
    let c1Fetcher = InMemoryPassDataFetcher(status: initial)
    let c1Store = InMemoryPurchaseService()
    let c1VM = PassViewModel(fetcher: c1Fetcher, purchaseService: c1Store, initialStatus: initial)
    await c1Store.setPurchaseHook { @MainActor in
      await c1VM.refresh()
    }
    await c1VM.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: accountToken)
    #expect(c1VM.isPurchasing == false)
    #expect(c1VM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(await c1Store.finishedProductIds == [PassCatalog.season1.passProductId])
    #expect(c1VM.purchaseNoticeStyle == .success)

    // C1 (Restore): Foreground `refresh()` during AppStore.sync() MUST NOT drop restore or lock `isRestoring`!
    let c1RestoreFetcher = InMemoryPassDataFetcher(status: initial)
    let c1RestoreStore = InMemoryPurchaseService()
    await c1RestoreStore.setRestoredProducts([(PassCatalog.season1.passProductId, "stub-pass-jws")])
    let c1RestoreVM = PassViewModel(
      fetcher: c1RestoreFetcher, purchaseService: c1RestoreStore, initialStatus: initial)
    await c1RestoreStore.setRestoreHook { @MainActor in
      await c1RestoreVM.refresh()
    }
    await c1RestoreVM.restorePurchases()
    #expect(c1RestoreVM.isRestoring == false)
    #expect(c1RestoreVM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(await c1RestoreStore.finishedProductIds == [PassCatalog.season1.passProductId])

    // M4a (deterministic barrier): Account switch (`resetOnSignOut`) mid-Transaction.updates
    // genuinely enters `verifyPurchase`, then discards the stale response and NEVER calls finish()!
    actor DeterministicGateFetcher: PassDataFetching {
      private var verifyEntered = false
      private var verifyWaiter: CheckedContinuation<Void, Never>?
      private var verifyResume: CheckedContinuation<ClientPassStatus, Never>?
      private var fetchEntered = false
      private var fetchWaiter: CheckedContinuation<Void, Never>?
      private var fetchResume: CheckedContinuation<ClientPassStatus, Never>?

      func waitUntilVerifyStarted() async {
        if verifyEntered { return }
        await withCheckedContinuation { verifyWaiter = $0 }
      }

      func releaseVerify(_ status: ClientPassStatus) {
        verifyResume?.resume(returning: status)
        verifyResume = nil
      }

      func waitUntilFetchStarted() async {
        if fetchEntered { return }
        await withCheckedContinuation { fetchWaiter = $0 }
      }

      func releaseFetch(_ status: ClientPassStatus) {
        fetchResume?.resume(returning: status)
        fetchResume = nil
      }

      func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
        fetchEntered = true
        fetchWaiter?.resume()
        fetchWaiter = nil
        return await withCheckedContinuation { fetchResume = $0 }
      }

      func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus()
      }

      func verifyPurchase(
        signedTransactionInfo: String
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        verifyEntered = true
        verifyWaiter?.resume()
        verifyWaiter = nil
        return await withCheckedContinuation { verifyResume = $0 }
      }
    }

    let switchFetcher = DeterministicGateFetcher()
    let switchStore = InMemoryPurchaseService()
    let switchVM = PassViewModel(
      fetcher: switchFetcher, purchaseService: switchStore, initialStatus: initial)
    await switchVM.startStoreUpdateListener()
    let updateTask = Task {
      await switchStore.emitTransactionUpdate(
        productId: PassCatalog.season1.passProductId, signedJWS: "stub-pass-jws")
    }
    await switchFetcher.waitUntilVerifyStarted()
    // Verified deterministically inside `verifyPurchase` — now switch accounts!
    switchVM.resetOnSignOut()
    await switchFetcher.releaseVerify(
      ClientPassStatus(
        purchasesEnabled: true,
        entitlements: [
          PassCatalog.season1Id: PassEntitlement(seasonId: PassCatalog.season1Id, ownsPass: true)
        ]
      )
    )
    await updateTask.value
    #expect(switchVM.entitlement(for: PassCatalog.season1Id).ownsPass == false)
    #expect(await switchStore.finishedProductIds.isEmpty)

    // N1: An older in-flight refresh() started before a background Transaction.updates grant
    //     MUST NOT overwrite the newly granted Pass when the stale refresh returns later!
    let n1Fetcher = DeterministicGateFetcher()
    let n1Store = InMemoryPurchaseService()
    let n1VM = PassViewModel(fetcher: n1Fetcher, purchaseService: n1Store, initialStatus: initial)
    await n1VM.startStoreUpdateListener()
    let staleRefreshTask = Task { await n1VM.refresh() }
    await n1Fetcher.waitUntilFetchStarted()
    let grantUpdateTask = Task {
      await n1Store.emitTransactionUpdate(
        productId: PassCatalog.season1.passProductId, signedJWS: "stub-pass-jws")
    }
    await n1Fetcher.waitUntilVerifyStarted()
    await n1Fetcher.releaseVerify(
      ClientPassStatus(
        purchasesEnabled: true,
        entitlements: [
          PassCatalog.season1Id: PassEntitlement(seasonId: PassCatalog.season1Id, ownsPass: true)
        ]
      )
    )
    await grantUpdateTask.value
    #expect(n1VM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    // Now the older pre-grant refresh finishes -> MUST be discarded!
    await n1Fetcher.releaseFetch(initial)
    await staleRefreshTask.value
    #expect(n1VM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(n1VM.isLoading == false)

    // M4b: Transaction update arriving while signed out / purchasesEnabled == false stays unfinished,
    //      then drains cleanly when user signs in and refresh() succeeds!
    let drainFetcher = InMemoryPassDataFetcher(status: initial)
    let drainStore = InMemoryPurchaseService()
    let drainVM = PassViewModel(
      fetcher: drainFetcher,
      purchaseService: drainStore,
      initialStatus: ClientPassStatus(purchasesEnabled: false)
    )
    await drainVM.startStoreUpdateListener()
    await drainStore.emitTransactionUpdate(
      productId: PassCatalog.season1.passProductId, signedJWS: "stub-pass-jws")
    // Not processed yet because signed out / purchasesEnabled was false!
    #expect(drainVM.entitlement(for: PassCatalog.season1Id).ownsPass == false)
    #expect(await drainStore.finishedProductIds.isEmpty)
    // User signs in -> refresh() gets purchasesEnabled: true and drains Transaction.unfinished!
    await drainVM.refresh()
    #expect(drainVM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(await drainStore.finishedProductIds == [PassCatalog.season1.passProductId])

    // M6: Partly failed Restore continues past `other-account` and `revoked` items, finishes permanent rejections,
    //     and still restores the valid Pass!
    let partialFetcher = InMemoryPassDataFetcher(status: initial)
    let partialStore = InMemoryPurchaseService()
    await partialStore.setRestoredProducts([
      ("com.surrealdente.surrealpolitik.pass.2026s1", "other-account-jws"),
      ("com.surrealdente.surrealpolitik.pass.2026s2", "revoked-jws"),
      (PassCatalog.season1.passProductId, "stub-pass-jws"),
    ])
    let partialVM = PassViewModel(
      fetcher: partialFetcher, purchaseService: partialStore, initialStatus: initial)
    await partialVM.restorePurchases()
    #expect(partialVM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(partialVM.purchaseNotice == "1 App Store purchase restored.")
    #expect(partialVM.purchaseNoticeStyle == .success)
    #expect(partialVM.errorMessage != nil)
    // All 3 finished (valid restored + permanent other-account + permanent revoked)!
    #expect(await partialStore.finishedProductIds.count == 3)
  }
}
