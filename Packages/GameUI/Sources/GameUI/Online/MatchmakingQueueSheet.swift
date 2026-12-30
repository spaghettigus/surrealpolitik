import GameClient
import GameCore
import SwiftUI

/// Non-button flat telemetry matchmaking sheet with optional 30-second Clockwork Automaton fallback
/// and a single 44pt+ Cancel / Leave Queue button.
public struct MatchmakingQueueSheet: View {
  public let progress: QueueProgress?
  public let onAcceptComputer: ((ComputerMatchDifficulty) -> Void)?
  public let onCancel: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    progress: QueueProgress?,
    onAcceptComputer: ((ComputerMatchDifficulty) -> Void)? = nil,
    onCancel: @escaping () -> Void
  ) {
    self.progress = progress
    self.onAcceptComputer = onAcceptComputer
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
          Text(isSeasonClosing ? "Season Closing" : "Searching the Chamber")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(
              isSeasonClosing ? "online.queueSeasonClosingNotice" : "online.queueTitle"
            )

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
              : (progress?.computerOffer != nil
                ? "Still searching for a human rival…"
                : "Matching near rating ±\(progress?.ratingBracket ?? 100)")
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

        if let offer = progress?.computerOffer, !isSeasonClosing {
          computerOfferCard(offer)
        }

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

  private func computerOfferCard(_ offer: ClientComputerOffer) -> some View {
    let options: [ClientComputerStakeOption] =
      offer.options.isEmpty
      ? ComputerMatchDifficulty.allCases.map {
        ClientComputerStakeOption(
          difficulty: $0,
          winDelta: offer.isCapped ? 0 : $0.winDelta,
          lossDelta: offer.isCapped ? 0 : $0.lossDelta
        )
      }
      : offer.options

    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Image(systemName: "cpu")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.youGoldDeep)
        Text("Play Clockwork Automaton")
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
      }

      Text(
        offer.isCapped
          ? "Season computer cap (+\(offer.seasonCap)) reached · unrated"
          : "Challenge an automaton now or stay queued for a human rival."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .fixedSize(horizontal: false, vertical: true)

      HStack(spacing: 6) {
        ForEach(options, id: \.difficulty) { option in
          let stakesText =
            offer.isCapped
            ? "0 / 0"
            : "+\(option.winDelta) / \(option.lossDelta)"
          Button {
            onAcceptComputer?(option.difficulty)
          } label: {
            VStack(spacing: 2) {
              Text(option.difficulty.displayName)
                .font(theme.typography.actionButton)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
              Text(stakesText)
                .font(theme.typography.jewelBadge)
                .monospacedDigit()
                .foregroundStyle(theme.palette.youGoldDeep)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget + 4)
            .background(theme.palette.controlSelectedFill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .stroke(theme.palette.doubleRule, lineWidth: 1.2)
            )
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("online.queueComputer.\(option.difficulty.rawValue)")
          .accessibilityLabel(
            "Play \(option.difficulty.displayName) Clockwork Automaton, rating stakes \(stakesText)"
          )
        }
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityIdentifier("online.queueComputerOffer")
  }

  private var formattedWait: String {
    let totalSeconds = max(0, (progress?.waitedMs ?? 0) / 1_000)
    let minutes = totalSeconds / 60
    let seconds = totalSeconds % 60
    return String(format: "%d:%02d", minutes, seconds)
  }
}
