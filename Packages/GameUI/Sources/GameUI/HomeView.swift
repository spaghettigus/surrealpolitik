import GameCore
import SwiftUI

/// Sunlit 1920s Theater Home screen: live full-body Rive candidate center stage,
/// clean difficulty selector, Start Debate primary button, and Alignment Quiz / Wardrobe access.
public struct HomeView: View {
  public let model: MatchFlowModel

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(model: MatchFlowModel) {
    self.model = model
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w

      let sheetFraction: CGFloat = isCompactSE ? 0.39 : (isRegular ? 0.30 : 0.36)

      ZStack(alignment: .bottom) {
        TheaterStageBackdrop(
          route: .home,
          showBoardFloor: true,
          floorHeight: h * sheetFraction + 38,
          dimmed: false,
          spotlightSide: .centerSolo
        )

        // Top pelmet bar + center-stage full-body Rive candidate standing cleanly on the wooden floor
        VStack(spacing: 0) {
          topBar
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, 8)

          Spacer(minLength: 4)

          AvatarView(
            look: model.playerLook,
            pose: .idle,
            mirrored: true,
            shoutTriggerCount: model.playerShoutCount
          )
          .frame(height: min(h * (isCompactSE ? 0.40 : 0.45), isRegular ? 560 : 365))
          .padding(.bottom, h * sheetFraction + 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        // Opaque matte-vellum lower entry sheet
        homeSheet(isCompactSE: isCompactSE)
          .frame(maxWidth: contentMaxW)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }

  private var topBar: some View {
    HStack {
      Text("SURREALPOLITIK")
        .font(.system(.subheadline, design: .serif, weight: .bold))
        .tracking(2.0)
        .foregroundStyle(theme.palette.youGoldSurface)
        .accessibilityAddTraits(.isHeader)

      Spacer(minLength: 8)

      Button {
        model.toggleMute()
      } label: {
        Image(systemName: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
          .font(.footnote.weight(.bold))
          .foregroundStyle(theme.palette.inkOnDark)
          .frame(width: 36, height: 36)
          .background(theme.palette.hudEspresso, in: Circle())
          .overlay(Circle().stroke(theme.palette.hudBorder, lineWidth: 1))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("home.muteButton")
      .accessibilityLabel(model.isMuted ? "Unmute sound effects" : "Mute sound effects")
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func homeSheet(isCompactSE: Bool) -> some View {
    VStack(spacing: isCompactSE ? 10 : 14) {
      if let errorMessage = model.errorMessage {
        SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
      }

      VStack(spacing: 4) {
        Text("The Grand Debate")
          .font(
            isCompactSE
              ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle
          )
          .foregroundStyle(theme.palette.inkPrimary)

        Text("3 surreal topics · 9 turns · outspin your rival's wheel")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
      }

      // Opponent strategy selector (explicitly labeled for new players)
      VStack(alignment: .leading, spacing: 5) {
        Text("RIVAL STYLE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        HStack(spacing: 6) {
          ForEach(ComputerStrategy.allCases, id: \.self) { strategy in
            let isSelected = model.selectedStrategy == strategy
            Button {
              model.selectStrategy(strategy)
            } label: {
              Text(model.strategyDisplayName(strategy))
                .font(theme.typography.jewelBadge)
                .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(
                  isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                  in: RoundedRectangle(cornerRadius: 11)
                )
                .overlay {
                  RoundedRectangle(cornerRadius: 11)
                    .stroke(
                      isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                      lineWidth: isSelected ? 1.6 : 1
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.strategy.\(strategy.rawValue)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
      }

      // Primary CTA: Start Debate
      Button {
        model.startMatch()
      } label: {
        HStack(spacing: 8) {
          Text("Start Debate")
          Image(systemName: "arrow.right")
            .font(.subheadline.weight(.bold))
        }
        .font(theme.typography.actionButton)
        .foregroundStyle(theme.palette.inkOnDark)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(theme.palette.hudEspresso, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("home.startDebateButton")

      // Quiet secondary utility row: Alignment Quiz & Wardrobe
      HStack(spacing: 10) {
        Button {
          model.openAlignmentQuiz()
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "sparkles")
              .font(.caption.weight(.bold))
              .foregroundStyle(theme.palette.youGoldDeep)
            Text("Alignment Quiz")
          }
          .font(theme.typography.sliceMeta)
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(maxWidth: .infinity, minHeight: 42)
          .background(theme.palette.vellumElevated, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.quizButton")

        Button {
          model.openCustomizer()
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "theatermasks")
              .font(.caption.weight(.bold))
              .foregroundStyle(theme.palette.inkPrimary)
            Text("Wardrobe")
          }
          .font(theme.typography.sliceMeta)
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(maxWidth: .infinity, minHeight: 42)
          .background(theme.palette.vellumElevated, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.wardrobeButton")
      }
    }
    .padding(.horizontal, 18)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 16)
    .frame(maxWidth: .infinity)
    .background {
      UnevenRoundedRectangle(
        topLeadingRadius: theme.metrics.sheetCornerRadius,
        bottomLeadingRadius: 0,
        bottomTrailingRadius: 0,
        topTrailingRadius: theme.metrics.sheetCornerRadius
      )
      .fill(theme.palette.vellumSheet)
      .shadow(color: .black.opacity(0.08), radius: 14, y: -4)
      .ignoresSafeArea(edges: .bottom)
    }
  }
}
