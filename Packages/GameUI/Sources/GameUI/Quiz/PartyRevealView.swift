import GameCore
import SwiftUI

/// Full-screen 1920s "ELECTION EXTRA · OFFICIAL PLATFORM TALLY" post-quiz reveal and political party
/// selector. Pinned header + scrollable dossier core + pinned 2-control bottom action row (`Retake` | `Claim Ticket`).
public struct PartyRevealView: View {
  public let model: MatchFlowModel
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(model: MatchFlowModel, isActive: Bool = true) {
    self.model = model
    self.isActive = isActive
  }

  private var evaluation: QuizEvaluation {
    if let latest = model.latestQuizEvaluation {
      return latest
    }
    return PoliticalPartyCatalog.evaluateQuiz(answersByCategory: [:])
  }

  private var selectedPartyId: String {
    model.selectedPartyIdInReveal ?? evaluation.recommendedParty.id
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
          route: .quiz,
          showBoardFloor: false,
          dimmed: false,
          spotlightSide: .centerSolo,
          stageLook: model.playerStageLook,
          isActive: isActive
        )

        VStack(spacing: 0) {
          dossierCard(isCompactSE: isCompactSE)
            .frame(maxWidth: contentMaxW, maxHeight: .infinity)
            .padding(.horizontal, isCompactSE ? 10 : 14)
            .padding(.top, isCompactSE ? 6 : 10)
            .padding(.bottom, isCompactSE ? 6 : 10)
        }
        .frame(width: w, height: h)

        if let errorMessage = model.errorMessage {
          SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
            .frame(maxWidth: contentMaxW)
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
  }

