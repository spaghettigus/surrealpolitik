import SwiftUI

/// Top-level entry view rendered by SurrealpolitikApp.
public struct SurrealpolitikRootView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var model: MatchFlowModel

  public init(model: MatchFlowModel? = nil) {
    _model = State(
      initialValue: model ?? MatchFlowModel(launchConfiguration: .fromProcessArguments())
    )
  }

  public var body: some View {
    Group {
      switch model.screen {
      case .chooseBase:
        ChooseBaseView(model: model) { compact in
          IdeologyCompassView(
            selected: model.chosenBase,
            playerBase: model.chosenBase,
            isEnabled: true,
            compact: compact
          ) { ideology in
            model.selectBase(ideology)
          }
        }
      case .debate:
        DebateView(model: model)
      case .result:
        MatchResultView(model: model)
      }
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.screen)
  }
}
