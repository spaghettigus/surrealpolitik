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
      .onOpenURL { url in
        _ = composition.accountModel.handleIncomingURL(url)
      }
      .onChange(of: scenePhase) { _, newPhase in
        switch newPhase {
        case .background:
          composition.flowModel.handleAppBackground()
          composition.accountModel.handleAppBackground()
        case .active:
          #if DEBUG
            if MatchLaunchConfiguration.fromProcessArguments().initialStage != nil {
              return
            }
          #endif
          composition.flowModel.handleAppForeground()
          composition.accountModel.handleAppForeground()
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
        || stage.hasPrefix("stage3d-") || stage.hasPrefix("party-hq")
        || stage == "debate-v4-stakes" || stage == "debate-rival-card"
        || stage == "debate-general-election" || stage == "debate-party-primary"
        || stage == "debate-grudge-banner" || stage == "result-election"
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
        if let initialStageForStore {
          initialStageForStore.hasPrefix("league-")
            ? InMemoryTokenStore(initialToken: "debug-league-stage-token")
            : InMemoryTokenStore()
        } else {
          KeychainTokenStore()
        }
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
      if flow?.screen == .league {
        flow?.closeLeague()
      }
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
    account.canPresentURLInteractively = { [weak flow] in
      flow?.screen != .debate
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
    flow.onConfirmPartyRemote = { [weak account] partyId, bases in
      guard let account else { return .failure(.missingSessionToken) }
      if account.isSignedIn {
        return await account.switchPartyRemote(partyId: partyId, bases: bases)
      }
      if account.hasOfflineStoredSession {
        return .failure(
          .transportFailed(
            "You are offline with a signed-in account. Reconnect before updating your seasonal party ticket."
          )
        )
      }
      return .failure(.missingSessionToken)
    }
    flow.describePartySwitchError = { [weak account] error in
      account?.describePartySwitchError(error)
        ?? "Could not update your political party right now."
    }
    account.onPartySwitched = { [weak league] _ in
      league?.invalidateAfterMatch()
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
        if initialStage.hasPrefix("league-") || initialStage.hasPrefix("party-hq") {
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
      if MatchLaunchConfiguration.fromProcessArguments().initialStage != nil {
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
