import GameCore
import SwiftUI

/// Wardrobe Option A (`Slot Tabs + Tray`) with the Integrated Playbill Marquee Header.
/// Lets players freely mix-and-match all 9 independent candidate slots (`Head`, `Arms`, `Bottom`,
/// `Neck`, `Top`, `Hair`, `Hat`, `Glasses`, `Lapel`) with per-element custom color selectors
/// (curated archival + surreal pigments + inline Custom Ink Mixer clamped via `TintGamut`),
/// audition Celebrations, Reactions, and Dances live on stage, and try on Season Pass items
/// without overwriting owned parts.
public struct CustomizerView: View {
  private enum WardrobeSection: String, CaseIterable {
    case candidate
    case emotes
    case stage

    var title: String {
      switch self {
      case .candidate: "Candidate"
      case .emotes: "Emotes"
      case .stage: "Stage"
      }
    }
  }

  public let model: MatchFlowModel
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var selectedSection: WardrobeSection = .candidate
  @State private var selectedSlot: CandidatePartSlot = .head
  @State private var selectedEmoteSlot: CandidateEmoteSlot = .dance
  @State private var wardrobeBlinkCount: Int = 0
  @State private var isShowingColorMixer: Bool = false
  @State private var isShowingCurtainMixer: Bool = false
  @State private var previewLockedSignStyleId: String?

  // Inline Candidate Ink Mixer state (integer Hue / Richness / Tone clamped via TintGamut)
  @State private var mixerHue: Double = 220
  @State private var mixerSaturation: Double = 72
  @State private var mixerLightness: Double = 50

  // Inline Curtain Ink Mixer state (WCAG AAA >= 7.0:1 bimodal gamut clamped via TintGamut)
  @State private var curtainHue: Double = 160
  @State private var curtainSaturation: Double = 64
  @State private var curtainLightness: Double = 18
  @State private var curtainBandIsLight: Bool = false

  public init(model: MatchFlowModel, isActive: Bool = true) {
    self.model = model
    self.isActive = isActive
  }

  private var effectiveWardrobeStageLook: StageLook {
    var stage = model.activeWardrobeStageLook
    if let previewLockedSignStyleId {
      stage.signStyleId = previewLockedSignStyleId
    }
    return stage
  }

