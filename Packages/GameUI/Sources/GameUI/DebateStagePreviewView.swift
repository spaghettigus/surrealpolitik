import GameCore
import SwiftUI

/// Placeholder debate stage wired to GameCore for Phase 2 look exploration.
public struct DebateStagePreviewView: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  private let prompt: DebatePrompt

  public init() {
    self.prompt = DebatePrompts.all[0]
  }

  public var body: some View {
    ZStack {
      NewsprintTokens.Colors.paper
        .ignoresSafeArea()

      VStack(spacing: NewsprintTokens.Spacing.md) {
        mastheadBand
        stageSection
        ideologyBar
      }
      .padding(NewsprintTokens.Spacing.md)
      .frame(maxWidth: horizontalSizeClass == .regular ? 680 : .infinity, maxHeight: .infinity)
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private var mastheadBand: some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      Text("THE SURREALPOLITIK GAZETTE")
        .font(.caption.weight(.bold))
        .tracking(1.5)
        .foregroundStyle(NewsprintTokens.Colors.inkSecondary)

      Rectangle()
        .fill(NewsprintTokens.Colors.rule)
        .frame(height: NewsprintTokens.Border.rule)

      Text(prompt.headline)
        .font(.title3.weight(.bold))
        .foregroundStyle(NewsprintTokens.Colors.ink)
        .multilineTextAlignment(.center)
        .lineLimit(2)

      Text(prompt.detail)
        .font(.footnote)
        .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        .multilineTextAlignment(.center)
        .lineLimit(2)
    }
    .padding(.vertical, NewsprintTokens.Spacing.sm)
    .padding(.horizontal, NewsprintTokens.Spacing.md)
    .frame(maxWidth: .infinity)
    .background(NewsprintTokens.Colors.paperElevated)
    .overlay(
      Rectangle()
        .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
    )
    .accessibilityElement(children: .combine)
  }

  private var stageSection: some View {
    HStack(spacing: NewsprintTokens.Spacing.lg) {
      AvatarView(look: .boarMagnate)
      Text("VS")
        .font(.headline.weight(.heavy))
        .foregroundStyle(NewsprintTokens.Colors.accent)
        .accessibilityLabel("Versus")
      AvatarView(look: .vultureSenator)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(NewsprintTokens.Spacing.md)
    .overlay(
      Rectangle()
        .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
    )
  }

  private var ideologyBar: some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      ForEach(Ideology.allCases, id: \.self) { ideology in
        Text(ideology.displayName)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(NewsprintTokens.Colors.ink)
          .frame(maxWidth: .infinity)
          .padding(.vertical, NewsprintTokens.Spacing.sm)
          .background(NewsprintTokens.Colors.paperElevated)
          .overlay(
            Rectangle()
              .stroke(NewsprintTokens.Colors.ink, lineWidth: NewsprintTokens.Border.hairline)
          )
          .accessibilityLabel("\(ideology.displayName) ideology")
      }
    }
  }
}
