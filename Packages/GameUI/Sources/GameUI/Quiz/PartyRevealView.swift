import GameClient
import GameCore
import SwiftUI

/// Full-screen 1920s "ELECTION EXTRA · OFFICIAL PLATFORM TALLY" post-quiz reveal and political party
/// selector. Pinned header + scrollable dossier core + pinned 2-control bottom action row (`Retake` | `Claim Ticket`).
public struct PartyRevealView: View {
  public let model: MatchFlowModel
  public let accountModel: AccountSessionModel?
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isConfirmingRetake = false

  public init(
    model: MatchFlowModel,
    accountModel: AccountSessionModel? = nil,
    isActive: Bool = true
  ) {
    self.model = model
    self.accountModel = accountModel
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

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(
          maxContentWidth: contentMaxW,
          title: "PARTY TICKET",
          isCompactSE: isCompactSE,
          titleIdentifier: "quizResult.title"
        ) {
          MarqueeBackButton(
            "HOME",
            isEnabled: !model.isSubmittingPartySelection && model.admittedPartyCharterId == nil,
            identifier: "quizResult.closeButton",
            accessibilityLabel: "Return home without saving party ticket"
          ) {
            model.exitQuizToHome()
          }
        } trailing: {
          let pillShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          Text("\(evaluation.compassTotal)/28")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(theme.palette.vellumElevated, in: pillShape)
            .overlay(
              pillShape.stroke(
                theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.55),
                lineWidth: 1.1
              )
            )
            .accessibilityIdentifier("quizResult.compassScore")
            .accessibilityLabel("Compass tally \(evaluation.compassTotal) out of 28")
        }
        .zIndex(2)

        ZStack(alignment: .top) {
          if isRegular {
            TheaterStageBackdrop(
              route: .quiz,
              showBoardFloor: false,
              dimmed: false,
              spotlightSide: .centerSolo,
              ignoresTopSafeArea: false,
              stageLook: model.playerStageLook,
              isActive: isActive
            )
          } else {
            ZStack {
              theme.palette.vellumSheet
              PaperGrainOverlay(opacityScale: 0.55)
            }
            .ignoresSafeArea(edges: .bottom)
            .accessibilityHidden(true)
          }

          dossierCard(isCompactSE: isCompactSE, isRegular: isRegular)
            .frame(maxWidth: contentMaxW, maxHeight: .infinity)
            .padding(.top, isRegular ? 8 : 0)

          if let errorMessage = model.errorMessage {
            SurrealErrorBanner(message: errorMessage, onDismiss: { model.dismissError() })
              .frame(maxWidth: contentMaxW)
              .padding(.horizontal, 16)
              .padding(.top, 10)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
    }
    .background(theme.palette.vellumSheet.ignoresSafeArea())
    .confirmationDialog(
      "Retake Alignment Quiz?",
      isPresented: $isConfirmingRetake,
      titleVisibility: .visible
    ) {
      Button("Retake Quiz", role: .destructive) {
        model.retakeQuizFromReveal()
      }
      Button("Keep Results", role: .cancel) {}
    } message: {
      Text("Your 21 quiz answers and current platform tally will be cleared.")
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .sensoryFeedback(.selection, trigger: model.wheelTickHapticCount) { _, _ in
      !reduceMotion
    }
    .task {
      await accountModel?.refreshPartySwitchStatusIfSignedIn()
    }
  }

  private func dossierCard(isCompactSE: Bool, isRegular: Bool) -> some View {
    let eval = evaluation
    let rules = RuleSet.v6Offline
    let baseWinText = HalfPointFormatter.formatCompactWin(rules.unalignedWinHalfPoints)
    let partyWinText = HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.partyMatchBonusHalfPoints
    )
    let stackedWinText = HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
        + rules.partyMatchBonusHalfPoints
    )
    let eligibleStatuses = eval.partyStatuses.filter(\.isQualified).sorted { lhs, rhs in
      let lhsRec = lhs.party.id == eval.recommendedParty.id
      let rhsRec = rhs.party.id == eval.recommendedParty.id
      if lhsRec != rhsRec { return lhsRec }
      return false
    }
    let lockedStatuses = eval.partyStatuses.filter { !$0.isQualified }

