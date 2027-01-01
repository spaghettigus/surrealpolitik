import GameCore
import SwiftUI

/// Vertical & horizontal framing modes for `AvatarView` over the unified `680×880` `Candidate` rig.
/// `.fullBody` renders the entire standing candidate (feet on stage floor).
/// `.bossBust` crops cleanly at the waist (`top 64%`) with full horizontal width so Party Bosses
/// fill Party HQ caucus desks and broadsheet cards boldly while never clipping tall hats
/// (`top_hat`, `opera_crown`, `surreal_birdcage`, `cuckoo_stovepipe`) or `clockwork_antlers`.
/// `.bossPortrait` crops tightly to head-and-shoulders (`top 44%`, centered `58%` horizontal width)
/// so compact 48–56pt dispatch thumbnails (`PartyBossDispatchView` on `PartyRevealView` and
/// `MatchResultView`) frame Boss faces boldly with zero tall-hat or antler clipping.
public nonisolated enum AvatarFraming: Equatable, Hashable, Sendable {
  case fullBody
  case bossBust
  case bossPortrait

  /// Native aspect ratio of the unified `Candidate` Rive artboard (`680 × 880`).
  public static let rigAspectRatio: CGFloat = 680.0 / 880.0

  /// Fraction of the rig's `880pt` vertical height visible from the top edge (`y = 0`).
  /// `.bossBust` keeps the full top margin (`y = 0`) down to `y ≈ 563` (just below chest/lapels/hands).
  /// `.bossPortrait` keeps the full top margin (`y = 0`) down to `y ≈ 387` (head & shoulders).
  public var visibleTopFraction: CGFloat {
    switch self {
    case .fullBody: 1.0
    case .bossBust: 0.64
    case .bossPortrait: 0.44
    }
  }

  /// Fraction of the rig's `680pt` horizontal width visible around the horizontal center (`x = 340`).
  /// `.fullBody` and `.bossBust` expose 100% width; `.bossPortrait` trims empty outer arm-swing
  /// margins (`0.58` = `394pt` centered) while keeping wide `elephant_fans`, `clockwork_antlers`,
  /// and tall hats completely unclipped inside compact 48–56pt portrait thumbnails.
  public var visibleWidthFraction: CGFloat {
    switch self {
    case .fullBody, .bossBust: 1.0
    case .bossPortrait: 0.58
    }
  }

  /// Natural container aspect ratio (`width / height`) that exposes `visibleWidthFraction` of the
  /// rig's width and `visibleTopFraction` of the rig's height with zero clipping.
  public var aspectRatio: CGFloat {
    (Self.rigAspectRatio * visibleWidthFraction) / visibleTopFraction
  }

  /// Computes the rendered size of the underlying `680×880` Rive player inside `containerSize`
  /// when top-center aligned and clipped. Always keeps `visibleWidthFraction` centered and
  /// `y = 0` top margin unclipped.
  public func playerSize(in containerSize: CGSize) -> CGSize {
    guard containerSize.width > 0, containerSize.height > 0 else { return .zero }
    let heightFromTopWindow = containerSize.height / visibleTopFraction
    let widthFromTopWindow = heightFromTopWindow * Self.rigAspectRatio
    let maxWidthForVisibleWindow = containerSize.width / visibleWidthFraction
    let finalWidth = min(widthFromTopWindow, maxWidthForVisibleWindow)
    let finalHeight = finalWidth / Self.rigAspectRatio
    return CGSize(width: finalWidth, height: finalHeight)
  }
}

