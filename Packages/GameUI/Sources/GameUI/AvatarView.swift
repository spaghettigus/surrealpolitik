import GameCore
import SwiftUI

/// Single avatar abstraction used by every screen in `GameUI`.
/// Renders the live multi-species studio Rive rig (`boar`, `octopus`, `vulture`, `elephant`),
/// pauses automatically when off-screen or backgrounded, and renders an honest visible fallback
/// if `look.unknownParts` is non-empty or a `.riv` fails to load.
public struct AvatarView: View {
  public let look: CandidateLook
  public let pose: CandidatePose
  public let mirrored: Bool
  public let shoutTriggerCount: Int
  public let winTriggerCount: Int
  public let loseTriggerCount: Int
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
    shoutTriggerCount: Int = 0,
    winTriggerCount: Int = 0,
    loseTriggerCount: Int = 0,
    isActive: Bool = true,
    controller: RiveAvatarController? = nil
  ) {
    self.look = look
    self.pose = pose
    self.mirrored = mirrored
    self.shoutTriggerCount = shoutTriggerCount
    self.winTriggerCount = winTriggerCount
    self.loseTriggerCount = loseTriggerCount
    self.isActive = isActive
    _controller = State(initialValue: controller ?? RiveAvatarController())
  }

  private var unknownParts: [CandidatePartSlot: String] {
    look.unknownParts
  }

  private var shouldPause: Bool {
    !isActive || !isOnScreen || scenePhase != .active
  }

  public var body: some View {
    ZStack {
      if !unknownParts.isEmpty {
        fallbackCard(
          badge: "UNKNOWN PART",
          detail: unknownParts.sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.rawValue): \($0.value)" }
            .joined(separator: ", ")
        )
      } else if controller.isLoaded, controller.loadErrorMessage == nil {
        RiveAvatarPlayerView(controller: controller)
      } else if let errorMessage = controller.loadErrorMessage {
        fallbackCard(badge: "STATIC PORTRAIT", detail: errorMessage)
      } else {
        // Brief clean silhouette placeholder while the local .riv parses (~15ms)
        Color.clear
          .overlay {
            ProgressView()
              .tint(theme.palette.brassAccent)
              .opacity(0.45)
          }
      }
    }
    .aspectRatio(680.0 / 880.0, contentMode: .fit)
    .task {
      guard unknownParts.isEmpty else { return }
      await controller.loadIfNeeded(
        initialLook: look,
        pose: pose,
        mirrored: mirrored,
        reduceMotion: reduceMotion,
        theme: theme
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
    .onChange(of: reduceMotion) { _, _ in
      syncInputs()
    }
    .onChange(of: shoutTriggerCount) { _, _ in
      controller.fireReaction(.shout, reduceMotion: reduceMotion)
    }
    .onChange(of: winTriggerCount) { _, _ in
      controller.fireReaction(.winFlourish, reduceMotion: reduceMotion)
    }
    .onChange(of: loseTriggerCount) { _, _ in
      controller.fireReaction(.loseWince, reduceMotion: reduceMotion)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityDescription)
  }

  private func syncInputs() {
    guard unknownParts.isEmpty else { return }
    controller.apply(
      look: look,
      pose: pose,
      mirrored: mirrored,
      reduceMotion: reduceMotion,
      theme: theme
    )
  }

  private func fallbackCard(badge: String, detail: String) -> some View {
    VStack(spacing: 8) {
      Image(
        systemName: unknownParts.isEmpty ? "theatermasks.fill" : "exclamationmark.triangle.fill"
      )
      .font(.title2)
      .foregroundStyle(
        unknownParts.isEmpty ? theme.palette.brassAccent : theme.palette.loseCrimson
      )

      Text(badge)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.palette.inkOnDark)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
          unknownParts.isEmpty ? theme.palette.hudEspresso : theme.palette.loseCrimson,
          in: Capsule()
        )

      Text(look.face.replacingOccurrences(of: "_", with: " ").capitalized)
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
    let faceName = look.face.replacingOccurrences(of: "_", with: " ").capitalized
    let accName = look.accessory.replacingOccurrences(of: "_", with: " ")
    if !unknownParts.isEmpty {
      return "Candidate fallback for \(faceName), contains unknown part"
    }
    if controller.loadErrorMessage != nil {
      return "Static portrait fallback for \(faceName), animated avatar unavailable"
    }
    return "\(faceName) candidate wearing \(look.accessoryColor) \(accName), \(pose.rawValue)"
  }
}