    return VStack(alignment: .leading, spacing: 0) {
      // Scrollable dossier core
      ScrollView {
        VStack(alignment: .leading, spacing: isCompactSE ? 9 : 11) {
          topSummaryBand(eval: eval, isCompactSE: isCompactSE, isRegular: isRegular)

          if let switchStatus = accountModel?.partySwitchStatus, accountModel?.isSignedIn == true {
            seasonalSwitchNotice(status: switchStatus)
          }

          VStack(alignment: .leading, spacing: isCompactSE ? 6 : 8) {
            Text("CHOOSE YOUR POLITICAL PARTY")
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.youGoldDeep)

            Text(
              "Base win \(baseWinText)% · +1% Personal · +1% Party (max \(stackedWinText)%) · -1% Betrayal."
            )
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

            if let selectedParty = PoliticalPartyCatalog.party(id: selectedPartyId) {
              PartyBossDispatchView(
                party: selectedParty,
                event: .welcome,
                pose: .smug,
                isActive: isActive,
                isCompact: true
              )
              .accessibilityIdentifier("quizResult.bossWelcomeDispatch")
            }

            ForEach(eligibleStatuses) { status in
              let isFrontrunner =
                accountModel?.isSignedIn == true
                && accountModel?.partySwitchStatus?.frontrunnerPartyId == status.party.id
              eligiblePartyCard(
                status: status,
                eval: eval,
                partyWinText: partyWinText,
                stackedWinText: stackedWinText,
                isSelected: status.party.id == selectedPartyId,
                isRecommended: status.party.id == eval.recommendedParty.id,
                isCurrentFrontrunner: isFrontrunner,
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
              .background(
                theme.palette.vellumSheet,
                in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              )
              .overlay(
                RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                  .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
              )
            }
          }
        }
        .padding(.horizontal, isCompactSE ? 12 : 16)
        .padding(.top, isCompactSE ? 8 : 10)
        .padding(.bottom, 26)
      }
      .scrollIndicators(.visible)
      .overlay(alignment: .bottom) {
        LinearGradient(
          stops: [
            .init(color: theme.palette.vellumSheet.opacity(0), location: 0.0),
            .init(color: theme.palette.vellumSheet.opacity(0.86), location: 0.72),
            .init(color: theme.palette.vellumSheet, location: 1.0),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(height: 22)
        .allowsHitTesting(false)
      }

      // Pinned 2-control bottom action row (action-row compliant: Retake | Claim Ticket)
      let isKeepingCurrentParty =
        accountModel?.isSignedIn == true && accountModel?.account?.partyId == selectedPartyId
      let isBusy = model.isSubmittingPartySelection || model.admittedPartyCharterId != nil
      EditorialActionRow(showTopRule: true) {
        Button {
          isConfirmingRetake = true
        } label: {
          BroadsheetButtonLabel(
            "Retake",
            role: .secondary,
            isEnabled: !isBusy
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(isBusy)
        .accessibilityIdentifier("quizResult.retakeButton")

        Button {
          model.confirmPartySelectionAndFinishQuiz(withCharterStamp: !reduceMotion)
        } label: {
          BroadsheetButtonLabel(
            model.admittedPartyCharterId != nil
              ? "Admitted!"
              : (isKeepingCurrentParty ? "Keep Ticket" : "Claim Ticket"),
            role: .primary,
            isEnabled: !isBusy,
            isWorking: model.isSubmittingPartySelection,
            trailingIcon: model.isSubmittingPartySelection ? nil : "checkmark"
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(isBusy)
        .accessibilityIdentifier("quizResult.confirmButton")
      }
      .padding(.horizontal, isCompactSE ? 12 : 16)
      .padding(.top, 2)
      .padding(.bottom, isCompactSE ? 8 : 12)
      .sensoryFeedback(.impact(weight: .heavy), trigger: model.admittedPartyCharterId) { _, new in
        new != nil && !reduceMotion
      }
    }
    .gazettePaperSheet()
  }

  private func topSummaryBand(
    eval: QuizEvaluation,
    isCompactSE: Bool,
    isRegular: Bool
  ) -> some View {
    let compassFraction = min(1.0, max(0.0, CGFloat(eval.compassTotal) / 28.0))
    let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: isRegular ? 7 : 4)

    return VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 10) {
        // Compact candidate portrait
        ZStack(alignment: .bottom) {
          RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            .fill(theme.palette.vellumSheet)
          AvatarView(
            look: model.playerLook,
            pose: .smug,
            mirrored: true,
            isActive: isActive
          )
          .frame(height: isCompactSE ? 56 : 64)
          .padding(.bottom, 2)
        }
        .frame(width: isCompactSE ? 48 : 54, height: isCompactSE ? 60 : 68)
        .clipShape(RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
        .overlay(
          RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            .stroke(theme.palette.doubleRule, lineWidth: 1)
        )
        .accessibilityHidden(true)

        // Overall Alignment + Compass Meter (0...28)
        VStack(alignment: .leading, spacing: 4) {
          Text(eval.overallAlignment.displayName.uppercased())
            .font(.system(isCompactSE ? .subheadline : .headline, design: .serif, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityIdentifier("quizResult.overallAlignment")

          GeometryReader { barProxy in
            let barW = barProxy.size.width
            ZStack(alignment: .leading) {
              RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                .fill(theme.palette.chartTrack)
                .frame(height: 6)
              RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                .fill(theme.palette.youGold)
                .frame(width: max(8, barW * compassFraction), height: 6)
            }
          }
          .frame(height: 6)

          HStack {
            Text(isRegular ? "RADICAL (0)" : "0 · Radical")
            Spacer(minLength: 4)
            Text(isRegular ? "MODERATE (14)" : "14 · Mod")
            Spacer(minLength: 4)
            Text(isRegular ? "REACTIONARY (28)" : "28 · React.")
          }
          .font(.caption2.weight(.semibold))
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        }
      }

      // 7-category compact personal stance grid
      LazyVGrid(columns: columns, spacing: 3) {
        ForEach(TopicCategory.allCases) { category in
          let base = eval.profile.base(for: category)
          VStack(spacing: 1) {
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
          .padding(.horizontal, 3)
          .padding(.vertical, 3)
          .frame(maxWidth: .infinity)
          .background(
            theme.palette.vellumSheet,
            in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          )
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        }
      }
      .accessibilityIdentifier("quizResult.categoryGrid")
    }
    .padding(8)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.palette.doubleRule, lineWidth: 1)
    )
  }

  private func seasonalSwitchNotice(status: ClientPartySwitchStatus) -> some View {
    let cfg = PartyElectionConfig.v1
    let headline: String
    let detail: String
    let tint: Color

    if status.filingFreezeActive {
      headline = "\(cfg.filingFreezeDaysBeforeRollover)-DAY FILING FREEZE ACTIVE"
      detail =
        "Switching to a new party is locked for the final \(status.daysUntilRollover) days before season rollover. You can still keep your current party to update personal stances."
      tint = theme.palette.loseCrimson
    } else if !status.canSwitch {
      headline = "SEASONAL PARTY TICKET LOCKED"
      switch status.denialReason {
      case .alreadyUsedMidSeasonSwitch:
        detail =
          "You already used your \(cfg.maxMidSeasonSwitches) mid-season defection this quarter. You can still keep your current party to update personal stances."
      case .frontrunnerEmbargo:
        detail =
          "You cannot switch into the leading #1 party after Day \(cfg.frontrunnerEmbargoStartDay) of the season."
      default:
        detail = "Your party ticket is set for this quarter."
      }
      tint = theme.palette.loseCrimson
    } else if status.midSeasonSwitchCount == 0 && !status.graceSwitchUsed {
      headline = "ANTI-CARPETBAGGER SWITCH RULES"
      detail =
        "1 grace switch before \(cfg.graceSwitchMaxHumanMatches) human matches, then \(cfg.maxMidSeasonSwitches) mid-season switch (leading #1 party closed after Day \(cfg.frontrunnerEmbargoStartDay); frozen final \(cfg.filingFreezeDaysBeforeRollover) days)."
      tint = theme.palette.youGoldDeep
    } else {
      headline = "\(cfg.maxMidSeasonSwitches) MID-SEASON SWITCH AVAILABLE"
      detail =
        "Prior party votes stay banked for your old party; you restart at 0 votes and 0 Cabinet matches in your new party."
      tint = theme.palette.youGoldDeep
    }

    return VStack(alignment: .leading, spacing: 3) {
      Text(headline)
        .font(theme.typography.jewelBadge)
        .tracking(0.6)
        .foregroundStyle(tint)
      Text(detail)
        .font(.caption2)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(tint.opacity(0.55), lineWidth: 1)
    )
    .accessibilityIdentifier("quizResult.switchNotice")
  }

  private func eligiblePartyCard(
    status: PartyRequirementStatus,
    eval: QuizEvaluation,
    partyWinText: String,
    stackedWinText: String,
    isSelected: Bool,
    isRecommended: Bool,
    isCurrentFrontrunner: Bool,
    isCompactSE: Bool
  ) -> some View {
    let party = status.party
    let platform = party.platformProfile(for: eval.profile)
    let partySwatch = PartyColorPalette.swatch(
      for: party.id,
      isDarkChrome: theme.isDarkChrome,
      isDarkDial: theme.pinwheel.isDarkDial
    )

    return Button {
      model.selectPartyInReveal(party.id)
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        HStack(alignment: .top, spacing: 8) {
          PartyCrestBadgeView(party: party, size: 32)
            .padding(2)
            .background(
              isSelected ? partySwatch.fill.opacity(0.20) : theme.palette.vellumSheet,
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            )
            .overlay(
              RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                .stroke(
                  isSelected ? partySwatch.fill : partySwatch.fill.opacity(0.45),
                  lineWidth: isSelected ? 1.5 : 1.0
                )
            )

          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
              if isRecommended {
                Text("BEST MATCH")
                  .font(.caption2.weight(.heavy))
                  .tracking(0.8)
                  .foregroundStyle(theme.palette.partyBrass)
                  .accessibilityIdentifier("quizResult.bestMatchKicker")
              } else if isCurrentFrontrunner {
                Text("#1 LEADING PARTY")
                  .font(.caption2.weight(.bold))
                  .tracking(0.5)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)
              } else {
                Text("ELIGIBLE COALITION")
                  .font(.caption2.weight(.bold))
                  .tracking(0.7)
                  .foregroundStyle(theme.palette.inkMuted)
              }

              Spacer(minLength: 4)

              Text("SELECTED")
                .font(.caption2.weight(.heavy))
                .tracking(0.6)
                .foregroundStyle(theme.palette.inkOnDark)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                  theme.palette.youOxblood,
                  in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                )
                .opacity(isSelected ? 1 : 0)
                .accessibilityHidden(!isSelected)
            }

            Text(party.name)
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.82)

            Text(party.tagline)
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.inkSecondary)
              .multilineTextAlignment(.leading)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

        VStack(alignment: .leading, spacing: 2) {
          Text("\(status.exactMatchCount) of 7 arenas stack to \(stackedWinText)%")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(theme.palette.youGoldDeep)

          Text(
            status.exactMatchCount > 0
              ? "Highlighted chips match your personal stance (\(stackedWinText)%)"
              : "No overlap with your personal stances · party wins pay \(partyWinText)%"
          )
          .font(.caption2.weight(.medium))
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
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
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            )
            .overlay(
              RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                .stroke(
                  matchesPersonal ? theme.palette.partyBrass.opacity(0.65) : theme.palette.hairline,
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
        in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      )
      .overlay(
        RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          .stroke(
            isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
            lineWidth: isSelected ? 1.8 : 1.0
          )
      )
      .overlay {
        if model.admittedPartyCharterId == party.id {
          BroadsheetInkStampBadge(
            title: "ADMITTED TO THE ROLLS",
            tint: partySwatch.fill,
            angleDegrees: -6.5,
            isCompact: isCompactSE,
            isStamped: true
          )
          .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
          .allowsHitTesting(false)
          .accessibilityIdentifier("quizResult.admittedStamp")
        }
      }
    }
    .buttonStyle(BroadsheetPressButtonStyle())
    .disabled(model.admittedPartyCharterId != nil)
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