  private func dossierCard(isCompactSE: Bool) -> some View {
    let eval = evaluation
    let eligibleStatuses = eval.partyStatuses.filter(\.isQualified)
    let lockedStatuses = eval.partyStatuses.filter { !$0.isQualified }

    return VStack(alignment: .leading, spacing: 0) {
      // Pinned broadsheet header
      VStack(alignment: .leading, spacing: 4) {
        Text("ELECTION EXTRA · OFFICIAL PLATFORM TALLY")
          .font(theme.typography.jewelBadge)
          .tracking(1.0)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.76)

        Text("Your Platform & Party Ticket")
          .font(
            isCompactSE
              ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle
          )
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("quizResult.title")

        BroadsheetDoubleRule()
          .padding(.top, 2)
      }
      .padding(.horizontal, isCompactSE ? 14 : 18)
      .padding(.top, isCompactSE ? 12 : 16)
      .padding(.bottom, 8)

      // Scrollable dossier core
      ScrollView {
        VStack(alignment: .leading, spacing: isCompactSE ? 12 : 14) {
          topSummaryBand(eval: eval, isCompactSE: isCompactSE)

          VStack(alignment: .leading, spacing: 8) {
            Text("CHOOSE YOUR POLITICAL PARTY")
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.youGoldDeep)

            Text(
              "Win a turn on your Personal Base (★) for +2, your Party Line (⚑) for +2, or stack both (★⚑) for +3."
            )
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

            ForEach(eligibleStatuses) { status in
              eligiblePartyCard(
                status: status,
                eval: eval,
                isSelected: status.party.id == selectedPartyId,
                isCompactSE: isCompactSE
              )
            }
          }

          if !lockedStatuses.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
              Text("LOCKED COALITIONS")
                .font(theme.typography.jewelBadge)
                .tracking(0.8)
                .foregroundStyle(theme.palette.inkMuted)
                .padding(.top, 4)

              VStack(spacing: 0) {
                ForEach(Array(lockedStatuses.enumerated()), id: \.element.id) { idx, status in
                  lockedPartyRow(
                    status: status,
                    showBottomRule: idx < lockedStatuses.count - 1
                  )
                }
              }
              .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 4))
              .overlay(
                RoundedRectangle(cornerRadius: 4)
                  .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
              )
            }
          }
        }
        .padding(.horizontal, isCompactSE ? 14 : 18)
        .padding(.top, 4)
        .padding(.bottom, 18)
      }
      .scrollIndicators(.visible)

      BroadsheetDoubleRule()
        .padding(.horizontal, isCompactSE ? 14 : 18)

      // Pinned 2-control bottom action row (action-row compliant: Retake | Claim Ticket)
      HStack(spacing: 10) {
        Button {
          model.retakeQuizFromReveal()
        } label: {
          BroadsheetButtonLabel("Retake", role: .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quizResult.retakeButton")

        Button {
          model.confirmPartySelectionAndFinishQuiz()
        } label: {
          BroadsheetButtonLabel("Claim Ticket", role: .primary, trailingIcon: "checkmark")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quizResult.confirmButton")
      }
      .padding(.horizontal, isCompactSE ? 14 : 18)
      .padding(.vertical, isCompactSE ? 10 : 12)
    }
    .background {
      BroadsheetCardBackground()
    }
  }

  private func topSummaryBand(eval: QuizEvaluation, isCompactSE: Bool) -> some View {
    let compassFraction = min(1.0, max(0.0, CGFloat(eval.compassTotal) / 28.0))
    let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: isCompactSE ? 4 : 7)

    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 12) {
        // Compact candidate portrait
        ZStack(alignment: .bottom) {
          RoundedRectangle(cornerRadius: 4)
            .fill(theme.palette.vellumSheet)
          AvatarView(
            look: model.playerLook,
            pose: .smug,
            mirrored: true,
            isActive: isActive
          )
          .frame(height: isCompactSE ? 68 : 78)
          .padding(.bottom, 2)
        }
        .frame(width: isCompactSE ? 58 : 66, height: isCompactSE ? 72 : 82)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
          RoundedRectangle(cornerRadius: 4)
            .stroke(theme.palette.doubleRule, lineWidth: 1)
        )
        .accessibilityHidden(true)

        // Overall Compass Meter (0...28)
        VStack(alignment: .leading, spacing: 5) {
          HStack(alignment: .firstTextBaseline) {
            Text("COMPASS TALLY")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
            Spacer(minLength: 4)
            Text("\(eval.compassTotal) / 28")
              .font(theme.typography.hudPill)
              .monospacedDigit()
              .foregroundStyle(theme.palette.youGoldDeep)
              .accessibilityIdentifier("quizResult.compassScore")
          }

          Text(eval.overallAlignment.displayName.uppercased())
            .font(.system(.headline, design: .serif, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityIdentifier("quizResult.overallAlignment")

          GeometryReader { barProxy in
            let barW = barProxy.size.width
            ZStack(alignment: .leading) {
              RoundedRectangle(cornerRadius: 2)
                .fill(theme.palette.chartTrack)
                .frame(height: 7)
              RoundedRectangle(cornerRadius: 2)
                .fill(theme.palette.youGold)
                .frame(width: max(8, barW * compassFraction), height: 7)
            }
          }
          .frame(height: 7)

          HStack {
            Text("RADICAL (0)")
            Spacer()
            Text("MODERATE (14)")
            Spacer()
            Text("REACTIONARY (28)")
          }
          .font(.caption2.weight(.semibold))
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
        }
      }

      // 7-category compact personal stance grid
      LazyVGrid(columns: columns, spacing: 4) {
        ForEach(TopicCategory.allCases) { category in
          let base = eval.profile.base(for: category)
          VStack(spacing: 2) {
            Text(category.shortName.uppercased())
              .font(.caption2.weight(.bold))
              .foregroundStyle(theme.palette.inkSecondary)
              .lineLimit(1)
              .minimumScaleFactor(0.72)
            Text(base.shortAbbreviation.uppercased())
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
          }
          .padding(.horizontal, 4)
          .padding(.vertical, 5)
          .frame(maxWidth: .infinity)
          .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 4))
          .overlay(
            RoundedRectangle(cornerRadius: 4)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        }
      }
      .accessibilityIdentifier("quizResult.categoryGrid")
    }
    .padding(10)
    .background(theme.palette.vellumSheet.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
    .overlay(
      RoundedRectangle(cornerRadius: 4)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
  }

  private func eligiblePartyCard(
    status: PartyRequirementStatus,
    eval: QuizEvaluation,
    isSelected: Bool,
    isCompactSE: Bool
  ) -> some View {
    let party = status.party
    let platform = party.platformProfile(for: eval.profile)

    return Button {
      model.selectPartyInReveal(party.id)
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        HStack(alignment: .top, spacing: 8) {
          Image(systemName: party.crestSymbol)
            .font(.headline.weight(.bold))
            .foregroundStyle(isSelected ? theme.palette.youGoldDeep : theme.palette.inkPrimary)
            .frame(width: 28, height: 28)
            .background(
              isSelected ? theme.palette.youGoldSurface : theme.palette.vellumSheet,
              in: RoundedRectangle(cornerRadius: 4)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 4)
                .stroke(
                  isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                  lineWidth: 1
                )
            )

          VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
              Text(party.name)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.palette.inkPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.82)

              Spacer(minLength: 4)

              if isSelected {
                Text("SELECTED")
                  .font(.caption2.weight(.heavy))
                  .tracking(0.6)
                  .foregroundStyle(theme.palette.inkOnDark)
                  .padding(.horizontal, 7)
                  .padding(.vertical, 3)
                  .background(theme.palette.youGold, in: RoundedRectangle(cornerRadius: 3))
              }
            }

            Text(party.tagline)
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.inkSecondary)
              .multilineTextAlignment(.leading)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

        HStack(spacing: 6) {
          Text("\(status.exactMatchCount)/7 personal + party +3 arenas")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
          Spacer(minLength: 0)
        }

        // Compact row of the party's 7 arena stances
        HStack(spacing: 3) {
          ForEach(TopicCategory.allCases) { category in
            let partyStance = platform.base(for: category)
            let matchesPersonal = partyStance == eval.profile.base(for: category)
            VStack(spacing: 1) {
              Text(category.shortName.prefix(3).uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.palette.inkMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
              Text(partyStance.shortAbbreviation.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(
                  matchesPersonal ? theme.palette.youGoldDeep : theme.palette.inkPrimary
                )
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            }
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity)
            .background(
              matchesPersonal ? theme.palette.youGoldSurface : theme.palette.vellumSheet,
              in: RoundedRectangle(cornerRadius: 3)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 3)
                .stroke(
                  matchesPersonal ? theme.palette.youGold.opacity(0.6) : theme.palette.hairline,
                  lineWidth: 0.75
                )
            )
          }
        }
      }
      .padding(isCompactSE ? 10 : 12)
      .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
      .background(
        isSelected ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
        in: RoundedRectangle(cornerRadius: 4)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 4)
          .stroke(
            isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
            lineWidth: isSelected ? 1.8 : 1.0
          )
      )
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("quizResult.party.\(party.id)")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityLabel(
      "\(party.name), \(status.exactMatchCount) of 7 double-bonus arenas\(isSelected ? ", selected" : "")"
    )
  }

  private func lockedPartyRow(
    status: PartyRequirementStatus,
    showBottomRule: Bool
  ) -> some View {
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: 8) {
        Image(systemName: "lock.fill")
          .font(.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkMuted)
          .padding(.top, 2)

        VStack(alignment: .leading, spacing: 2) {
          Text(status.party.name)
            .font(theme.typography.caption.weight(.semibold))
            .foregroundStyle(theme.palette.inkSecondary)
          Text("Needs: \(status.party.requirementsSummary)")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 0)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)

      if showBottomRule {
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
      }
    }
    .accessibilityIdentifier("quizResult.lockedParty.\(status.party.id)")
  }
}
