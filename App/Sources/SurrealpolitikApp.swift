import Foundation
import GameClient
import GameUI
import SwiftUI

@main
struct SurrealpolitikApp: App {
  @Environment(\.scenePhase) private var scenePhase
  @State private var composition = AppComposition()

  var body: some Scene {
    WindowGroup {
      SurrealpolitikRootView(
        model: composition.flowModel,
        accountModel: composition.accountModel,
        leagueModel: composition.leagueModel,
        passModel: composition.passModel
      )
      .task {
        await composition.bootstrapOnLaunch()
      }
      .onChange(of: scenePhase) { _, newPhase in
        switch newPhase {
        case .background:
          composition.flowModel.handleAppBackground()
        case .active:
          #if DEBUG
            if let stage = MatchLaunchConfiguration.fromProcessArguments().initialStage,
              Self.isStaticDebugVisualStage(stage)
            {
              return
            }
          #endif
          composition.flowModel.handleAppForeground()
          Task {
            await composition.accountModel.refreshSessionOnForeground()
            await composition.passModel.refresh()
          }
        default:
          break
        }
      }
    }
  }

  #if DEBUG
    fileprivate static func isStaticDebugVisualStage(_ stage: String) -> Bool {
      stage.hasPrefix("online-") || stage.hasPrefix("league-") || stage.hasPrefix("pass-")
        || stage == "debate-v4-stakes" || stage == "debate-rival-card"
    }
  #endif
}

@MainActor
private final class AppComposition {
  let baseURL: URL
  let tokenStore: any TokenStoring
  let accountClient: AccountHTTPClient
  let onlineDriver: OnlineMatchDriver
  let flowModel: MatchFlowModel
  let accountModel: AccountSessionModel
  let leagueModel: LeagueViewModel
  let passModel: PassViewModel

  init() {
    let infoPlistServerURL =
      Bundle.main.object(
        forInfoDictionaryKey: "SURREALPOLITIK_SERVER_URL"
      ) as? String
    #if DEBUG
      let debugArgs = DebugTestLaunchArguments.fromProcessArguments()
      let endpoint = ServerEndpointConfiguration.resolve(
        infoPlistValue: infoPlistServerURL,
        debugOverrideURL: debugArgs.serverURL,
        allowCleartextHTTP: true
      )
    #else
      let endpoint = ServerEndpointConfiguration.resolve(
        infoPlistValue: infoPlistServerURL,
        allowCleartextHTTP: false
      )
    #endif

    let resolvedBaseURL = endpoint.httpBaseURL
    let wsURL = endpoint.websocketURL

    self.baseURL = resolvedBaseURL
    #if DEBUG
      let initialStageForStore = MatchLaunchConfiguration.fromProcessArguments().initialStage
      let store: any TokenStoring =
        initialStageForStore?.hasPrefix("league-") == true
        ? InMemoryTokenStore(initialToken: "debug-league-stage-token")
        : KeychainTokenStore()
    #else
      let store: any TokenStoring = KeychainTokenStore()
    #endif
    self.tokenStore = store
    let client = AccountHTTPClient(baseURL: resolvedBaseURL, tokenStore: store)
    self.accountClient = client

    let driver = OnlineMatchDriver {
      GameClient(
        websocketURL: wsURL,
        accountClient: client,
        tokenStore: store
      )
    }
    self.onlineDriver = driver

    let flow = MatchFlowModel(
      launchConfiguration: .fromProcessArguments(),
      onlineDriver: driver
    )
    self.flowModel = flow

    let account = AccountSessionModel(
      accountClient: client,
      tokenStore: store
    )
    self.accountModel = account

    let league = LeagueViewModel(fetcher: client)
    self.leagueModel = league

    #if DEBUG
      let initialStageForPass = MatchLaunchConfiguration.fromProcessArguments().initialStage
      let isPassVisualStage = initialStageForPass?.hasPrefix("pass-") == true
      let passFetcher: any PassDataFetching =
        isPassVisualStage
        ? InMemoryPassDataFetcher()
        : HTTPPassDataFetcher(client: client)
      let purchaseService: any PurchaseServing =
        isPassVisualStage
        ? InMemoryPurchaseService()
        : StoreKitPurchaseService()
    #else
      let passFetcher: any PassDataFetching = HTTPPassDataFetcher(client: client)
      let purchaseService: any PurchaseServing = StoreKitPurchaseService()
    #endif
    let pass = PassViewModel(fetcher: passFetcher, purchaseService: purchaseService)
    self.passModel = pass

    driver.onSessionReplaced = { [weak flow, weak account] in
      flow?.handleOnlineSessionTerminated()
      account?.handleSessionMoved()
    }
    driver.onUnauthorized = { [weak flow, weak account] in
      flow?.handleOnlineSessionTerminated()
      Task {
        await account?.handleUnauthorized()
      }
    }
    league.onUnauthorized = { [weak flow, weak account] in
      flow?.closeLeague()
      Task {
        await account?.handleUnauthorized()
      }
    }
    pass.onUnauthorized = { [weak flow, weak account] in
      flow?.closePassHub()
      Task {
        await account?.handleUnauthorized()
      }
    }
    account.onSignedIn = { [weak pass] in
      Task {
        await pass?.refresh()
      }
    }
    account.onReadyToQueueOnline = { [weak flow] in
      flow?.startOnlineMatch()
    }
    account.onReadyToOpenLeague = { [weak flow] in
      flow?.openLeague()
    }
    flow.currentLifetimeBestElo = { [weak account] in
      account?.account?.lifetimeBestElo
    }
    flow.onOnlineMatchFinished = { [weak account, weak league, weak pass] change in
      account?.applyFinishedMatchRating(change)
      league?.invalidateAfterMatch()
      Task {
        await pass?.refresh()
      }
    }
    account.onActiveMatchDetected = { [weak flow] _ in
      flow?.reconnectToActiveOnlineMatch()
    }
    account.onSignedOut = { [weak flow, weak league, weak pass] in
      flow?.handleOnlineSessionTerminated()
      league?.resetOnSignOut()
      pass?.resetOnSignOut()
    }

    #if DEBUG
      let initialStage = MatchLaunchConfiguration.fromProcessArguments().initialStage
      if let initialStage, SurrealpolitikApp.isStaticDebugVisualStage(initialStage) {
        if !initialStage.hasPrefix("pass-") {
          account.applyDebugVisualStage(initialStage)
        }
        if initialStage.hasPrefix("league-") {
          league.applyDebugVisualStage(initialStage)
        }
        if initialStage.hasPrefix("pass-") {
          pass.applyDebugVisualStage(initialStage)
        }
      }
    #endif
  }

  func bootstrapOnLaunch() async {
    #if DEBUG
      let stage = MatchLaunchConfiguration.fromProcessArguments().initialStage
      if let stage, SurrealpolitikApp.isStaticDebugVisualStage(stage) {
        return
      }
      let debugArgs = DebugTestLaunchArguments.fromProcessArguments()
      if debugArgs.testUserHandle != nil {
        await DebugTestLaunchSupport.performTestSignInIfConfigured(
          arguments: debugArgs,
          baseURL: baseURL,
          tokenStore: tokenStore,
          accountModel: accountModel
        )
        await passModel.refresh()
        return
      }
    #endif
    await passModel.startStoreUpdateListener()
    await accountModel.refreshSessionOnForeground()
    await passModel.refresh()
  }
}
