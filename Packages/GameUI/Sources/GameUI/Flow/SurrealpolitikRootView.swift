import SwiftUI

/// Top-level route-aware entry view rendered by `SurrealpolitikApp`.
/// Dynamically injects the active player's chosen Stage & UI/UX theme across every screen.
public struct SurrealpolitikRootView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var model: MatchFlowModel
  @State private var accountModel: AccountSessionModel?
  @State private var leagueModel: LeagueViewModel
  @State private var passModel: PassViewModel
  private let themeOverride: SurrealpolitikTheme?

  public init(
    model: MatchFlowModel,
    accountModel: AccountSessionModel? = nil,
    leagueModel: LeagueViewModel,
    passModel: PassViewModel,
    theme: SurrealpolitikTheme? = nil
  ) {
    passModel.onEntitlementsChanged = { [weak model] entitlements in
      model?.updatePassEntitlements(entitlements)
    }
    passModel.onItemMasteryChanged = { [weak model] mastery in
      model?.updateItemMastery(mastery)
    }
    _model = State(initialValue: model)
    _accountModel = State(initialValue: accountModel)
    _leagueModel = State(initialValue: leagueModel)
    _passModel = State(initialValue: passModel)
    self.themeOverride = theme
  }

  #if DEBUG
    public init(
      model: MatchFlowModel? = nil,
      accountModel: AccountSessionModel? = nil,
      leagueModel: LeagueViewModel? = nil,
      passModel: PassViewModel? = nil,
      theme: SurrealpolitikTheme? = nil
    ) {
      let resolvedModel = model ?? MatchFlowModel(launchConfiguration: .fromProcessArguments())
      let resolvedLeagueModel =
        leagueModel ?? LeagueViewModel(fetcher: InMemoryLeagueDataFetcher())
      let resolvedPassModel =
        passModel ?? PassViewModel(fetcher: InMemoryPassDataFetcher())
      self.init(
        model: resolvedModel,
        accountModel: accountModel,
        leagueModel: resolvedLeagueModel,
        passModel: resolvedPassModel,
        theme: theme
      )
    }
  #endif

  private var activeTheme: SurrealpolitikTheme {
    themeOverride ?? SurrealpolitikTheme.resolve(for: model.currentStageLook)
  }

  /// Matches the iOS status bar ink to the top surface behind it:
  /// - Full-view stage screens (`Home`, `Debate`, `Result`) render the painted theater curtain
  ///   behind the top safe area via `StageValanceBannerBar`, so follow the stage backdrop tone.
  /// - Paper/marquee screens (`Quiz`, `PartyReveal`, `Customizer`, `League`, `PassHub`) follow
  ///   the active UI chrome.
  private var isStatusBarDarkSurface: Bool {
    if model.isShowingTitleSplash {
      return activeTheme.isDarkChrome
    }
    switch model.screen {
    case .home, .debate, .result:
      return model.currentStageLook.resolvedThemeForRendering.isDarkBackdrop
    case .quiz, .quizResult, .customizer, .league, .passHub, .partyHQ:
      return activeTheme.isDarkChrome
    }
  }

  /// Subtle 1920s broadsheet page-turn transition between screens with an archival paper-fold
  /// seam along the leading edge (collapses cleanly to opacity-only under Reduce Motion).
  private var pageTurnTransition: AnyTransition {
    guard !reduceMotion else { return .opacity }
    return .asymmetric(
      insertion: .modifier(
        active: BroadsheetPageCreaseModifier(isActive: true),
        identity: BroadsheetPageCreaseModifier(isActive: false)
      )
      .combined(with: .move(edge: .trailing))
      .combined(with: .opacity),
      removal: .move(edge: .leading).combined(with: .opacity)
    )
  }

  public var body: some View {
    let resolvedTheme = activeTheme

    ZStack {
      Group {
        switch model.screen {
        case .home:
          HomeView(
            model: model,
            accountModel: accountModel,
            unclaimedPassCount: passModel.totalClaimableCount,
            isActive: !hasActiveOverlay
          )
          .transition(pageTurnTransition)
        case .quiz:
          AlignmentQuizView(model: model, isActive: !hasActiveOverlay)
            .transition(pageTurnTransition)
        case .quizResult:
          PartyRevealView(
            model: model,
            accountModel: accountModel,
            isActive: !hasActiveOverlay
          )
          .transition(pageTurnTransition)
        case .customizer:
          CustomizerView(model: model, isActive: !hasActiveOverlay)
            .transition(pageTurnTransition)
        case .debate:
          DebateView(
            model: model,
            accountModel: accountModel,
            isActive: !hasActiveOverlay,
            onReportRival: reportActiveRivalAction,
            onBlockRival: blockActiveRivalAction
          )
          .transition(pageTurnTransition)
        case .result:
          MatchResultView(
            model: model,
            accountModel: accountModel,
            isActive: !hasActiveOverlay,
            onReportRival: reportActiveRivalAction,
            onBlockRival: blockActiveRivalAction
          )
          .transition(pageTurnTransition)
        case .league:
          LeagueView(
            model: leagueModel,
            accountModel: accountModel,
            playerLook: model.playerLook,
            playerStageLook: model.playerStageLook,
            isActive: !hasActiveOverlay,
            onClose: { model.closeLeague() }
          )
          .transition(pageTurnTransition)
        case .passHub:
          PassHubView(
            model: passModel,
            stageLook: model.playerStageLook,
            activeParty: model.activeParty,
            onClose: { model.closePassHub() },
            onTryOnInWardrobe: { model.openCustomizer() },
            onOpenPurchaseSheet: { passModel.openPurchaseSheet() }
          )
          .transition(pageTurnTransition)
        case .partyHQ:
          PartyHomeView(
            model: model,
            leagueModel: leagueModel,
            accountModel: accountModel,
            isActive: !hasActiveOverlay
          )
          .transition(pageTurnTransition)
        }
      }
      .disabled(hasActiveOverlay)
      .accessibilityHidden(hasActiveOverlay)

      if model.isShowingTitleSplash {
        BroadsheetLaunchSplashView(
          autoDismissDuration: model.titleSplashAutoDismissDuration,
          onDismiss: { model.dismissTitleSplash() }
        )
        .transition(
          reduceMotion
            ? .opacity
            : .asymmetric(
              insertion: .opacity,
              removal: .move(edge: .leading).combined(with: .opacity)
            )
        )
        .zIndex(50)
      }

      Group {
        if model.isSearchingOnline {
          MatchmakingQueueSheet(
            progress: model.queueProgress,
            onAcceptComputer: { model.acceptOnlineComputerMatch(difficulty: $0) },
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
      .disabled(model.isShowingTitleSplash)
      .accessibilityHidden(model.isShowingTitleSplash)
    }
    .environment(\.surrealpolitikTheme, resolvedTheme)
    .preferredColorScheme(isStatusBarDarkSurface ? .dark : .light)
    .animation(
      reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.90), value: model.screen
    )
    .animation(
      reduceMotion ? nil : .easeInOut(duration: 0.30), value: model.isShowingTitleSplash
    )
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.isSearchingOnline)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: accountModel?.activeModal)
    .animation(
      reduceMotion ? nil : .easeInOut(duration: 0.18), value: passModel.isShowingPurchaseSheet
    )
    .onAppear {
      model.activateLobbyMusicIfNeeded()
    }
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
    model.isShowingTitleSplash || model.isSearchingOnline || accountModel?.activeModal != nil
      || passModel.isShowingPurchaseSheet
  }

  private var reportActiveRivalAction: (() -> Void)? {
    guard let accountModel,
      accountModel.isSignedIn,
      let rivalId = model.board?.opponentUserId,
      !model.isOpponentComputer
    else {
      return nil
    }
    let rivalName = model.board?.opponentUsername ?? model.board?.opponentName
    return {
      accountModel.openReportPlayer(userId: rivalId, username: rivalName)
    }
  }

  private var blockActiveRivalAction: (() -> Void)? {
    guard let accountModel,
      accountModel.isSignedIn,
      let rivalId = model.board?.opponentUserId,
      !model.isOpponentComputer
    else {
      return nil
    }
    return {
      Task {
        await accountModel.blockPlayer(userId: rivalId)
      }
    }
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
      AccountSheet(model: accountModel, activeParty: model.activeParty)
    case .friendChallenge:
      FriendChallengeSheet(
        accountModel: accountModel,
        playerBases: model.playerBases,
        playerPartyId: model.activeParty.id,
        playerLook: model.playerLook,
        playerStageLook: model.playerStageLook
      )
    case .blockedPlayers:
      BlockedPlayersSheet(model: accountModel)
    case .reportPlayer(let userId, let username):
      ReportPlayerSheet(
        reportedUserId: userId,
        reportedUsername: username,
        isWorking: accountModel.isWorking,
        errorMessage: accountModel.modalErrorMessage,
        onSubmit: { reason, details in
          Task {
            await accountModel.reportPlayer(userId: userId, reason: reason, details: details)
          }
        },
        onCancel: { accountModel.dismissModal() }
      )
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

/// Subtle vertical newspaper-fold shadow seam along the incoming page edge during screen turns.
private struct BroadsheetPageCreaseModifier: ViewModifier {
  let isActive: Bool

  func body(content: Content) -> some View {
    content
      .overlay(alignment: .leading) {
        if isActive {
          LinearGradient(
            colors: [.black.opacity(0.20), .black.opacity(0.0)],
            startPoint: .leading,
            endPoint: .trailing
          )
          .frame(width: 14)
          .ignoresSafeArea()
          .allowsHitTesting(false)
        }
      }
  }
}
