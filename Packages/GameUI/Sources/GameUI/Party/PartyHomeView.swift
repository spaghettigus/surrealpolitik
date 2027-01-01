import GameClient
import GameCore
import SwiftUI

/// Party Headquarters ("Party Home") route showcasing your party's live Rive Party Boss at a
/// 1920s caucus desk, tappable satirical speech bubble cycling HQ/Brag/Meltdown/Gossip reactions,
/// Personal Season Party Dossier + Boss Approval Stamp, and the dynamically generated Society Page
/// Seasonal Chronicle weaving live Electoral College stats with Ballyhoo party gossip.
public struct PartyHomeView: View {
  public let model: MatchFlowModel
  public let leagueModel: LeagueViewModel
  public let accountModel: AccountSessionModel?
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var quipCycleIndex: Int = 0
  @State private var hasUserCycledQuip: Bool = false
  @State private var bossShoutCount: Int = 0
  @State private var bossWinCount: Int = 0
  @State private var bossLoseCount: Int = 0
  @State private var speechTapHapticCount: Int = 0

  public init(
    model: MatchFlowModel,
    leagueModel: LeagueViewModel,
    accountModel: AccountSessionModel? = nil,
    isActive: Bool = true
  ) {
    self.model = model
    self.leagueModel = leagueModel
    self.accountModel = accountModel
    self.isActive = isActive
  }

  private var party: PoliticalParty {
    model.activeParty
  }

  private var boss: PartyBoss {
    PartyBossCatalog.boss(for: party)
  }

  private var currentQuipEvent: PartyBossQuipEvent {
    let events = PartyBoss.hqCycleEvents
    return events[quipCycleIndex % events.count]
  }

  private var currentQuipLabel: String {
    switch currentQuipEvent {
    case .hq: "CAUCUS GREETING"
    case .brag: "PLATFORM BOAST"
    case .meltdown: "TOUCHY SUBJECT"
    case .gossip: "PARLOUR GOSSIP"
    default: "DISPATCH"
    }
  }

  private var bossPose: CandidatePose {
    #if DEBUG
      if !hasUserCycledQuip, let override = model.debugPartyHQBossPoseOverride {
        return override
      }
    #endif
    switch currentQuipEvent {
    case .hq:
      return chronicleReport.isPartyTrailing ? .deadlock : .idle
    case .brag:
      return .smug
    case .meltdown:
      return .shocked
    case .gossip:
      return .speaking
    default:
      return .idle
    }
  }

  private var matchesViewerParty: Bool {
    guard let standings = leagueModel.electionStandings else { return false }
    return standings.yourPartyId == party.id
  }

  private var chronicleInput: PartyChronicleInput {
    let standings = leagueModel.electionStandings
    let partyRow = standings?.standings.first { $0.partyId == party.id }
    let president = partyRow?.cabinetLeaders.first { $0.role == .president }?.username
    let vicePresident = partyRow?.cabinetLeaders.first { $0.role == .vicePresident }?.username
    let hasPersonalStats = matchesViewerParty

    #if DEBUG
      let debugTrailing = model.debugPartyHQTrailingPreview
    #else
      let debugTrailing = false
    #endif

    return PartyChronicleInput(
      partyId: party.id,
      seasonId: standings?.seasonId ?? "",
      hasLiveStandings: partyRow != nil || debugTrailing,
      displayRank: partyRow?.displayRank ?? (debugTrailing ? 7 : 1),
      electoralVotesTenths: partyRow?.totalBps ?? (debugTrailing ? 640 : 0),
      totalActiveVoters: standings?.totalActiveVoters ?? 0,
      presidentUsername: president,
      vicePresidentUsername: vicePresident,
      yourEffectiveVotes: hasPersonalStats ? (standings?.yourEffectiveVotes ?? 0) : 0,
      yourPublicGEMatches: hasPersonalStats ? (standings?.yourPublicGEMatches ?? 0) : 0,
      yourCaucusRank: hasPersonalStats ? standings?.yourCaucusRank : nil,
      yourBestArena: standings?.yourBestArena,
      yourWorstArena: standings?.yourWorstArena,
      yourSeasonUpsets: hasPersonalStats ? (standings?.yourSeasonUpsets ?? 0) : 0,
      yourLoyaltyRateBps: standings?.yourLoyaltyRateBps
    )
  }

  private var chronicleReport: PartyChronicleReport {
    PartyChronicleEngine.generate(for: chronicleInput)
  }

