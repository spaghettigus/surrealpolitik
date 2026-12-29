import GameClient
import GameCore
import SwiftUI

/// Post-match finale screen on the Light Surreal Theater stage with both full-body Rive
/// candidates in final victory/defeat/deadlock poses, final tally plaque, and turn ledger.
public struct MatchResultView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(model: MatchFlowModel, accountModel: AccountSessionModel? = nil) {
    self.model = model
    self.accountModel = accountModel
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
          route: .result,
          showBoardFloor: false,
          dimmed: false,
          spotlightSide: resultSpotlight
        )

        VStack(spacing: 0) {
          HStack {
            Text("FINAL TALLY")
              .font(.system(.subheadline, design: .serif, weight: .bold))
              .tracking(1.8)
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 14)
              .frame(minHeight: theme.metrics.minTapTarget)
              .editorialFloatingPill()
              .accessibilityAddTraits(.isHeader)
            Spacer()
          }
          .frame(maxWidth: contentMaxW)
          .padding(.horizontal, 16)
          .padding(.top, isCompactSE ? 4 : 8)
          .dynamicTypeSize(...DynamicTypeSize.large)

          GeometryReader { stageProxy in
            let stageH = stageProxy.size.height
            let avatarH = min(max(150, stageH - 26), isRegular ? 490 : 325)

            ZStack(alignment: .bottom) {
              StageFloorBand(
                height: isRegular ? 56 : 40,
                horizontalInset: theme.curtainWidth(for: .result, containerWidth: w)
              )

              HStack(alignment: .bottom, spacing: -14) {
                AvatarView(look: model.playerLook, pose: model.playerPose, mirrored: true)
                  .frame(height: avatarH, alignment: .bottom)
                AvatarView(look: model.opponentLook, pose: model.opponentPose, mirrored: false)
                  .frame(height: avatarH, alignment: .bottom)
              }
              .padding(.bottom, isRegular ? 10 : 4)
            }
            .frame(width: stageProxy.size.width, height: stageH, alignment: .bottom)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)

          resultSheet(isCompactSE: isCompactSE)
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

  private var resultSpotlight: TheaterStageBackdrop.SpotlightSide {
    let outcome =
      model.matchEnding?.outcome
      ?? {
        if case .finished(let visible) = model.visibleState?.phase {
          return visible
        }
        return nil
      }()
    switch outcome {
    case .youWon: return .leftWinner
    case .opponentWon: return .rightWinner
    default: return .balanced
    }
  }

  private func resultSheet(isCompactSE: Bool) -> some View {
    let history = model.visibleState?.history ?? []

    return VStack(spacing: isCompactSE ? 10 : 14) {
      VStack(spacing: 4) {
        Text(model.outcomeTitle)
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityIdentifier("result.outcomeTitle")

        Text(model.outcomeSubtitle)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
      }

      // Score plaque (Burnt Sienna = YOU, Cobalt = OPP)
      HStack(spacing: 12) {
        scorePlaque(
          label: "YOU", score: model.playerScoreText, color: theme.palette.youGold, onDark: true)
        scorePlaque(
          label: "OPP", score: model.opponentScoreText, color: theme.palette.oppCobalt, onDark: true
        )
      }
      .accessibilityIdentifier("result.scoreSummary")

      if let rating = model.matchEnding?.yourRating {
        ratingDeltaPlaque(
          rating: rating,
          isDoubleForfeit: model.matchEnding?.endReason == .doubleForfeit,
          previousBest: accountModel?.account?.lifetimeBestElo
        )
      }

      // Compact scrollable turn ledger (hidden when a forfeit ends the debate before turn 1 scores)
      if history.isEmpty {
        Text("Concluded before the first ballot was scored.")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 10)
          .padding(.horizontal, 12)
          .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
          .overlay(
            RoundedRectangle(cornerRadius: 12)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
      } else {
        VStack(alignment: .leading, spacing: 4) {
          Text("TURN LOG · \(history.count) \(history.count == 1 ? "TURN" : "TURNS")")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)

          ScrollView {
            VStack(spacing: 6) {
              ForEach(history, id: \.turnIndex) { turn in
                HStack(spacing: 8) {
                  Text("T\(turn.turnIndex + 1)")
                    .font(theme.typography.jewelBadge)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.inkMuted)
                    .frame(width: 26, alignment: .leading)

                  Text(turn.yourMove?.displayName ?? "Missed")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .lineLimit(1)

                  Text("vs")
                    .font(.caption2)
                    .foregroundStyle(theme.palette.inkMuted)

                  Text(turn.opponentMove?.displayName ?? "Missed")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.palette.inkSecondary)
                    .lineLimit(1)

                  Spacer(minLength: 4)

                  Text(turnDeltaBadge(turn))
                    .font(theme.typography.jewelBadge)
                    .monospacedDigit()
                    .foregroundStyle(turnDeltaColor(turn))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 10))
              }
            }
            .padding(.bottom, 12)
          }
          .scrollIndicators(.visible)
          .frame(maxHeight: isCompactSE ? 104 : 138)
          .overlay(alignment: .bottom) {
            LinearGradient(
              colors: [theme.palette.vellumSheet.opacity(0), theme.palette.vellumSheet],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 18)
            .allowsHitTesting(false)
          }
        }
      }

      // Clean two-control action row: full-capsule hit targets inside each button label!
      HStack(spacing: 10) {
        Button {
          model.returnToHome()
        } label: {
          Text("Home")
            .font(theme.typography.actionButton)
            .foregroundStyle(theme.palette.inkPrimary)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumElevated, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("result.homeButton")

        Button {
          model.playAgain()
        } label: {
          Text(model.isOnlineSession || model.isOnlineMatch ? "Play Again" : "Debate Again")
            .font(theme.typography.actionButton)
            .foregroundStyle(theme.palette.inkOnDark)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.hudEspresso, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("result.playAgainButton")
      }
    }
    .padding(.horizontal, 18)
    .padding(.top, isCompactSE ? 14 : 18)
    .padding(.bottom, isCompactSE ? 10 : 16)
    .frame(maxWidth: .infinity)
    .editorialPaperSheet()
  }

  private func ratingDeltaPlaque(
    rating: ClientRatingChange,
    isDoubleForfeit: Bool,
    previousBest: Int?
  ) -> some View {
    let delta = rating.delta
    let deltaText = delta > 0 ? "+\(delta)" : "\(delta)"
    let deltaColor: Color =
      if delta > 0 {
        theme.palette.winEmerald
      } else if delta < 0 {
        theme.palette.loseCrimson
      } else {
        theme.palette.inkMuted
      }

    let subCaption: String? = {
      if isDoubleForfeit {
        return "NO RATING CHANGE"
      }
      if let previousBest {
        if rating.after > previousBest {
          return "NEW CAREER BEST"
        }
        return "CAREER BEST \(previousBest)"
      }
      return nil
    }()

    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text("SEASON RATING")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkSecondary)

        Text("\(rating.before) → \(rating.after)")
          .font(.system(.headline, design: .serif, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkPrimary)
      }

      Spacer(minLength: 8)

      VStack(alignment: .trailing, spacing: 3) {
        Text(deltaText)
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(delta == 0 ? theme.palette.inkSecondary : theme.palette.inkOnDark)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(
            delta == 0 ? theme.palette.lockedStone : deltaColor,
            in: Capsule()
          )

        if let subCaption {
          Text(subCaption)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(
              subCaption == "NEW CAREER BEST" ? theme.palette.winEmerald : theme.palette.inkMuted
            )
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("result.ratingDelta")
  }

  private func scorePlaque(label: String, score: String, color: Color, onDark: Bool) -> some View {
    HStack {
      Text(label)
        .font(theme.typography.jewelBadge)
        .foregroundStyle(
          onDark ? theme.palette.inkOnDark.opacity(0.85) : theme.palette.inkPrimary.opacity(0.78))
      Spacer()
      Text(score)
        .font(.system(.title3, design: .serif, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(onDark ? theme.palette.inkOnDark : theme.palette.inkPrimary)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity)
    .background(color, in: RoundedRectangle(cornerRadius: 14))
  }

  private func turnDeltaBadge(_ turn: VisibleTurnResolution) -> String {
    switch turn.winner {
    case .you: "YOU \(HalfPointFormatter.formatDelta(turn.yourDeltaHalfPoints))"
    case .opponent: "OPP \(HalfPointFormatter.formatDelta(turn.opponentDeltaHalfPoints))"
    case .none: "TIE 0.0"
    }
  }

  private func turnDeltaColor(_ turn: VisibleTurnResolution) -> Color {
    switch turn.winner {
    case .you: theme.palette.winEmerald
    case .opponent: theme.palette.loseCrimson
    case .none: theme.palette.inkMuted
    }
  }
}
