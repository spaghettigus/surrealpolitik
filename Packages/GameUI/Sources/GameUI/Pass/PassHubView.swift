import GameClient
import GameCore
import SwiftUI

/// Calm, Fine Cotton Broadsheet Election Pass Hub:
/// - Pinned Pass Library switcher + Season Summary Card + max-2-button action row
/// - Scrolling 11-level progress track (~100 Pass games = 10,000 pts) with lifted Dynamic Type
/// - Instant Opening Night Package summary & Lv 11 Capstone showcase
/// - Quiet entry to the $2.99 Pass / discouraged $9.99 Pass Completion sheet when enabled
public struct PassHubView: View {
  public let model: PassViewModel
  public let stageLook: StageLook
  public let onClose: () -> Void
  public let onTryOnInWardrobe: () -> Void
  public let onOpenPurchaseSheet: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    model: PassViewModel,
    stageLook: StageLook = .standardBroadsheet,
    onClose: @escaping () -> Void,
    onTryOnInWardrobe: @escaping () -> Void,
    onOpenPurchaseSheet: (() -> Void)? = nil
  ) {
    self.model = model
    self.stageLook = stageLook
    self.onClose = onClose
    self.onTryOnInWardrobe = onTryOnInWardrobe
    self.onOpenPurchaseSheet = onOpenPurchaseSheet
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isCompactSE = h < 700 || w < 380
      let isRegular = horizontalSizeClass == .regular
      let contentMaxW = isRegular ? theme.metrics.regularMaxWidth : w
      let viewedSeasonId = model.viewedSeasonId
      let season = model.activeSeasonDefinition
      let entitlement = model.entitlement(for: viewedSeasonId)
      let effectiveLevel = model.effectiveLevel(for: viewedSeasonId)

      VStack(spacing: 0) {
        PlaybillMarqueeHeader(maxContentWidth: contentMaxW) {
          Button {
            onClose()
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
          .accessibilityIdentifier("pass.backButton")
          .accessibilityLabel("Return to Home")
        } center: {
          Text("ELECTION PASS")
            .font(.system(isCompactSE ? .caption : .subheadline, design: .serif, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
        } trailing: {
          if let season {
            Text("LV \(effectiveLevel)/\(season.maxLevel)")
              .font(theme.typography.hudPill)
              .tracking(0.6)
              .monospacedDigit()
              .foregroundStyle(
                entitlement.ownsPass ? theme.palette.youGoldDeep : theme.palette.inkSecondary
              )
              .padding(.horizontal, 10)
              .frame(minHeight: 32)
              .background(
                entitlement.ownsPass ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                in: GazettePanelChrome.ledgerShape
              )
              .overlay(
                GazettePanelChrome.ledgerShape.stroke(
                  entitlement.ownsPass
                    ? theme.palette.youGold.opacity(0.75)
                    : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.50),
                  lineWidth: 1.1
                )
              )
              .accessibilityIdentifier("pass.levelBadge")
              .accessibilityLabel("Pass level \(effectiveLevel) of \(season.maxLevel)")
          } else {
            Text("PASS")
              .font(theme.typography.hudPill)
              .tracking(0.6)
              .foregroundStyle(theme.palette.inkSecondary)
              .padding(.horizontal, 10)
              .frame(minHeight: 32)
              .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
              .accessibilityIdentifier("pass.levelBadge")
          }
        }
        .zIndex(2)

        ZStack(alignment: .top) {
          if isRegular {
            // Wide-margin theater framing in outer iPad wings, with a solid bounded Gazette column
            // backing behind the cards so stage stars & curtains never leak through inter-card gutters.
            TheaterStageBackdrop(
              route: .passHub,
              showBoardFloor: false,
              dimmed: false,
              spotlightSide: .centerSolo,
              ignoresTopSafeArea: false,
              stageLook: stageLook,
              isActive: false
            )

            passHubPaperBackdrop
              .frame(maxWidth: contentMaxW)
              .overlay(alignment: .leading) {
                Rectangle()
                  .fill(theme.palette.hairline)
                  .frame(width: theme.metrics.hairlineWidth)
              }
              .overlay(alignment: .trailing) {
                Rectangle()
                  .fill(theme.palette.hairline)
                  .frame(width: theme.metrics.hairlineWidth)
              }
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .allowsHitTesting(false)
          } else {
            // Calm Front-Page Gazette paper/newsprint backing on compact phones so moon, stars,
            // and curtain lines never poke through 8–12pt inter-card gaps.
            passHubPaperBackdrop
              .ignoresSafeArea(edges: [.bottom, .horizontal])
              .allowsHitTesting(false)
          }

          VStack(spacing: 0) {
            // Pinned chrome: error banner + Pass Library switcher + Active Summary Card + Actions
            VStack(spacing: isCompactSE ? 8 : 10) {
              if let error = model.errorMessage {
                SurrealErrorBanner(message: error, onDismiss: { model.dismissError() })
              }

              librarySwitcherCard(isCompactSE: isCompactSE)

              if let season {
                seasonSummaryCard(
                  season: season,
                  entitlement: entitlement,
                  isCompactSE: isCompactSE
                )
              } else {
                unknownSeasonSummaryCard(
                  seasonId: viewedSeasonId,
                  entitlement: entitlement
                )
              }
            }
            .padding(.horizontal, isCompactSE ? 14 : 18)
            .padding(.top, isCompactSE ? 10 : 12)
            .padding(.bottom, 10)
            .frame(maxWidth: contentMaxW)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)

            // Scrolling reward track (lifted Dynamic Type cap per layout rules)
            ScrollView {
              VStack(spacing: isCompactSE ? 10 : 12) {
                if let season {
                  instantPackageCard(season: season, entitlement: entitlement)
                  levelTrackSection(season: season, entitlement: entitlement)
                } else {
                  Text(
                    "Update Surrealpolitik to view this Content Pass's reward track. Your \(entitlement.earnedPoints) earned points are saved safely on your account."
                  )
                  .font(theme.typography.body)
                  .foregroundStyle(theme.palette.inkSecondary)
                  .padding(16)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
                  .overlay(
                    GazettePanelChrome.ledgerShape.stroke(theme.palette.hairline, lineWidth: 1.2)
                  )
                }
              }
              .padding(.horizontal, isCompactSE ? 14 : 18)
              .padding(.top, 2)
              .padding(.bottom, 20)
              .frame(maxWidth: contentMaxW)
              .frame(maxWidth: .infinity)
            }
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.viewedSeasonId)
    }
    .task {
      await model.refresh()
      await model.loadStoreProducts()
    }
  }

  // MARK: - Pass Library Switcher

  private func librarySwitcherCard(isCompactSE: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text("PASS LIBRARY")
          .font(theme.typography.jewelBadge)
          .tracking(0.8)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
        Spacer(minLength: 4)
        Text("Owned passes never expire")
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
          .minimumScaleFactor(0.78)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(model.librarySeasonIds, id: \.self) { seasonId in
            let def = PassCatalog.season(id: seasonId)
            let title = def?.title ?? seasonId
            let isViewed = model.viewedSeasonId == seasonId
            let isActiveEarning = model.isViewingActivePass(seasonId)
            let owns = model.entitlement(for: seasonId).ownsPass

            Button {
              model.selectViewedSeason(seasonId)
            } label: {
              HStack(spacing: 6) {
                Text(title.uppercased())
                  .font(.system(.caption, design: .serif, weight: .bold))
                  .tracking(0.6)
                  .foregroundStyle(
                    isViewed ? theme.palette.inkPrimary : theme.palette.inkSecondary
                  )
                  .lineLimit(1)
                if isActiveEarning {
                  GazettePanelChrome.statusStamp(
                    text: "ACTIVE",
                    foreground: theme.palette.winEmerald,
                    theme: theme
                  )
                } else if owns {
                  Text("OWNED")
                    .font(theme.typography.jewelBadge)
                    .foregroundStyle(theme.palette.youGoldDeep)
                }
              }
              .padding(.horizontal, isCompactSE ? 10 : 12)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background {
                GazettePanelChrome.liftedTileBackground(theme: theme, isSelected: isViewed)
              }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("pass.library.\(seasonId)")
            .accessibilityLabel(
              "\(title)\(isActiveEarning ? ", currently active pass" : (owns ? ", owned pass" : ""))"
            )
            .accessibilityAddTraits(isViewed ? .isSelected : [])
          }
        }
      }
    }
    .padding(12)
    .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
    .overlay {
      GazettePanelChrome.ledgerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
          lineWidth: 1.2
        )
    }
  }

  // MARK: - Season Summary & Pinned Actions (Max 2 Buttons)

  private func seasonSummaryCard(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement,
    isCompactSE: Bool
  ) -> some View {
    let earnedLevel = model.earnedLevel(for: season.id)
    let effectiveLevel = model.effectiveLevel(for: season.id)
    let progressFraction: Double =
      season.capstonePoints > 0
      ? min(1.0, Double(entitlement.earnedPoints) / Double(season.capstonePoints))
      : 0
    let canSwitchHere =
      !model.isViewingActivePass(season.id)
      && (entitlement.ownsPass || season.id == model.status.activeSeasonId)
    let showPurchaseAction =
      onOpenPurchaseSheet != nil && model.status.purchasesEnabled
      && (!entitlement.ownsPass || model.canOfferCompletion(for: season.id))

    return VStack(alignment: .leading, spacing: isCompactSE ? 8 : 10) {
      HStack(alignment: .top, spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(season.subtitle.uppercased())
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(theme.palette.youGold)
          Text(season.title)
            .font(
              isCompactSE
                ? .system(.title3, design: .serif, weight: .bold) : theme.typography.stageTitle
            )
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }

        Spacer(minLength: 6)

        if entitlement.ownsCompletion {
          statusSeal(text: "COMPLETED", foreground: theme.palette.winEmerald)
        } else if entitlement.ownsPass {
          statusSeal(text: "PASS OWNED", foreground: theme.palette.youGoldDeep)
        } else {
          statusSeal(text: "FREE TRACK", foreground: theme.palette.inkSecondary)
        }
      }

      GazettePanelChrome.doubleRule(theme: theme)

      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Text(
            entitlement.ownsCompletion
              ? "All \(season.maxLevel) Levels Unlocked"
              : "Level \(effectiveLevel) of \(season.maxLevel)"
          )
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)

          Spacer(minLength: 6)

          Text("\(entitlement.earnedPoints) / \(season.capstonePoints) pts")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }

        GeometryReader { barProxy in
          ZStack(alignment: .leading) {
            GazettePanelChrome.ledgerShape
              .fill(theme.palette.chartTrack)
              .frame(height: 8)
              .overlay(
                GazettePanelChrome.ledgerShape.stroke(
                  theme.palette.hairline, lineWidth: 0.75
                )
              )

            GazettePanelChrome.ledgerShape
              .fill(entitlement.ownsPass ? theme.palette.youGold : theme.palette.chartInkMid)
              .frame(
                width: max(
                  entitlement.earnedPoints > 0 ? 8 : 0,
                  barProxy.size.width * (entitlement.ownsCompletion ? 1.0 : progressFraction)
                ),
                height: 8
              )
          }
        }
        .frame(height: 8)
        .accessibilityHidden(true)

        if !entitlement.ownsPass && earnedLevel > 0 {
          Text(
            model.status.purchasesEnabled
              ? "Banked \(earnedLevel) level\(earnedLevel == 1 ? "" : "s"). Buying the Pass unlocks them immediately."
              : "Banked \(earnedLevel) level\(earnedLevel == 1 ? "" : "s") toward Season 1."
          )
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.youGoldDeep)
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(
        {
          var base =
            entitlement.ownsCompletion
            ? "All \(season.maxLevel) levels unlocked, \(entitlement.earnedPoints) of \(season.capstonePoints) points"
            : "Level \(effectiveLevel) of \(season.maxLevel), \(entitlement.earnedPoints) of \(season.capstonePoints) points, \(Int((progressFraction * 100).rounded())) percent complete"
          if !entitlement.ownsPass && earnedLevel > 0 {
            let levelWord = earnedLevel == 1 ? "level" : "levels"
            base +=
              model.status.purchasesEnabled
              ? ". Banked \(earnedLevel) \(levelWord). Buying the Pass unlocks them immediately."
              : ". Banked \(earnedLevel) \(levelWord) toward Season 1."
          }
          return base
        }()
      )

      Text(
        "Wins & losses earn equal points (+\(season.passPointsPerMatch) Pass · +\(season.basePointsPerMatch) free). Quits & practice earn 0. Cosmetic only: never affects Rating."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .fixedSize(horizontal: false, vertical: true)

      if canSwitchHere || showPurchaseAction {
        HStack(spacing: 8) {
          if canSwitchHere {
            Button {
              Task { await model.setActivePass(season.id) }
            } label: {
              Text(model.isSwitchingPass ? "SWITCHING…" : "EARN POINTS HERE")
                .font(.system(.subheadline, design: .serif, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(theme.palette.inkOnDark)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
            }
            .buttonStyle(.plain)
            .disabled(model.isSwitchingPass)
            .accessibilityIdentifier("pass.setActiveButton")
          }

          if showPurchaseAction, let onOpenPurchaseSheet {
            let passPrice = model.productsById[season.passProductId]?.displayPrice
            let completionPrice = model.productsById[season.completionProductId]?.displayPrice
            if !entitlement.ownsPass {
              Button {
                onOpenPurchaseSheet()
              } label: {
                Text(passPrice.map { "GET PASS · \($0)" } ?? "GET ELECTION PASS")
                  .font(.system(.subheadline, design: .serif, weight: .bold))
                  .tracking(0.7)
                  .foregroundStyle(theme.palette.inkOnDark)
                  .lineLimit(1)
                  .minimumScaleFactor(0.76)
                  .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                  .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("pass.openPurchaseButton")
            } else if model.canOfferCompletion(for: season.id) {
              Button {
                onOpenPurchaseSheet()
              } label: {
                Text(completionPrice.map { "PASS COMPLETION (\($0))" } ?? "PASS COMPLETION")
                  .font(.system(.caption, design: .serif, weight: .bold))
                  .tracking(0.7)
                  .foregroundStyle(theme.palette.inkSecondary)
                  .lineLimit(1)
                  .minimumScaleFactor(0.76)
                  .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                  .background {
                    GazettePanelChrome.secondaryButtonBackground(
                      theme: theme, fill: theme.palette.vellumElevated
                    )
                  }
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("pass.openCompletionButton")
            }
          }
        }
      }
    }
    .padding(isCompactSE ? 13 : 15)
    .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
    .overlay {
      GazettePanelChrome.ledgerShape
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
          lineWidth: 1.5
        )
    }
    .overlay { GazettePanelChrome.cornerDiamonds(theme: theme) }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.summaryCard")
  }

  private func unknownSeasonSummaryCard(
    seasonId: String,
    entitlement: PassEntitlement
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(seasonId.uppercased())
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Spacer(minLength: 6)
        statusSeal(
          text: entitlement.ownsPass ? "PASS OWNED" : "UPDATE APP",
          foreground: theme.palette.youGoldDeep
        )
      }

      Text("\(entitlement.earnedPoints) pts saved · Update app to inspect rewards")
        .font(theme.typography.caption)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)

      if !model.isViewingActivePass(seasonId) && entitlement.ownsPass {
        Button {
          Task { await model.setActivePass(seasonId) }
        } label: {
          Text(model.isSwitchingPass ? "SWITCHING…" : "EARN POINTS HERE")
            .font(.system(.subheadline, design: .serif, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(theme.palette.inkOnDark)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.primaryButtonBackground(theme: theme) }
        }
        .buttonStyle(.plain)
        .disabled(model.isSwitchingPass)
        .accessibilityIdentifier("pass.setActiveButton")
      }
    }
    .padding(14)
    .background(theme.palette.vellumElevated, in: GazettePanelChrome.ledgerShape)
    .overlay(
      GazettePanelChrome.ledgerShape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
        lineWidth: 1.5
      )
    )
    .overlay { GazettePanelChrome.cornerDiamonds(theme: theme) }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.summaryCard")
  }

  // MARK: - Instant Opening Night Package

  private func instantPackageCard(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement
  ) -> some View {
    let rewards = PassViewModel.instantPackageRewards(for: season.id)
    let passPrice = model.productsById[season.passProductId]?.displayPrice
    let statusText: String =
      if entitlement.ownsPass {
        "UNLOCKED"
      } else if model.status.purchasesEnabled, let passPrice {
        "INSTANT · \(passPrice)"
      } else {
        "INCLUDED IN PASS"
      }

    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Text("INSTANT PACKAGE")
          .font(theme.typography.jewelBadge)
          .tracking(0.8)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        Spacer(minLength: 4)

        Text(statusText)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(
            entitlement.ownsPass ? theme.palette.winEmerald : theme.palette.inkSecondary
          )
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        Button {
          onTryOnInWardrobe()
        } label: {
          Text("TRY ON")
            .font(theme.typography.jewelBadge)
            .tracking(0.7)
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 10)
            .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
            .background { GazettePanelChrome.headerButtonBackground(theme: theme) }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pass.tryOnButton")
        .accessibilityLabel("Try on Pass items in Wardrobe")
      }

      GazettePanelChrome.doubleRule(theme: theme)

      ForEach(rewards) { reward in
        HStack(spacing: 8) {
          Image(systemName: entitlement.ownsPass ? "checkmark.seal.fill" : "seal")
            .font(.caption.weight(.bold))
            .foregroundStyle(
              entitlement.ownsPass ? theme.palette.winEmerald : theme.palette.youGold
            )
            .accessibilityHidden(true)
          Text(reward.title)
            .font(theme.typography.sliceMeta)
            .foregroundStyle(theme.palette.inkPrimary)
          Spacer(minLength: 4)
          Text(reward.category)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
          "\(reward.title), \(reward.category), \(entitlement.ownsPass ? "Unlocked" : "Instant Pass reward")"
        )
      }
    }
    .padding(14)
    .background {
      GazettePanelChrome.ledgerShape
        .fill(theme.palette.vellumElevated)
        .overlay(
          GazettePanelChrome.ledgerShape
            .fill(theme.palette.youGoldSurface.opacity(0.65))
        )
    }
    .overlay {
      GazettePanelChrome.ledgerShape
        .stroke(theme.palette.youGold.opacity(0.80), lineWidth: 1.4)
    }
    .overlay { GazettePanelChrome.cornerDiamonds(theme: theme) }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.instantPackageCard")
  }

  // MARK: - 11-Level Earned Track

  private func levelTrackSection(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement
  ) -> some View {
    let effectiveLevel = model.effectiveLevel(for: season.id)
    let earnedLevel = model.earnedLevel(for: season.id)

    return VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text("11-LEVEL CAMPAIGN TRACK (~100 PASS GAMES)")
          .font(theme.typography.jewelBadge)
          .tracking(0.9)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        GazettePanelChrome.doubleRule(theme: theme)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
      .overlay(
        GazettePanelChrome.ledgerShape.stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
          lineWidth: 1.1
        )
      )

      ForEach(1...season.maxLevel, id: \.self) { level in
        let threshold = season.pointsRequired(forLevel: level) ?? 0
        let rewards = PassViewModel.rewards(forLevel: level, in: season.id)
        let isCapstone = level == season.maxLevel
        let isUnlocked = effectiveLevel >= level
        let isBankedFree = !entitlement.ownsPass && earnedLevel >= level

        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            Text(isCapstone ? "LV \(level) ★ CAPSTONE" : "LEVEL \(level)")
              .font(theme.typography.hudPill)
              .foregroundStyle(
                isCapstone ? theme.palette.youGoldDeep : theme.palette.inkPrimary
              )
              .lineLimit(1)
              .minimumScaleFactor(0.78)

            Text("· \(threshold) pts")
              .font(theme.typography.caption)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
              .lineLimit(1)
              .minimumScaleFactor(0.78)

            Spacer(minLength: 4)

            if isUnlocked {
              statusSeal(text: "UNLOCKED", foreground: theme.palette.winEmerald)
            } else if isBankedFree {
              statusSeal(text: "EARNED", foreground: theme.palette.youGoldDeep)
            } else {
              Text("LOCKED")
                .font(theme.typography.jewelBadge)
                .foregroundStyle(theme.palette.inkMuted)
                .lineLimit(1)
            }
          }

          if rewards.isEmpty {
            Text("Campaign Milestone · Progress toward Midnight Grand Opera")
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
          } else {
            ForEach(rewards) { reward in
              HStack(spacing: 6) {
                Image(systemName: isCapstone ? "sparkles" : "star.fill")
                  .font(.caption2.weight(.bold))
                  .foregroundStyle(
                    isUnlocked ? theme.palette.winEmerald : theme.palette.youGold
                  )
                  .accessibilityHidden(true)
                Text(reward.title)
                  .font(theme.typography.sliceMeta)
                  .foregroundStyle(theme.palette.inkPrimary)
                Spacer(minLength: 4)
                Text(reward.category)
                  .font(theme.typography.caption)
                  .foregroundStyle(theme.palette.inkMuted)
              }
            }
          }
        }
        .padding(12)
        .background {
          GazettePanelChrome.ledgerShape
            .fill(theme.palette.vellumElevated)
            .overlay {
              if isCapstone {
                GazettePanelChrome.ledgerShape
                  .fill(theme.palette.youGoldSurface.opacity(0.85))
              }
            }
        }
        .overlay {
          GazettePanelChrome.ledgerShape
            .stroke(
              isCapstone
                ? theme.palette.youGold
                : (isUnlocked
                  ? theme.palette.winEmerald.opacity(0.65)
                  : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.34 : 0.42)),
              lineWidth: isCapstone ? 1.6 : 1.1
            )
        }
        .overlay {
          if isCapstone {
            GazettePanelChrome.cornerDiamonds(theme: theme)
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pass.level.\(level)")
      }
    }
  }

  private func statusSeal(text: String, foreground: Color) -> some View {
    GazettePanelChrome.statusStamp(text: text, foreground: foreground, theme: theme)
  }

  /// Calm Front-Page Gazette archival paper/newsprint backing so stage stars & curtains
  /// never poke through inter-card gutters on compact phones or inside iPad's ledger column.
  private var passHubPaperBackdrop: some View {
    ZStack {
      theme.palette.vellumSheet
      if !theme.isDarkChrome, let grain = StageArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(theme.palette.paperGrainOpacity * 0.72)
      }
    }
  }
}
