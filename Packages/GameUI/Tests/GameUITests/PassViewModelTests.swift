import Foundation
import GameClient
import GameCore
import GameUI
import SwiftUI
import Testing
import UIKit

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
    #expect(vm.effectiveLevel(for: PassCatalog.season1Id) == 6)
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
    "Catalog-derived Dual-Track 20-stage reward lists include Instant Package, Free & Paid tracks, and Stage 20 Capstone"
  )
  func catalogDerivedRewardsIncludeInstantAndCapstone() {
    let instant = PassViewModel.instantPackageRewards(for: PassCatalog.season1Id)
    #expect(instant.contains { $0.title == "Gilded Campaign Fez" })
    #expect(instant.contains { $0.title == "Dramatic Opera Swoon" })

    let stg1Free = PassViewModel.rewards(forLevel: 1, track: .free, in: PassCatalog.season1Id)
    let stg1Paid = PassViewModel.rewards(forLevel: 1, track: .paid, in: PassCatalog.season1Id)
    #expect(stg1Free.contains { $0.title == "Press Pass Fedora" })
    #expect(stg1Paid.contains { $0.title == "Powdered Barrister Wig" })

    let stg4Paid = PassViewModel.rewards(forLevel: 4, track: .paid, in: PassCatalog.season1Id)
    #expect(
      stg4Paid.contains { $0.title == "Expanding Pleated Curtain" && $0.category == "Debate Sign" })

    let stg5Paid = PassViewModel.rewards(forLevel: 5, track: .paid, in: PassCatalog.season1Id)
    #expect(stg5Paid.contains { $0.title == "Parlor Emerald Speakeasy" })
    #expect(stg5Paid.contains { $0.title == "Speakeasy Brass Podium" })
    #expect(stg5Paid.contains { $0.title == "Emerald Gaslight" })

    let stg10Free = PassViewModel.rewards(forLevel: 10, track: .free, in: PassCatalog.season1Id)
    let stg10Paid = PassViewModel.rewards(forLevel: 10, track: .paid, in: PassCatalog.season1Id)
    #expect(stg10Free.contains { $0.title == "Speakeasy Shimmy" })
    #expect(
      stg10Paid.contains { $0.title == "Broadsheet Marquee Ribbon" && $0.category == "Debate Sign" }
    )

    let stg14Free = PassViewModel.rewards(forLevel: 14, track: .free, in: PassCatalog.season1Id)
    #expect(stg14Free.contains { $0.title == "Opera Cape Flourish" && $0.category == "Dance" })

    let stg15Free = PassViewModel.rewards(forLevel: 15, track: .free, in: PassCatalog.season1Id)
    #expect(stg15Free.contains { $0.title == "Speakeasy Skeleton Key" })

    let stg18Paid = PassViewModel.rewards(forLevel: 18, track: .paid, in: PassCatalog.season1Id)
    #expect(
      stg18Paid.contains { $0.title == "Vaudeville Cane Bow" && $0.category == "Celebration" })

    let stg19Free = PassViewModel.rewards(forLevel: 19, track: .free, in: PassCatalog.season1Id)
    let stg19Paid = PassViewModel.rewards(forLevel: 19, track: .paid, in: PassCatalog.season1Id)
    #expect(stg19Free.contains { $0.title == "Inaugural Salute" && $0.category == "Celebration" })
    #expect(stg19Paid.contains { $0.title == "Velvet Opera Crown" })

    let capstoneFree = PassViewModel.rewards(forLevel: 20, track: .free, in: PassCatalog.season1Id)
    let capstonePaid = PassViewModel.rewards(forLevel: 20, track: .paid, in: PassCatalog.season1Id)
    #expect(capstoneFree.contains { $0.title == "Filibuster Laurel Crown" && $0.isCapstone })
    #expect(capstonePaid.contains { $0.title == "Presidential Gold Sash" && $0.isCapstone })
    #expect(capstonePaid.contains { $0.title == "Midnight Grand Opera" && $0.isCapstone })
    #expect(capstonePaid.contains { $0.title == "Gilded Footlights" && $0.isCapstone })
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

      func claimPassRewards(
        seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus()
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
    #expect(vm.effectiveLevel(for: PassCatalog.season1Id) == 20)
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

      func claimPassRewards(
        seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
      ) async throws(ClientHTTPError) -> ClientPassStatus {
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

  @Test(
    "5-slot StageLook resolves independent UI Chrome & Pinwheel themes, one-tap Full Sets, active-player stage, and Candidate Stage Showcases"
  )
  func fiveSlotStageThemesPresetsAndLeaderboardShowcases() {
    // 1. SurrealpolitikTheme resolves all 3 UI chromes + 3 independent Pinwheel finishes cleanly
    let broadsheetTheme = SurrealpolitikTheme.resolve(for: .standardBroadsheet)
    #expect(!broadsheetTheme.isDarkChrome)
    #expect(broadsheetTheme.pinwheel.id == StageCatalog.classicVellumPinwheelId)

    let mixedStage = StageLook(
      themeId: StageCatalog.standardBroadsheetId,
      podiumId: StageCatalog.grandOperaPodiumId,
      lightingId: StageCatalog.gildedFootlightsId,
      chromeId: StageCatalog.parchmentGildedChromeId,
      pinwheelId: StageCatalog.gildedOperaPinwheelId
    )
    let mixedTheme = SurrealpolitikTheme.resolve(for: mixedStage)
    #expect(!mixedTheme.isDarkChrome)
    #expect(mixedTheme.palette == .parchmentGildedTheater)
    #expect(mixedTheme.pinwheel == .gildedOpera)

    let operaTheme = SurrealpolitikTheme.resolve(for: .midnightGrandOpera)
    #expect(operaTheme.isDarkChrome)
    #expect(operaTheme.palette == .velvetPlaybillTheater)
    #expect(operaTheme.pinwheel == .gildedOpera)

    // 2. MatchFlowModel: Full Set preset auditions unowned slots in Wardrobe without losing owned gear
    let flow = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    flow.openCustomizer()
    if let operaPreset = StageCatalog.allPresets.first(where: {
      $0.id == StageCatalog.midnightGrandOperaId
    }) {
      flow.applyStagePreset(operaPreset)
    }
    #expect(flow.activeWardrobeStageLook == .midnightGrandOpera)
    #expect(flow.playerStageLook == .standardBroadsheet)
    #expect(flow.previewedLockedStageCount == 6)
    #expect(flow.currentStageLook == .midnightGrandOpera)

    // Previewing Parlor Emerald Speakeasy (Lv 8 preset with custom AAA curtain tint + pleated curtain sign)
    if let speakeasyPreset = StageCatalog.allPresets.first(where: {
      $0.id == StageCatalog.parlorEmeraldId
    }) {
      flow.applyStagePreset(speakeasyPreset)
    }
    #expect(flow.activeWardrobeStageLook == .parlorEmeraldSpeakeasy)
    #expect(flow.activeWardrobeStageLook.curtainColor == 0x104A38)
    #expect(flow.activeWardrobeStageLook.signStyleId == StageCatalog.expandingCurtainSignId)
    #expect(flow.playerStageLook == .standardBroadsheet)
    #expect(flow.previewedLockedStageCount == 6)

    flow.revertLockedWardrobePreview()
    #expect(flow.activeWardrobeStageLook == .standardBroadsheet)
    #expect(flow.previewedLockedStageCount == 0)

    // Stage 15 claimed player owns Opera Podium, Gilded Parchment, and Brass Filigree,
    // but NOT the Stage 20 Opera slots: previewing the locked Opera Full Set must NOT overwrite
    // playerStageLook with partial owned slots, so Revert restores Standard Broadsheet intact.
    flow.updatePassEntitlements([
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 12_600,
        claimedFreeLevels: Set(1...15), claimedPaidLevels: Set(1...15)
      )
    ])
    if let operaPreset = StageCatalog.allPresets.first(where: {
      $0.id == StageCatalog.midnightGrandOperaId
    }) {
      flow.applyStagePreset(operaPreset)
    }
    #expect(flow.activeWardrobeStageLook == .midnightGrandOpera)
    #expect(flow.playerStageLook == .standardBroadsheet)
    flow.revertLockedWardrobePreview()
    #expect(flow.activeWardrobeStageLook == .standardBroadsheet)
    #expect(flow.playerStageLook == .standardBroadsheet)

    // Unlock Season 1 Stage 20 (claimed) -> Full Set persists all 5 slots cleanly
    flow.updatePassEntitlements([
      PassCatalog.season1Id: PassEntitlement(
        seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 20_000,
        claimedFreeLevels: Set(1...20), claimedPaidLevels: Set(1...20)
      )
    ])
    if let operaPreset = StageCatalog.allPresets.first(where: {
      $0.id == StageCatalog.midnightGrandOperaId
    }) {
      flow.applyStagePreset(operaPreset)
    }
    #expect(flow.playerStageLook == .midnightGrandOpera)
    #expect(flow.previewedLockedStageCount == 0)

    // 3. LeagueViewModel: Inspecting ranked Standings & Hall of Fame opens their stage showcase,
    //    while deleted Former Candidates cannot be inspected
    let leagueVM = LeagueViewModel(fetcher: InMemoryLeagueDataFetcher())
    let rankedEntry = ClientSeasonStandingEntry(
      rank: 1,
      username: "MadameVelvet",
      currentSeasonElo: 1_492,
      lifetimeBestElo: 1_518,
      matchesPlayed: 38,
      look: .octopusDiva,
      stageLook: .midnightGrandOpera
    )
    leagueVM.inspectStanding(rankedEntry, seasonId: "2026-Q4")
    #expect(leagueVM.inspectedShowcase?.displayName == "MadameVelvet")
    #expect(leagueVM.inspectedShowcase?.stageLook == .midnightGrandOpera)
    #expect(leagueVM.inspectedShowcase?.look == .octopusDiva)

    leagueVM.dismissShowcase()
    #expect(leagueVM.inspectedShowcase == nil)

    let formerEntry = ClientHallOfFameEntry(
      rank: 2,
      displayName: "Former Candidate",
      isFormerCandidate: true,
      finalElo: nil,
      look: nil,
      stageLook: nil,
      badge: nil
    )
    leagueVM.inspectHallEntry(formerEntry, seasonId: "2026-Q3")
    #expect(leagueVM.inspectedShowcase == nil)
  }

  @Test(
    "All 3 UI Chrome palettes, all 3 Pinwheel finishes, and TintGamut custom curtains meet strict WCAG AAA (>= 7.0:1) contrast"
  )
  func chromeAndPinwheelThemesMeetWCAGContrast() {
    func relativeLuminance(_ color: SwiftUI.Color) -> Double {
      var r: CGFloat = 0
      var g: CGFloat = 0
      var b: CGFloat = 0
      var a: CGFloat = 0
      UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
      func linear(_ c: CGFloat) -> Double {
        let v = Double(max(0, min(1, c)))
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrastRatio(_ fg: SwiftUI.Color, on bg: SwiftUI.Color) -> Double {
      let l1 = relativeLuminance(fg)
      let l2 = relativeLuminance(bg)
      return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    let aaaNormal = 7.0

    let palettes: [(String, SurrealpolitikTheme.Palette)] = [
      ("fineCotton", .lightSurrealTheater),
      ("parchmentGilded", .parchmentGildedTheater),
      ("velvetPlaybill", .velvetPlaybillTheater),
    ]
    for (name, p) in palettes {
      #expect(
        contrastRatio(p.inkPrimary, on: p.vellumSheet) >= aaaNormal,
        "\(name) inkPrimary on vellumSheet")
      #expect(
        contrastRatio(p.inkPrimary, on: p.vellumElevated) >= aaaNormal,
        "\(name) inkPrimary on vellumElevated")
      #expect(
        contrastRatio(p.inkPrimary, on: p.youGoldSurface) >= aaaNormal,
        "\(name) inkPrimary on youGoldSurface")
      #expect(
        contrastRatio(p.inkPrimary, on: p.oppCobaltSurface) >= aaaNormal,
        "\(name) inkPrimary on oppCobaltSurface")
      #expect(
        contrastRatio(p.inkSecondary, on: p.vellumSheet) >= aaaNormal,
        "\(name) inkSecondary on vellumSheet")
      #expect(
        contrastRatio(p.inkSecondary, on: p.vellumElevated) >= aaaNormal,
        "\(name) inkSecondary on vellumElevated")
      #expect(
        contrastRatio(p.inkMuted, on: p.vellumSheet) >= aaaNormal,
        "\(name) inkMuted on vellumSheet")
      #expect(
        contrastRatio(p.inkMuted, on: p.vellumElevated) >= aaaNormal,
        "\(name) inkMuted on vellumElevated")
      #expect(
        contrastRatio(p.inkMuted, on: p.youGoldSurface) >= aaaNormal,
        "\(name) inkMuted on youGoldSurface")
      #expect(
        contrastRatio(p.inkOnDark, on: p.hudEspresso) >= aaaNormal,
        "\(name) inkOnDark on hudEspresso CTA")
      #expect(
        contrastRatio(p.youGold, on: p.vellumSheet) >= aaaNormal,
        "\(name) youGold on vellumSheet")
      #expect(
        contrastRatio(p.youGold, on: p.vellumElevated) >= aaaNormal,
        "\(name) youGold on vellumElevated")
      #expect(
        contrastRatio(p.youGoldDeep, on: p.youGoldSurface) >= aaaNormal,
        "\(name) youGoldDeep on youGoldSurface")
      #expect(
        contrastRatio(p.oppCobalt, on: p.vellumElevated) >= aaaNormal,
        "\(name) oppCobalt on vellumElevated")
      #expect(
        contrastRatio(p.oppCobaltDeep, on: p.oppCobaltSurface) >= aaaNormal,
        "\(name) oppCobaltDeep on oppCobaltSurface")
      #expect(
        contrastRatio(p.winEmerald, on: p.vellumSheet) >= aaaNormal,
        "\(name) winEmerald on vellumSheet")
      #expect(
        contrastRatio(p.winEmerald, on: p.vellumElevated) >= aaaNormal,
        "\(name) winEmerald on vellumElevated")
      #expect(
        contrastRatio(p.loseCrimson, on: p.vellumSheet) >= aaaNormal,
        "\(name) loseCrimson on vellumSheet")
      #expect(
        contrastRatio(p.loseCrimson, on: p.vellumElevated) >= aaaNormal,
        "\(name) loseCrimson on vellumElevated")
      #expect(
        contrastRatio(p.urgentCrimson, on: p.vellumSheet) >= aaaNormal,
        "\(name) urgentCrimson on vellumSheet")
      #expect(
        contrastRatio(p.urgentCrimson, on: p.vellumElevated) >= aaaNormal,
        "\(name) urgentCrimson on vellumElevated")
      #expect(
        contrastRatio(p.medalGold, on: p.medalGoldSurface) >= aaaNormal,
        "\(name) medalGold on medalGoldSurface")
      #expect(
        contrastRatio(p.medalSilver, on: p.medalSilverSurface) >= aaaNormal,
        "\(name) medalSilver on medalSilverSurface")
      #expect(
        contrastRatio(p.medalBronze, on: p.medalBronzeSurface) >= aaaNormal,
        "\(name) medalBronze on medalBronzeSurface")
      #expect(
        contrastRatio(p.medalSlate, on: p.medalSlateSurface) >= aaaNormal,
        "\(name) medalSlate on medalSlateSurface")
      // Interactive control elevation tokens: quiet recessed inactive -> bright lifted selected
      #expect(
        contrastRatio(p.inkPrimary, on: p.controlSelectedFill) >= aaaNormal,
        "\(name) inkPrimary on controlSelectedFill")
      #expect(
        contrastRatio(p.inkSecondary, on: p.controlInactiveFill) >= aaaNormal,
        "\(name) inkSecondary on controlInactiveFill")
      #expect(
        contrastRatio(p.controlSelectedTabInk, on: p.controlSelectedTabFill) >= aaaNormal,
        "\(name) controlSelectedTabInk on controlSelectedTabFill")
      #expect(
        contrastRatio(p.winEmerald, on: p.controlInactiveFill) >= aaaNormal,
        "\(name) winEmerald on controlInactiveFill")
      #expect(
        contrastRatio(p.youGoldDeep, on: p.controlSelectedFill) >= aaaNormal,
        "\(name) youGoldDeep on controlSelectedFill")
      // Selected surfaces must always have strictly HIGHER luminance than recessed inactive surfaces!
      #expect(
        relativeLuminance(p.controlSelectedFill) > relativeLuminance(p.controlInactiveFill),
        "\(name) controlSelectedFill must pop brighter than recessed controlInactiveFill")
      #expect(
        relativeLuminance(p.controlSelectedTabFill) > relativeLuminance(p.controlInactiveFill),
        "\(name) controlSelectedTabFill must pop brighter than recessed controlInactiveFill")
    }

    let pinwheels: [(String, SurrealpolitikTheme.PinwheelStyle)] = [
      ("classicVellum", .classicVellum),
      ("brassFiligree", .brassFiligree),
      ("gildedOpera", .gildedOpera),
    ]
    for (name, pw) in pinwheels {
      #expect(
        contrastRatio(pw.activeTitleInk, on: pw.activeWedgeFill) >= aaaNormal,
        "\(name) activeTitleInk on activeWedgeFill")
      #expect(
        contrastRatio(pw.activeTitleInk, on: pw.baseWedgeFill) >= aaaNormal,
        "\(name) activeTitleInk on baseWedgeFill")
      #expect(
        contrastRatio(pw.activeTitleInk, on: pw.focusedWedgeFill) >= aaaNormal,
        "\(name) activeTitleInk on focusedWedgeFill")
      #expect(
        contrastRatio(pw.lockedTitleInk, on: pw.lockedWedgeFill) >= aaaNormal,
        "\(name) lockedTitleInk on lockedWedgeFill")
      #expect(
        contrastRatio(pw.metaInk, on: pw.activeWedgeFill) >= aaaNormal,
        "\(name) metaInk on activeWedgeFill")
      #expect(
        contrastRatio(pw.metaInk, on: pw.focusedWedgeFill) >= aaaNormal,
        "\(name) metaInk on focusedWedgeFill")
      #expect(
        contrastRatio(pw.baseMetaInk, on: pw.baseWedgeFill) >= aaaNormal,
        "\(name) baseMetaInk on baseWedgeFill")
      #expect(
        contrastRatio(pw.castPillInk, on: pw.castPillBackground) >= aaaNormal,
        "\(name) castPillInk on castPillBackground")
      #expect(
        contrastRatio(pw.winInk, on: pw.activeWedgeFill) >= aaaNormal,
        "\(name) winInk on activeWedgeFill")
      #expect(
        contrastRatio(pw.winInk, on: pw.focusedWedgeFill) >= aaaNormal,
        "\(name) winInk on focusedWedgeFill")
      #expect(
        contrastRatio(pw.loseInk, on: pw.activeWedgeFill) >= aaaNormal,
        "\(name) loseInk on activeWedgeFill")
      #expect(
        contrastRatio(pw.loseInk, on: pw.focusedWedgeFill) >= aaaNormal,
        "\(name) loseInk on focusedWedgeFill")
      #expect(
        contrastRatio(pw.hubIconInk, on: pw.hubOuterFill) >= aaaNormal,
        "\(name) hubIconInk on hubOuterFill")
      #expect(
        contrastRatio(pw.hubHoldInk, on: pw.hubOuterFill) >= aaaNormal,
        "\(name) hubHoldInk on hubOuterFill")
      #expect(
        contrastRatio(pw.jewelInk, on: pw.jewelYouFill) >= aaaNormal,
        "\(name) jewelInk on jewelYouFill")
      #expect(
        contrastRatio(pw.jewelInk, on: pw.jewelOppFill) >= aaaNormal,
        "\(name) jewelInk on jewelOppFill")
    }

    // Verify every curated curtain swatch AND HSL mixer sweep meets strict WCAG AAA (>= 7.0:1)
    let palette = SurrealpolitikTheme.Palette.lightSurrealTheater
    for swatch in CandidateColorSwatch.curatedCurtainSwatches {
      let bg = palette.color(forRGB: swatch.rgb)
      let fg = palette.curtainContrastingInk(forRGB: swatch.rgb)
      #expect(
        contrastRatio(fg, on: bg) >= aaaNormal,
        "Curated curtain swatch \(swatch.id) must meet WCAG AAA (>= 7.0:1)")
    }
    for hue in stride(from: 0, to: 360, by: 30) {
      for lightness in [12, 24, 42, 55, 72, 84] {
        for sat in [20, 75] {
          let clamped = TintGamut.clampedCurtainRGB(
            hueDegrees: hue, saturationPercent: sat, lightnessPercent: lightness)
          let bg = palette.color(forRGB: clamped)
          let fg = palette.curtainContrastingInk(forRGB: clamped)
          #expect(
            contrastRatio(fg, on: bg) >= aaaNormal,
            "Clamped curtain HSL(\(hue),\(sat),\(lightness)) -> \(TintGamut.hexString(for: clamped)) must meet WCAG AAA"
          )
        }
      }
    }

    // M6 regression: verify polarity-matched pleated banner overlays strictly maintain >= 7.0:1 AAA
    // even at the darkest light-drape boundary (#A2A2A2 + white 18% pleat) and lightest dark-velvet boundary (#4A4A4A + black 10% pleat)
    let boundaryLight = TintGamut.clampCurtainRGB(0xA2A2A2)
    let cL = TintGamut.channels(boundaryLight)
    let lightPleatBg = SwiftUI.Color(
      red: (Double(cL.r) / 255.0) * 0.82 + 0.18,
      green: (Double(cL.g) / 255.0) * 0.82 + 0.18,
      blue: (Double(cL.b) / 255.0) * 0.82 + 0.18
    )
    #expect(
      contrastRatio(palette.curtainContrastingInk(forRGB: boundaryLight), on: lightPleatBg)
        >= aaaNormal,
      "Light pleated drape boundary must preserve WCAG AAA contrast"
    )

    let boundaryDark = TintGamut.clampCurtainRGB(0x4A4A4A)
    let cD = TintGamut.channels(boundaryDark)
    let darkPleatBg = SwiftUI.Color(
      red: (Double(cD.r) / 255.0) * 0.90,
      green: (Double(cD.g) / 255.0) * 0.90,
      blue: (Double(cD.b) / 255.0) * 0.90
    )
    #expect(
      contrastRatio(palette.curtainContrastingInk(forRGB: boundaryDark), on: darkPleatBg)
        >= aaaNormal,
      "Dark pleated velvet boundary must preserve WCAG AAA contrast"
    )
  }

  @Test(
    "C1 & M2 regression: StageWardrobePersistenceGuard blocks unowned signStyle persistence after partial preset revert and bimodal bands stay distinct"
  )
  func curtainPersistenceGuardBlocksUnownedSignStyleAndBandsStayDistinct() {
    let flow = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    flow.openCustomizer()

    // Reproduce exact C1 sequence on a free account:
    // 1. Tap Speakeasy preset (starts locked preview including expanding_curtain Lv 4)
    if let speakeasy = StageCatalog.allPresets.first(where: {
      $0.id == StageCatalog.parlorEmeraldId
    }) {
      flow.applyStagePreset(speakeasy)
    }
    // 2. Tap free options in all 5 StagePartSlots -> preview stays non-nil only because signStyleId is locked!
    flow.selectStagePart(StageCatalog.standardBroadsheetId, for: .theme)
    flow.selectStagePart(StageCatalog.broadsheetLecternId, for: .podium)
    flow.selectStagePart(StageCatalog.parlorDaylightId, for: .lighting)
    flow.selectStagePart(StageCatalog.fineCottonChromeId, for: .chrome)
    flow.selectStagePart(StageCatalog.classicVellumPinwheelId, for: .pinwheel)
    #expect(flow.activeWardrobeStageLook.signStyleId == StageCatalog.expandingCurtainSignId)

    // 3. Apply a custom curtain swatch via StageWardrobePersistenceGuard ->
    //    must strip unowned expanding_curtain into previewLockedSignStyleId and NEVER save it to playerStageLook!
    let resolution = StageWardrobePersistenceGuard.stageLookForCurtainChange(
      activeStage: flow.activeWardrobeStageLook,
      savedStage: flow.playerStageLook,
      newCurtainRGB: 0x6A1624,
      entitlements: flow.passEntitlements
    )
    #expect(resolution.previewLockedSignStyleId == StageCatalog.expandingCurtainSignId)
    #expect(resolution.stageLookForPreset.signStyleId == StageCatalog.hangingSignId)
    #expect(resolution.stageLookForPreset.curtainColor == 0x6A1624)

    // Stage Curtain Ink requires 10 debates mastery on Standard Broadsheet to persist (auditions live before 10).
    flow.applyStagePreset(
      StagePreset(
        id: "curtain_color",
        displayName: "Custom Curtain Ink",
        shortLabel: "Curtain",
        look: resolution.stageLookForPreset,
        unlock: .baseFree
      )
    )
    #expect(flow.playerStageLook.curtainColor == nil)
    #expect(flow.activeWardrobeStageLook.curtainColor == 0x6A1624)

    flow.updateItemMastery(["stage:standard_broadsheet": 10])
    flow.applyStagePreset(
      StagePreset(
        id: "curtain_color",
        displayName: "Custom Curtain Ink",
        shortLabel: "Curtain",
        look: resolution.stageLookForPreset,
        unlock: .baseFree
      )
    )
    #expect(flow.playerStageLook.signStyleId == StageCatalog.hangingSignId)
    #expect(flow.playerStageLook.curtainColor == 0x6A1624)
    #expect(flow.playerStageLook.unownedStageReasons(entitlements: [:]).isEmpty)

    // M2 verification: Dark Velvet (12...28) stays strictly in dark band; Light Drape (64...84) stays strictly in light band
    for lightness in [12, 18, 24, 28] {
      let darkRGB = TintGamut.clampedCurtainRGB(
        hueDegrees: 160, saturationPercent: 64, lightnessPercent: lightness)
      #expect(TintGamut.curtainUsesLightInk(for: darkRGB))
    }
    for lightness in [64, 72, 78, 84] {
      let lightRGB = TintGamut.clampedCurtainRGB(
        hueDegrees: 160, saturationPercent: 40, lightnessPercent: lightness)
      #expect(!TintGamut.curtainUsesLightInk(for: lightRGB))
    }
  }

  @Test(
    "Dual-Track Pass claiming ceremony, itemMastery sync, and Body Build selection work end-to-end")
  func dualTrackClaimCeremonyMasteryAndBodyBuilds() async {
    let initial = ClientPassStatus(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: true,
      entitlements: [
        PassCatalog.season1Id: PassEntitlement(
          seasonId: PassCatalog.season1Id,
          ownsPass: true,
          earnedPoints: 750
        )
      ],
      itemMastery: ["hat:press_fedora": 9]
    )
    let fetcher = InMemoryPassDataFetcher(status: initial)
    let vm = PassViewModel(fetcher: fetcher, initialStatus: initial)
    let flow = MatchFlowModel(
      seed: 1924,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    vm.onEntitlementsChanged = { flow.updatePassEntitlements($0) }
    vm.onItemMasteryChanged = { flow.updateItemMastery($0) }

    await vm.refresh()
    #expect(vm.totalClaimableCount == 6)  // Stages 1..3 Free + Paid
    #expect(flow.itemMastery["hat:press_fedora"] == 9)

    // Claim Stage 1 Free individually -> triggers haptic counter + claim toast + unlocks Press Pass Fedora
    await vm.claimReward(seasonId: PassCatalog.season1Id, track: .free, level: 1)
    #expect(vm.claimCeremonyHapticCount == 1)
    #expect(vm.lastClaimedToast?.contains("Press Pass Fedora") == true)
    #expect(vm.totalClaimableCount == 5)
    #expect(
      PassProgressEngine.isOwned(
        unlock: .passFreeLevel(seasonId: PassCatalog.season1Id, level: 1),
        entitlements: flow.passEntitlements))

    // Claim All remaining 5 rewards -> totalClaimableCount drops to 0 cleanly
    await vm.claimAllRewards(seasonId: PassCatalog.season1Id)
    #expect(vm.claimCeremonyHapticCount == 2)
    #expect(vm.totalClaimableCount == 0)
    #expect(vm.entitlement(for: PassCatalog.season1Id).claimedFreeLevels == [1, 2, 3])
    #expect(vm.entitlement(for: PassCatalog.season1Id).claimedPaidLevels == [1, 2, 3])

    // Parametric Body Builds persist immediately through MatchFlowModel.selectBodyBuild
    flow.selectBodyBuild(.lanky)
    #expect(flow.playerLook.bodyBuild == "lanky")
    flow.selectBodyBuild(.stout)
    #expect(flow.playerLook.bodyBuild == "stout")

    // Audit regressions: (1) vaultClosed blocks purchasePass cleanly while allowing Restore,
    // (2) concurrent refresh() while claimReward is in flight never deadlocks isClaiming,
    // (3) claimAll returning 0 newly claimed reports honest notice instead of stale count.
    let closedStatus = ClientPassStatus(
      activeSeasonId: PassCatalog.season1Id,
      selectedActivePassId: PassCatalog.season1Id,
      purchasesEnabled: true,
      entitlements: [
        PassCatalog.season1Id: PassEntitlement(
          seasonId: PassCatalog.season1Id,
          ownsPass: false,
          earnedPoints: 450,
          offerState: .vaultClosed
        )
      ]
    )
    let closedStore = InMemoryPurchaseService()
    let closedVM = PassViewModel(
      fetcher: InMemoryPassDataFetcher(status: closedStatus),
      purchaseService: closedStore,
      initialStatus: closedStatus
    )
    await closedVM.purchasePass(seasonId: PassCatalog.season1Id, appAccountToken: UUID())
    #expect(closedVM.errorMessage?.contains("Vault") == true)
    #expect(await closedStore.finishedProductIds.isEmpty)

    // Concurrent refresh() during claimReward must NEVER strand isClaiming = true
    actor SlowClaimFetcher: PassDataFetching {
      var claimEntered = false
      var enteredWaiter: CheckedContinuation<Void, Never>?
      var claimResume: CheckedContinuation<ClientPassStatus, Never>?
      func waitUntilClaimEntered() async {
        if claimEntered { return }
        await withCheckedContinuation { enteredWaiter = $0 }
      }
      func releaseClaim(_ status: ClientPassStatus) {
        claimResume?.resume(returning: status)
        claimResume = nil
      }
      func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus()
      }
      func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
        ClientPassStatus()
      }
      func claimPassRewards(
        seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        claimEntered = true
        enteredWaiter?.resume()
        enteredWaiter = nil
        return await withCheckedContinuation { claimResume = $0 }
      }
      func verifyPurchase(
        signedTransactionInfo: String
      ) async throws(ClientHTTPError) -> ClientPassStatus { ClientPassStatus() }
    }

    let slowFetcher = SlowClaimFetcher()
    let slowVM = PassViewModel(fetcher: slowFetcher, initialStatus: initial)
    let claimTask = Task {
      await slowVM.claimReward(seasonId: PassCatalog.season1Id, track: .free, level: 1)
    }
    await slowFetcher.waitUntilClaimEntered()
    await slowVM.refresh()  // foreground refresh while claim is in flight
    await slowFetcher.releaseClaim(
      ClientPassStatus(
        purchasesEnabled: true,
        entitlements: [
          PassCatalog.season1Id: PassEntitlement(
            seasonId: PassCatalog.season1Id, ownsPass: true, earnedPoints: 750,
            claimedFreeLevels: [1])
        ]
      ))
    await claimTask.value
    #expect(slowVM.isClaiming == false)
    #expect(slowVM.entitlement(for: PassCatalog.season1Id).claimedFreeLevels == [1])
  }

  @Test(
    "Signed-out restore prompts Sign in with Apple, pre-refresh Transaction.updates buffer until refresh, and Surrealpolitik.storekit matches PassCatalog"
  )
  func signedOutRestorePreRefreshBufferAndStoreKitConfigParity() async throws {
    // 1. Signed-out Restore via explicit flag surfaces clear Sign in with Apple prompt without syncing StoreKit
    let initial = ClientPassStatus(purchasesEnabled: true)
    let signedOutStore = InMemoryPurchaseService()
    let signedOutVM = PassViewModel(
      fetcher: InMemoryPassDataFetcher(status: initial),
      purchaseService: signedOutStore,
      initialStatus: initial
    )
    await signedOutVM.restorePurchases(isSignedIn: false)
    #expect(signedOutVM.errorMessage == "Sign in with Apple first to restore purchases.")
    #expect(await signedOutStore.syncCallCount == 0)

    // 2. Signed-out Restore when fetcher throws .missingSessionToken also surfaces clear prompt and never calls finish()
    actor MissingSessionPassFetcher: PassDataFetching {
      func fetchPassStatus() async throws(ClientHTTPError) -> ClientPassStatus {
        throw .missingSessionToken
      }
      func setActivePass(seasonId: String) async throws(ClientHTTPError) -> ClientPassStatus {
        throw .missingSessionToken
      }
      func claimPassRewards(
        seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        throw .missingSessionToken
      }
      func verifyPurchase(
        signedTransactionInfo: String
      ) async throws(ClientHTTPError) -> ClientPassStatus {
        throw .missingSessionToken
      }
    }
    let missingSessionStore = InMemoryPurchaseService()
    await missingSessionStore.setRestoredProducts([
      (PassCatalog.season1.passProductId, "stub-pass-jws")
    ])
    let missingSessionVM = PassViewModel(
      fetcher: MissingSessionPassFetcher(),
      purchaseService: missingSessionStore,
      initialStatus: initial
    )
    await missingSessionVM.restorePurchases()
    #expect(missingSessionVM.errorMessage == "Sign in with Apple first to restore purchases.")
    #expect(await missingSessionStore.finishedProductIds.isEmpty)

    // 3. Pre-refresh Transaction.updates event that is NOT in unfinishedEntitlements (e.g. StoreKit 2
    //    revocation / finished update) is buffered until initial refresh() confirms purchasesEnabled == true!
    actor UpdatesOnlyPurchaseService: PurchaseServing {
      private var handler: (@Sendable (VerifiedStoreEntitlement) async -> Void)?
      private(set) var finishedCount = 0

      func loadProducts(productIds: [String]) async -> [StoreProductInfo] { [] }
      func purchase(productId: String, appAccountToken: UUID?) async throws
        -> StorePurchaseOutcome
      {
        .userCancelled
      }
      func restoreEntitlements() async throws -> [VerifiedStoreEntitlement] { [] }
      func unfinishedEntitlements() async -> [VerifiedStoreEntitlement] { [] }
      func startTransactionUpdates(
        handler: @escaping @Sendable (VerifiedStoreEntitlement) async -> Void
      ) async {
        self.handler = handler
      }
      func stopTransactionUpdates() async { self.handler = nil }
      func emitUpdate(productId: String, signedJWS: String) async {
        guard let handler else { return }
        await handler(
          VerifiedStoreEntitlement(
            productId: productId,
            signedJWS: signedJWS,
            finish: { [weak self] in await self?.incrementFinished() }
          )
        )
      }
      private func incrementFinished() { finishedCount += 1 }
    }

    let updatesOnlyStore = UpdatesOnlyPurchaseService()
    let bufferedFetcher = InMemoryPassDataFetcher(status: initial)
    let bufferedVM = PassViewModel(
      fetcher: bufferedFetcher,
      purchaseService: updatesOnlyStore,
      initialStatus: ClientPassStatus(purchasesEnabled: false)
    )
    await bufferedVM.startStoreUpdateListener()
    await updatesOnlyStore.emitUpdate(
      productId: PassCatalog.season1.passProductId, signedJWS: "stub-pass-jws")
    #expect(bufferedVM.entitlement(for: PassCatalog.season1Id).ownsPass == false)
    #expect(await updatesOnlyStore.finishedCount == 0)

    await bufferedVM.refresh()
    #expect(bufferedVM.entitlement(for: PassCatalog.season1Id).ownsPass == true)
    #expect(await updatesOnlyStore.finishedCount == 1)

    // 4. Local StoreKit configuration product IDs match PassCatalog.season1 verbatim (no drift)
    struct StoreKitDocument: Decodable {
      struct Product: Decodable {
        struct Localization: Decodable {
          let description: String
        }
        let productID: String
        let localizations: [Localization]
      }
      let products: [Product]
    }
    let testFileURL = URL(fileURLWithPath: #filePath)
    let repoRoot =
      testFileURL
      .deletingLastPathComponent()  // GameUITests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // GameUI
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // game root
    let storeKitURL = repoRoot.appendingPathComponent("App/Config/Surrealpolitik.storekit")
    let rawData = try Data(contentsOf: storeKitURL)
    let doc = try JSONDecoder().decode(StoreKitDocument.self, from: rawData)
    let ids = Set(doc.products.map(\.productID))
    #expect(ids.contains(PassCatalog.season1.passProductId))
    #expect(ids.contains(PassCatalog.season1.completionProductId))
    for product in doc.products {
      for loc in product.localizations {
        #expect(!loc.description.contains("11 levels"))
      }
    }
  }
}
