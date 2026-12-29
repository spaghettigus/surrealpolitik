import GameClient
import SwiftUI

/// Non-button flat telemetry matchmaking sheet with a single 44pt+ Cancel / Leave Queue button.
public struct MatchmakingQueueSheet: View {
  public let progress: QueueProgress?
  public let onCancel: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(progress: QueueProgress?, onCancel: @escaping () -> Void) {
    self.progress = progress
    self.onCancel = onCancel
  }

  private var isSeasonClosing: Bool {
    progress?.hold == .seasonRollingOver
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 380,
      isBarrierDismissDisabled: true
    ) {
      VStack(spacing: 16) {
        VStack(spacing: 6) {
          if isSeasonClosing {
            Text("QUARTERLY ROLLOVER")
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.medalGold)
              .padding(.horizontal, 10)
              .padding(.vertical, 4)
              .background(theme.palette.medalGoldSurface, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.medalGold.opacity(0.6), lineWidth: 1))
              .accessibilityIdentifier("online.queueSeasonClosingNotice")
          }

          Text(isSeasonClosing ? "Season Closing" : "Searching the Chamber")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)

          Text(
            isSeasonClosing
              ? "Final quarterly standings are settling. Your wait time is preserved and pairing resumes automatically once the tally closes."
              : "Pairing you with a rival debater."
          )
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        }

        // Flat non-button telemetry readout
        VStack(spacing: 8) {
          HStack(spacing: 8) {
            ProgressView()
              .tint(isSeasonClosing ? theme.palette.medalGold : theme.palette.youGold)
            Text("Waiting \(formattedWait)")
              .font(theme.typography.sectionHeader)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkPrimary)
          }

          Text(
            isSeasonClosing
              ? "Wait time preserved while final results settle"
              : "Matching near rating ±\(progress?.ratingBracket ?? 100)"
          )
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

        // Sole 44pt+ Cancel / Leave Queue control
        Button {
          onCancel()
        } label: {
          Text(isSeasonClosing ? "Leave Queue" : "Cancel")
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
