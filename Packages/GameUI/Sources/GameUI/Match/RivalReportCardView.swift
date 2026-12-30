import GameCore
import SwiftUI

/// Reusable WCAG AAA archival scouting dossier for `PlayerReportCard`.
/// Renders cleanly both as a compact non-blocking in-debate card (above the Brass Pinwheel)
/// and as a full-detail dossier inside `PlayerProfileSheet`.
public struct RivalReportCardView: View {
  public let card: PlayerReportCard
  public let rivalName: String?
  public let compact: Bool
  public let maxHeight: CGFloat?
  public let onReport: (() -> Void)?
  public let onBlock: (() -> Void)?
  public let onDismiss: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    card: PlayerReportCard,
    rivalName: String? = nil,
    compact: Bool = false,
    maxHeight: CGFloat? = nil,
    onReport: (() -> Void)? = nil,
    onBlock: (() -> Void)? = nil,
    onDismiss: (() -> Void)? = nil
  ) {
    self.card = card
    self.rivalName = rivalName
    self.compact = compact
    self.maxHeight = maxHeight
    self.onReport = onReport
    self.onBlock = onBlock
    self.onDismiss = onDismiss
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: compact ? 5 : 12) {
      // Header row
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(rivalName.map { "\($0.uppercased()) · SCOUTING" } ?? "SCOUTING REPORT")
            .font(theme.typography.jewelBadge)
            .tracking(0.6)
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.76)

          Text("\(card.wins)W–\(card.losses)L–\(card.draws)D")
            .font(compact ? theme.typography.sectionHeader : theme.typography.stageTitle)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }

        Spacer(minLength: 4)

        if !card.recentForm.isEmpty {
          recentFormDots
        }

        if let onDismiss {
          Button(action: onDismiss) {
            Image(systemName: "xmark")
              .font(.caption.weight(.bold))
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
              .background(theme.palette.controlInactiveFill, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.inkPrimary.opacity(0.55), lineWidth: 1.1)
              )
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Dismiss rival report card")
          .accessibilityIdentifier("rivalCard.dismissButton")
        }
      }

      if let maxHeight {
        ScrollView {
          cardDetailContent
        }
        .scrollIndicators(.visible)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: max(76, maxHeight - 66))
      } else {
        cardDetailContent
      }
    }
    .padding(compact ? 8 : 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.50 : 0.72),
          lineWidth: 1.35
        )
    )
    .overlay(
      RoundedRectangle(cornerRadius: 1)
        .stroke(theme.palette.doubleRule.opacity(0.75), lineWidth: 0.6)
        .padding(3)
    )
    .shadow(color: .black.opacity(compact ? 0.16 : 0.06), radius: compact ? 10 : 4, y: 3)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("rival.reportCard")
  }

  @ViewBuilder
  private var cardDetailContent: some View {
    VStack(alignment: .leading, spacing: compact ? 5 : 12) {
      if !card.hasEnoughData {
        insufficientDataView
      } else {
        tendenciesContent
      }

      if onReport != nil || onBlock != nil {
        HStack(spacing: 8) {
          Spacer(minLength: 0)

          if let onReport {
            Button(action: onReport) {
              HStack(spacing: 4) {
                Image(systemName: "flag")
                  .font(.caption2.weight(.bold))
                Text("REPORT")
                  .font(.system(.caption2, design: .serif, weight: .bold))
                  .tracking(0.4)
              }
              .foregroundStyle(theme.palette.loseCrimson)
              .padding(.horizontal, 12)
              .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.loseCrimson.opacity(0.65), lineWidth: 1.1)
              )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("rivalCard.reportButton")
          }

          if let onBlock {
            Button(action: onBlock) {
              HStack(spacing: 4) {
                Image(systemName: "hand.raised.slash")
                  .font(.caption2.weight(.bold))
                Text("BLOCK")
                  .font(.system(.caption2, design: .serif, weight: .bold))
                  .tracking(0.4)
              }
              .foregroundStyle(theme.palette.loseCrimson)
              .padding(.horizontal, 12)
              .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.loseCrimson.opacity(0.65), lineWidth: 1.1)
              )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("rivalCard.blockButton")
          }
        }
      }
    }
  }

  private var recentFormDots: some View {
    HStack(spacing: 4) {
      ForEach(Array(card.recentForm.prefix(5).enumerated()), id: \.offset) { _, result in
        let letter: String =
          switch result {
          case .you: "W"
          case .opponent: "L"
          case .none: "D"
          }
        let bg: Color =
          switch result {
          case .you: theme.palette.winEmerald
          case .opponent: theme.palette.loseCrimson
          case .none: theme.palette.lockedStone
          }
        let fg: Color = result == .none ? theme.palette.inkSecondary : theme.palette.inkOnDark
        Text(letter)
          .font(.caption2.weight(.bold))
          .foregroundStyle(fg)
          .frame(width: 20, height: 20)
          .background(bg, in: RoundedRectangle(cornerRadius: 2))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(recentFormAccessibilityLabel)
  }

  private var recentFormAccessibilityLabel: String {
    let words = card.recentForm.prefix(5).map { result -> String in
      switch result {
      case .you: "Win"
      case .opponent: "Loss"
      case .none: "Draw"
      }
    }
    return "Recent form: \(words.joined(separator: ", "))"
  }

  private var insufficientDataView: some View {
    let current = min(card.completedHumanMatches, card.minimumMatchesRequired)
    let required = max(1, card.minimumMatchesRequired)
    let fraction = CGFloat(current) / CGFloat(required)

    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("\(card.completedHumanMatches) / \(card.minimumMatchesRequired) human debates")
          .font(theme.typography.caption)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
        Spacer()
        Text("\(Int((fraction * 100).rounded()))%")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.youGoldDeep)
      }

      GeometryReader { proxy in
        ZStack(alignment: .leading) {
          Rectangle()
            .fill(theme.palette.chartTrack)
          Rectangle()
            .fill(theme.palette.youOxblood)
            .frame(width: max(6, proxy.size.width * fraction))
        }
      }
      .frame(height: 6)

      Text(
        "Scouting report unlocks after \(card.minimumMatchesRequired) completed human debates. Excludes computer matches and auto-picks."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityIdentifier("rivalCard.insufficientData")
  }

  private var tendenciesContent: some View {
    VStack(alignment: .leading, spacing: compact ? 5 : 10) {
      if let strongest = card.strongestCategory, let weakest = card.weakestCategory {
        HStack(spacing: 8) {
          topicPill(
            label: "STRONGEST",
            value: strongest.shortName,
            accent: theme.palette.winEmerald
          )
          topicPill(
            label: "WEAKEST",
            value: weakest.shortName,
            accent: theme.palette.loseCrimson
          )
        }
      }

      let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
      ]
      LazyVGrid(columns: columns, spacing: 6) {
        metricTile(title: "LOYALTY 2×", value: formatBps(card.loyaltyRateBps))
        metricTile(title: "HOLD RATE", value: formatBps(card.holdRateBps))
        metricTile(title: "AVG PACE", value: formatPace(card.averagePickMilliseconds))
        if !compact {
          metricTile(
            title: "WIN HOLD",
            value: formatBps(card.postWinHoldRateBps),
            accessibilityLabel: "Post-win hold rate, \(formatBps(card.postWinHoldRateBps))"
          )
          metricTile(
            title: "LOSS SHIFT",
            value: formatBps(card.postLossShiftRateBps),
            accessibilityLabel: "Post-loss shift rate, \(formatBps(card.postLossShiftRateBps))"
          )
          metricTile(title: "COMEBACKS", value: "\(card.comebackWins)")
        }
      }
    }
  }

  private func topicPill(label: String, value: String, accent: Color) -> some View {
    VStack(alignment: .leading, spacing: compact ? 1 : 2) {
      Text(label)
        .font(.caption2.weight(.bold))
        .foregroundStyle(accent)
        .lineLimit(1)
      Text(value)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
    .padding(.horizontal, compact ? 8 : 10)
    .padding(.vertical, compact ? 4 : 6)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }

  private func metricTile(
    title: String,
    value: String,
    accessibilityLabel: String? = nil
  ) -> some View {
    VStack(alignment: .leading, spacing: compact ? 1 : 2) {
      Text(title)
        .font(.caption2.weight(.bold))
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
      Text(value)
        .font(compact ? theme.typography.caption.weight(.bold) : theme.typography.sectionHeader)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
    }
    .padding(.horizontal, compact ? 7 : 8)
    .padding(.vertical, compact ? 4 : 6)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel ?? "\(title), \(value)")
  }

  private func formatBps(_ bps: Int?) -> String {
    guard let bps else { return "-" }
    let pct = (bps + 50) / 100
    return "\(pct)%"
  }

  private func formatPace(_ ms: Int?) -> String {
    guard let ms else { return "-" }
    let tenths = (ms + 50) / 100
    return "\(tenths / 10).\(tenths % 10)s"
  }
}
