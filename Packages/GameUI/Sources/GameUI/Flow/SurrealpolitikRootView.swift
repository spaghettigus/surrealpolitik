import SwiftUI

/// Top-level route-aware entry view rendered by `SurrealpolitikApp`.
public struct SurrealpolitikRootView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var model: MatchFlowModel
  @State private var accountModel: AccountSessionModel?
  @State private var leagueModel: LeagueViewModel
  @State private var passModel: PassViewModel
  private let theme: SurrealpolitikTheme

  public init(
    model: MatchFlowModel? = nil,
    accountModel: AccountSessionModel? = nil,
    leagueModel: LeagueViewModel? = nil,
    passModel: PassViewModel? = nil,
    theme: SurrealpolitikTheme = .lightSurreal
  ) {
    let resolvedModel = model ?? MatchFlowModel(launchConfiguration: .fromProcessArguments())
    let resolvedPassModel = passModel ?? PassViewModel()
    resolvedPassModel.onEntitlementsChanged = { [weak resolvedModel] entitlements in
      resolvedModel?.updatePassEntitlements(entitlements)
    }
    _model = State(initialValue: resolvedModel)
    _accountModel = State(initialValue: accountModel)
    _leagueModel = State(
      initialValue: leagueModel ?? LeagueViewModel(fetcher: InMemoryLeagueDataFetcher())
    )
    _passModel = State(initialValue: resolvedPassModel)
    self.theme = theme
  }

  public var body: some View {
    ZStack {
      Group {
        switch model.screen {
        case .home:
          HomeView(model: model, accountModel: accountModel, isActive: !hasActiveOverlay)
        case .quiz:
          AlignmentQuizView(model: model)
        case .customizer:
          CustomizerView(model: model, isActive: !hasActiveOverlay)
        case .debate:
          DebateView(model: model, isActive: !hasActiveOverlay)
        case .result:
          MatchResultView(model: model, accountModel: accountModel)
        case .league:
          LeagueView(
            model: leagueModel,
            accountModel: accountModel,
            onClose: { model.closeLeague() }
          )
        case .passHub:
          PassHubView(
            model: passModel,
            onClose: { model.closePassHub() },
            onTryOnInWardrobe: { model.openCustomizer() },
            onOpenPurchaseSheet: { passModel.openPurchaseSheet() }
          )
        }
      }
      .disabled(hasActiveOverlay)
      .accessibilityHidden(hasActiveOverlay)

      if model.isSearchingOnline {
        MatchmakingQueueSheet(
          progress: model.queueProgress,
          onCancel: { model.cancelOnlineQueue() }
        )
        .transition(.opacity)
        .zIndex(30)
      }

      if let accountModel, let modal = accountModel.activeModal {
        accountModalView(modal, accountModel: accountModel)
          .transition(.opacity)
          .zIndex(40)
      }

      if passModel.isShowingPurchaseSheet, let season = passModel.activeSeasonDefinition {
        PassPurchaseSheet(
          model: passModel,
          season: season,
          appAccountToken: accountModel?.account?.userId,
          onDismiss: { passModel.closePurchaseSheet() }
        )
        .transition(.opacity)
        .zIndex(45)
      }
    }
    .environment(\.surrealpolitikTheme, theme)
    .preferredColorScheme(.light)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: model.screen)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.isSearchingOnline)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: accountModel?.activeModal)
    .animation(
      reduceMotion ? nil : .easeInOut(duration: 0.18), value: passModel.isShowingPurchaseSheet
    )
    .sensoryFeedback(.success, trigger: model.matchCompleteHapticCount) { _, _ in
      !reduceMotion
    }
    .onChange(of: model.accessibilityAnnouncementCount) { _, _ in
      let message = model.accessibilityAnnouncementText
      guard !message.isEmpty else { return }
      AccessibilityNotification.Announcement(message).post()
    }
  }

  private var hasActiveOverlay: Bool {
    model.isSearchingOnline || accountModel?.activeModal != nil || passModel.isShowingPurchaseSheet
  }

  @ViewBuilder
  private func accountModalView(
    _ modal: AccountModal,
    accountModel: AccountSessionModel
  ) -> some View {
    switch modal {
    case .signIn:
      SignInSheet(model: accountModel)
    case .username:
      StageNameSheet(model: accountModel)
    case .consent:
      ConsentSheet(model: accountModel)
    case .account:
      AccountSheet(model: accountModel)
    case .deleteConfirm:
      DeleteAccountConfirmDialog(model: accountModel)
    case .deleting:
      DeletingAccountDialog()
    case .deleteReceipt:
      AccountDeletedReceiptDialog(onDone: { accountModel.dismissDeleteReceipt() })
    case .sessionMoved:
      SessionMovedDialog(onDismiss: { accountModel.dismissSessionMoved() })
    }
  }
}
