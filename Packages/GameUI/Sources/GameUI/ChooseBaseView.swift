import GameCore
import SwiftUI

/// Look A ("Broadsheet Extra") base-declaration screen.
/// Generic over the compass component so base selection plugs directly into the 5-node compass.
public struct ChooseBaseView<Compass: View>: View {
  public let model: MatchFlowModel
  private let compass: (Bool, Bool) -> Compass

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var strategySelectionFeedbackCount: Int = 0

  public init(
    model: MatchFlowModel,
    @ViewBuilder compass: @escaping (Bool, Bool) -> Compass
  ) {
    self.model = model
    self.compass = compass
  }

  public var body: some View {
    GeometryReader { proxy in
      let isCompactHeight = proxy.size.height < 720
      let isRegularWidth = horizontalSizeClass == .regular
      let horizontalPadding: CGFloat = isCompactHeight ? 10 : NewsprintTokens.Spacing.md
      let verticalPadding: CGFloat =
        isCompactHeight ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.sm
      let sectionSpacing: CGFloat =
        if isCompactHeight {
          NewsprintTokens.Spacing.sm
        } else if isRegularWidth {
          NewsprintTokens.Spacing.lg
        } else {
          NewsprintTokens.Spacing.md
        }

      ZStack {
        NewsprintTokens.Colors.paper
          .ignoresSafeArea()

        VStack(spacing: sectionSpacing) {
          mastheadBand
          strategySelectorStrip
          compassStage(compact: isCompactHeight, regular: isRegularWidth)
          actionRow(compact: isCompactHeight)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .frame(
          maxWidth: isRegularWidth ? NewsprintTokens.Layout.regularMaxWidth : .infinity,
          maxHeight: isRegularWidth ? nil : .infinity
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .sensoryFeedback(.selection, trigger: strategySelectionFeedbackCount) { _, _ in
      !reduceMotion
    }
  }

  // MARK: - 1. Single Broadsheet Masthead Band

  private var mastheadBand: some View {
    VStack(spacing: 0) {
      doubleRule(heavyFirst: true)

      Text("SURREALPOLITIK EXTRA")
        .font(NewsprintTokens.Typography.mastheadStrip)
        .tracking(NewsprintTokens.Tracking.editorial)
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity)
        .padding(.vertical, NewsprintTokens.Spacing.xs + NewsprintTokens.Spacing.xxs)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      VStack(spacing: NewsprintTokens.Spacing.xs) {
        Text("DECLARE YOUR BASE")
          .font(NewsprintTokens.Typography.headline)
          .tracking(NewsprintTokens.Tracking.tight)
          .foregroundStyle(NewsprintTokens.Colors.ink)
          .multilineTextAlignment(.center)
          .lineLimit(1)
          .minimumScaleFactor(0.85)

        Text("Your base pays 2x on wins; adjacent pays 1x; opposite pays 0.5x.")
          .font(NewsprintTokens.Typography.deck)
          .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.85)
      }
      .padding(.vertical, NewsprintTokens.Spacing.sm)
      .padding(.horizontal, NewsprintTokens.Spacing.sm)
      .frame(maxWidth: .infinity)
      .background(NewsprintTokens.Colors.paperElevated)

      doubleRule(heavyFirst: false)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Surrealpolitik Extra. Declare your base. "
        + "Your base pays 2x on wins; adjacent pays 1x; opposite pays 0.5x."
    )
  }

  private func doubleRule(heavyFirst: Bool) -> some View {
    VStack(spacing: NewsprintTokens.Layout.doubleRuleGap) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.heavyRule : NewsprintTokens.Border.hairline
        )
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(
          height: heavyFirst ? NewsprintTokens.Border.hairline : NewsprintTokens.Border.heavyRule
        )
    }
  }

  // MARK: - 2. Opponent Difficulty Selector Strip

  private var strategySelectorStrip: some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      HStack(spacing: NewsprintTokens.Spacing.sm) {
        ForEach(ComputerStrategy.allCases, id: \.self) { strategy in
          strategyChip(for: strategy)
        }
      }
      .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: model.selectedStrategy)

      Text(model.strategySummary(model.selectedStrategy))
        .font(NewsprintTokens.Typography.deck)
        .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .frame(maxWidth: .infinity)
    }
  }

  private func strategyChip(for strategy: ComputerStrategy) -> some View {
    let isSelected = model.selectedStrategy == strategy
    let title = model.strategyDisplayName(strategy)

    return Button {
      if model.selectedStrategy != strategy {
        model.selectStrategy(strategy)
        strategySelectionFeedbackCount += 1
      }
    } label: {
      Text(title)
        .font(NewsprintTokens.Typography.ballotTitle)
        .foregroundStyle(isSelected ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .frame(maxWidth: .infinity)
        .padding(.vertical, NewsprintTokens.Spacing.sm)
        .padding(.horizontal, NewsprintTokens.Spacing.xs)
        .background(
          isSelected ? NewsprintTokens.Colors.accentSurface : NewsprintTokens.Colors.paperElevated
        )
        .overlay {
          Rectangle()
            .stroke(
              isSelected ? NewsprintTokens.Colors.accent : NewsprintTokens.Colors.rule,
              lineWidth: isSelected ? NewsprintTokens.Border.rule : NewsprintTokens.Border.hairline
            )
        }
        .overlay(alignment: .topTrailing) {
          if isSelected {
            Circle()
              .fill(NewsprintTokens.Colors.accent)
              .frame(
                width: NewsprintTokens.Layout.cornerMarkSize,
                height: NewsprintTokens.Layout.cornerMarkSize
              )
              .padding(NewsprintTokens.Spacing.xs)
          }
        }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("chooseBase.strategy.\(strategy.rawValue)")
    .accessibilityLabel("\(title) opponent. \(model.strategySummary(strategy))")
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
  }

  // MARK: - 3. Injected Compass Stage

  private func compassStage(compact: Bool, regular: Bool) -> some View {
    compass(compact, regular)
      .frame(maxWidth: .infinity, maxHeight: regular ? nil : .infinity)
  }

  // MARK: - 4. Trailing Primary Action Row

  private func actionRow(compact: Bool) -> some View {
    VStack(spacing: compact ? NewsprintTokens.Spacing.xs : NewsprintTokens.Spacing.sm) {
      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.hairline)

      HStack {
        Spacer(minLength: 0)
        startDebateButton(compact: compact)
      }
    }
  }

  private func startDebateButton(compact: Bool) -> some View {
    let verticalPad = compact ? NewsprintTokens.Spacing.sm + 2 : NewsprintTokens.Spacing.md

    return Button {
      model.startMatch()
    } label: {
      Text("START DEBATE")
        .font(NewsprintTokens.Typography.stampAction)
        .tracking(NewsprintTokens.Tracking.stamp)
        .foregroundStyle(NewsprintTokens.Colors.inkOnDark)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, NewsprintTokens.Spacing.lg)
        .padding(.vertical, verticalPad)
        .background(NewsprintTokens.Colors.ink)
        .overlay {
          Rectangle()
            .inset(by: NewsprintTokens.Spacing.xxs)
            .stroke(
              NewsprintTokens.Colors.stampInnerRule,
              lineWidth: NewsprintTokens.Border.hairline
            )
        }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("chooseBase.startDebate")
    .accessibilityLabel("Start debate with \(model.chosenBase.displayName) base")
  }
}
