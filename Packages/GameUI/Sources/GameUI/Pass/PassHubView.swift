import GameClient
import GameCore
import SwiftUI

/// Fine Cotton / Velvet Playbill 20-Stage Dual-Track Election Pass Hub:
/// - Pinned Pass Library switcher (when multi-season), Season Summary Card + Morning Edition
///   Daily EXP Coupon + max-2-button action row (`CLAIM ALL` / `GET PASS` / `EARN POINTS HERE`)
/// - Scrolling 20-Stage Dual-Track Gazette Ledger (`FREE` in-season column vs `PAID 2×` forever column)
///   with explicit wax-seal `CLAIM` buttons, Ballyhoo milestone banners (Stages 5, 10, 15, 20),
///   Vault Special re-offer banner, and non-blocking `"EQUIP NOW"` claim ceremony toast
public struct PassHubView: View {
  public let model: PassViewModel
  public let stageLook: StageLook
  public let activeParty: PoliticalParty
  public let onClose: () -> Void
  public let onTryOnInWardrobe: () -> Void
  public let onOpenPurchaseSheet: (() -> Void)?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    model: PassViewModel,
    stageLook: StageLook = .standardBroadsheet,
    activeParty: PoliticalParty = PoliticalPartyCatalog.bleachedBrass,
    onClose: @escaping () -> Void,
    onTryOnInWardrobe: @escaping () -> Void,
    onOpenPurchaseSheet: (() -> Void)? = nil
  ) {
    self.model = model
    self.stageLook = stageLook
    self.activeParty = activeParty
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
        PlaybillMarqueeHeader(
          maxContentWidth: contentMaxW,
          title: "ELECTION PASS",
          isCompactSE: isCompactSE
        ) {
          MarqueeBackButton(
            "HOME",
            identifier: "pass.backButton",
            accessibilityLabel: "Return to Home"
          ) {
            onClose()
          }
        } trailing: {
          let pillShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          if let season {
            Text("STG \(effectiveLevel)/\(season.maxLevel)")
              .font(theme.typography.hudPill)
              .tracking(0.6)
              .monospacedDigit()
              .foregroundStyle(
                entitlement.ownsPass ? theme.palette.youGoldDeep : theme.palette.inkSecondary
              )
              .padding(.horizontal, 10)
              .frame(minHeight: 36)
              .background(
                entitlement.ownsPass ? theme.palette.youGoldSurface : theme.palette.vellumElevated,
                in: pillShape
              )
              .overlay(
                pillShape.stroke(
                  entitlement.ownsPass
                    ? theme.palette.youGold.opacity(0.75)
                    : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.42 : 0.50),
                  lineWidth: 1.1
                )
              )
              .accessibilityIdentifier("pass.levelBadge")
              .accessibilityLabel("Pass stage \(effectiveLevel) of \(season.maxLevel)")
          } else {
            Text("PASS")
              .font(theme.typography.hudPill)
              .tracking(0.6)
              .foregroundStyle(theme.palette.inkSecondary)
              .padding(.horizontal, 10)
              .frame(minHeight: 36)
              .background { GazetteHeaderControlBackground() }
              .accessibilityIdentifier("pass.levelBadge")
          }
        }
        .zIndex(2)

        ZStack(alignment: .top) {
          if isRegular {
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
            passHubPaperBackdrop
              .ignoresSafeArea(edges: [.bottom, .horizontal])
              .allowsHitTesting(false)
          }

          VStack(spacing: 0) {
            // Pinned chrome: error banner + Pass Library switcher + Season Summary + Morning Edition
            VStack(spacing: isCompactSE ? 6 : 8) {
              if let error = model.errorMessage {
                SurrealErrorBanner(message: error, onDismiss: { model.dismissError() })
              }

              if model.librarySeasonIds.count > 1 {
                librarySwitcherCard(isCompactSE: isCompactSE)
              }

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
            .padding(.horizontal, isCompactSE ? 12 : 16)
            .padding(.top, isCompactSE ? 8 : 10)
            .padding(.bottom, 8)
            .frame(maxWidth: contentMaxW)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)

            // Scrolling Dual-Track 20-Stage Ledger (lifted Dynamic Type cap per layout rules)
            ScrollView {
              VStack(spacing: isCompactSE ? 8 : 10) {
                if let season {
                  instantPackageCard(season: season, entitlement: entitlement)
                  dualTrackSection(
                    season: season,
                    entitlement: entitlement,
                    isCompactSE: isCompactSE
                  )
                } else {
                  Text(
                    "Update Surrealpolitik to view this Content Pass's reward track. Your \(entitlement.earnedPoints) earned EXP is saved safely on your account."
                  )
                  .font(theme.typography.body)
                  .foregroundStyle(theme.palette.inkSecondary)
                  .padding(16)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(
                    theme.palette.vellumElevated,
                    in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
                      theme.palette.hairline, lineWidth: 1.2)
                  )
                }
              }
              .padding(.horizontal, isCompactSE ? 12 : 16)
              .padding(.top, 2)
              .padding(.bottom, model.lastClaimedToast != nil ? 76 : 20)
              .frame(maxWidth: contentMaxW)
              .frame(maxWidth: .infinity)
            }
          }

          // Non-blocking Wax-Seal Claim Toast overlay (zero layout jump per visual-rules.md `steady`)
          if let toast = model.lastClaimedToast {
            VStack {
              Spacer()
              claimToastBanner(message: toast)
                .frame(maxWidth: contentMaxW)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .zIndex(10)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: w, height: h)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.viewedSeasonId)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.lastClaimedToast)
      .sensoryFeedback(.impact(weight: .heavy), trigger: model.claimCeremonyHapticCount) { _, _ in
        !reduceMotion
      }
    }
    .task {
      await model.refresh()
      await model.loadStoreProducts()
    }
  }

  // MARK: - Wax-Seal Claim Toast Overlay

  private func claimToastBanner(message: String) -> some View {
    let boss = PartyBossCatalog.boss(for: activeParty)
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        PartyCrestBadgeView(party: activeParty, size: 26)
          .accessibilityHidden(true)

        Text(message)
          .font(theme.typography.caption.weight(.bold))
          .foregroundStyle(theme.palette.inkOnDark)
          .lineLimit(3)
          .minimumScaleFactor(0.76)
          .fixedSize(horizontal: false, vertical: true)

        Spacer(minLength: 4)

        Button {
          model.dismissClaimToast()
          onTryOnInWardrobe()
        } label: {
          BroadsheetButtonLabel("Equip", role: .compact)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("pass.claimToast.equipButton")
        .accessibilityLabel("Equip claimed reward in Wardrobe")

        Button {
          model.dismissClaimToast()
        } label: {
          Image(systemName: "xmark")
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.palette.inkOnDark)
            .frame(width: theme.metrics.minTapTarget, height: theme.metrics.minTapTarget)
            .background(
              theme.palette.inkOnDark.opacity(0.10),
              in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
            )
            .overlay(
              RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
                .stroke(theme.palette.brassGoldBright.opacity(0.45), lineWidth: 0.9)
            )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("pass.claimToast.dismissButton")
        .accessibilityLabel("Dismiss claim confirmation")
      }

      Rectangle()
        .fill(theme.palette.brassGoldBright.opacity(0.35))
        .frame(height: 0.75)

      Text("\(boss.shortName): \"\(boss.quip(for: .passClaim))\"")
        .font(theme.typography.caption)
        .italic()
        .foregroundStyle(theme.palette.brassGoldBright)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(
      theme.palette.hudEspresso,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
        theme.palette.brassGoldBright, lineWidth: 1.4)
    )
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.claimToast")
  }

  // MARK: - Pass Library Switcher (Shown when multiple passes exist)

  private func librarySwitcherCard(isCompactSE: Bool) -> some View {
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
                GazetteStatusStamp("ACTIVE", foreground: theme.palette.winEmerald)
              } else if owns {
                Text("OWNED")
                  .font(theme.typography.jewelBadge)
                  .foregroundStyle(theme.palette.youGoldDeep)
              }
            }
            .padding(.horizontal, isCompactSE ? 10 : 12)
            .frame(minHeight: theme.metrics.minTapTarget)
            .background {
              GazetteLiftedTileBackground(isSelected: isViewed)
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

  // MARK: - Season Summary Card + Morning Edition Daily Coupon + Pinned Actions (Max 2 Buttons)

  private func seasonSummaryCard(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement,
    isCompactSE: Bool
  ) -> some View {
    let effectiveLevel = model.effectiveLevel(for: season.id)
    let claimableCount = model.claimableCount(for: season.id)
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
    let dailyBonus =
      entitlement.ownsPass ? season.dailyFirstMatchPassBonus : season.dailyFirstMatchBaseBonus

    return VStack(alignment: .leading, spacing: isCompactSE ? 7 : 9) {
      HStack(alignment: .top, spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(season.subtitle.uppercased())
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(theme.palette.youGoldDeep)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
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
        } else if entitlement.offerState == .specialReoffer && !entitlement.ownsPass {
          statusSeal(text: "VAULT SPECIAL", foreground: theme.palette.youOxblood)
        } else if entitlement.ownsPass {
          statusSeal(text: "2× PASS", foreground: theme.palette.youGoldDeep)
        } else if entitlement.offerState == .vaultClosed {
          statusSeal(text: "VAULT CLOSED", foreground: theme.palette.inkMuted)
        } else {
          statusSeal(text: "FREE TRACK", foreground: theme.palette.inkSecondary)
        }
      }

      BroadsheetDoubleRule()

      // Progress Bar
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(
            entitlement.ownsCompletion
              ? "All \(season.maxLevel) Stages Unlocked"
              : "Stage \(effectiveLevel) of \(season.maxLevel)"
          )
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)

          Spacer(minLength: 6)

          Text("\(entitlement.earnedPoints) / \(season.capstonePoints) EXP")
            .font(theme.typography.hudPill)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
        }

        GeometryReader { barProxy in
          let barShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          ZStack(alignment: .leading) {
            barShape
              .fill(theme.palette.chartTrack)
              .frame(height: 8)
              .overlay(
                barShape.stroke(theme.palette.hairline, lineWidth: 0.75)
              )

            barShape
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
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(
        entitlement.ownsCompletion
          ? "All \(season.maxLevel) stages unlocked, \(entitlement.earnedPoints) of \(season.capstonePoints) EXP"
          : "Stage \(effectiveLevel) of \(season.maxLevel), \(entitlement.earnedPoints) of \(season.capstonePoints) EXP"
      )

      // Morning Edition Daily First-Debate Perforated Coupon Strip
      let couponShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      HStack(spacing: 6) {
        Image(systemName: entitlement.dailyBonusClaimedToday ? "checkmark.seal.fill" : "newspaper")
          .font(.caption.weight(.bold))
          .foregroundStyle(
            entitlement.dailyBonusClaimedToday
              ? theme.palette.winEmerald : theme.palette.youGoldDeep
          )
          .accessibilityHidden(true)

        Text("MORNING EDITION · +\(dailyBonus) EXP DAILY")
          .font(theme.typography.jewelBadge)
          .tracking(0.5)
          .foregroundStyle(theme.palette.inkPrimary)
          .lineLimit(1)
          .minimumScaleFactor(0.74)

        Spacer(minLength: 4)

        Text(entitlement.dailyBonusClaimedToday ? "COLLECTED" : "READY")
          .font(theme.typography.jewelBadge)
          .tracking(0.6)
          .foregroundStyle(
            entitlement.dailyBonusClaimedToday
              ? theme.palette.winEmerald : theme.palette.youOxblood
          )
          .lineLimit(1)
      }
      .padding(.horizontal, 9)
      .padding(.vertical, 5)
      .background(theme.palette.vellumSheet, in: couponShape)
      .overlay(
        couponShape.stroke(
          style: StrokeStyle(lineWidth: 1, dash: [4, 3])
        )
        .foregroundStyle(theme.palette.hairline)
      )
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("pass.morningEditionCoupon")
      .accessibilityLabel(
        "Morning Edition daily bonus, plus \(dailyBonus) EXP on your first debate today, \(entitlement.dailyBonusClaimedToday ? "already collected" : "ready to earn")"
      )

      // Vault Special re-offer notice when active on a past season
      if entitlement.offerState == .specialReoffer && !entitlement.ownsPass {
        Text(
          "The Barrel Reserve is open! Unlock this season's Pass to reopen all earned Free & Paid stages forever."
        )
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.youOxblood)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("pass.vaultSpecialBanner")
      }

      // Pinned Action Row (strictly max 2 controls per visual-rules.md `action-row`)
      if claimableCount > 0 || canSwitchHere || showPurchaseAction {
        HStack(spacing: 8) {
          if claimableCount > 0 {
            Button {
              Task { await model.claimAllRewards(seasonId: season.id) }
            } label: {
              BroadsheetButtonLabel(
                model.isClaiming ? "Stamping…" : "Claim All (\(claimableCount))",
                role: .primary,
                isEnabled: !model.isClaiming,
                isWorking: model.isClaiming
              )
            }
            .buttonStyle(BroadsheetPressButtonStyle())
            .disabled(model.isClaiming)
            .accessibilityIdentifier("pass.claimAllButton")
            .accessibilityLabel("Claim all \(claimableCount) ready pass rewards")
          } else if canSwitchHere {
            Button {
              Task { await model.setActivePass(season.id) }
            } label: {
              BroadsheetButtonLabel(
                model.isSwitchingPass ? "Switching…" : "Earn EXP Here",
                role: .primary,
                isEnabled: !model.isSwitchingPass,
                isWorking: model.isSwitchingPass
              )
            }
            .buttonStyle(BroadsheetPressButtonStyle())
            .disabled(model.isSwitchingPass)
            .accessibilityIdentifier("pass.setActiveButton")
          }

          if showPurchaseAction, let onOpenPurchaseSheet {
            let passPrice = model.productsById[season.passProductId]?.displayPrice
            let completionPrice = model.productsById[season.completionProductId]?.displayPrice
            if !entitlement.ownsPass {
              let canBuy = entitlement.offerState.allowsPassPurchase
              Button {
                onOpenPurchaseSheet()
              } label: {
                BroadsheetButtonLabel(
                  canBuy
                    ? (passPrice.map { "Get Pass · \($0)" } ?? "Get Election Pass")
                    : "Restore Pass",
                  role: (canBuy && claimableCount == 0 && !canSwitchHere) ? .primary : .secondary
                )
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .accessibilityIdentifier(
                canBuy ? "pass.openPurchaseButton" : "pass.openRestoreButton")
            } else if model.canOfferCompletion(for: season.id) {
              Button {
                onOpenPurchaseSheet()
              } label: {
                BroadsheetButtonLabel(
                  completionPrice.map { "Complete (\($0))" } ?? "Pass Completion",
                  role: .secondary
                )
              }
              .buttonStyle(BroadsheetPressButtonStyle())
              .accessibilityIdentifier("pass.openCompletionButton")
            }
          }
        }
      }
    }
    .padding(isCompactSE ? 11 : 13)
    .background(
      theme.palette.vellumElevated,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay {
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
          lineWidth: 1.5
        )
    }
    .overlay { GazetteCornerDiamonds() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.summaryCard")
  }

  private func unknownSeasonSummaryCard(
    seasonId: String,
    entitlement: PassEntitlement
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    return VStack(alignment: .leading, spacing: 8) {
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

      Text("\(entitlement.earnedPoints) EXP saved · Update app to inspect rewards")
        .font(theme.typography.caption)
        .monospacedDigit()
        .foregroundStyle(theme.palette.inkSecondary)

      if !model.isViewingActivePass(seasonId) && entitlement.ownsPass {
        Button {
          Task { await model.setActivePass(seasonId) }
        } label: {
          BroadsheetButtonLabel(
            model.isSwitchingPass ? "Switching…" : "Earn EXP Here",
            role: .primary,
            isEnabled: !model.isSwitchingPass,
            isWorking: model.isSwitchingPass
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(model.isSwitchingPass)
        .accessibilityIdentifier("pass.setActiveButton")
      }
    }
    .padding(14)
    .background(theme.palette.vellumElevated, in: shape)
    .overlay(
      shape.stroke(
        theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.48 : 0.80),
        lineWidth: 1.5
      )
    )
    .overlay { GazetteCornerDiamonds() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.summaryCard")
  }

  // MARK: - Instant Opening Night Package

  private func instantPackageCard(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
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

    return VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 6) {
        if entitlement.ownsPass {
          Image(systemName: "checkmark.seal.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.palette.winEmerald)
            .accessibilityHidden(true)
        }

        VStack(alignment: .leading, spacing: 1) {
          Text(entitlement.ownsPass ? "OPENING NIGHT UNLOCKED" : "OPENING NIGHT INSTANT")
            .font(theme.typography.jewelBadge)
            .tracking(0.8)
            .foregroundStyle(
              entitlement.ownsPass ? theme.palette.winEmerald : theme.palette.youGoldDeep
            )
            .lineLimit(1)
            .minimumScaleFactor(0.74)

          if entitlement.ownsPass {
            Text("\(rewards.count) bonus items ready in Wardrobe")
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
          }
        }

        Spacer(minLength: 4)

        if !entitlement.ownsPass {
          Text(statusText)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.74)
        }

        Button {
          onTryOnInWardrobe()
        } label: {
          BroadsheetButtonLabel("Try On", role: .compact)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("pass.tryOnButton")
        .accessibilityLabel("Try on Pass items in Wardrobe")
      }

      if !entitlement.ownsPass {
        BroadsheetDoubleRule()

        ForEach(rewards) { reward in
          HStack(spacing: 8) {
            Image(systemName: "seal")
              .font(.caption.weight(.bold))
              .foregroundStyle(theme.palette.youGold)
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
          .accessibilityLabel("\(reward.title), \(reward.category), Instant Pass reward")
        }
      }
    }
    .padding(entitlement.ownsPass ? 10 : 12)
    .background {
      shape
        .fill(theme.palette.vellumElevated)
        .overlay(
          shape
            .fill(theme.palette.youGoldSurface.opacity(0.65))
        )
    }
    .overlay {
      shape
        .stroke(theme.palette.youGold.opacity(0.80), lineWidth: 1.4)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass.instantPackageCard")
  }

  // MARK: - 20-Stage Dual-Track Gazette Ledger (FREE vs PAID 2×)

  private func dualTrackSection(
    season: PassSeasonDefinition,
    entitlement: PassEntitlement,
    isCompactSE: Bool
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    return VStack(alignment: .leading, spacing: 8) {
      // Sticky-look Ledger Column Header
      HStack(spacing: 8) {
        Text("FREE · IN-SEASON")
          .font(theme.typography.jewelBadge)
          .tracking(0.7)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
          .frame(maxWidth: .infinity, alignment: .leading)

        Rectangle()
          .fill(theme.palette.hairline)
          .frame(width: 1, height: 14)

        Text("PAID · 2× FOREVER")
          .font(theme.typography.jewelBadge)
          .tracking(0.7)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
          .minimumScaleFactor(0.72)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(theme.palette.vellumSheet, in: shape)
      .overlay(
        shape.stroke(
          theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
          lineWidth: 1.1
        )
      )

      ForEach(1...season.maxLevel, id: \.self) { level in
        let threshold = season.pointsRequired(forLevel: level) ?? 0
        let freeRewards = PassViewModel.rewards(forLevel: level, track: .free, in: season.id)
        let paidRewards = PassViewModel.rewards(forLevel: level, track: .paid, in: season.id)
        let isCapstone = level == season.maxLevel
        let milestoneTitle = season.milestoneTitle(forLevel: level)

        VStack(alignment: .leading, spacing: 6) {
          // Stage Masthead Row (with Ballyhoo Chapter Milestone Title at Stages 5, 10, 15, 20)
          HStack(spacing: 6) {
            Text(isCapstone ? "STAGE \(level) ★ CAPSTONE" : "STAGE \(level)")
              .font(theme.typography.hudPill)
              .foregroundStyle(
                milestoneTitle != nil ? theme.palette.youGoldDeep : theme.palette.inkPrimary
              )
              .lineLimit(1)
              .minimumScaleFactor(0.76)

            if let milestoneTitle {
              Text("· \(milestoneTitle.uppercased())")
                .font(theme.typography.jewelBadge)
                .tracking(0.4)
                .foregroundStyle(theme.palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            }

            Spacer(minLength: 4)

            Text("\(threshold) EXP")
              .font(theme.typography.caption)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkMuted)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
          }

          // Side-by-Side Free & Paid Ledger Columns
          HStack(alignment: .top, spacing: 8) {
            dualTrackCell(
              season: season,
              level: level,
              track: .free,
              rewards: freeRewards,
              entitlement: entitlement,
              isCompactSE: isCompactSE
            )

            dualTrackCell(
              season: season,
              level: level,
              track: .paid,
              rewards: paidRewards,
              entitlement: entitlement,
              isCompactSE: isCompactSE
            )
          }
        }
        .padding(isCompactSE ? 9 : 11)
        .background {
          shape
            .fill(theme.palette.vellumElevated)
            .overlay {
              if isCapstone {
                shape
                  .fill(theme.palette.youGoldSurface.opacity(0.82))
              } else if milestoneTitle != nil {
                shape
                  .fill(theme.palette.youGoldSurface.opacity(0.32))
              }
            }
        }
        .overlay {
          shape
            .stroke(
              isCapstone
                ? theme.palette.youGold
                : (milestoneTitle != nil
                  ? theme.palette.youGold.opacity(0.70)
                  : theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.34 : 0.42)),
              lineWidth: isCapstone ? 1.6 : 1.1
            )
        }
        .overlay {
          if isCapstone {
            GazetteCornerDiamonds()
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pass.level.\(level)")
      }
    }
  }

  private func dualTrackCell(
    season: PassSeasonDefinition,
    level: Int,
    track: PassTrackKind,
    rewards: [PassRewardSummary],
    entitlement: PassEntitlement,
    isCompactSE: Bool
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    let isPaid = track == .paid
    let canClaim = PassProgressEngine.canClaim(
      track: track, level: level, entitlement: entitlement, in: season)
    let isClaimed: Bool =
      if entitlement.ownsPass && entitlement.ownsCompletion {
        true
      } else if isPaid {
        entitlement.ownsPass && entitlement.claimedPaidLevels.contains(level)
      } else {
        entitlement.claimedFreeLevels.contains(level)
      }
    let isExpiredFree =
      !isPaid
      && PassProgressEngine.isExpiredFreeStage(level: level, entitlement: entitlement, in: season)
    let isReached = PassProgressEngine.effectiveLevel(for: entitlement, in: season) >= level
    let isBankedPaid = isPaid && !entitlement.ownsPass && isReached

    return VStack(alignment: .leading, spacing: 5) {
      ForEach(rewards) { reward in
        VStack(alignment: .leading, spacing: 1) {
          Text(reward.title)
            .font(isCompactSE ? .caption.weight(.semibold) : theme.typography.sliceMeta)
            .foregroundStyle(
              isExpiredFree ? theme.palette.inkMuted : theme.palette.inkPrimary
            )
            .fixedSize(horizontal: false, vertical: true)
          Text(reward.category)
            .font(.caption2)
            .foregroundStyle(theme.palette.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
      }

      Spacer(minLength: 2)

      if canClaim {
        Button {
          Task { await model.claimReward(seasonId: season.id, track: track, level: level) }
        } label: {
          BroadsheetButtonLabel(
            "Claim",
            role: .primary,
            isEnabled: !model.isClaiming,
            leadingIcon: "seal.fill"
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(model.isClaiming)
        .accessibilityIdentifier("pass.claim.\(track.rawValue).\(level)")
        .accessibilityLabel(
          "Claim Stage \(level) \(isPaid ? "Paid" : "Free") \(rewards.map(\.title).joined(separator: ", "))"
        )
      } else if isClaimed {
        HStack(spacing: 4) {
          Image(systemName: "checkmark.seal.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(theme.palette.winEmerald)
            .accessibilityHidden(true)
          Text("CLAIMED")
            .font(theme.typography.jewelBadge)
            .tracking(0.5)
            .foregroundStyle(theme.palette.winEmerald)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("pass.claimed.\(track.rawValue).\(level)")
      } else if isExpiredFree {
        Text("EXPIRED")
          .font(theme.typography.jewelBadge)
          .tracking(0.5)
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
      } else if isBankedPaid {
        Text("PASS BANKED")
          .font(theme.typography.jewelBadge)
          .tracking(0.5)
          .foregroundStyle(theme.palette.youGoldDeep)
          .lineLimit(1)
      } else {
        Text(isPaid ? "PAID" : "FREE")
          .font(theme.typography.jewelBadge)
          .tracking(0.5)
          .foregroundStyle(theme.palette.inkMuted)
          .lineLimit(1)
      }
    }
    .padding(8)
    .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
    .background(
      isPaid
        ? theme.palette.youGoldSurface.opacity(isClaimed ? 0.55 : 0.34)
        : theme.palette.vellumSheet,
      in: shape
    )
    .overlay(
      shape.stroke(
        canClaim
          ? (isPaid ? theme.palette.youOxblood : theme.palette.youGold)
          : (isClaimed
            ? theme.palette.winEmerald.opacity(0.65)
            : theme.palette.hairline),
        lineWidth: canClaim ? 1.4 : 0.9
      )
    )
  }

  private func statusSeal(text: String, foreground: Color) -> some View {
    GazetteStatusStamp(text, foreground: foreground)
  }

  private var passHubPaperBackdrop: some View {
    ZStack {
      theme.palette.vellumSheet
      PaperGrainOverlay(opacityScale: 0.72)
    }
  }
}
