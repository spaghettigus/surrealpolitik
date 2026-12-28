import SwiftUI

/// Top-level route-aware entry view rendered by `SurrealpolitikApp`.
public struct SurrealpolitikRootView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var model: MatchFlowModel
  private let theme: SurrealpolitikTheme

  public init(
    model: MatchFlowModel? = nil,
    theme: SurrealpolitikTheme = .lightSurreal
  ) {
    _model = State(
      initialValue: model ?? MatchFlowModel(launchConfiguration: .fromProcessArguments())
    )
    self.theme = theme
  }

  public var body: some View {
    Group {
      switch model.screen {
      case .home:
        HomeView(model: model)
      case .quiz:
        AlignmentQuizView(model: model)
      case .customizer:
        CustomizerView(model: model)
      case .debate:
        DebateView(model: model)
      case .result:
        MatchResultView(model: model)
      }
    }
    .environment(\.surrealpolitikTheme, theme)
    .preferredColorScheme(.light)
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: model.screen)
    .sensoryFeedback(.success, trigger: model.matchCompleteHapticCount) { _, _ in
      !reduceMotion
    }
  }
}
