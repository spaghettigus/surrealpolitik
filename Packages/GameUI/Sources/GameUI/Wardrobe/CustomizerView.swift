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

  private enum WardrobeStageSection: String, CaseIterable {
    case fullSet
    case theme
    case signStyle
    case curtainInk
    case podium
    case lighting
    case chrome
    case pinwheel

    var title: String {
      switch self {
      case .fullSet: "Full Set"
      case .theme: "Theater Stage"
      case .signStyle: "Debate Sign"
      case .curtainInk: "Curtain Ink"
      case .podium: "Podium"
      case .lighting: "Lighting"
      case .chrome: "Paper Chrome"
      case .pinwheel: "Pinwheel Finish"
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
  @State private var selectedStageSection: WardrobeStageSection = .fullSet
  @State private var wardrobeBlinkCount: Int = 0
  @State private var isShowingColorMixer: Bool = false
  @State private var isShowingCurtainMixer: Bool = false
  @State private var previewLockedSignStyleId: String?
  @State private var previewStageGag: StageGagKind?
  @State private var previewStageGagCount: Int = 0
  @State private var debugFrozenGagProgress: Double?

  // Inline Option A Custom Ink Wheel + Tone & Shading state (clamped via TintGamut)
  @State private var mixerHue: Double = 220
  @State private var mixerWheelRadius: Double = 78
  @State private var mixerLightness: Double = 50
  @State private var mixerShadingHue: Double = 340
  @State private var mixerShadingAuto: Bool = true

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
              Text("DONE")
                .font(.system(.caption, design: .serif, weight: .bold))
                .tracking(0.8)
                .lineLimit(1)
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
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
          Menu {
            Section("1-Tap Archetypes (Free)") {
              ForEach(CandidateLook.archetypePresets) { preset in
                Button {
                  previewLockedSignStyleId = nil
                  isShowingColorMixer = false
                  model.applyArchetypePreset(preset)
                  syncMixerFromSelectedSlot()
                } label: {
                  Text(preset.displayName)
                }
                .accessibilityIdentifier("customizer.preset.\(preset.id)")
              }
            }
            Divider()
            Button {
              previewLockedSignStyleId = nil
              isShowingColorMixer = false
              model.randomizeUnhingedLook()
              syncMixerFromSelectedSlot()
            } label: {
              Label("Unhinged Randomize!", systemImage: "dice")
            }
            .accessibilityIdentifier("customizer.preset.unhinged")
          } label: {
            HStack(spacing: 5) {
              Text("PRESETS")
                .font(theme.typography.jewelBadge)
                .tracking(0.7)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
              Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 11)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.presetsMenu")
          .accessibilityLabel("Starter candidate presets and randomizer")
        }
        .zIndex(2)

        wardrobeStatusSubBar(isCompactSE: isCompactSE, contentMaxW: contentMaxW)
          .zIndex(2)

        ZStack(alignment: .top) {
          let activeStage = effectiveWardrobeStageLook
          let stageFloorH: CGFloat = isRegular ? 58 : 44
          let sideCurtainW: CGFloat =
            isRegular ? min(w * 0.15, 144) : (isCompactSE ? w * 0.145 : w * 0.155)

          // Calm Gazette paper backing beneath the lower tray (zero curtain bleed past floorboards on iPad)
          ZStack {
            theme.palette.vellumSheet
            if !theme.isDarkChrome, let grain = StageArtAsset.image(for: .cottonPaperGrain) {
              Image(uiImage: grain)
                .resizable(resizingMode: .tile)
                .opacity(theme.palette.paperGrainOpacity * 0.72)
            }
          }
          .ignoresSafeArea(edges: [.bottom, .horizontal])
          .allowsHitTesting(false)

          VStack(spacing: 0) {
            GeometryReader { stageProxy in
              let stageH = stageProxy.size.height
              let topHeadroom: CGFloat = selectedSection == .stage ? (isCompactSE ? 54 : 62) : 14
              let avatarH = min(
                max(138, stageH - topHeadroom),
                isRegular ? 500 : 326
              )

              ZStack(alignment: .bottom) {
                // Planes 1–3: Theater backdrop clipped cleanly at StageFloorBand top horizon seam
                TheaterStageBackdrop(
                  route: .customizer,
                  showBoardFloor: false,
                  floorHeight: stageFloorH,
                  dimmed: false,
                  spotlightSide: .centerSolo,
                  ignoresTopSafeArea: false,
                  stageLook: activeStage,
                  isActive: isActive
                )
                .frame(width: stageProxy.size.width, height: stageH)
                .clipped()

                // Plane 4: Full-width stage apron IN FRONT OF the tucked-back curtains + grounded wing shadows
                StageFloorBand(
                  height: stageFloorH,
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
                    height: max(80, avatarH * 0.42)
                  )
                  .padding(.trailing, isRegular ? 48 : (isCompactSE ? 14 : 20))
                  .padding(.bottom, isRegular ? 12 : 4)
                  .transition(.opacity)
                } else {
                  Button {
                    model.cycleCustomizerPreviewPose()
                  } label: {
                    HStack(spacing: 5) {
                      Text(model.customizerPreviewPose.rawValue.uppercased())
                        .font(theme.typography.jewelBadge)
                        .tracking(0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                      Image(systemName: "arrow.trianglehead.2.clockwise")
                        .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(theme.palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .frame(
                      minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget
                    )
                    .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
                  }
                  .buttonStyle(.plain)
                  .padding(.trailing, isRegular ? 24 : 12)
                  .padding(.bottom, isRegular ? 10 : 6)
                  .accessibilityIdentifier("customizer.poseCycleButton")
                  .accessibilityLabel(
                    "Stage pose: \(model.customizerPreviewPose.rawValue), tap to cycle")
                }
              }
              .overlay(alignment: .bottomLeading) {
                if selectedSection == .stage {
                  Button {
                    let all = StageGagKind.allCases
                    let next: StageGagKind =
                      if let current = previewStageGag, let idx = all.firstIndex(of: current) {
                        all[(idx + 1) % all.count]
                      } else {
                        .convictionClash
                      }
                    debugFrozenGagProgress = nil
                    previewStageGag = next
                    previewStageGagCount += 1
                  } label: {
                    HStack(spacing: 5) {
                      Text((previewStageGag?.shortLabel ?? "STAGE FX").uppercased())
                        .font(theme.typography.jewelBadge)
                        .tracking(0.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                      Image(systemName: "sparkles")
                        .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(theme.palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .frame(
                      minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget
                    )
                    .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
                  }
                  .buttonStyle(.plain)
                  .padding(.leading, isRegular ? 24 : 12)
                  .padding(.bottom, isRegular ? 10 : 6)
                  .accessibilityIdentifier("customizer.stageGagButton")
                  .accessibilityLabel("Preview living debate stage gag")
                  .transition(.opacity)
                } else if selectedSection == .candidate {
                  bodyBuildMenuButton(isRegular: isRegular)
                }
              }
              .overlay {
                if selectedSection == .stage {
                  StageGagOverlayView(
                    gag: previewStageGag,
                    triggerCount: previewStageGagCount,
                    isDarkBackdrop: activeStage.resolvedThemeForRendering.isDarkBackdrop,
                    isActive: isActive,
                    frozenProgress: debugFrozenGagProgress
                  )
                }
              }
              .overlay(alignment: .top) {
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
                  .padding(.horizontal, max(24, sideCurtainW + 8))
                  .padding(.top, isCompactSE ? 6 : 8)
                  .transition(.opacity)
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
      .animation(
        reduceMotion ? nil : .easeInOut(duration: 0.16),
        value: selectedStageSection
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
      #if DEBUG
        applyDebugWardrobeLaunchOverrides()
      #endif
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

  // MARK: - Steady Front-Page Gazette Sub-Bar (Zero Layout Jump, Zero Collision with Stage Sign)

  private func bodyBuildMenuButton(isRegular: Bool) -> some View {
    let activeBuild =
      CandidateBodyBuild(rawValue: model.activeWardrobeLook.resolvedBodyBuildForRendering)
      ?? .classic

    return Menu {
      Section("Body Build (Free)") {
        ForEach(CandidateBodyBuild.allCases, id: \.self) { build in
          Button {
            model.selectBodyBuild(build)
          } label: {
            if build == activeBuild {
              Label(build.displayName, systemImage: "checkmark")
            } else {
              Text(build.displayName)
            }
          }
          .accessibilityIdentifier("customizer.bodyBuild.\(build.rawValue)")
        }
      }
    } label: {
      HStack(spacing: 5) {
        Text(activeBuild.displayName.uppercased())
          .font(theme.typography.jewelBadge)
          .tracking(0.6)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
        Image(systemName: "chevron.up.chevron.down")
          .font(.caption2.weight(.bold))
      }
      .foregroundStyle(theme.palette.inkPrimary)
      .padding(.horizontal, 10)
      .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
      .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
    }
    .buttonStyle(.plain)
    .padding(.leading, isRegular ? 24 : 12)
    .padding(.bottom, isRegular ? 10 : 6)
    .accessibilityIdentifier("customizer.bodyBuildMenu")
    .accessibilityLabel("Body build: \(activeBuild.displayName), tap to switch")
    .transition(.opacity)
  }

  private func wardrobeStatusSubBar(isCompactSE: Bool, contentMaxW: CGFloat) -> some View {
    let lockedCount = effectiveLockedPreviewCount
    let savedUnmasteredCount = model.savedUnmasteredInkCount
    let itemWord = lockedCount == 1 ? "ITEM" : "ITEMS"
    let seasonTitle = PassCatalog.season1.title

    return VStack(spacing: 0) {
      HStack(spacing: 8) {
        if lockedCount > 0 {
          Image(systemName: "sparkles")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.youGoldDeep)
            .accessibilityHidden(true)

          let previewHeading: String =
            if model.previewedUnmasteredInkCount > 0
              && model.previewedLockedCount == model.previewedUnmasteredInkCount
            {
              "MASTERY PREVIEW · \(lockedCount) \(lockedCount == 1 ? "INK" : "INKS")"
            } else {
              "LOCKED PREVIEW · \(lockedCount) \(itemWord)"
            }
          Text(previewHeading)
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Spacer(minLength: 6)

          Button {
            previewLockedSignStyleId = nil
            model.revertLockedWardrobePreview()
          } label: {
            Text("REVERT")
              .font(theme.typography.jewelBadge)
              .tracking(0.7)
              .foregroundStyle(theme.palette.inkOnDark)
              .padding(.horizontal, 12)
              .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
              .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.revertPreviewButton")
          .accessibilityLabel("Revert \(seasonTitle) preview items to owned wardrobe")
        } else if savedUnmasteredCount > 0 {
          Image(systemName: "exclamationmark.triangle.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.youOxblood)
            .accessibilityHidden(true)

          Text(
            "UNMASTERED \(savedUnmasteredCount == 1 ? "INK" : "INKS") · \(savedUnmasteredCount) SAVED"
          )
          .font(theme.typography.jewelBadge)
          .tracking(0.6)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.74)

          Spacer(minLength: 6)

          Button {
            model.resetSavedUnmasteredInks()
          } label: {
            Text("RESET INKS")
              .font(theme.typography.jewelBadge)
              .tracking(0.6)
              .foregroundStyle(theme.palette.inkOnDark)
              .padding(.horizontal, 10)
              .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
              .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.resetUnmasteredInksButton")
          .accessibilityLabel("Reset unmastered custom inks to artist defaults")
        } else {
          Image(systemName: "diamond.fill")
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(theme.palette.brassGoldMid)
            .accessibilityHidden(true)

          Text(model.wardrobeStatusNotice ?? activeWardrobeFolioStatus)
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(
              model.wardrobeStatusNotice != nil
                ? theme.palette.youGoldDeep : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.74)

          Spacer(minLength: 4)

          Image(systemName: "diamond.fill")
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(theme.palette.brassGoldMid)
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, isCompactSE ? 14 : 16)
      .frame(maxWidth: contentMaxW)
      .frame(height: theme.metrics.minTapTarget)
      .frame(maxWidth: .infinity)
      .background(
        (lockedCount > 0 || savedUnmasteredCount > 0)
          ? theme.palette.youGoldSurface.opacity(theme.isDarkChrome ? 0.55 : 0.72)
          : theme.palette.vellumSheet
      )
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier(
        lockedCount > 0 ? "customizer.lockedPreviewBanner" : "customizer.statusSubBar"
      )

      GazettePanelChrome.doubleRule(theme: theme)
    }
  }

  private var activeWardrobeFolioStatus: String {
    switch selectedSection {
    case .candidate:
      let look = model.activeWardrobeLook
      let itemId = look.value(for: selectedSlot)
      if itemId != "none", selectedSlot != .eyes,
        CosmeticCatalog.item(slot: selectedSlot, id: itemId)?.supportsCustomColor == true
      {
        let key = ObjectMasteryEngine.wearableKey(slot: selectedSlot, itemId: itemId)
        let debates = model.itemMastery[key] ?? 0
        let tier = ObjectMasteryEngine.tier(forDebates: debates)
        if let next = tier.nextTier {
          return
            "\(selectedSlot.displayName.uppercased()) · \(tier.shortLabel.uppercased()) (\(debates)/\(next.requiredDebates))"
        }
        return "\(selectedSlot.displayName.uppercased()) · \(tier.displayName.uppercased())"
      }
      let headLabel =
        CosmeticCatalog.item(slot: .head, id: look.head)?.shortLabel ?? look.head
      let groupLabel = selectedSlot.group.title
      let slotName = selectedSlot.displayName
      return "\(headLabel.uppercased()) · \(groupLabel.uppercased()) · \(slotName.uppercased())"
    case .emotes:
      let emoteId = model.activeWardrobeLook.emoteValue(for: selectedEmoteSlot)
      let emoteLabel =
        CosmeticCatalog.emote(slot: selectedEmoteSlot, id: emoteId)?.shortLabel ?? emoteId
      return
        "\(LeagueViewModel.emoteSlotDisplayName(selectedEmoteSlot).uppercased()) · \(emoteLabel.uppercased())"
    case .stage:
      let stage = effectiveWardrobeStageLook
      let stageKey = ObjectMasteryEngine.stageThemeKey(themeId: stage.resolvedThemeForRendering.id)
      let stageDebates = model.itemMastery[stageKey] ?? 0
      if selectedStageSection == .curtainInk {
        let req = ObjectMasteryEngine.stageCurtainInkDebatesRequired
        return stageDebates >= req
          ? "\(stage.resolvedThemeForRendering.shortLabel.uppercased()) · CURTAIN INK MASTERED"
          : "\(stage.resolvedThemeForRendering.shortLabel.uppercased()) · CURTAIN INK (\(stageDebates)/\(req))"
      }
      return
        "\(stage.resolvedThemeForRendering.shortLabel.uppercased()) · \(stage.resolvedSignStyleForRendering.shortLabel.uppercased())"
    }
  }

  // MARK: - Clean 2-State Option A Front-Page Gazette Ledger Tray (Single Bottom Tab Bar)

  private func wardrobeSheet(isCompactSE: Bool, isRegular: Bool) -> some View {
    VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
      switch selectedSection {
      case .candidate:
        if isShowingColorMixer {
          customInkDrawerContent(isCompactSE: isCompactSE, isRegular: isRegular)
        } else {
          compactSlotStepperRow
          itemTrayGrid(isCompactSE: isCompactSE, isRegular: isRegular)
          slotColorSwatchesRow(isCompactSE: isCompactSE)
        }
      case .emotes:
        emoteTabsStrip
        emoteTrayGrid(isCompactSE: isCompactSE, isRegular: isRegular)
        emoteHintRow(isCompactSE: isCompactSE)
      case .stage:
        stageSectionStepperRow
        stagePreviewTray(isCompactSE: isCompactSE, isRegular: isRegular)
      }

      GazettePanelChrome.doubleRule(theme: theme)
      sectionSwitchRow
    }
    .padding(.horizontal, 16)
    .padding(.top, isCompactSE ? 10 : 12)
    .padding(.bottom, isCompactSE ? 8 : 10)
    .frame(maxWidth: .infinity)
    .editorialPaperSheet()
  }

  /// Grouped Gazette dropdown + `◀ / ▶` stepper for all 13 Candidate slots (`Face` & `Body` sections).
  private var compactSlotStepperRow: some View {
    let slots = CandidatePartSlot.wearableSlots
    let currentIndex = slots.firstIndex(of: selectedSlot) ?? 0
    let lockedSlots = Set(model.previewedLockedPassItems.map(\.slot))
    let hasLockedPreview = lockedSlots.contains(selectedSlot)
    let customRGB = model.activeWardrobeLook.tintRGB(for: selectedSlot)
    let groupName = selectedSlot.group.title.uppercased()
    let slotName = selectedSlot.displayName.uppercased()

    return HStack(spacing: 6) {
      Button {
        let prevIndex = (currentIndex - 1 + slots.count) % slots.count
        selectedSlot = slots[prevIndex]
        isShowingColorMixer = false
      } label: {
        Image(systemName: "chevron.left")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
          .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.slotPrev")
      .accessibilityLabel("Previous candidate slot")

      Menu {
        Section("Face") {
          ForEach(CandidatePartSlot.faceSlots, id: \.self) { slot in
            Button {
              selectedSlot = slot
              isShowingColorMixer = false
            } label: {
              if slot == selectedSlot {
                Label(slot.displayName, systemImage: "checkmark")
              } else {
                Text(slot.displayName)
              }
            }
            .accessibilityIdentifier("customizer.slot.\(slot.rawValue)")
          }
        }
        Section("Body") {
          ForEach(CandidatePartSlot.bodySlots, id: \.self) { slot in
            Button {
              selectedSlot = slot
              isShowingColorMixer = false
            } label: {
              if slot == selectedSlot {
                Label(slot.displayName, systemImage: "checkmark")
              } else {
                Text(slot.displayName)
              }
            }
            .accessibilityIdentifier("customizer.slot.\(slot.rawValue)")
          }
        }
      } label: {
        HStack(spacing: 6) {
          if let customRGB {
            Circle()
              .fill(theme.palette.color(forRGB: customRGB))
              .frame(width: 9, height: 9)
              .overlay(
                Circle().stroke(theme.palette.controlSelectedTabInk, lineWidth: 1)
              )
              .accessibilityHidden(true)
          }

          Text("\(groupName) · \(slotName)")
            .font(.system(.caption, design: .serif, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(theme.palette.controlSelectedTabInk)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Image(systemName: "chevron.down")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.controlSelectedTabInk)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background {
          GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: true)
        }
        .overlay(alignment: .topTrailing) {
          if hasLockedPreview {
            Circle()
              .fill(theme.palette.youGold)
              .frame(width: 8, height: 8)
              .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
              .offset(x: -4, y: 4)
          }
        }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.slotPicker")
      .accessibilityLabel(
        "\(slotTabAccessibilityLabel(selectedSlot, hasLockedPreview: hasLockedPreview, customRGB: customRGB)), \(groupName.lowercased()) slot \(currentIndex + 1) of \(slots.count)"
      )

      Button {
        let nextIndex = (currentIndex + 1) % slots.count
        selectedSlot = slots[nextIndex]
        isShowingColorMixer = false
      } label: {
        Image(systemName: "chevron.right")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
          .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.slotNext")
      .accessibilityLabel("Next candidate slot")
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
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
          Text(section.title.uppercased())
            .font(.system(.caption, design: .serif, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background {
              GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: isSelected)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.tab.\(section.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  // MARK: - Candidate Item Grid, In-Place Custom Ink Drawer & 3-Default Palette Strip

  private func itemTrayGrid(isCompactSE: Bool, isRegular: Bool) -> some View {
    let items = CosmeticCatalog.items(for: selectedSlot)
    let activeValue = model.activeWardrobeLook.value(for: selectedSlot)
    let columnCount = isRegular ? 4 : 3
    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount)
    let trayHeight: CGFloat = isRegular ? 174 : (isCompactSE ? 136 : 156)
    let isMouthHiddenByBeak =
      selectedSlot == .mouth && CosmeticCatalog.isFullBeak(noseId: model.activeWardrobeLook.nose)

    return VStack(spacing: 4) {
      if isMouthHiddenByBeak {
        Text("Full Beak active: switch Nose to mix standalone Mouths")
          .font(.caption2.weight(.semibold))
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
          .frame(maxWidth: .infinity, alignment: .leading)
      }

      ScrollView {
        LazyVGrid(columns: columns, spacing: 6) {
          ForEach(items, id: \.id) { item in
            let isSelected = activeValue == item.id
            itemTile(item: item, isSelected: isSelected, isCompactSE: isCompactSE)
          }
        }
        .padding(.vertical, 2)
      }
    }
    .frame(height: trayHeight)
    .scrollIndicators(.visible)
    .accessibilityIdentifier("customizer.itemGrid.\(selectedSlot.rawValue)")
  }

  private func itemTile(item: CosmeticItem, isSelected: Bool, isCompactSE: Bool) -> some View {
    let isOwned = PassProgressEngine.isOwned(
      unlock: item.unlock, entitlements: model.passEntitlements)
    let badgeText: String? =
      if item.unlock.isFreeBase || isOwned {
        nil
      } else if item.unlock.isInstantPackage {
        "INSTANT"
      } else if let level = item.unlock.level {
        item.unlock.kind == CosmeticUnlock.Kind.passFreeLevel ? "FREE \(level)" : "STG \(level)"
      } else {
        "PASS"
      }

    let thumbSize: CGFloat = isCompactSE ? 34 : 40
    let tileHeight: CGFloat = isCompactSE ? 62 : 70

    return Button {
      selectWardrobeItem(item, currentValue: model.activeWardrobeLook.value(for: item.slot))
    } label: {
      VStack(spacing: 3) {
        WardrobePartThumbnailView(slot: item.slot, itemId: item.id, size: thumbSize)

        Text(item.shortLabel)
          .font(theme.typography.sliceMeta)
          .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .padding(.horizontal, 6)
      .padding(.top, badgeText != nil ? 10 : 5)
      .padding(.bottom, 5)
      .frame(maxWidth: .infinity, minHeight: tileHeight)
      .background {
        GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isSelected)
      }
      .overlay(alignment: .topTrailing) {
        if let badgeText {
          GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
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

  /// Applies a Wardrobe part selection; when switching to a different Head dome, auto-pairs
  /// matched native ears, nose, and mouth (and clears stale per-slot tints on those sub-features
  /// so Match-Head inherits cleanly) rather than fusing giant cross-species ears onto the new skull.
  /// Applies a Wardrobe tile selection directly through `MatchFlowModel.selectPart`, which
  /// atomically auto-pairs native ears/nose/mouth and clears stale sub-feature tints on Head swaps.
  static func applyWardrobeSelection(
    item: CosmeticItem,
    currentValue: String,
    model: MatchFlowModel
  ) {
    _ = currentValue
    model.selectPart(item.id, for: item.slot)
  }

  private func selectWardrobeItem(_ item: CosmeticItem, currentValue: String) {
    Self.applyWardrobeSelection(item: item, currentValue: currentValue, model: model)
    syncMixerFromSelectedSlot()
  }

  /// State 2 In-Place Custom Ink Drawer (replaces Slot Stepper + Part Grid in the exact same
  /// vertical height so the live 1920s theater stage never jumps!).
  private func customInkDrawerContent(isCompactSE: Bool, isRegular: Bool) -> some View {
    let liveBaseRGB = TintGamut.clampedWheelRGB(
      angleDegrees: Int(mixerHue.rounded()),
      radiusPercent: Int(mixerWheelRadius.rounded()),
      tonePercent: Int(mixerLightness.rounded())
    )
    let liveShadeRGB =
      mixerShadingAuto
      ? TintGamut.harmonizedShadingRGB(forBaseRGB: liveBaseRGB)
      : TintGamut.clampedRGB(
        hueDegrees: Int(mixerShadingHue.rounded()),
        saturationPercent: 72,
        lightnessPercent: 40
      )
    let slotName = selectedSlot.displayName.uppercased()
    let wheelSize: CGFloat = isRegular ? 114 : (isCompactSE ? 88 : 100)
    let deckHeight: CGFloat = isRegular ? 174 : (isCompactSE ? 136 : 156)

    return VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
      // 1. Drawer Header Bar (`CUSTOM INK · SLOT` + Reset + Done)
      HStack(spacing: 8) {
        Text("CUSTOM INK · \(slotName)")
          .font(.system(.caption, design: .serif, weight: .bold))
          .tracking(0.8)
          .foregroundStyle(theme.palette.inkOnDark)
          .lineLimit(1)
          .minimumScaleFactor(0.76)

        Spacer(minLength: 4)

        if model.activeWardrobeLook.hasAnyCustomColor {
          Button {
            model.clearAllSlotColors()
            syncMixerFromSelectedSlot()
          } label: {
            Text("RESET")
              .font(theme.typography.jewelBadge)
              .tracking(0.6)
              .foregroundStyle(theme.palette.inkOnDark.opacity(0.9))
              .padding(.horizontal, 8)
              .frame(minHeight: theme.metrics.minTapTarget)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.mixer.resetAll")
        }

        Button {
          isShowingColorMixer = false
        } label: {
          Text("DONE")
            .font(theme.typography.jewelBadge)
            .tracking(0.7)
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
            .frame(minHeight: theme.metrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("customizer.mixer.doneButton")
      }
      .padding(.horizontal, 12)
      .frame(height: theme.metrics.minTapTarget)
      .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }

      // 2. Same 4-Chip Palette Strip right at top so 1 tap bounces back to any Artist Default!
      slotColorSwatchesRow(isCompactSE: isCompactSE)

      // 3. Balanced Option A Deck: Archival Hue Wheel (left) + Tone & Shading Sliders (right)
      HStack(alignment: .center, spacing: isCompactSE ? 10 : 14) {
        VStack(spacing: 4) {
          ArchivalColorWheel(
            hueDegrees: $mixerHue,
            radiusPercent: $mixerWheelRadius,
            tonePercent: mixerLightness,
            liveRGB: liveBaseRGB,
            diameter: wheelSize,
            slotName: selectedSlot.displayName,
            onChanged: { applyMixerColor() }
          )
          Text("BASE HUE")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
        }

        VStack(alignment: .leading, spacing: isCompactSE ? 6 : 10) {
          // Tone slider (clamped archival gamut)
          VStack(alignment: .leading, spacing: 2) {
            HStack {
              Text("TONE")
                .font(theme.typography.jewelBadge)
                .foregroundStyle(theme.palette.inkPrimary)
              Spacer()
              Text(TintGamut.hexString(for: liveBaseRGB))
                .font(theme.typography.jewelBadge)
                .foregroundStyle(theme.palette.inkSecondary)
            }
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
            .tint(theme.palette.color(forRGB: liveBaseRGB))
            .accessibilityIdentifier("customizer.mixer.toneSlider")
            .accessibilityLabel("\(selectedSlot.displayName) ink tone")
            .accessibilityValue("\(Int(mixerLightness.rounded())) percent")
          }

          // Shading & Trim slider + AUTO toggle pill
          VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
              Text("SHADING")
                .font(theme.typography.jewelBadge)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
              Spacer()
              Button {
                mixerShadingAuto.toggle()
                if mixerShadingAuto {
                  model.selectSlotShadingColor(nil, for: selectedSlot)
                } else {
                  applyShadingColor()
                }
              } label: {
                Text(mixerShadingAuto ? "AUTO: ON" : "CUSTOM")
                  .font(theme.typography.jewelBadge)
                  .tracking(0.5)
                  .foregroundStyle(
                    mixerShadingAuto ? theme.palette.youGoldDeep : theme.palette.inkOnDark
                  )
                  .padding(.horizontal, 7)
                  .padding(.vertical, 2)
                  .background(
                    mixerShadingAuto
                      ? theme.palette.youGoldSurface : theme.palette.hudEspresso,
                    in: GazettePanelChrome.ledgerShape
                  )
                  .overlay(
                    GazettePanelChrome.ledgerShape
                      .stroke(theme.palette.youGold.opacity(0.75), lineWidth: 0.9)
                  )
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("customizer.mixer.shadingAutoButton")
              .accessibilityLabel(
                mixerShadingAuto
                  ? "Automatic shading harmony enabled, tap to customize"
                  : "Custom shading enabled, tap to restore automatic harmony")
            }

            Slider(
              value: Binding(
                get: { mixerShadingHue },
                set: { newValue in
                  mixerShadingHue = newValue
                  mixerShadingAuto = false
                  applyShadingColor()
                }
              ),
              in: 0...359,
              step: 1
            )
            .tint(theme.palette.color(forRGB: liveShadeRGB))
            .accessibilityIdentifier("customizer.mixer.shadingSlider")
            .accessibilityLabel("\(selectedSlot.displayName) shading and trim tint")
            .accessibilityValue(
              mixerShadingAuto
                ? "Auto harmonized"
                : "\(Int(mixerShadingHue.rounded())) degrees, \(TintGamut.hexString(for: liveShadeRGB))"
            )
          }
        }
        .frame(maxWidth: .infinity)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(height: deckHeight)
      .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
      .overlay(
        GazettePanelChrome.ledgerShape
          .stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
            lineWidth: 1.2
          )
      )
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("customizer.colorMixerTray")
  }

  /// Slim 1-Row Inline Ink Palette Strip: 3 Curated Artist Defaults (+ Match Head on ears/nose)
  /// plus 1 `Custom ▶` chip that opens the in-place Option A Hue Wheel & Shading drawer.
  private func slotColorSwatchesRow(isCompactSE: Bool) -> some View {
    let look = model.activeWardrobeLook
    let activeItemId = look.value(for: selectedSlot)
    let presets = CosmeticCatalog.defaultPalettes(
      for: selectedSlot,
      itemId: activeItemId,
      headId: look.head,
      headCustomRGB: look.tintRGB(for: .head)
    )
    let activePrimary = look.tintRGB(for: selectedSlot)
    let activeShading = look.shadingTintRGB(for: selectedSlot)
    let matchedPresetId = presets.first { preset in
      preset.primaryRGB == activePrimary && preset.shadingRGB == activeShading
    }?.id
    let isCustomActive =
      isShowingColorMixer
      || (matchedPresetId == nil && (activePrimary != nil || activeShading != nil))
    let rowHeight: CGFloat = isCompactSE ? 48 : 52

    return Group {
      if presets.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "paintbrush.pointed")
            .font(.caption2)
            .foregroundStyle(theme.palette.inkSecondary)
            .accessibilityHidden(true)
          Text(
            selectedSlot == .eyes
              ? "1920s archival eyes preserve hand-inked parchment sclera"
              : "Equip an item above to unlock its 3 artist defaults + custom ink"
          )
          .font(.caption2)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: rowHeight)
        .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
        .overlay(GazettePanelChrome.ledgerShape.stroke(theme.palette.hairline, lineWidth: 1))
      } else {
        HStack(spacing: 6) {
          let masteryKey = ObjectMasteryEngine.wearableKey(slot: selectedSlot, itemId: activeItemId)
          let masteryDebates = model.itemMastery[masteryKey] ?? 0

          ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
            let isSelected = !isShowingColorMixer && matchedPresetId == preset.id
            let isMasteryLocked =
              !ObjectMasteryEngine.isPresetUnlocked(presetIndex: index, debates: masteryDebates)
            let reqDebates = ObjectMasteryEngine.requiredTier(forPresetIndex: index).requiredDebates
            Button {
              model.selectSlotPalette(preset, for: selectedSlot)
              isShowingColorMixer = false
              syncMixerFromSelectedSlot()
            } label: {
              VStack(spacing: 3) {
                Circle()
                  .fill(theme.palette.color(forRGB: preset.previewRGB))
                  .frame(width: 18, height: 18)
                  .overlay(
                    Circle().stroke(
                      isSelected ? theme.palette.inkPrimary : theme.palette.hairline,
                      lineWidth: isSelected ? 2 : 1
                    )
                  )
                Text(preset.shortLabel)
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(
                    isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary
                  )
                  .lineLimit(1)
                  .minimumScaleFactor(0.72)
              }
              .padding(.horizontal, 4)
              .frame(maxWidth: .infinity, minHeight: rowHeight)
              .background {
                GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isSelected)
              }
              .overlay(alignment: .topTrailing) {
                if isMasteryLocked {
                  Text("\(reqDebates)D")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(theme.palette.youGoldDeep)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 1))
                    .offset(x: -3, y: 2)
                    .accessibilityHidden(true)
                }
              }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("customizer.color.\(preset.id)")
            .accessibilityLabel(
              "\(preset.shortLabel) default palette for \(selectedSlot.displayName)\(isMasteryLocked ? ", unlocks at \(reqDebates) debates worn" : "")"
            )
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }

          // 4th Chip: Custom Ink (opens Option A Wheel + Tone & Shading in-place!)
          let customInkLocked = !ObjectMasteryEngine.isCustomInkUnlocked(debates: masteryDebates)
          Button {
            isShowingColorMixer.toggle()
            if isShowingColorMixer {
              syncMixerFromSelectedSlot()
              if activePrimary == nil {
                applyMixerColor()
              }
            }
          } label: {
            let previewRGB =
              activePrimary
              ?? TintGamut.clampedWheelRGB(
                angleDegrees: Int(mixerHue.rounded()),
                radiusPercent: Int(mixerWheelRadius.rounded()),
                tonePercent: Int(mixerLightness.rounded())
              )
            VStack(spacing: 3) {
              Circle()
                .fill(theme.palette.color(forRGB: previewRGB))
                .frame(width: 18, height: 18)
                .overlay(
                  Circle().stroke(
                    isCustomActive ? theme.palette.youGold : theme.palette.inkPrimary,
                    lineWidth: 2
                  )
                )
              HStack(spacing: 2) {
                Text("Custom")
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(
                    isCustomActive
                      ? theme.palette.controlSelectedTabInk : theme.palette.inkPrimary
                  )
                  .lineLimit(1)
                  .minimumScaleFactor(0.72)
                if !isShowingColorMixer {
                  Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(
                      isCustomActive
                        ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
                    )
                }
              }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: rowHeight)
            .background {
              GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: isCustomActive)
            }
            .overlay(alignment: .topTrailing) {
              if customInkLocked {
                Text("15D")
                  .font(.caption2.weight(.bold))
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .padding(.horizontal, 4)
                  .padding(.vertical, 1)
                  .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 1))
                  .offset(x: -3, y: 2)
                  .accessibilityHidden(true)
              }
            }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("customizer.color.mixButton")
          .accessibilityLabel(
            "Custom ink wheel and shading for \(selectedSlot.displayName)\(customInkLocked ? ", Hand-Inked Original at 15 debates worn" : "")"
          )
          .accessibilityAddTraits(isCustomActive ? .isSelected : [])
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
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
          Text(LeagueViewModel.emoteSlotDisplayName(slot).uppercased())
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background {
              GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: isSelected)
            }
            .overlay(alignment: .topTrailing) {
              if hasLockedPreview {
                Circle()
                  .fill(theme.palette.youGold)
                  .frame(width: 8, height: 8)
                  .overlay(Circle().stroke(theme.palette.vellumElevated, lineWidth: 1.5))
                  .offset(x: -4, y: 4)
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
    let trayHeight: CGFloat = isCompactSE ? 118 : 124

    return ScrollView {
      LazyVGrid(columns: columns, spacing: 6) {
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
      VStack(spacing: 2) {
        Image(systemName: emoteSymbol(for: emote.slot))
          .font(.caption.weight(.semibold))
          .foregroundStyle(isSelected ? theme.palette.youGoldDeep : theme.palette.inkSecondary)

        Text(emote.shortLabel)
          .font(theme.typography.sliceMeta)
          .foregroundStyle(isSelected ? theme.palette.inkPrimary : theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
      }
      .padding(.horizontal, 6)
      .padding(.top, badgeText != nil ? 12 : 4)
      .padding(.bottom, 4)
      .frame(maxWidth: .infinity, minHeight: 54)
      .background {
        GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isSelected)
      }
      .overlay(alignment: .topTrailing) {
        if let badgeText {
          GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
            .offset(x: -4, y: 2)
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

  // MARK: - Stage & UI/UX Theme Section (8-Section Compact Stepper + 1-Tap Grids)

  private var stageSectionStepperRow: some View {
    let sections = WardrobeStageSection.allCases
    let currentIndex = sections.firstIndex(of: selectedStageSection) ?? 0
    let activeTitle = selectedStageSection.title.uppercased()

    return HStack(spacing: 6) {
      Button {
        let prevIndex = (currentIndex - 1 + sections.count) % sections.count
        selectedStageSection = sections[prevIndex]
        if selectedStageSection != .curtainInk {
          isShowingCurtainMixer = false
        }
      } label: {
        Image(systemName: "chevron.left")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
          .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.stageSectionPrev")
      .accessibilityLabel("Previous stage category")

      Menu {
        ForEach(sections, id: \.self) { sec in
          Button {
            selectedStageSection = sec
            if sec != .curtainInk {
              isShowingCurtainMixer = false
            }
          } label: {
            if sec == selectedStageSection {
              Label(sec.title, systemImage: "checkmark")
            } else {
              Text(sec.title)
            }
          }
          .accessibilityIdentifier("customizer.stageSection.\(sec.rawValue)")
        }
      } label: {
        HStack(spacing: 6) {
          Text("\(activeTitle) (\(currentIndex + 1)/\(sections.count))")
            .font(.system(.caption, design: .serif, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(theme.palette.controlSelectedTabInk)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Image(systemName: "chevron.down")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.controlSelectedTabInk)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background {
          GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: true)
        }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.stageSectionPicker")
      .accessibilityLabel(
        "\(selectedStageSection.title), stage section \(currentIndex + 1) of \(sections.count)"
      )

      Button {
        let nextIndex = (currentIndex + 1) % sections.count
        selectedStageSection = sections[nextIndex]
        if selectedStageSection != .curtainInk {
          isShowingCurtainMixer = false
        }
      } label: {
        Image(systemName: "chevron.right")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
          .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("customizer.stageSectionNext")
      .accessibilityLabel("Next stage category")
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private func stagePreviewTray(isCompactSE: Bool, isRegular: Bool) -> some View {
    let activeStage = effectiveWardrobeStageLook
    let baseTrayHeight: CGFloat = isCompactSE ? 118 : 124
    let trayHeight: CGFloat =
      (selectedStageSection == .curtainInk && isShowingCurtainMixer) ? 186 : baseTrayHeight

    return VStack(alignment: .leading, spacing: 8) {
      Group {
        switch selectedStageSection {
        case .fullSet:
          stagePresetRow(activeStage: activeStage)
        case .theme:
          stagePartRow(
            header: "THEATER STAGE (YOUR VIEW)",
            options: StageCatalog.allThemes.map { ($0.id, $0.shortLabel, $0.unlock) },
            activeId: activeStage.themeId,
            slot: .theme
          )
        case .signStyle:
          stageSignStyleRow(activeStage: activeStage)
        case .curtainInk:
          stageCurtainColorRow(activeStage: activeStage, isCompactSE: isCompactSE)
        case .podium:
          stagePartRow(
            header: "PERSONAL PODIUM",
            options: StageCatalog.allPodiums.map { ($0.id, $0.shortLabel, $0.unlock) },
            activeId: activeStage.podiumId,
            slot: .podium
          )
        case .lighting:
          stagePartRow(
            header: "STAGE LIGHTING",
            options: StageCatalog.allLighting.map { ($0.id, $0.shortLabel, $0.unlock) },
            activeId: activeStage.lightingId,
            slot: .lighting
          )
        case .chrome:
          stagePartRow(
            header: "UI PAPER & CHROME",
            options: StageCatalog.allChromes.map { ($0.id, $0.shortLabel, $0.unlock) },
            activeId: activeStage.chromeId,
            slot: .chrome
          )
        case .pinwheel:
          stagePartRow(
            header: "PINWHEEL FINISH",
            options: StageCatalog.allPinwheels.map { ($0.id, $0.shortLabel, $0.unlock) },
            activeId: activeStage.pinwheelId,
            slot: .pinwheel
          )
        }
      }
      .frame(maxWidth: .infinity, minHeight: trayHeight, alignment: .topLeading)

      stageSectionFooterNote(activeStage: activeStage)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("customizer.stageTray")
  }

  private func stageSectionFooterNote(activeStage: StageLook) -> some View {
    let noteText: String =
      switch selectedStageSection {
      case .fullSet: "Applies stage, sign, podium & UI look together."
      case .theme: "Shown in your debates & rival stage showcase."
      case .signStyle: "Frames the prompt placard on every debate turn."
      case .curtainInk: "Custom drape ink stays WCAG AAA (>= 7.0:1)."
      case .podium: "Hand-inked personal podium grounds your stage."
      case .lighting: "Footlights & gaslight cast warm stage glow."
      case .chrome: "Sets paper stock & Gazette ink across screens."
      case .pinwheel: "Sets the brass compass dial rim & wedge style."
      }

    return HStack(spacing: 8) {
      Image(systemName: "theatermasks.fill")
        .font(.caption.weight(.bold))
        .foregroundStyle(theme.palette.youGoldDeep)
      Text(noteText)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
      Spacer(minLength: 0)
    }
    .frame(minHeight: theme.metrics.minTapTarget)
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
              "STG 20 ★"
            } else if let level = preset.unlock.level {
              "STG \(level)"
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
              .background {
                GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isExactMatch)
              }
              .overlay(alignment: .topTrailing) {
                if let badgeText {
                  GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
                    .fixedSize()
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
    let stageKey = ObjectMasteryEngine.stageThemeKey(
      themeId: activeStage.resolvedThemeForRendering.id)
    let stageDebates = model.itemMastery[stageKey] ?? 0
    let curtainReq = ObjectMasteryEngine.stageCurtainInkDebatesRequired
    let curtainMastered = ObjectMasteryEngine.isStageCurtainInkMastered(
      stageLook: activeStage,
      mastery: model.itemMastery
    )
    let curtainLocked = stageDebates < curtainReq

    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text("CURTAIN INK")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        if curtainLocked {
          Text("\(stageDebates)/\(curtainReq)D")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(theme.palette.youGoldSurface, in: GazettePanelChrome.ledgerShape)
            .overlay(
              GazettePanelChrome.ledgerShape.stroke(
                theme.palette.youGold.opacity(0.65),
                lineWidth: 0.8
              )
            )
            .accessibilityLabel(
              "Custom curtain ink unlocks after \(curtainReq) debates on this stage, currently \(stageDebates)"
            )
        }

        Spacer(minLength: 4)

        if let activeCurtainRGB {
          let ratioText = formattedContrastRatio(forCurtainRGB: activeCurtainRGB)
          let previewSuffix =
            (model.previewedLockedStageCount > 0 || !curtainMastered) ? " · Preview" : ""
          Text("\(TintGamut.hexString(for: activeCurtainRGB)) · AAA \(ratioText)\(previewSuffix)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.winEmerald)
            .lineLimit(1)
            .minimumScaleFactor(0.74)
            .accessibilityLabel(
              "Custom curtain ink \(TintGamut.hexString(for: activeCurtainRGB)), WCAG AAA contrast \(ratioText)\((model.previewedLockedStageCount > 0 || !curtainMastered) ? ", previewing until unlocked" : "")"
            )
        } else {
          Text(
            model.previewedLockedStageCount > 0
              ? "Previewing on Pass stage · AAA guaranteed"
              : curtainLocked
                ? "Theme native drapes · \(curtainReq)D unlocks custom dye"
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
          .background(theme.palette.color(forRGB: liveRGB), in: GazettePanelChrome.ledgerShape)
          .overlay(GazettePanelChrome.ledgerShape.stroke(theme.palette.hudEspresso, lineWidth: 1.2))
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
          Text("DONE")
            .font(theme.typography.jewelBadge)
            .tracking(0.7)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 10)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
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
    .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
          lineWidth: 1.2
        )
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
      Text(title.uppercased())
        .font(theme.typography.jewelBadge)
        .tracking(0.6)
        .foregroundStyle(
          isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
        )
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background {
          GazettePanelChrome.liftedTabBackground(theme: theme, isSelected: isSelected)
        }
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
          .tracking(0.8)
          .foregroundStyle(theme.palette.inkSecondary)

        if StageCatalog.signStyle(id: activeId) == nil {
          GazettePanelChrome.statusStamp(
            text: "UPDATE TO SEE",
            foreground: theme.palette.loseCrimson,
            theme: theme
          )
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
              .background {
                GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isSelected)
              }
              .overlay(alignment: .topTrailing) {
                if let badgeText {
                  GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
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
          .tracking(0.8)
          .foregroundStyle(theme.palette.inkSecondary)

        if !options.contains(where: { $0.id == activeId }) {
          GazettePanelChrome.statusStamp(
            text: "UPDATE TO SEE",
            foreground: theme.palette.loseCrimson,
            theme: theme
          )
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
                    GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
                  }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              }
            }
            .background {
              GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isSelected)
            }
            .overlay(alignment: .topTrailing) {
              if useCornerMark, let badgeText {
                GazettePanelChrome.stampBadge(text: badgeText, theme: theme)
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
    let look = model.activeWardrobeLook
    let rgb =
      look.tintRGB(for: selectedSlot)
      ?? CosmeticCatalog.nativeHeadSkinRGB(for: look.head)
    let hsl = TintGamut.hsl(of: rgb)
    mixerHue = Double(hsl.hue)
    mixerWheelRadius = Double(max(12, min(100, (max(0, hsl.saturation - 16) * 100) / 76)))
    mixerLightness = Double(max(28, min(76, hsl.lightness)))
    if let shadeRGB = look.shadingTintRGB(for: selectedSlot) {
      mixerShadingAuto = false
      mixerShadingHue = Double(TintGamut.hsl(of: shadeRGB).hue)
    } else {
      mixerShadingAuto = true
      mixerShadingHue = Double(
        TintGamut.hsl(of: TintGamut.harmonizedShadingRGB(forBaseRGB: rgb)).hue)
    }
  }

  private func applyMixerColor() {
    let rgb = TintGamut.clampedWheelRGB(
      angleDegrees: Int(mixerHue.rounded()),
      radiusPercent: Int(mixerWheelRadius.rounded()),
      tonePercent: Int(mixerLightness.rounded())
    )
    model.selectSlotColor(rgb, for: selectedSlot)
    if mixerShadingAuto {
      model.selectSlotShadingColor(nil, for: selectedSlot)
      mixerShadingHue = Double(
        TintGamut.hsl(of: TintGamut.harmonizedShadingRGB(forBaseRGB: rgb)).hue)
    }
  }

  private func applyShadingColor() {
    let shadeRGB = TintGamut.clampedRGB(
      hueDegrees: Int(mixerShadingHue.rounded()),
      saturationPercent: 72,
      lightnessPercent: 40
    )
    model.selectSlotShadingColor(shadeRGB, for: selectedSlot)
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

  #if DEBUG
    private func applyDebugWardrobeLaunchOverrides() {
      let args = ProcessInfo.processInfo.arguments
      var index = 0
      while index < args.count {
        let arg = args[index]
        if arg == "--surrealpolitik-wardrobe-preset", index + 1 < args.count {
          let presetId = args[index + 1]
          if presetId == "unhinged_demo" {
            model.randomizeUnhingedLook()
          } else if let preset = CandidateLook.archetypePresets.first(where: { $0.id == presetId })
          {
            model.applyArchetypePreset(preset)
          }
          index += 2
        } else if arg == "--surrealpolitik-wardrobe-slot", index + 1 < args.count {
          if let slot = CandidatePartSlot(rawValue: args[index + 1]),
            CandidatePartSlot.wearableSlots.contains(slot)
          {
            selectedSection = .candidate
            selectedSlot = slot
          }
          index += 2
        } else if arg == "--surrealpolitik-open-mixer" {
          selectedSection = .candidate
          isShowingColorMixer = true
          index += 1
        } else if arg == "--surrealpolitik-wardrobe-part", index + 1 < args.count {
          let pair = args[index + 1].split(separator: ":", maxSplits: 1)
          if pair.count == 2,
            let slot = CandidatePartSlot(rawValue: String(pair[0])),
            CandidatePartSlot.wearableSlots.contains(slot)
          {
            model.selectPart(String(pair[1]), for: slot)
          }
          index += 2
        } else if arg == "--surrealpolitik-wardrobe-tint", index + 1 < args.count {
          let pair = args[index + 1].split(separator: ":", maxSplits: 1)
          if pair.count == 2,
            let slot = CandidatePartSlot(rawValue: String(pair[0])),
            CandidatePartSlot.wearableSlots.contains(slot),
            let rgb = Int(pair[1], radix: 16)
          {
            model.selectSlotColor(rgb, for: slot)
          }
          index += 2
        } else if arg == "--surrealpolitik-stage-gag", index + 1 < args.count {
          if let gag = StageGagKind(rawValue: args[index + 1]) {
            selectedSection = .stage
            previewStageGag = gag
            previewStageGagCount += 1
            debugFrozenGagProgress = 0.42
          }
          index += 2
        } else {
          index += 1
        }
      }
    }
  #endif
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

/// Shared Front-Page Gazette editorial primitives for Wardrobe, Election Pass, and Showcase surfaces.
/// Mirrors `BroadsheetFormChrome.swift` (`.gazette` 2pt newsprint corners, double-rule dividers,
/// tracked serif headers, four brass corner diamonds, and WCAG AAA lifted-selected states) without
/// modifying shared theme files while parallel branches run.
@MainActor
enum GazettePanelChrome {
  static let cornerRadius: CGFloat = 2
  static var ledgerShape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) }

  static func doubleRule(theme: SurrealpolitikTheme) -> some View {
    VStack(spacing: 2) {
      Rectangle()
        .fill(theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.42))
        .frame(height: 1)
      Rectangle()
        .fill(theme.palette.doubleRule.opacity(0.85))
        .frame(height: 0.6)
    }
    .accessibilityHidden(true)
  }

  static func cornerDiamonds(theme: SurrealpolitikTheme) -> some View {
    let diamond = Image(systemName: "diamond.fill")
      .font(.system(size: 6, weight: .bold))
      .foregroundStyle(theme.palette.brassGoldMid)
    return VStack {
      HStack {
        diamond
        Spacer()
        diamond
      }
      Spacer()
      HStack {
        diamond
        Spacer()
        diamond
      }
    }
    .padding(5)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  static func headerButtonBackground(theme: SurrealpolitikTheme) -> some View {
    ZStack {
      ledgerShape.fill(theme.palette.vellumElevated)
      ledgerShape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.55),
        lineWidth: 1.2
      )
    }
  }

  static func primaryButtonBackground(
    theme: SurrealpolitikTheme,
    isEnabled: Bool = true
  ) -> some View {
    ZStack {
      ledgerShape.fill(isEnabled ? theme.palette.hudEspresso : theme.palette.vellumSheet)
      ledgerShape.stroke(
        isEnabled
          ? (theme.isDarkChrome ? theme.palette.brassGoldBright : theme.palette.inkPrimary)
          : theme.palette.hairline,
        lineWidth: isEnabled ? 1.5 : 1.0
      )
      if isEnabled {
        ledgerShape
          .inset(by: 2.5)
          .stroke(theme.palette.inkOnDark.opacity(0.32), lineWidth: 0.75)
      }
    }
  }

  static func secondaryButtonBackground(
    theme: SurrealpolitikTheme,
    fill: Color? = nil
  ) -> some View {
    ZStack {
      ledgerShape.fill(fill ?? theme.palette.vellumSheet)
      ledgerShape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.45 : 0.55),
        lineWidth: 1.2
      )
    }
  }

  static func liftedTabBackground(
    theme: SurrealpolitikTheme,
    isSelected: Bool
  ) -> some View {
    ZStack {
      ledgerShape.fill(
        isSelected ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill
      )
      ledgerShape.stroke(
        isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
        lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
      )
    }
    .shadow(color: .black.opacity(isSelected ? 0.14 : 0.0), radius: 3, y: 1.5)
  }

  static func liftedTileBackground(
    theme: SurrealpolitikTheme,
    isSelected: Bool
  ) -> some View {
    ZStack {
      ledgerShape.fill(
        isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill
      )
      ledgerShape.stroke(
        isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
        lineWidth: isSelected ? 2.0 : theme.metrics.hairlineWidth
      )
    }
    .shadow(color: .black.opacity(isSelected ? 0.12 : 0.0), radius: 3, y: 1.5)
  }

  static func stampBadge(text: String, theme: SurrealpolitikTheme) -> some View {
    Text(text)
      .font(theme.typography.jewelBadge)
      .tracking(0.5)
      .foregroundStyle(theme.palette.youGoldDeep)
      .padding(.horizontal, 5)
      .padding(.vertical, 1.5)
      .background(theme.palette.youGoldSurface, in: ledgerShape)
      .overlay(ledgerShape.stroke(theme.palette.youGold.opacity(0.75), lineWidth: 0.9))
  }

  static func statusStamp(
    text: String,
    foreground: Color,
    theme: SurrealpolitikTheme
  ) -> some View {
    Text(text)
      .font(theme.typography.jewelBadge)
      .tracking(0.6)
      .foregroundStyle(foreground)
      .lineLimit(1)
      .minimumScaleFactor(0.75)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(theme.palette.vellumSheet, in: ledgerShape)
      .overlay(ledgerShape.stroke(foreground.opacity(0.65), lineWidth: 1.0))
  }
}