  private var approvalTint: Color {
    switch chronicleReport.approvalStamp {
    case .cabinetMaterial: theme.palette.winEmerald
    case .loyalWardBoss: theme.palette.youGoldDeep
    case .chaosMaverick: theme.palette.youOxblood
    case .underInternalAudit: theme.palette.inkSecondary
    }
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w
      let stageFloorH: CGFloat = isRegular ? 56 : (isCompactSE ? 28 : 38)
      let stageBoxH: CGFloat =
        isRegular ? min(h * 0.36, 360) : (isCompactSE ? min(h * 0.30, 198) : min(h * 0.33, 256))
      let standings = leagueModel.electionStandings
      let partyRow = standings?.standings.first { $0.partyId == party.id }
      let rankBadgeText =
        partyRow.map {
          "#\($0.displayRank) · \(PartyChronicleEngine.formatElectoralVotes(bps: $0.totalBps)) EV"
        } ?? party.shortName.uppercased()

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
          Button {
            model.closePartyHQ()
          } label: {
            HStack(spacing: 4) {
              Image(systemName: "chevron.left")
                .font(.caption.weight(.bold))
              Text("HOME")
                .font(.system(.caption, design: .serif, weight: .bold))
                .tracking(0.8)
            }
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("partyHQ.backButton")
          .accessibilityLabel("Return to Home")
        } center: {
          Text("PARTY HQ")
            .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("partyHQ.title")
        } trailing: {
          HStack(spacing: 6) {
            PartyCrestBadgeView(party: party, size: isCompactSE ? 26 : 30)
            Text(rankBadgeText)
              .font(theme.typography.hudPill)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.75)
          }
          .padding(.horizontal, 8)
          .frame(minHeight: 34)
          .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
          .overlay(
            GazettePanelChrome.ledgerShape.stroke(
              theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.55),
              lineWidth: 1.1
            )
          )
          .accessibilityIdentifier("partyHQ.rankPill")
        }

        // Upper Theater Boss Stage (Boss Bust behind 1920s Caucus Desk + Tappable Speech Bubble)
        ZStack(alignment: .bottom) {
          TheaterStageBackdrop(
            route: .home,
            showBoardFloor: true,
            floorHeight: stageFloorH,
            dimmed: false,
            spotlightSide: .centerSolo,
            ignoresTopSafeArea: false,
            stageLook: model.playerStageLook,
            isActive: isActive
          )

          bossStageLayer(
            stageHeight: stageBoxH,
            contentMaxW: contentMaxW,
            isCompactSE: isCompactSE,
            isRegular: isRegular
          )
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageBoxH)
        .clipped()

        // Lower Front-Page Gazette Sheet (Pinned Masthead + Scrollable Society Page + Pinned 2-Slot Action Row)
        ZStack {
          theme.palette.vellumSheet
            .ignoresSafeArea(edges: .bottom)

          partySheet(
            isCompactSE: isCompactSE,
            isRegular: isRegular,
            contentMaxW: contentMaxW
          )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .sensoryFeedback(.impact(weight: .light), trigger: speechTapHapticCount) { _, _ in
      !reduceMotion
    }
    .task(id: "\(accountModel?.isSignedIn == true)-\(party.id)") {
      if accountModel?.isSignedIn == true {
        await leagueModel.selectTabAndLoad(.election)
      }
    }
  }

  // MARK: - Boss Stage & Speech Bubble

  private func bossStageLayer(
    stageHeight: CGFloat,
    contentMaxW: CGFloat,
    isCompactSE: Bool,
    isRegular: Bool
  ) -> some View {
    let avatarH = min(stageHeight * 0.94, isRegular ? 320 : (isCompactSE ? 182 : 232))
    let avatarW = avatarH * 0.86
    let deskH = max(56, min(stageHeight * 0.40, isRegular ? 128 : (isCompactSE ? 72 : 94)))

    return ZStack(alignment: .bottom) {
      HStack(alignment: .bottom, spacing: isCompactSE ? 6 : 12) {
        // Boss behind Caucus Desk on the left-center of the stage
        ZStack(alignment: .bottom) {
          AvatarView(
            look: boss.look,
            pose: bossPose,
            mirrored: true,
            framing: .bossBust,
            shoutTriggerCount: bossShoutCount,
            winTriggerCount: bossWinCount,
            loseTriggerCount: bossLoseCount,
            isActive: isActive
          )
          .frame(width: avatarW, height: avatarH, alignment: .bottom)
          .offset(y: isCompactSE ? -12 : -18)

          if let deskImg = StageArtAsset.image(for: .podiumCaucusDesk) {
            ZStack(alignment: .bottom) {
              Ellipse()
                .fill(Color.black.opacity(0.30))
                .frame(width: deskH * 1.35, height: max(8, deskH * 0.14))
                .blur(radius: 3.0)
                .offset(y: 2)

              Image(uiImage: deskImg)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: deskH)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
          }
        }
        .frame(
          width: min(avatarW * 1.05, isRegular ? 260 : (isCompactSE ? 148 : 176)),
          alignment: .bottom)

        // Tappable 1920s Broadsheet Boss Speech Bubble
        VStack(alignment: .leading, spacing: 0) {
          Spacer(minLength: 4)
          Button {
            cycleBossQuip()
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              HStack(spacing: 4) {
                Text(currentQuipLabel)
                  .font(theme.typography.jewelBadge)
                  .tracking(0.6)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .lineLimit(1)
                  .minimumScaleFactor(0.74)

                Spacer(minLength: 2)

                Text("TAP")
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(theme.palette.inkMuted)
                  .lineLimit(1)
              }

              Text("\"\(boss.quip(for: currentQuipEvent))\"")
                .font(
                  isRegular
                    ? .system(.callout, design: .serif)
                    : (isCompactSE ? theme.typography.caption : theme.typography.questionDetail)
                )
                .italic()
                .foregroundStyle(theme.palette.inkPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(isCompactSE ? 4 : 5)
                .minimumScaleFactor(0.78)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, isCompactSE ? 10 : 12)
            .padding(.vertical, isCompactSE ? 8 : 10)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)
            .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
            .overlay(
              GazettePanelChrome.ledgerShape
                .stroke(theme.palette.inkPrimary.opacity(0.68), lineWidth: 1.4)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 1)
                .stroke(theme.palette.doubleRule.opacity(0.75), lineWidth: 0.65)
                .padding(2.5)
            )
            .shadow(color: Color.black.opacity(0.16), radius: 4, y: 2)
            .contentShape(Rectangle())
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("partyHQ.bossSpeechBubble")
          .accessibilityLabel(
            "\(boss.name) says: \(boss.quip(for: currentQuipEvent)). Tap to hear another remark.")
          Spacer(minLength: isCompactSE ? 10 : 16)
        }
        .frame(maxWidth: .infinity)
      }
      .padding(.horizontal, isCompactSE ? 12 : 18)
      .frame(maxWidth: contentMaxW)
    }
  }

  private func cycleBossQuip() {
    hasUserCycledQuip = true
    quipCycleIndex = (quipCycleIndex + 1) % PartyBoss.hqCycleEvents.count
    speechTapHapticCount += 1
    switch currentQuipEvent {
    case .brag:
      bossWinCount += 1
    case .meltdown:
      bossLoseCount += 1
    default:
      bossShoutCount += 1
    }
  }

  // MARK: - Lower Gazette Sheet (Pinned Header + Scrollable Chronicle + Pinned Action Row)

  private func partySheet(
    isCompactSE: Bool,
    isRegular: Bool,
    contentMaxW: CGFloat
  ) -> some View {
    let report = chronicleReport
    let input = chronicleInput
    let cabinetGate = PartyElectionConfig.v1.cabinetMinPublicGEMatches
    let clampedMatches = min(cabinetGate, max(0, input.yourPublicGEMatches))
    let confidantBoss = PartyBossCatalog.boss(forPartyId: boss.confidantPartyId)
    let rivalBoss = PartyBossCatalog.boss(forPartyId: boss.rivalPartyId)

    return VStack(spacing: 0) {
      GazettePanelChrome.doubleRule(theme: theme)

      // Pinned Boss Masthead + Approval Stamp (full-width epithet below prevents phone truncation)
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .center, spacing: isCompactSE ? 8 : 10) {
          PartyCrestBadgeView(party: party, size: isCompactSE ? 32 : 36)

          VStack(alignment: .leading, spacing: 1) {
            Text(party.name.uppercased())
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.youGoldDeep)
              .lineLimit(1)
              .minimumScaleFactor(0.75)

            Text(boss.name)
              .font(
                isRegular
                  ? .system(.title3, design: .serif, weight: .bold)
                  : .system(.headline, design: .serif, weight: .bold)
              )
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .minimumScaleFactor(0.78)
              .accessibilityIdentifier("partyHQ.bossName")
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          if matchesViewerParty {
            BroadsheetInkStampBadge(
              title: report.approvalStamp.stampText,
              tint: approvalTint,
              angleDegrees: -4.0,
              isCompact: true,
              isStamped: true
            )
            .fixedSize()
            .accessibilityIdentifier("partyHQ.approvalStamp")
          }
        }

        Text(boss.epithet)
          .font(theme.typography.caption)
          .italic()
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, isCompactSE ? 12 : 16)
      .padding(.vertical, isCompactSE ? 7 : 9)
      .frame(maxWidth: contentMaxW)

      Rectangle()
        .fill(theme.palette.hairline)
        .frame(height: theme.metrics.hairlineWidth)
        .frame(maxWidth: contentMaxW)

      // Scrollable Society Page Core
      ScrollView {
        VStack(alignment: .leading, spacing: isCompactSE ? 10 : 12) {
          // 0. Honest Wire Status / Error Notice (never silently invent standings on fetch failure)
          if let errorMsg = leagueModel.errorMessage {
            HStack(spacing: 8) {
              Text(errorMsg)
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.youOxblood)
                .fixedSize(horizontal: false, vertical: true)
              Spacer(minLength: 4)
              Button {
                Task { await leagueModel.retryActiveTab() }
              } label: {
                Text("RETRY")
                  .font(theme.typography.jewelBadge)
                  .tracking(0.6)
                  .foregroundStyle(theme.palette.inkPrimary)
                  .padding(.horizontal, 10)
                  .frame(minWidth: theme.metrics.minTapTarget, minHeight: 36)
                  .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
                  .overlay(
                    GazettePanelChrome.ledgerShape.stroke(
                      theme.palette.inkPrimary.opacity(0.6), lineWidth: 1)
                  )
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("partyHQ.retryButton")
            }
            .padding(isCompactSE ? 8 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
            .overlay(
              GazettePanelChrome.ledgerShape.stroke(
                theme.palette.youOxblood.opacity(0.65), lineWidth: 1.2)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("partyHQ.errorBanner")
          } else if leagueModel.isLoadingElection && leagueModel.electionStandings == nil {
            HStack(spacing: 8) {
              ProgressView()
                .controlSize(.small)
              Text("Receiving live caucus wire...")
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
            .overlay(GazettePanelChrome.ledgerShape.stroke(theme.palette.hairline, lineWidth: 1))
          } else if leagueModel.electionStandings == nil && accountModel?.isSignedIn != true {
            Text(
              "Sign in via Election Race to sync live seasonal standings and your Party Dossier."
            )
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
            .overlay(GazettePanelChrome.ledgerShape.stroke(theme.palette.hairline, lineWidth: 1))
            .accessibilityIdentifier("partyHQ.signedOutNotice")
          }

          // 1. Compact Personal Season Party Dossier Strip
          let showPersonalStats = matchesViewerParty
          HStack(spacing: 6) {
            dossierStatCell(
              label: "VOTES",
              value: showPersonalStats ? input.yourEffectiveVotes.formatted(.number) : "--",
              isCompactSE: isCompactSE
            )
            dossierStatCell(
              label: "CAUCUS",
              value: showPersonalStats ? (input.yourCaucusRank.map { "#\($0)" } ?? "--") : "--",
              isCompactSE: isCompactSE
            )
            dossierStatCell(
              label: "CABINET",
              value: showPersonalStats ? "\(clampedMatches)/\(cabinetGate)" : "--",
              isCompactSE: isCompactSE
            )
            dossierStatCell(
              label: "UPSETS",
              value: showPersonalStats ? "\(input.yourSeasonUpsets)" : "--",
              isCompactSE: isCompactSE
            )
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("partyHQ.dossierStrip")

          // 2. The Society Page Seasonal Chronicle Broadsheet
          VStack(alignment: .leading, spacing: isCompactSE ? 6 : 8) {
            if isRegular {
              HStack(spacing: 6) {
                Text(report.mastheadKicker)
                  .font(theme.typography.jewelBadge)
                  .tracking(0.8)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)

                Spacer(minLength: 4)

                Text(boss.headquartersName.uppercased())
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(theme.palette.inkMuted)
                  .lineLimit(1)
                  .minimumScaleFactor(0.74)
              }
            } else {
              VStack(alignment: .leading, spacing: 2) {
                Text(report.mastheadKicker)
                  .font(theme.typography.jewelBadge)
                  .tracking(0.8)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)

                Text(boss.headquartersName.uppercased())
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(theme.palette.inkMuted)
                  .lineLimit(1)
                  .minimumScaleFactor(0.74)
              }
            }

            Text(report.headline)
              .font(
                isRegular
                  ? .system(.title3, design: .serif, weight: .bold)
                  : .system(.subheadline, design: .serif, weight: .bold)
              )
              .foregroundStyle(theme.palette.inkPrimary)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("partyHQ.chronicleHeadline")

            Text(report.datelineStats)
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkSecondary)
              .fixedSize(horizontal: false, vertical: true)

            BroadsheetDoubleRule()

            ForEach(Array(report.paragraphs.enumerated()), id: \.offset) { _, paragraph in
              Text(paragraph)
                .font(
                  isRegular ? .system(.callout, design: .default) : theme.typography.questionDetail
                )
                .foregroundStyle(theme.palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .padding(isCompactSE ? 10 : 12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
          .overlay(
            GazettePanelChrome.ledgerShape
              .stroke(
                theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.55), lineWidth: 1.2)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 1)
              .stroke(theme.palette.doubleRule.opacity(0.65), lineWidth: 0.6)
              .padding(2.5)
          )
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("partyHQ.chronicleCard")

          // 3. Backroom Dossier: Confidant, Mortal Rival & Combustion Trigger
          VStack(alignment: .leading, spacing: 8) {
            Text("BACKROOM DOSSIER")
              .font(theme.typography.jewelBadge)
              .tracking(0.8)
              .foregroundStyle(theme.palette.youGoldDeep)

            dossierRelationRow(
              badge: "SECRET CONFIDANT",
              name: confidantBoss.name,
              partyId: confidantBoss.partyId,
              detail: boss.confidantSummary
            )

            Rectangle()
              .fill(theme.palette.hairline)
              .frame(height: theme.metrics.hairlineWidth)

            dossierRelationRow(
              badge: "MORTAL RIVAL",
              name: rivalBoss.name,
              partyId: rivalBoss.partyId,
              detail: boss.rivalSummary
            )

            Rectangle()
              .fill(theme.palette.hairline)
              .frame(height: theme.metrics.hairlineWidth)

            VStack(alignment: .leading, spacing: 2) {
              Text("DO NOT MENTION")
                .font(theme.typography.jewelBadge)
                .tracking(0.6)
                .foregroundStyle(theme.palette.youOxblood)
              Text(boss.combustionTrigger)
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .padding(isCompactSE ? 10 : 12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
          .overlay(
            GazettePanelChrome.ledgerShape
              .stroke(theme.palette.hairline, lineWidth: 1.0)
          )
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("partyHQ.backroomDossier")
        }
        .padding(.horizontal, isCompactSE ? 12 : 16)
        .padding(.vertical, isCompactSE ? 8 : 10)
        .frame(maxWidth: contentMaxW)
        .frame(maxWidth: .infinity)
      }

      // Pinned 2-Control Gazette Action Row (Leading: Retake Quiz | Trailing: Election Race)
      VStack(spacing: 0) {
        GazettePanelChrome.doubleRule(theme: theme)

        HStack(spacing: 10) {
          Button {
            model.openAlignmentQuiz()
          } label: {
            BroadsheetButtonLabel("Retake Quiz", role: .secondary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("partyHQ.retakeQuizButton")
          .accessibilityLabel("Retake alignment quiz or switch party")

          Button {
            if let accountModel {
              if accountModel.isSignedIn {
                leagueModel.selectTab(.election)
              } else {
                leagueModel.prepareInitialTab(.election)
              }
              accountModel.requestOpenLeague()
            } else {
              leagueModel.selectTab(.election)
              model.openLeague()
            }
          } label: {
            BroadsheetButtonLabel("Election Race", role: .primary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("partyHQ.electionRaceButton")
          .accessibilityLabel("Open Seasonal Party Election Race")
        }
        .padding(.horizontal, isCompactSE ? 12 : 16)
        .padding(.vertical, isCompactSE ? 8 : 10)
        .frame(maxWidth: contentMaxW)
      }
      .frame(maxWidth: .infinity)
      .background(theme.palette.vellumSheet)
    }
  }

  private func dossierStatCell(label: String, value: String, isCompactSE: Bool) -> some View {
    VStack(spacing: 2) {
      Text(label)
        .font(theme.typography.jewelBadge)
        .tracking(0.4)
        .foregroundStyle(theme.palette.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)

      Text(value)
        .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .padding(.vertical, isCompactSE ? 6 : 7)
    .padding(.horizontal, 4)
    .frame(maxWidth: .infinity)
    .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape
        .stroke(theme.palette.hairline, lineWidth: 1.0)
    )
  }

  private func dossierRelationRow(
    badge: String,
    name: String,
    partyId: String,
    detail: String
  ) -> some View {
    HStack(alignment: .top, spacing: 8) {
      PartyCrestBadgeView(partyId: partyId, size: 28)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(badge)
            .font(theme.typography.jewelBadge)
            .tracking(0.5)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
          Text(name)
            .font(.system(.caption, design: .serif, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
        }
        Text(detail)
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
