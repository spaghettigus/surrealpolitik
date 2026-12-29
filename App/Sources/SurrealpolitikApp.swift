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
        leagueModel: composition.leagueModel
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
              stage.hasPrefix("online-") || stage.hasPrefix("league-")
            {
              return
            }
          #endif
          composition.flowModel.handleAppForeground()
          Task {
            await composition.accountModel.refreshSessionOnForeground()
          }
        default:
          break
        }
      }
    }
  }
}

@MainActor
private final class AppComposition {
  let baseURL: URL
  let tokenStore: KeychainTokenStore
  let accountClient: AccountHTTPClient
  let onlineDriver: OnlineMatchDriver
  let flowModel: MatchFlowModel
  let accountModel: AccountSessionModel
  let leagueModel: LeagueViewModel

  init() {
    let defaultBaseURL = URL(string: "https://api.surrealpolitik.surrealdente.com")!
    #if DEBUG
      let debugArgs = DebugTestLaunchArguments.fromProcessArguments()
      let resolvedBaseURL = debugArgs.serverURL ?? defaultBaseURL
      let wsURL = DebugTestLaunchArguments.websocketURL(from: resolvedBaseURL)
    #else
      let resolvedBaseURL = defaultBaseURL
      let wsURL = URL(string: "wss://api.surrealpolitik.surrealdente.com/v1/ws")!
    #endif

    self.baseURL = resolvedBaseURL
    let store = KeychainTokenStore()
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
    account.onReadyToQueueOnline = { [weak flow] in
      flow?.startOnlineMatch()
    }
    account.onReadyToOpenLeague = { [weak flow] in
      flow?.openLeague()
    }
    flow.currentLifetimeBestElo = { [weak account] in
      account?.account?.lifetimeBestElo
    }
    flow.onOnlineMatchFinished = { [weak account, weak league] change in
      account?.applyFinishedMatchRating(change)
      league?.invalidateAfterMatch()
    }
    account.onActiveMatchDetected = { [weak flow] _ in
      flow?.reconnectToActiveOnlineMatch()
    }
    account.onSignedOut = { [weak flow, weak league] in
      flow?.handleOnlineSessionTerminated()
      league?.resetOnSignOut()
    }

    #if DEBUG
      let initialStage = MatchLaunchConfiguration.fromProcessArguments().initialStage
      if let initialStage, initialStage.hasPrefix("online-") || initialStage.hasPrefix("league-") {
        account.applyDebugVisualStage(initialStage)
        if initialStage.hasPrefix("league-") {
          league.applyDebugVisualStage(initialStage)
        }
      }
    #endif
  }

  func bootstrapOnLaunch() async {
    #if DEBUG
      let stage = MatchLaunchConfiguration.fromProcessArguments().initialStage
      if let stage, stage.hasPrefix("online-") || stage.hasPrefix("league-") {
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
        return
      }
    #endif
    await accountModel.refreshSessionOnForeground()
  }
}
