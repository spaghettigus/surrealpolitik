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
}
