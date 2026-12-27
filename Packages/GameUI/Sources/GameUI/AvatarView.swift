import SwiftUI

/// Single avatar rendering boundary. Phase 2 draws a geometric stand-in;
/// Phase 4 swaps the implementation to a Rive rig without changing callers.
public struct AvatarView: View {
  public let look: AvatarLook
  public let shoutTriggerCount: Int

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(look: AvatarLook, shoutTriggerCount: Int = 0) {
    self.look = look
    self.shoutTriggerCount = shoutTriggerCount
  }

  public var body: some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      ZStack {
        RoundedRectangle(cornerRadius: NewsprintTokens.Radius.subtle)
          .fill(NewsprintTokens.Colors.paperElevated)
          .overlay(
            RoundedRectangle(cornerRadius: NewsprintTokens.Radius.subtle)
              .stroke(NewsprintTokens.Colors.ink, lineWidth: NewsprintTokens.Border.rule)
          )

        VStack(spacing: NewsprintTokens.Spacing.xs) {
          hatSilhouette
          headSilhouette
          Text(formattedPart(look.eyes))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(NewsprintTokens.Colors.inkSecondary)
        }
        .padding(NewsprintTokens.Spacing.sm)
      }
      .frame(width: 96, height: 112)
      .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: shoutTriggerCount)

      Text(formattedPart(look.head))
        .font(.caption.weight(.bold))
        .foregroundStyle(NewsprintTokens.Colors.ink)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(accessibilityDescription)
  }

  private var hatSilhouette: some View {
    Group {
      switch look.hat {
      case "top_hat":
        VStack(spacing: 0) {
          Rectangle()
            .fill(NewsprintTokens.Colors.ink)
            .frame(width: 28, height: 16)
          Rectangle()
            .fill(NewsprintTokens.Colors.ink)
            .frame(width: 44, height: 4)
        }
      case "bowler":
        VStack(spacing: 0) {
          Capsule()
            .fill(NewsprintTokens.Colors.ink)
            .frame(width: 34, height: 14)
          Rectangle()
            .fill(NewsprintTokens.Colors.ink)
            .frame(width: 42, height: 4)
        }
      default:
        Capsule()
          .fill(NewsprintTokens.Colors.ink)
          .frame(width: 36, height: 8)
      }
    }
  }

  private var headSilhouette: some View {
    ZStack {
      Circle()
        .stroke(NewsprintTokens.Colors.ink, lineWidth: NewsprintTokens.Border.rule)
        .frame(width: 42, height: 42)
      Text(String(look.head.prefix(1)).uppercased())
        .font(.headline.weight(.bold))
        .foregroundStyle(NewsprintTokens.Colors.ink)
    }
  }

  private func formattedPart(_ raw: String) -> String {
    raw.replacingOccurrences(of: "_", with: " ").capitalized
  }

  private var accessibilityDescription: String {
    let head = formattedPart(look.head)
    let hat = formattedPart(look.hat)
    let eyes = formattedPart(look.eyes)
    let appendage = formattedPart(look.appendage)
    return "Candidate avatar: \(head) wearing \(hat), \(eyes) eyes, \(appendage)"
  }
}