/// Single avatar abstraction used by every screen in `GameUI`.
/// Renders the live unified 9-slot composite Rive rig (`candidate.riv`) with zero player
/// rebuilds on any part, color, or emote swap, pauses automatically when off-screen or
/// backgrounded, and keeps unknown future items honest via a non-destructive per-slot badge
/// (never blanking out the entire candidate when one slot is from a newer season).
public struct AvatarView: View {
  public let look: CandidateLook
  public let pose: CandidatePose
  public let mirrored: Bool
  public let gaze: AvatarGazeTarget
  public let framing: AvatarFraming
  public let bodyBuild: String
  public let shoutTriggerCount: Int
  public let winTriggerCount: Int
  public let loseTriggerCount: Int
  public let blinkTriggerCount: Int
  public let flipFlopTriggerCount: Int
  public let clashTriggerCount: Int
  public let authenticMirrorTriggerCount: Int
  public let pollSweepTriggerCount: Int
  public let isActive: Bool

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.surrealpolitikTheme) private var theme

  @State private var controller: RiveAvatarController
  @State private var isOnScreen: Bool = false

  public init(
    look: CandidateLook,
    pose: CandidatePose = .idle,
    mirrored: Bool = false,
    gaze: AvatarGazeTarget = .center,
    framing: AvatarFraming = .fullBody,
    bodyBuild: String? = nil,
    shoutTriggerCount: Int = 0,
    winTriggerCount: Int = 0,
    loseTriggerCount: Int = 0,
    blinkTriggerCount: Int = 0,
    flipFlopTriggerCount: Int = 0,
    clashTriggerCount: Int = 0,
    authenticMirrorTriggerCount: Int = 0,
    pollSweepTriggerCount: Int = 0,
    isActive: Bool = true,
    controller: RiveAvatarController? = nil
  ) {
    self.look = look
    self.pose = pose
    self.mirrored = mirrored
    self.gaze = gaze
    self.framing = framing
    self.bodyBuild = bodyBuild ?? look.resolvedBodyBuildForRendering
    self.shoutTriggerCount = shoutTriggerCount
    self.winTriggerCount = winTriggerCount
    self.loseTriggerCount = loseTriggerCount
    self.blinkTriggerCount = blinkTriggerCount
    self.flipFlopTriggerCount = flipFlopTriggerCount
    self.clashTriggerCount = clashTriggerCount
    self.authenticMirrorTriggerCount = authenticMirrorTriggerCount
    self.pollSweepTriggerCount = pollSweepTriggerCount
    self.isActive = isActive
    _controller = State(
      initialValue: controller ?? RiveAvatarController(initiallyPaused: !isActive)
    )
  }

  private var validationIssues: [String: String] {
    look.validationIssues
  }

  public static func shouldPause(
    isActive: Bool,
    isOnScreen: Bool,
    scenePhase: ScenePhase
  ) -> Bool {
    !isActive || !isOnScreen || scenePhase != .active
  }

  private var shouldPause: Bool {
    Self.shouldPause(isActive: isActive, isOnScreen: isOnScreen, scenePhase: scenePhase)
  }

  public var body: some View {
    ZStack(alignment: .bottom) {
      if controller.isLoaded, controller.loadErrorMessage == nil {
        GeometryReader { proxy in
          let size = framing.playerSize(in: proxy.size)
          RiveAvatarPlayerView(controller: controller, isPaused: shouldPause)
            .frame(width: size.width, height: size.height)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .clipped()
      } else if let errorMessage = controller.loadErrorMessage {
        fallbackCard(badge: "STATIC PORTRAIT", detail: errorMessage)
          .accessibilityIdentifier("avatar.loadErrorFallback")
      } else {
        // Brief clean silhouette placeholder while the local .riv parses (~15ms)
        Color.clear
          .overlay {
            ProgressView()
              .tint(theme.palette.brassAccent)
              .opacity(0.45)
          }
      }

      // Honest, non-destructive per-slot badge when an older app encounters a newer season's item.
      if !validationIssues.isEmpty, controller.loadErrorMessage == nil {
        HStack(spacing: 4) {
          Image(systemName: "sparkles")
            .font(.caption2.weight(.semibold))
          Text("Update to see new gear")
            .font(theme.typography.jewelBadge)
            .lineLimit(1)
        }
        .foregroundStyle(theme.palette.inkOnDark)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(theme.palette.hudEspresso.opacity(0.9), in: Capsule())
        .padding(.bottom, 4)
        .accessibilityIdentifier("avatar.unknownPartBadge")
      }
    }
    .aspectRatio(framing.aspectRatio, contentMode: .fit)
    .task {
      await controller.loadIfNeeded(
        initialLook: look,
        pose: pose,
        mirrored: mirrored,
        reduceMotion: reduceMotion,
        theme: theme,
        gaze: gaze,
        bodyBuild: bodyBuild
      )
      controller.setPaused(shouldPause)
    }
    .onAppear {
      isOnScreen = true
      controller.setPaused(shouldPause)
    }
    .onDisappear {
      isOnScreen = false
      controller.setPaused(true)
    }
    .onChange(of: shouldPause) { _, newValue in
      controller.setPaused(newValue)
    }
    .onChange(of: look) { _, _ in
      syncInputs()
    }
    .onChange(of: pose) { _, _ in
      syncInputs()
    }
    .onChange(of: mirrored) { _, _ in
      syncInputs()
    }
    .onChange(of: gaze) { _, _ in
      syncInputs()
    }
    .onChange(of: bodyBuild) { _, _ in
      syncInputs()
    }
    .onChange(of: reduceMotion) { _, _ in
      syncInputs()
    }
    .onChange(of: theme) { _, _ in
      syncInputs()
    }
    .onChange(of: shoutTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.shout, reduceMotion: reduceMotion)
    }
    .onChange(of: winTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.winFlourish, reduceMotion: reduceMotion)
    }
    .onChange(of: loseTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.loseWince, reduceMotion: reduceMotion)
    }
    .onChange(of: blinkTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireBlink(reduceMotion: reduceMotion)
    }
    .onChange(of: flipFlopTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.flipFlopWince, reduceMotion: reduceMotion)
    }
    .onChange(of: clashTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.convictionClash, reduceMotion: reduceMotion)
    }
    .onChange(of: authenticMirrorTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.authenticMirror, reduceMotion: reduceMotion)
    }
    .onChange(of: pollSweepTriggerCount) { _, _ in
      guard !shouldPause else { return }
      controller.fireReaction(.pollSweepWin, reduceMotion: reduceMotion)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityDescription)
  }

  private func syncInputs() {
    controller.apply(
      look: look,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      theme: theme,
      gaze: gaze,
      bodyBuild: bodyBuild
    )
    controller.setPaused(shouldPause)
  }

  private func fallbackCard(badge: String, detail: String) -> some View {
    VStack(spacing: 8) {
      Image(systemName: "theatermasks.fill")
        .font(.title2)
        .foregroundStyle(theme.palette.brassAccent)

      Text(badge)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkOnDark)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(theme.palette.hudEspresso, in: Capsule())

      Text(look.head.replacingOccurrences(of: "_", with: " ").capitalized)
        .font(theme.typography.sectionHeader)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)

      Text(detail)
        .font(.caption2)
        .foregroundStyle(theme.palette.inkSecondary)
        .multilineTextAlignment(.center)
        .lineLimit(2)
    }
    .padding(12)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16)
        .stroke(theme.palette.hairline, lineWidth: 1)
    }
  }

  private var accessibilityDescription: String {
    let headName =
      CosmeticCatalog.item(slot: .head, id: look.head)?.shortLabel
      ?? look.head.replacingOccurrences(of: "_", with: " ").capitalized
    if controller.loadErrorMessage != nil {
      return "Static portrait fallback for \(headName), animated avatar unavailable"
    }
    var details: [String] = []
    if look.hair != "none",
      let hairName = CosmeticCatalog.item(slot: .hair, id: look.hair)?.shortLabel
    {
      details.append(hairName)
    }
    if look.hat != "none", let hatName = CosmeticCatalog.item(slot: .hat, id: look.hat)?.shortLabel
    {
      details.append(hatName)
    }
    if look.glasses != "none",
      let glassesName = CosmeticCatalog.item(slot: .glasses, id: look.glasses)?.shortLabel
    {
      details.append(glassesName)
    }
    if look.lapel != "none",
      let lapelName = CosmeticCatalog.item(slot: .lapel, id: look.lapel)?.shortLabel
    {
      details.append(lapelName)
    }
    if look.hasAnyCustomColor {
      details.append("custom ink colors")
    }
    let wearing =
      details.isEmpty
      ? "\(look.silkColor) silk" : "\(look.silkColor) \(details.joined(separator: ", "))"
    let suffix = validationIssues.isEmpty ? "" : ", update app to see new gear"
    return "\(headName) candidate wearing \(wearing), \(pose.rawValue)\(suffix)"
  }
}
