import GameCore
import SwiftUI

/// Dressing Room / Wardrobe Customizer: lets the player switch Archetype (`boar`, `octopus`,
/// `vulture`, `elephant`), Accessory (`top_hat`, `bowler`, `slicked_part`, `opera_glasses`,
/// `carnation`), and Silk Tint (`vermilion`, `gold`, `cobalt`, `emerald`, `plum`, `ivory`)
/// while auditioning all 7 Rive acting poses live with zero rebuilds on accessory/color swaps.
public struct CustomizerView: View {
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

      ZStack(alignment: .top) {
        TheaterStageBackdrop(
          route: .customizer,
          showBoardFloor: false,
          dimmed: false,
          spotlightSide: .centerSolo
        )

        VStack(spacing: 0) {
          topHeader
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, isCompactSE ? 4 : 8)

          GeometryReader { stageProxy in
            let stageH = stageProxy.size.height
            let avatarH = min(max(150, stageH - 28), isRegular ? 520 : 340)

            ZStack(alignment: .bottom) {
              StageFloorBand(
                height: isRegular ? 58 : 42,
                horizontalInset: theme.curtainWidth(for: .customizer, containerWidth: w)
              )

              AvatarView(
                look: model.playerLook,
                pose: model.playerPose,
                mirrored: true,
                shoutTriggerCount: model.playerShoutCount,
                winTriggerCount: model.playerWinCount,
                loseTriggerCount: model.playerLoseCount
              )
              .frame(height: avatarH)
              .padding(.bottom, isRegular ? 12 : 4)
            }
            .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

          wardrobeSheet(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW)
        }
        .frame(width: w, height: h)

        if let errorMessage = model.errorMessage {
          SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, isCompactSE ? 58 : 70)
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }

  private var topHeader: some View {
    HStack {
      Button {
        model.closeCustomizer()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "chevron.left")
            .font(.caption.weight(.bold))
          Text("DONE")
            .font(theme.typography.hudPill)
        }
        .foregroundStyle(theme.palette.inkOnDark)
        .padding(.horizontal, 14)
        .frame(minHeight: theme.metrics.minTapTarget)
        .background(theme.palette.hudEspresso, in: Capsule())
        .overlay(Capsule().stroke(theme.palette.hudBorder, lineWidth: 1))
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.doneButton")

      Spacer(minLength: 8)

      Text("WARDROBE")
        .font(.system(.caption, design: .serif, weight: .bold))
        .tracking(1.6)
        .foregroundStyle(theme.palette.youGoldSurface)
        .accessibilityAddTraits(.isHeader)
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func wardrobeSheet(isCompactSE: Bool) -> some View {
    VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
      // 1. Species Archetype row
      VStack(alignment: .leading, spacing: 6) {
        Text("CANDIDATE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        HStack(spacing: 8) {
          ForEach(CandidateLook.faces, id: \.self) { face in
            let isSelected = model.playerLook.face == face
            Button {
              model.selectArchetype(face: face)
            } label: {
              Text(face.capitalized)
                .font(theme.typography.sliceMeta)
                .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(
                  isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                  in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay {
                  RoundedRectangle(cornerRadius: 12)
                    .stroke(
                      isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                      lineWidth: isSelected ? 1.8 : 1
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("customizer.face.\(face)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
      }

      // 2. Live-swappable 5-Accessory row (unified Gold active selection token!)
      VStack(alignment: .leading, spacing: 6) {
        Text("ACCESSORY")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        HStack(spacing: 6) {
          ForEach(CandidateLook.accessories, id: \.self) { acc in
            let isSelected = model.playerLook.accessory == acc
            Button {
              model.selectAccessory(acc)
            } label: {
              Text(shortAccessoryLabel(acc))
                .font(theme.typography.jewelBadge)
                .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .padding(.horizontal, 4)
                .background(
                  isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                  in: Capsule()
                )
                .overlay {
                  Capsule()
                    .stroke(
                      isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                      lineWidth: isSelected ? 1.8 : 1
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("customizer.accessory.\(acc)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
      }

      // 3. Live-tinted 6-Color Silk Swatches
      VStack(alignment: .leading, spacing: 6) {
        Text("SILK TINT")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        HStack(spacing: 12) {
          ForEach(CandidateLook.accessoryColors, id: \.self) { colorName in
            let isSelected = model.playerLook.accessoryColor == colorName
            Button {
              model.selectAccessoryColor(colorName)
            } label: {
              Circle()
                .fill(theme.palette.accessoryColor(for: colorName))
                .frame(width: 34, height: 34)
                .overlay {
                  Circle()
                    .stroke(
                      isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                      lineWidth: isSelected ? 3 : 1
                    )
                }
                .overlay {
                  if isSelected {
                    Image(systemName: "checkmark")
                      .font(.caption.weight(.bold))
                      .foregroundStyle(colorName == "ivory" ? theme.palette.inkPrimary : .white)
                  }
                }
            }
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityIdentifier("customizer.color.\(colorName)")
            .accessibilityLabel("\(colorName.capitalized) silk tint")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
          Spacer(minLength: 0)
        }
      }

      // 4. Live Pose Audition Strip (unified Gold active selection token + full stroke inset!)
      VStack(alignment: .leading, spacing: 6) {
        Text("STAGE POSE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 7) {
            ForEach(CandidatePose.allCases, id: \.self) { pose in
              let isSelected = model.customizerPreviewPose == pose
              Button {
                model.setCustomizerPreviewPose(pose)
              } label: {
                Text(pose.rawValue.capitalized)
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(
                    isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary
                  )
                  .padding(.horizontal, 12)
                  .padding(.vertical, 8)
                  .background(
                    isSelected ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                    in: Capsule()
                  )
                  .overlay {
                    Capsule()
                      .stroke(
                        isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                        lineWidth: isSelected ? 1.8 : 1
                      )
                  }
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("customizer.pose.\(pose.rawValue)")
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
          }
          .padding(.vertical, 4)
          .padding(.leading, 2)
          .padding(.trailing, 20)
        }
        .overlay(alignment: .trailing) {
          LinearGradient(
            colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
            startPoint: .leading,
            endPoint: .trailing
          )
          .frame(width: 24)
          .allowsHitTesting(false)
        }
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

  private func shortAccessoryLabel(_ raw: String) -> String {
    switch raw {
    case "top_hat": "Top Hat"
    case "bowler": "Bowler"
    case "slicked_part": "Pomade"
    case "opera_glasses": "Opera"
    case "carnation": "Carnation"
    default: raw.capitalized
    }
  }
}
