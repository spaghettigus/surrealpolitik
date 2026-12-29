import SwiftUI

/// Non-button flat telemetry matchmaking sheet with a single 44pt+ Cancel button.
public struct MatchmakingQueueSheet: View {
  public let progress: QueueProgress?
  public let onCancel: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(progress: QueueProgress?, onCancel: @escaping () -> Void) {
    self.progress = progress
    self.onCancel = onCancel
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 380,
      isBarrierDismissDisabled: true
    ) {
      VStack(spacing: 16) {
        VStack(spacing: 6) {
          Text("Searching the Chamber")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)

          Text("Pairing you with a rival debater.")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
            .multilineTextAlignment(.center)
        }

        // Flat non-button telemetry readout
        VStack(spacing: 8) {
          HStack(spacing: 8) {
            ProgressView()
              .tint(theme.palette.youGold)
            Text("Waiting \(formattedWait)")
              .font(theme.typography.sectionHeader)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkPrimary)
          }

          Text("Matching near rating ±\(progress?.ratingBracket ?? 100)")
            .font(theme.typography.caption)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
          RoundedRectangle(cornerRadius: 12)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("online.queueStatus")

        // Sole 44pt+ Cancel control
        Button {
          onCancel()
        } label: {
          Text("Cancel")
            .font(theme.typography.actionButton)
            .foregroundStyle(theme.palette.inkPrimary)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumSheet, in: Capsule())
            .overlay(
              Capsule().stroke(theme.palette.inkPrimary.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("online.queueCancelButton")
      }
      .padding(22)
    }
  }

  private var formattedWait: String {
    let totalSeconds = max(0, (progress?.waitedMs ?? 0) / 1_000)
    let minutes = totalSeconds / 60
    let seconds = totalSeconds % 60
    return String(format: "%d:%02d", minutes, seconds)
  }
}
