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
        accountModel: composition.accountModel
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
              stage.hasPrefix("online-")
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
    account.onReadyToQueueOnline = { [weak flow] in
      flow?.startOnlineMatch()
    }
    account.onActiveMatchDetected = { [weak flow] _ in
      flow?.reconnectToActiveOnlineMatch()
    }
    account.onSignedOut = { [weak flow] in
      flow?.handleOnlineSessionTerminated()
    }
  }

  func bootstrapOnLaunch() async {
    #if DEBUG
      let stage = MatchLaunchConfiguration.fromProcessArguments().initialStage
      if let stage, stage.hasPrefix("online-") {
        accountModel.applyDebugVisualStage(stage)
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