  private var effectiveLockedPreviewCount: Int {
    let baseCount = model.previewedLockedCount
    guard let previewLockedSignStyleId else { return baseCount }
    let modelSignOwned =
      StageCatalog.signStyle(id: model.activeWardrobeStageLook.signStyleId).map {
        PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: model.passEntitlements)
      } ?? true
    let localSignLocked =
      StageCatalog.signStyle(id: previewLockedSignStyleId).map {
        !PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: model.passEntitlements)
      } ?? false
    return baseCount + (modelSignOwned && localSignLocked ? 1 : 0)
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
          Button {
            previewLockedSignStyleId = nil
            model.closeCustomizer()
          } label: {
            HStack(spacing: 4) {
              Image(systemName: "chevron.left")
                .font(.caption.weight(.bold))
              Text("Done")
                .font(theme.typography.hudPill)
                .lineLimit(1)
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(
              Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.doneButton")
          .accessibilityLabel("Done customizing")
        } center: {
          Text("WARDROBE")
            .font(.system(.caption, design: .serif, weight: .bold))
            .tracking(1.6)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
        } trailing: {
          Button {
            model.cycleCustomizerPreviewPose()
          } label: {
            HStack(spacing: 5) {
              Text(model.customizerPreviewPose.rawValue.capitalized)
                .font(theme.typography.jewelBadge)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
              Image(systemName: "arrow.trianglehead.2.clockwise")
                .font(.caption2.weight(.bold))
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 11)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(
              Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.poseCycleButton")
          .accessibilityLabel(
            "Stage pose: \(model.customizerPreviewPose.rawValue), tap to cycle")
        }
        .zIndex(2)

        ZStack(alignment: .top) {
          let activeStage = effectiveWardrobeStageLook
          TheaterStageBackdrop(
            route: .customizer,
            showBoardFloor: false,
            dimmed: false,
            spotlightSide: .centerSolo,
            ignoresTopSafeArea: false,
            stageLook: activeStage,
            isActive: isActive
          )

          VStack(spacing: 0) {
            GeometryReader { stageProxy in
              let stageH = stageProxy.size.height
              let avatarH = min(
                max(138, stageH - (isCompactSE ? 54 : 26)),
                isRegular ? 500 : 326
              )

              ZStack(alignment: .bottom) {
                // Full-width stage apron IN FRONT OF the tucked-back curtains so floorboards & podiums ground cleanly
                StageFloorBand(
                  height: isRegular ? 58 : 44,
                  horizontalInset: 0,
                  stageThemeId: activeStage.resolvedThemeForRendering.id,
                  isFootlightsEnabled: activeStage.resolvedLightingForRendering.id
                    == StageCatalog.gildedFootlightsId,
                  lightingId: activeStage.resolvedLightingForRendering.id
                )

                AvatarView(
                  look: model.activeWardrobeLook,
                  pose: model.playerPose,
                  mirrored: true,
                  gaze: isShowingColorMixer
                    ? .pinwheel : (selectedSection == .stage ? .sideEye : .center),
                  shoutTriggerCount: model.playerShoutCount,
                  winTriggerCount: model.playerWinCount,
                  loseTriggerCount: model.playerLoseCount,
                  blinkTriggerCount: wardrobeBlinkCount,
                  isActive: isActive
                )
                .frame(height: avatarH)
                .padding(.bottom, isRegular ? 12 : 4)
              }
              .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
              .overlay(alignment: .bottomTrailing) {
                if selectedSection == .stage {
                  StagePodiumView(
                    podiumId: activeStage.resolvedPodiumForRendering.id,
                    height: max(84, avatarH * 0.42)
                  )
                  .padding(.trailing, isRegular ? 48 : (isCompactSE ? 14 : 20))
                  .padding(.bottom, isRegular ? 12 : 4)
                  .transition(.opacity)
                }
              }
              .overlay(alignment: .top) {
                // Independent top overlays: steady layout so toggling preview pill never shifts the sign
                ZStack(alignment: .top) {
                  if selectedSection == .stage {
                    StageSignBannerView(
                      signStyleId: activeStage.resolvedSignStyleForRendering.id,
                      title: "THE DEBATE FLOOR",
                      subtitle: isRegular
                        ? activeStage.resolvedSignStyleForRendering.shortLabel : nil,
                      curtainColor: activeStage.resolvedCurtainRGB,
                      isDarkBackdrop: activeStage.resolvedThemeForRendering.isDarkBackdrop,
                      compact: !isRegular
                    )
                    .padding(
                      .horizontal,
                      max(28, theme.curtainWidth(for: .customizer, containerWidth: w) + 8)
                    )
                    .padding(.top, isCompactSE ? 52 : 56)
                    .transition(.opacity)
                  }

                  if effectiveLockedPreviewCount > 0 {
                    lockedPreviewBanner
                      .padding(.horizontal, 14)
                      .padding(.top, isCompactSE ? 4 : 6)
                      .transition(.opacity)
                  }
                }
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            wardrobeSheet(isCompactSE: isCompactSE, isRegular: isRegular)
              .frame(maxWidth: contentMaxW)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

          if let errorMessage = model.errorMessage {
            SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
              .frame(maxWidth: contentMaxW)
              .padding(.horizontal, 16)
              .padding(.top, 8)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.16),
        value: effectiveLockedPreviewCount > 0
      )
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.16),
        value: selectedSection
      )
    }
    .onAppear {
      if model.previewedLockedStageCount > 0 {
        selectedSection = .stage
      } else if model.customizerPreviewPose == .dancing {
        selectedSection = .emotes
        selectedEmoteSlot = .dance
      } else if selectedSlot == .head,
        let firstLocked = model.previewedLockedPassItems.first(where: { $0.slot == .hat })
          ?? model.previewedLockedPassItems.first
      {
        selectedSlot = firstLocked.slot
      }
      syncMixerFromSelectedSlot()
      syncCurtainMixerFromStage()
    }
    .onChange(of: selectedSlot) { _, _ in
      syncMixerFromSelectedSlot()
      wardrobeBlinkCount += 1
    }
    .onChange(of: model.activeWardrobeLook) { _, _ in
      wardrobeBlinkCount += 1
    }
    .onChange(of: model.activeWardrobeStageLook) { _, newStage in
      wardrobeBlinkCount += 1
      syncCurtainMixerFromStage()
      Task { await StageArtAsset.prewarm(stageLook: newStage) }
    }
    .onChange(of: model.passEntitlements) { _, newEntitlements in
      if let previewId = previewLockedSignStyleId,
        let style = StageCatalog.signStyle(id: previewId),
        PassProgressEngine.isOwned(unlock: style.unlock, entitlements: newEntitlements)
      {
        selectSignStyle(style)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }

  // MARK: - Locked Pass Try-On Overlay Pill (Zero Layout Shift)

  private var lockedPreviewBanner: some View {
    let lockedCount = effectiveLockedPreviewCount
    let itemWord = lockedCount == 1 ? "item" : "items"
    let seasonTitle = PassCatalog.season1.title

    return HStack(spacing: 8) {
      Image(systemName: "sparkles")
        .font(.caption2.weight(.bold))
        .foregroundStyle(theme.palette.youGold)

      Text("Season 1 Preview · \(lockedCount) \(itemWord)")
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)

      Button {
        previewLockedSignStyleId = nil
        model.revertLockedWardrobePreview()
      } label: {
        Text("Revert")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 11)
          .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.hudEspresso, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.revertPreviewButton")
      .accessibilityLabel("Revert \(seasonTitle) preview items to owned wardrobe")
    }
    .padding(.leading, 12)
    .padding(.trailing, 2)
    .background(theme.palette.vellumElevated.opacity(0.96), in: Capsule())
    .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.70), lineWidth: 1.25))
    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    .fixedSize(horizontal: true, vertical: false)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("customizer.lockedPreviewBanner")
  }

  // MARK: - Option A Bottom Cotton-Paper Tray

  private func wardrobeSheet(isCompactSE: Bool, isRegular: Bool) -> some View {
    VStack(alignment: .leading, spacing: isCompactSE ? 8 : 11) {
      sectionSwitchRow

      switch selectedSection {
      case .candidate:
        slotTabsStrip
        if isShowingColorMixer {
          customInkMixerTray(isCompactSE: isCompactSE, isRegular: isRegular)
        } else {
          itemTrayGrid(isCompactSE: isCompactSE, isRegular: isRegular)
        }
        slotColorSwatchesRow(isCompactSE: isCompactSE)
      case .emotes:
        emoteTabsStrip
        emoteTrayGrid(isCompactSE: isCompactSE, isRegular: isRegular)
        emoteHintRow(isCompactSE: isCompactSE)
      case .stage:
        stagePreviewTray(isCompactSE: isCompactSE, isRegular: isRegular)
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, isCompactSE ? 12 : 16)
    .padding(.bottom, isCompactSE ? 10 : 14)
    .frame(maxWidth: .infinity)
    .editorialPaperSheet()
  }

  private var sectionSwitchRow: some View {
    HStack(spacing: 8) {
      ForEach(WardrobeSection.allCases, id: \.self) { section in
        let isSelected = selectedSection == section
        Button {
          selectedSection = section
          if section != .candidate {
            isShowingColorMixer = false
          }
          if section == .emotes {
            let previewPose: CandidatePose =
              switch selectedEmoteSlot {
              case .celebration: .victorious
              case .reaction: .shocked
              case .dance: .dancing
              }
            model.setCustomizerPreviewPose(previewPose)
          }
        } label: {
          Text(section.title)
            .font(theme.typography.sliceMeta)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected
                ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
              in: Capsule()
            )
            .overlay {
              Capsule().stroke(
                isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
              )
            }
            .shadow(color: .black.opacity(isSelected ? 0.14 : 0.0), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.tab.\(section.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  // MARK: - Candidate 9-Slot Strip, Item Tray & Inline Custom Ink Mixer

  private var slotTabsStrip: some View {
    let lockedSlots = Set(model.previewedLockedPassItems.map(\.slot))

    return ScrollViewReader { scrollProxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(CandidatePartSlot.wearableSlots, id: \.self) { slot in
            let isSelected = selectedSlot == slot
            let hasLockedPreview = lockedSlots.contains(slot)
            let customRGB = model.activeWardrobeLook.tintRGB(for: slot)

            Button {
              selectedSlot = slot
            } label: {
              HStack(spacing: 5) {
                Text(LeagueViewModel.slotDisplayName(slot))
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(
                    isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
                  )
                  .lineLimit(1)

                if let customRGB {
                  Circle()
                    .fill(theme.palette.color(forRGB: customRGB))
                    .frame(width: 8, height: 8)
                    .overlay(
                      Circle().stroke(
                        isSelected
                          ? theme.palette.controlSelectedTabInk : theme.palette.hairline,
                        lineWidth: 1
                      )
                    )
                    .accessibilityHidden(true)
                }
              }
              .padding(.horizontal, 12)
              .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
              .background(
                isSelected
                  ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
                in: Capsule()
              )
              .overlay {
                Capsule().stroke(
                  isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                  lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
                )
              }
              .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
              .overlay(alignment: .topTrailing) {
                if hasLockedPreview {
                  Circle()
                    .fill(theme.palette.youGold)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
                    .offset(x: -2, y: 2)
                }
              }
            }
            .buttonStyle(.plain)
            .id(slot)
            .accessibilityIdentifier("customizer.slot.\(slot.rawValue)")
            .accessibilityLabel(
              slotTabAccessibilityLabel(
                slot, hasLockedPreview: hasLockedPreview, customRGB: customRGB)
            )
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
        .padding(.vertical, 2)
        .padding(.trailing, 24)
      }
      .onAppear {
        scrollProxy.scrollTo(selectedSlot, anchor: .center)
      }
      .onChange(of: selectedSlot) { _, newSlot in
        if reduceMotion {
          scrollProxy.scrollTo(newSlot, anchor: .center)
        } else {
          withAnimation(.easeInOut(duration: 0.18)) {
            scrollProxy.scrollTo(newSlot, anchor: .center)
          }
        }
      }
    }
    .overlay(alignment: .trailing) {
      LinearGradient(
        colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
        startPoint: .leading,
        endPoint: .trailing
      )
      .frame(width: 28)
      .allowsHitTesting(false)
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func itemTrayGrid(isCompactSE: Bool, isRegular: Bool) -> some View {
    let items = CosmeticCatalog.items(for: selectedSlot)
    let activeValue = model.activeWardrobeLook.value(for: selectedSlot)
    let columnCount = isRegular ? 4 : 3
    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount)
    let trayHeight: CGFloat = isCompactSE ? 106 : (isRegular ? 124 : 132)

    return ScrollView {
      LazyVGrid(columns: columns, spacing: 8) {
        ForEach(items, id: \.id) { item in
          let isSelected = activeValue == item.id
          itemTile(item: item, isSelected: isSelected)
        }
      }
      .padding(.vertical, 2)
    }
    .frame(height: trayHeight)
    .scrollIndicators(.visible)
    .accessibilityIdentifier("customizer.itemGrid.\(selectedSlot.rawValue)")
  }

  private func itemTile(item: CosmeticItem, isSelected: Bool) -> some View {
    let badgeText: String? =
      if item.unlock.isFreeBase {
        nil
      } else if item.unlock.isInstantPackage {
        "INSTANT"
      } else if let level = item.unlock.level {
        "LV \(level)"
      } else {
        "PASS"
      }

    let slotTintRGB = model.activeWardrobeLook.tintRGB(for: item.slot)

    return Button {
      model.selectPart(item.id, for: item.slot)
    } label: {
      VStack(spacing: 2) {
        Text(item.shortLabel)
          .font(theme.typography.sliceMeta)
          .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.74)

        if item.supportsCustomColor {
          Circle()
            .fill(
              slotTintRGB.map { theme.palette.color(forRGB: $0) }
                ?? theme.palette.accessoryColor(for: model.activeWardrobeLook.silkColor)
            )
            .frame(width: 6, height: 6)
            .overlay(Circle().stroke(theme.palette.hairline, lineWidth: 0.5))
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 8)
      .padding(.top, badgeText != nil ? 12 : 4)
      .padding(.bottom, 4)
      .frame(maxWidth: .infinity, minHeight: 54)
      .background(
        isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
        in: RoundedRectangle(cornerRadius: 12)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 12)
          .stroke(
            isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
            lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
          )
      }
      .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
      .overlay(alignment: .topTrailing) {
        if let badgeText {
          Text(badgeText)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.youGoldDeep)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(theme.palette.youGoldSurface, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
            .offset(x: -4, y: 3)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("customizer.\(item.slot.rawValue).\(item.id)")
    .accessibilityLabel(accessibilityLabel(for: item))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  /// Inline Custom Ink Mixer — swaps into the exact item-tray height (zero layout jump!).
  private func customInkMixerTray(isCompactSE: Bool, isRegular: Bool) -> some View {
    let trayHeight: CGFloat = isCompactSE ? 106 : (isRegular ? 124 : 132)
    let liveRGB = TintGamut.clampedRGB(
      hueDegrees: Int(mixerHue.rounded()),
      saturationPercent: Int(mixerSaturation.rounded()),
      lightnessPercent: Int(mixerLightness.rounded())
    )
    let slotName = LeagueViewModel.slotDisplayName(selectedSlot)

    return VStack(spacing: isCompactSE ? 6 : 8) {
      HStack(spacing: 8) {
        Circle()
          .fill(theme.palette.color(forRGB: liveRGB))
          .frame(width: 24, height: 24)
          .overlay(Circle().stroke(theme.palette.hudEspresso, lineWidth: 1.5))

        VStack(alignment: .leading, spacing: 1) {
          Text("\(slotName) Custom Ink · \(TintGamut.hexString(for: liveRGB))")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
          Text("Ink-guarded palette keeps linework crisp")
            .font(.caption2)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
        }

        Spacer(minLength: 4)

        if model.activeWardrobeLook.hasAnyCustomColor {
          Button {
            model.clearAllSlotColors()
            syncMixerFromSelectedSlot()
          } label: {
            Text("Reset All")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
              .padding(.horizontal, 8)
              .padding(.vertical, 6)
              .background(theme.palette.vellumElevated, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
              .frame(minHeight: theme.metrics.minTapTarget)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.mixer.resetAll")
        }

        Button {
          isShowingColorMixer = false
        } label: {
          Text("Items")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.palette.hudEspresso, in: Capsule())
            .frame(minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.mixer.doneButton")
      }

      HStack(spacing: 8) {
        Text("HUE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)
          .frame(width: 34, alignment: .leading)
        Slider(
          value: Binding(
            get: { mixerHue },
            set: { newValue in
              mixerHue = newValue
              applyMixerColor()
            }
          ),
          in: 0...359,
          step: 1
        )
        .tint(theme.palette.color(forRGB: liveRGB))
        .accessibilityIdentifier("customizer.mixer.hueSlider")
        .accessibilityLabel("\(slotName) ink hue")
        .accessibilityValue(
          "\(Int(mixerHue.rounded())) degrees, \(TintGamut.hexString(for: liveRGB))")
      }

      HStack(spacing: 10) {
        HStack(spacing: 6) {
          Text("TONE")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
          Slider(
            value: Binding(
              get: { mixerLightness },
              set: { newValue in
                mixerLightness = newValue
                applyMixerColor()
              }
            ),
            in: 28...76,
            step: 1
          )
          .tint(theme.palette.hudEspresso)
          .accessibilityIdentifier("customizer.mixer.toneSlider")
          .accessibilityLabel("\(slotName) ink tone")
          .accessibilityValue("\(Int(mixerLightness.rounded())) percent")
        }

        HStack(spacing: 6) {
          Text("VIVID")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
          Slider(
            value: Binding(
              get: { mixerSaturation },
              set: { newValue in
                mixerSaturation = newValue
                applyMixerColor()
              }
            ),
            in: 15...92,
            step: 1
          )
          .tint(theme.palette.color(forRGB: liveRGB))
          .accessibilityIdentifier("customizer.mixer.vividSlider")
          .accessibilityLabel("\(slotName) ink vividness")
          .accessibilityValue("\(Int(mixerSaturation.rounded())) percent")
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(height: trayHeight)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("customizer.colorMixerTray")
  }

  /// Per-element custom color strip (always available on every wearable slot!).
  private func slotColorSwatchesRow(isCompactSE: Bool) -> some View {
    let activeRGB = model.activeWardrobeLook.tintRGB(for: selectedSlot)
    let swatchSize: CGFloat = isCompactSE ? 28 : 30
    let slotShort = LeagueViewModel.slotDisplayName(selectedSlot).uppercased()

    return HStack(spacing: 6) {
      Text(slotShort)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .frame(minWidth: 44, alignment: .leading)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: isCompactSE ? 2 : 4) {
          // 1. Original (Artist's Authored Palette)
          Button {
            model.selectSlotColor(nil, for: selectedSlot)
            isShowingColorMixer = false
          } label: {
            ZStack {
              Circle()
                .fill(theme.palette.vellumElevated)
                .frame(width: swatchSize, height: swatchSize)
              Image(systemName: "arrow.uturn.backward")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.inkPrimary)
            }
            .overlay {
              Circle().stroke(
                activeRGB == nil ? theme.palette.hudEspresso : theme.palette.hairline,
                lineWidth: activeRGB == nil ? 2.4 : 1
              )
            }
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.color.original")
          .accessibilityLabel("Original \(slotShort.lowercased()) color")
          .accessibilityAddTraits(activeRGB == nil ? .isSelected : [])

          // 2. Inline Custom Ink Mixer Toggle
          Button {
            isShowingColorMixer.toggle()
            if isShowingColorMixer {
              syncMixerFromSelectedSlot()
              if activeRGB == nil {
                applyMixerColor()
              }
            }
          } label: {
            ZStack {
              Circle()
                .fill(
                  AngularGradient(
                    colors: [
                      theme.palette.color(forRGB: 0xD93829),
                      theme.palette.color(forRGB: 0xD49A2A),
                      theme.palette.color(forRGB: 0x96B82E),
                      theme.palette.color(forRGB: 0x1FA3A8),
                      theme.palette.color(forRGB: 0x2855C7),
                      theme.palette.color(forRGB: 0xCF387A),
                      theme.palette.color(forRGB: 0xD93829),
                    ],
                    center: .center
                  )
                )
                .frame(width: swatchSize, height: swatchSize)
              Circle()
                .fill(theme.palette.vellumElevated)
                .frame(width: swatchSize * 0.56, height: swatchSize * 0.56)
              Image(systemName: "slider.horizontal.3")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.inkPrimary)
            }
            .overlay {
              Circle().stroke(
                isShowingColorMixer ? theme.palette.hudEspresso : theme.palette.hairline,
                lineWidth: isShowingColorMixer ? 2.4 : 1
              )
            }
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.color.mixButton")
          .accessibilityLabel("Mix custom ink color for \(slotShort.lowercased())")
          .accessibilityAddTraits(isShowingColorMixer ? .isSelected : [])

          // 3. Curated Editorial + Surrealist Swatches
          ForEach(CandidateColorSwatch.curatedSwatches) { swatch in
            let isSelected = activeRGB == swatch.rgb
            Button {
              model.selectSlotColor(swatch.rgb, for: selectedSlot)
              if let silkMatch = AccessoryPalette(rawValue: swatch.id) {
                model.selectSilkColor(silkMatch.rawValue)
              }
              syncMixerFromSelectedSlot()
            } label: {
              Circle()
                .fill(theme.palette.color(forRGB: swatch.rgb))
                .frame(width: swatchSize, height: swatchSize)
                .overlay {
                  Circle().stroke(
                    isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                    lineWidth: isSelected ? 2.5 : 1
                  )
                }
                .overlay {
                  if isSelected {
                    Image(systemName: "checkmark")
                      .font(.caption2.weight(.bold))
                      .foregroundStyle(theme.palette.contrastingInk(forRGB: swatch.rgb))
                  }
                }
                .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("customizer.color.\(swatch.id)")
            .accessibilityLabel("\(swatch.displayName) color for \(slotShort.lowercased())")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
        .padding(.trailing, 18)
      }
      .overlay(alignment: .trailing) {
        LinearGradient(
          colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: 22)
        .allowsHitTesting(false)
      }
    }
  }

  // MARK: - Emotes Section (Celebrations, Reactions, Dances)

  private var emoteTabsStrip: some View {
    let lockedEmoteSlots = Set(model.previewedLockedPassEmotes.map(\.slot))

    return HStack(spacing: 8) {
      ForEach(CandidateEmoteSlot.allCases, id: \.self) { slot in
        let isSelected = selectedEmoteSlot == slot
        let hasLockedPreview = lockedEmoteSlots.contains(slot)

        Button {
          selectedEmoteSlot = slot
          let previewPose: CandidatePose =
            switch slot {
            case .celebration: .victorious
            case .reaction: .shocked
            case .dance: .dancing
            }
          model.setCustomizerPreviewPose(previewPose)
        } label: {
          Text(LeagueViewModel.emoteSlotDisplayName(slot))
            .font(theme.typography.jewelBadge)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected
                ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
              in: Capsule()
            )
            .overlay {
              Capsule().stroke(
                isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
              )
            }
            .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
            .overlay(alignment: .topTrailing) {
              if hasLockedPreview {
                Circle()
                  .fill(theme.palette.youGold)
                  .frame(width: 8, height: 8)
                  .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
                  .offset(x: -6, y: 4)
              }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.emoteSlot.\(slot.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func emoteTrayGrid(isCompactSE: Bool, isRegular: Bool) -> some View {
    let emotes = CosmeticCatalog.emotes(for: selectedEmoteSlot)
    let activeId = model.activeWardrobeLook.emoteValue(for: selectedEmoteSlot)
    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    let trayHeight: CGFloat = isCompactSE ? 106 : (isRegular ? 124 : 132)

    return ScrollView {
      LazyVGrid(columns: columns, spacing: 8) {
        ForEach(emotes, id: \.id) { emote in
          let isSelected = activeId == emote.id
          emoteTile(emote: emote, isSelected: isSelected)
        }
      }
      .padding(.vertical, 2)
    }
    .frame(height: trayHeight)
    .accessibilityIdentifier("customizer.emoteGrid.\(selectedEmoteSlot.rawValue)")
  }

  private func emoteTile(emote: EmoteItem, isSelected: Bool) -> some View {
    let badgeText: String? =
      if emote.unlock.isFreeBase {
        nil
      } else if emote.unlock.isInstantPackage {
        "INSTANT"
      } else if emote.unlock.isCapstone {
        "LV 11 ★"
      } else if let level = emote.unlock.level {
        "LV \(level)"
      } else {
        "PASS"
      }

    return Button {
      model.selectEmote(emote.id, for: emote.slot)
    } label: {
      VStack(spacing: 4) {
        Image(systemName: emoteSymbol(for: emote.slot))
          .font(.callout.weight(.semibold))
          .foregroundStyle(isSelected ? theme.palette.youGoldDeep : theme.palette.inkSecondary)

        Text(emote.shortLabel)
          .font(theme.typography.sliceMeta)
          .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .padding(.horizontal, 8)
      .padding(.top, badgeText != nil ? 14 : 8)
      .padding(.bottom, 8)
      .frame(maxWidth: .infinity, minHeight: 74)
      .background(
        isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
        in: RoundedRectangle(cornerRadius: 12)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 12)
          .stroke(
            isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
            lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
          )
      }
      .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
      .overlay(alignment: .topTrailing) {
        if let badgeText {
          Text(badgeText)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.youGoldDeep)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(theme.palette.youGoldSurface, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
            .offset(x: -4, y: 3)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("customizer.emote.\(emote.slot.rawValue).\(emote.id)")
    .accessibilityLabel("\(emote.displayName), \(emoteAccessibilitySuffix(for: emote.unlock))")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func emoteHintRow(isCompactSE: Bool) -> some View {
    let hintText: String =
      switch selectedEmoteSlot {
      case .celebration: "Plays when you win a debate or flourish on the podium."
      case .reaction: "Plays when a surprise reveal catches you off-guard."
      case .dance: "Plays live on stage & during victory encores."
      }

    return HStack(spacing: 8) {
      Image(systemName: "play.circle.fill")
        .font(.subheadline)
        .foregroundStyle(theme.palette.youGold)
      Text(hintText)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
      Spacer(minLength: 0)
    }
    .frame(minHeight: theme.metrics.minTapTarget)
  }

  // MARK: - Stage & UI/UX Theme Section (Modular Slots, Curtain AAA Dye, Sign Styles & Full Sets)

  private func stagePreviewTray(isCompactSE: Bool, isRegular: Bool) -> some View {
    let trayHeight: CGFloat = isCompactSE ? 214 : (isRegular ? 238 : 246)
    let activeStage = effectiveWardrobeStageLook

    return ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        stagePresetRow(activeStage: activeStage)

        stageCurtainColorRow(activeStage: activeStage, isCompactSE: isCompactSE)

        stageSignStyleRow(activeStage: activeStage)

        stagePartRow(
          header: "THEATER STAGE (YOUR VIEW)",
          options: StageCatalog.allThemes.map { ($0.id, $0.shortLabel, $0.unlock) },
          activeId: activeStage.themeId,
          slot: .theme
        )

        stagePartRow(
          header: "UI PAPER & CHROME",
          options: StageCatalog.allChromes.map { ($0.id, $0.shortLabel, $0.unlock) },
          activeId: activeStage.chromeId,
          slot: .chrome
        )

        stagePartRow(
          header: "PINWHEEL FINISH",
          options: StageCatalog.allPinwheels.map { ($0.id, $0.shortLabel, $0.unlock) },
          activeId: activeStage.pinwheelId,
          slot: .pinwheel
        )

        stagePartRow(
          header: "PERSONAL PODIUM",
          options: StageCatalog.allPodiums.map { ($0.id, $0.shortLabel, $0.unlock) },
          activeId: activeStage.podiumId,
          slot: .podium
        )

        stagePartRow(
          header: "STAGE LIGHTING",
          options: StageCatalog.allLighting.map { ($0.id, $0.shortLabel, $0.unlock) },
          activeId: activeStage.lightingId,
          slot: .lighting
        )
      }
      .padding(.vertical, 2)
    }
    .frame(height: trayHeight)
    .accessibilityIdentifier("customizer.stageTray")
  }

  private func stagePresetRow(activeStage: StageLook) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Text("APPLY FULL SET")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)
        Spacer(minLength: 4)
        Text("Shown in your debates & profile showcase")
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }

      HStack(spacing: 6) {
        ForEach(StageCatalog.allPresets) { preset in
          let isExactMatch = activeStage == preset.look
          let isOwned = PassProgressEngine.isOwned(
            unlock: preset.unlock, entitlements: model.passEntitlements)
          let badgeText: String? =
            if preset.unlock.isFreeBase || isOwned {
              nil
            } else if preset.unlock.isCapstone {
              "LV 11 ★"
            } else if let level = preset.unlock.level {
              "LV \(level)"
            } else {
              "PASS"
            }

          Button {
            previewLockedSignStyleId = nil
            model.applyStagePreset(preset)
            syncCurtainMixerFromStage()
          } label: {
            Text(preset.shortLabel)
              .font(theme.typography.sliceMeta)
              .foregroundStyle(
                isExactMatch ? theme.palette.inkPrimary : theme.palette.inkSecondary
              )
              .lineLimit(1)
              .minimumScaleFactor(0.74)
              .padding(.horizontal, 6)
              .padding(.top, badgeText != nil ? 12 : 4)
              .padding(.bottom, 4)
              .frame(maxWidth: .infinity, minHeight: 50)
              .background(
                isExactMatch
                  ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
                in: RoundedRectangle(cornerRadius: 12)
              )
              .overlay {
                RoundedRectangle(cornerRadius: 12)
                  .stroke(
                    isExactMatch ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                    lineWidth: isExactMatch ? 2.0 : theme.metrics.hairlineWidth
                  )
              }
              .shadow(color: .black.opacity(isExactMatch ? 0.12 : 0.0), radius: 3, y: 1.5)
              .overlay(alignment: .topTrailing) {
                if let badgeText {
                  Text(badgeText)
                    .font(theme.typography.jewelBadge)
                    .foregroundStyle(theme.palette.youGoldDeep)
                    .fixedSize()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(theme.palette.youGoldSurface, in: Capsule())
                    .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
                    .offset(x: -4, y: 3)
                    .accessibilityHidden(true)
                }
              }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.stage.preset.\(preset.id)")
          .accessibilityLabel(
            "\(preset.displayName), applies full stage, sign style, and UI set"
          )
          .accessibilityAddTraits(isExactMatch ? .isSelected : [])
        }
      }
    }
  }

  /// Flexible Curtain Dye picker (12 curated AAA swatches + inline HSL mixer clamped via `TintGamut`).
  private func stageCurtainColorRow(activeStage: StageLook, isCompactSE: Bool) -> some View {
    let activeCurtainRGB = activeStage.resolvedCurtainRGB
    let swatchSize: CGFloat = isCompactSE ? 28 : 30

    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text("CURTAIN INK")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        Spacer(minLength: 4)

        if let activeCurtainRGB {
          let ratioText = formattedContrastRatio(forCurtainRGB: activeCurtainRGB)
          let previewSuffix = model.previewedLockedStageCount > 0 ? " · Preview" : ""
          Text("\(TintGamut.hexString(for: activeCurtainRGB)) · AAA \(ratioText)\(previewSuffix)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.winEmerald)
            .lineLimit(1)
            .minimumScaleFactor(0.74)
            .accessibilityLabel(
              "Custom curtain ink \(TintGamut.hexString(for: activeCurtainRGB)), WCAG AAA contrast \(ratioText)\(model.previewedLockedStageCount > 0 ? ", previewing on locked Pass stage" : "")"
            )
        } else {
          Text(
            model.previewedLockedStageCount > 0
              ? "Previewing on Pass stage · AAA guaranteed"
              : "Theme native drapes · AAA guaranteed"
          )
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
        }
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: isCompactSE ? 2 : 4) {
          // 1. Reset to Theme Native Curtains
          Button {
            selectCurtainColor(nil)
            isShowingCurtainMixer = false
          } label: {
            ZStack {
              Circle()
                .fill(theme.palette.vellumElevated)
                .frame(width: swatchSize, height: swatchSize)
              Image(systemName: "arrow.uturn.backward")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.inkPrimary)
            }
            .overlay {
              Circle().stroke(
                activeCurtainRGB == nil ? theme.palette.hudEspresso : theme.palette.hairline,
                lineWidth: activeCurtainRGB == nil ? 2.4 : 1
              )
            }
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.stage.curtainColor.native")
          .accessibilityLabel("Theme native curtain color")
          .accessibilityAddTraits(activeCurtainRGB == nil ? .isSelected : [])

          // 2. Toggle Custom Curtain Ink Mixer (opening never mutates native drapes until edited)
          Button {
            isShowingCurtainMixer.toggle()
            if isShowingCurtainMixer {
              syncCurtainMixerFromStage()
            }
          } label: {
            ZStack {
              Circle()
                .fill(
                  AngularGradient(
                    colors: [
                      theme.palette.color(forRGB: 0x6A1624),
                      theme.palette.color(forRGB: 0xE0C16A),
                      theme.palette.color(forRGB: 0x104A38),
                      theme.palette.color(forRGB: 0x0E4652),
                      theme.palette.color(forRGB: 0x182E6B),
                      theme.palette.color(forRGB: 0x481B5C),
                      theme.palette.color(forRGB: 0x6A1624),
                    ],
                    center: .center
                  )
                )
                .frame(width: swatchSize, height: swatchSize)
              Circle()
                .fill(theme.palette.vellumElevated)
                .frame(width: swatchSize * 0.56, height: swatchSize * 0.56)
              Image(systemName: "slider.horizontal.3")
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.inkPrimary)
            }
            .overlay {
              Circle().stroke(
                isShowingCurtainMixer ? theme.palette.hudEspresso : theme.palette.hairline,
                lineWidth: isShowingCurtainMixer ? 2.4 : 1
              )
            }
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.stage.curtainColor.mixButton")
          .accessibilityLabel("Open custom curtain ink mixer")
          .accessibilityAddTraits(isShowingCurtainMixer ? .isSelected : [])

          // 3. 12 Curated WCAG AAA Theatrical Curtain Dye Swatches
          ForEach(CandidateColorSwatch.curatedCurtainSwatches) { swatch in
            let isSelected = activeCurtainRGB == swatch.rgb
            let ratioText = formattedContrastRatio(forCurtainRGB: swatch.rgb)
            Button {
              selectCurtainColor(swatch.rgb)
              syncCurtainMixerFromStage()
            } label: {
              Circle()
                .fill(theme.palette.color(forRGB: swatch.rgb))
                .frame(width: swatchSize, height: swatchSize)
                .overlay {
                  Circle().stroke(
                    isSelected ? theme.palette.hudEspresso : theme.palette.hairline,
                    lineWidth: isSelected ? 2.5 : 1
                  )
                }
                .overlay {
                  if isSelected {
                    Image(systemName: "checkmark")
                      .font(.caption2.weight(.bold))
                      .foregroundStyle(theme.palette.curtainContrastingInk(forRGB: swatch.rgb))
                  }
                }
                .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("customizer.stage.curtainColor.\(swatch.id)")
            .accessibilityLabel("\(swatch.displayName) curtain ink, WCAG AAA \(ratioText) contrast")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
        .padding(.trailing, 18)
      }
      .overlay(alignment: .trailing) {
        LinearGradient(
          colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: 22)
        .allowsHitTesting(false)
      }

      if isShowingCurtainMixer {
        curtainInkMixerCard
      }
    }
  }

  private var curtainInkMixerCard: some View {
    let toneRange: ClosedRange<Double> = curtainBandIsLight ? 64...84 : 12...28
    let clampedTone = min(toneRange.upperBound, max(toneRange.lowerBound, curtainLightness))
    let liveRGB = TintGamut.clampedCurtainRGB(
      hueDegrees: Int(curtainHue.rounded()),
      saturationPercent: Int(curtainSaturation.rounded()),
      lightnessPercent: Int(clampedTone.rounded())
    )
    let ratioText = formattedContrastRatio(forCurtainRGB: liveRGB)
    let inkLabel = TintGamut.curtainUsesLightInk(for: liveRGB) ? "Light Ink" : "Dark Ink"

    return VStack(spacing: 6) {
      HStack(spacing: 8) {
        Text("Aa")
          .font(theme.typography.hudPill)
          .foregroundStyle(theme.palette.curtainContrastingInk(forRGB: liveRGB))
          .frame(width: 34, height: 24)
          .background(theme.palette.color(forRGB: liveRGB), in: Capsule())
          .overlay(Capsule().stroke(theme.palette.hudEspresso, lineWidth: 1.2))
          .accessibilityHidden(true)

        Text("AAA \(ratioText) · \(inkLabel)")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)

        Spacer(minLength: 4)

        Button {
          isShowingCurtainMixer = false
        } label: {
          Text("Done")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 10)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.hudEspresso, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.stage.curtainMixer.doneButton")
        .accessibilityLabel("Close custom curtain ink mixer")
      }

      // Bimodal WCAG AAA Tone Band switcher so VoiceOver and touch users jump smoothly across the dead zone
      HStack(spacing: 6) {
        curtainBandButton(title: "Dark Velvet", isLightBand: false)
        curtainBandButton(title: "Light Drape", isLightBand: true)
      }

      HStack(spacing: 8) {
        Text("HUE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)
          .frame(width: 34, alignment: .leading)
        Slider(
          value: Binding(
            get: { curtainHue },
            set: { newValue in
              curtainHue = newValue
              applyCurtainMixerColor()
            }
          ),
          in: 0...359,
          step: 1
        )
        .tint(theme.palette.color(forRGB: liveRGB))
        .accessibilityIdentifier("customizer.stage.curtainMixer.hueSlider")
        .accessibilityLabel("Curtain ink hue")
        .accessibilityValue(
          "\(Int(curtainHue.rounded())) degrees, \(TintGamut.hexString(for: liveRGB))"
        )
      }

      HStack(spacing: 10) {
        HStack(spacing: 6) {
          Text("TONE")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
          Slider(
            value: Binding(
              get: { clampedTone },
              set: { newValue in
                curtainLightness = newValue
                applyCurtainMixerColor()
              }
            ),
            in: toneRange,
            step: 1
          )
          .tint(theme.palette.hudEspresso)
          .accessibilityIdentifier("customizer.stage.curtainMixer.toneSlider")
          .accessibilityLabel(curtainBandIsLight ? "Light drape tone" : "Dark velvet tone")
          .accessibilityValue(
            "\(Int(clampedTone.rounded())) percent, \(inkLabel), contrast \(ratioText)"
          )
        }

        HStack(spacing: 6) {
          Text("VIVID")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
          Slider(
            value: Binding(
              get: { curtainSaturation },
              set: { newValue in
                curtainSaturation = newValue
                applyCurtainMixerColor()
              }
            ),
            in: 10...88,
            step: 1
          )
          .tint(theme.palette.color(forRGB: liveRGB))
          .accessibilityIdentifier("customizer.stage.curtainMixer.vividSlider")
          .accessibilityLabel("Curtain ink vividness")
          .accessibilityValue("\(Int(curtainSaturation.rounded())) percent")
        }
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("customizer.stage.curtainMixerCard")
  }

  private func curtainBandButton(title: String, isLightBand: Bool) -> some View {
    let isSelected = curtainBandIsLight == isLightBand
    return Button {
      curtainBandIsLight = isLightBand
      curtainLightness = isLightBand ? 74 : 20
      applyCurtainMixerColor()
    } label: {
      Text(title)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(
          isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
        )
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background(
          isSelected ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
          in: Capsule()
        )
        .overlay(
          Capsule().stroke(
            isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
            lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
          )
        )
        .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(
      "customizer.stage.curtainMixer.band.\(isLightBand ? "light" : "dark")"
    )
    .accessibilityLabel("\(title) WCAG AAA band")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  /// Unlockable Debate Sign & Banner Style row (`Hanging Sign`, `Pleated Curtain`, `Marquee Banner`).
  private func stageSignStyleRow(activeStage: StageLook) -> some View {
    let activeId = activeStage.signStyleId

    return VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Text("DEBATE SIGN STYLE")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        if StageCatalog.signStyle(id: activeId) == nil {
          Text("Update to see")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.loseCrimson)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.loseCrimson.opacity(0.6), lineWidth: 0.8))
        }
      }

      HStack(spacing: 6) {
        ForEach(StageCatalog.allSignStyles) { style in
          let isSelected = activeId == style.id
          let isOwned = PassProgressEngine.isOwned(
            unlock: style.unlock, entitlements: model.passEntitlements)
          let badgeText: String? =
            if style.unlock.isFreeBase || isOwned {
              nil
            } else if let level = style.unlock.level {
              "LV \(level)"
            } else {
              "PASS"
            }
          let unlockSpoken: String =
            if style.unlock.isFreeBase || isOwned {
              "Unlocked"
            } else if let level = style.unlock.level {
              "Pass 1, Level \(level), preview only"
            } else {
              "Pass 1 unlock, preview only"
            }

          Button {
            selectSignStyle(style)
          } label: {
            Text(style.shortLabel)
              .font(theme.typography.sliceMeta)
              .foregroundStyle(
                isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary
              )
              .lineLimit(1)
              .minimumScaleFactor(0.74)
              .padding(.horizontal, 6)
              .padding(.top, badgeText != nil ? 12 : 4)
              .padding(.bottom, 4)
              .frame(maxWidth: .infinity, minHeight: 50)
              .background(
                isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
                in: RoundedRectangle(cornerRadius: 12)
              )
              .overlay {
                RoundedRectangle(cornerRadius: 12)
                  .stroke(
                    isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                    lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
                  )
              }
              .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
              .overlay(alignment: .topTrailing) {
                if let badgeText {
                  Text(badgeText)
                    .font(theme.typography.jewelBadge)
                    .foregroundStyle(theme.palette.youGoldDeep)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(theme.palette.youGoldSurface, in: Capsule())
                    .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
                    .offset(x: -4, y: 3)
                    .accessibilityHidden(true)
                }
              }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.stage.signStyle.\(style.id)")
          .accessibilityLabel("\(style.displayName), \(unlockSpoken)")
          .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
      }
    }
  }

  private func stagePartRow(
    header: String,
    options: [(id: String, label: String, unlock: CosmeticUnlock)],
    activeId: String,
    slot: StagePartSlot
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Text(header)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        if !options.contains(where: { $0.id == activeId }) {
          Text("Update to see")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.loseCrimson)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.loseCrimson.opacity(0.6), lineWidth: 0.8))
        }
      }

      let useCornerMark = options.count > 2
      HStack(spacing: useCornerMark ? 6 : 8) {
        ForEach(options, id: \.id) { opt in
          let isSelected = activeId == opt.id
          let isOwned = PassProgressEngine.isOwned(
            unlock: opt.unlock, entitlements: model.passEntitlements)
          let badgeText: String? =
            if opt.unlock.isFreeBase || isOwned {
              nil
            } else if opt.unlock.isCapstone {
              "LV 11 ★"
            } else if let level = opt.unlock.level {
              "LV \(level)"
            } else {
              "PASS"
            }
          let unlockSpoken: String =
            if opt.unlock.isFreeBase || isOwned {
              "Unlocked"
            } else if opt.unlock.isCapstone {
              "Pass 1 Capstone, Level 11, preview only"
            } else if let level = opt.unlock.level {
              "Pass 1, Level \(level), preview only"
            } else {
              "Pass 1 Instant Package, preview only"
            }

          Button {
            model.selectStagePart(opt.id, for: slot)
          } label: {
            Group {
              if useCornerMark {
                Text(opt.label)
                  .font(theme.typography.sliceMeta)
                  .foregroundStyle(
                    isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary
                  )
                  .lineLimit(1)
                  .minimumScaleFactor(0.74)
                  .padding(.horizontal, 6)
                  .padding(.top, badgeText != nil ? 12 : 4)
                  .padding(.bottom, 4)
                  .frame(maxWidth: .infinity, minHeight: 50)
              } else {
                HStack(spacing: 6) {
                  Text(opt.label)
                    .font(theme.typography.sliceMeta)
                    .foregroundStyle(
                      isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                  Spacer(minLength: 4)

                  if let badgeText {
                    Text(badgeText)
                      .font(theme.typography.jewelBadge)
                      .foregroundStyle(theme.palette.youGoldDeep)
                      .padding(.horizontal, 6)
                      .padding(.vertical, 2)
                      .background(theme.palette.youGoldSurface, in: Capsule())
                      .overlay(
                        Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
                  }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              }
            }
            .background(
              isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
              in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay {
              RoundedRectangle(cornerRadius: 12)
                .stroke(
                  isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                  lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
                )
            }
            .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
            .overlay(alignment: .topTrailing) {
              if useCornerMark, let badgeText {
                Text(badgeText)
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .padding(.horizontal, 5)
                  .padding(.vertical, 1)
                  .background(theme.palette.youGoldSurface, in: Capsule())
                  .overlay(Capsule().stroke(theme.palette.youGold.opacity(0.65), lineWidth: 0.8))
                  .offset(x: -4, y: 3)
                  .accessibilityHidden(true)
              }
            }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.stage.\(slot.rawValue).\(opt.id)")
          .accessibilityLabel("\(opt.label), \(unlockSpoken)")
          .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
      }
    }
  }

  // MARK: - Helpers

  private func syncMixerFromSelectedSlot() {
    let rgb =
      model.activeWardrobeLook.tintRGB(for: selectedSlot)
      ?? AccessoryPalette(rawValue: model.activeWardrobeLook.silkColor)?.rgb
      ?? 0x2855C7
    let hsl = TintGamut.hsl(of: rgb)
    mixerHue = Double(hsl.hue)
    mixerSaturation = Double(max(15, min(92, hsl.saturation)))
    mixerLightness = Double(max(28, min(76, hsl.lightness)))
  }

  private func applyMixerColor() {
    let rgb = TintGamut.clampedRGB(
      hueDegrees: Int(mixerHue.rounded()),
      saturationPercent: Int(mixerSaturation.rounded()),
      lightnessPercent: Int(mixerLightness.rounded())
    )
    model.selectSlotColor(rgb, for: selectedSlot)
  }

  private func syncCurtainMixerFromStage() {
    let rgb = effectiveWardrobeStageLook.resolvedCurtainRGB ?? 0x104A38
    let hsl = TintGamut.hsl(of: rgb)
    let isLightBand = !TintGamut.curtainUsesLightInk(for: rgb)
    curtainBandIsLight = isLightBand
    curtainHue = Double(hsl.hue)
    curtainSaturation = Double(max(10, min(88, hsl.saturation)))
    curtainLightness =
      isLightBand
      ? Double(max(64, min(84, hsl.lightness)))
      : Double(max(12, min(28, hsl.lightness)))
  }

  private func applyCurtainMixerColor() {
    let toneRange: ClosedRange<Double> = curtainBandIsLight ? 64...84 : 12...28
    let clampedTone = min(toneRange.upperBound, max(toneRange.lowerBound, curtainLightness))
    let rgb = TintGamut.clampedCurtainRGB(
      hueDegrees: Int(curtainHue.rounded()),
      saturationPercent: Int(curtainSaturation.rounded()),
      lightnessPercent: Int(clampedTone.rounded())
    )
    selectCurtainColor(rgb)
  }

  private func selectCurtainColor(_ rgb: Int?) {
    let resolution = StageWardrobePersistenceGuard.stageLookForCurtainChange(
      activeStage: model.activeWardrobeStageLook,
      savedStage: model.playerStageLook,
      newCurtainRGB: rgb,
      entitlements: model.passEntitlements
    )
    if let lockedSign = resolution.previewLockedSignStyleId {
      previewLockedSignStyleId = lockedSign
    }
    model.applyStagePreset(
      StagePreset(
        id: "curtain_color",
        displayName: "Custom Curtain Ink",
        shortLabel: "Curtain",
        look: resolution.stageLookForPreset,
        unlock: .baseFree
      )
    )
  }

  private func selectSignStyle(_ style: StageSignStyleItem) {
    let isOwned = PassProgressEngine.isOwned(
      unlock: style.unlock, entitlements: model.passEntitlements)
    if isOwned {
      previewLockedSignStyleId = nil
      var updated = model.activeWardrobeStageLook
      updated.signStyleId = style.id
      model.applyStagePreset(
        StagePreset(
          id: "sign_style.\(style.id)",
          displayName: style.displayName,
          shortLabel: style.shortLabel,
          look: updated,
          unlock: style.unlock
        )
      )
    } else {
      previewLockedSignStyleId = style.id
    }
  }

  private func formattedContrastRatio(forCurtainRGB rgb: Int) -> String {
    let clamped = TintGamut.clampCurtainRGB(rgb)
    let ink = TintGamut.curtainContrastingInkRGB(for: clamped)
    let milli = TintGamut.wcagContrastMilli(fg: ink, bg: clamped)
    let whole = milli / 1000
    let tenths = (milli % 1000) / 100
    return "\(whole).\(tenths):1"
  }

  private func emoteSymbol(for slot: CandidateEmoteSlot) -> String {
    switch slot {
    case .celebration: "sparkles"
    case .reaction: "exclamationmark.bubble"
    case .dance: "music.note"
    }
  }

  private func slotTabAccessibilityLabel(
    _ slot: CandidatePartSlot,
    hasLockedPreview: Bool,
    customRGB: Int?
  ) -> String {
    var parts = [LeagueViewModel.slotDisplayName(slot)]
    if let customRGB {
      parts.append("tinted \(TintGamut.hexString(for: customRGB))")
    }
    if hasLockedPreview {
      parts.append("previewing Pass item")
    }
    return parts.joined(separator: ", ")
  }

  private func accessibilityLabel(for item: CosmeticItem) -> String {
    "\(item.displayName), \(emoteAccessibilitySuffix(for: item.unlock))"
  }

  private func emoteAccessibilitySuffix(for unlock: CosmeticUnlock) -> String {
    if unlock.isFreeBase {
      return "free base item"
    }
    if unlock.isInstantPackage {
      return "Season 1 Instant Opening Night unlock preview"
    }
    if let level = unlock.level {
      return "Season 1 Level \(level) unlock preview"
    }
    return "Season Pass unlock preview"
  }
}

/// Pure persistence guard ensuring an unowned `signStyleId` from a locked stage preset preview
/// is never accidentally persisted into `playerStageLook` when editing the free `curtainColor`.
public enum StageWardrobePersistenceGuard {
  public struct CurtainChangeResolution: Equatable, Sendable {
    public let stageLookForPreset: StageLook
    public let previewLockedSignStyleId: String?
  }

  public static func stageLookForCurtainChange(
    activeStage: StageLook,
    savedStage: StageLook,
    newCurtainRGB: Int?,
    entitlements: [String: PassEntitlement]
  ) -> CurtainChangeResolution {
    var updated = activeStage
    updated.curtainColor = newCurtainRGB.map { TintGamut.clampCurtainRGB($0) }

    let activeSignOwned =
      StageCatalog.signStyle(id: updated.signStyleId).map {
        PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: entitlements)
      } ?? false

    if activeSignOwned {
      return CurtainChangeResolution(stageLookForPreset: updated, previewLockedSignStyleId: nil)
    }

    let lockedPreviewId = updated.signStyleId
    let savedSignOwned =
      StageCatalog.signStyle(id: savedStage.signStyleId).map {
        PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: entitlements)
      } ?? false
    updated.signStyleId = savedSignOwned ? savedStage.signStyleId : StageCatalog.hangingSignId
    return CurtainChangeResolution(
      stageLookForPreset: updated,
      previewLockedSignStyleId: lockedPreviewId
    )
  }
}
