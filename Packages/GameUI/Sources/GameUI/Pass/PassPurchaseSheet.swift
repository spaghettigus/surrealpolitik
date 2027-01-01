import GameClient
import GameCore
import SwiftUI

/// Fine Cotton Broadsheet non-consumable purchase sheet for the Election Pass and optional
/// discouraged Pass Completion, strictly showing localized StoreKit `displayPrice` values
/// with mandatory Restore Purchases (App Store Review Guidelines 3.1.1 & 3.2.1).
public struct PassPurchaseSheet: View {
  public let model: PassViewModel
  public let season: PassSeasonDefinition
  public let appAccountToken: UUID?
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    model: PassViewModel,
    season: PassSeasonDefinition,
    appAccountToken: UUID? = nil,
    onDismiss: @escaping () -> Void
  ) {
    self.model = model
    self.season = season
    self.appAccountToken = appAccountToken
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let entitlement = model.entitlement(for: season.id)
    let isBusy = model.isPurchasing || model.isRestoring
    // Never substitute hardcoded US prices if StoreKit has not returned localized product info.
    let passPrice = model.productsById[season.passProductId]?.displayPrice
    let completionPrice = model.productsById[season.completionProductId]?.displayPrice
    let showCompletion = entitlement.ownsPass && model.canOfferCompletion(for: season.id)
    let canBuyPass =
      !isBusy && model.status.purchasesEnabled && entitlement.offerState.allowsPassPurchase
      && passPrice != nil
    let canBuyCompletion = !isBusy && model.status.purchasesEnabled && completionPrice != nil

    EditorialModalCard(
      maxWidth: 420,
      isBarrierDismissDisabled: isBusy,
      onBarrierDismiss: onDismiss
    ) {
      VStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
              Text(season.subtitle.uppercased())
                .font(theme.typography.jewelBadge)
                .tracking(0.8)
                .foregroundStyle(theme.palette.youGold)
              Text(season.title)
                .font(theme.typography.stageTitle)
                .foregroundStyle(theme.palette.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            }

            GazettePanelChrome.doubleRule(theme: theme)

            Text(
              "One-time non-consumable · Never expires once purchased · Cosmetic only: never affects competitive Rating."
            )
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

            if let notice = model.purchaseNotice {
              let isSuccess = model.purchaseNoticeStyle == .success
              HStack(spacing: 8) {
                Image(systemName: isSuccess ? "checkmark.seal.fill" : "info.circle.fill")
                  .font(.caption.weight(.bold))
                  .foregroundStyle(
                    isSuccess ? theme.palette.winEmerald : theme.palette.inkSecondary
                  )
                  .accessibilityHidden(true)
                Text(notice)
                  .font(theme.typography.caption)
                  .foregroundStyle(theme.palette.inkPrimary)
                  .fixedSize(horizontal: false, vertical: true)
              }
              .padding(10)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
              .overlay(
                GazettePanelChrome.ledgerShape.stroke(
                  isSuccess ? theme.palette.winEmerald.opacity(0.75) : theme.palette.hairline,
                  lineWidth: 1.2)
              )
              .accessibilityIdentifier("passPurchase.receiptBanner")
            }

            if let error = model.errorMessage {
              SurrealErrorBanner(message: error, onDismiss: { model.dismissError() })
            }

            // Primary Section: Election Pass (or Owned Confirmation)
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(passPrice.map { "ELECTION PASS · \($0)" } ?? "ELECTION PASS")
                  .font(theme.typography.hudPill)
                  .foregroundStyle(theme.palette.inkPrimary)
                Spacer(minLength: 4)
                if entitlement.ownsPass {
                  Text("OWNED")
                    .font(theme.typography.jewelBadge)
                    .foregroundStyle(theme.palette.winEmerald)
                }
              }

              let instantCount = PassViewModel.instantPackageRewards(for: season.id).count
              bulletRow(
                "Instant Opening Night Package (\(instantCount) wearables & emotes immediately)")
              bulletRow(
                "2× Pass EXP (+\(season.passPointsPerMatch) EXP/debate, +\(season.dailyFirstMatchPassBonus) Morning Edition daily bonus, plus Double Down & REALPOLITIK series bonuses)"
              )
              bulletRow(
                "All \(season.maxLevel) Dual-Track stages: Paid rewards at every stage culminating in Midnight Grand Opera & Gilded Footlights"
              )
              bulletRow(
                "Never expires: keep earning & claiming your Free + Paid stages even after Season 1 closes"
              )

              if !entitlement.ownsPass {
                Button {
                  Task {
                    await model.purchasePass(seasonId: season.id, appAccountToken: appAccountToken)
                  }
                } label: {
                  HStack(spacing: 8) {
                    if model.isPurchasing || (model.isLoadingProducts && passPrice == nil) {
                      ProgressView()
                        .controlSize(.small)
                        .tint(canBuyPass ? theme.palette.inkOnDark : theme.palette.inkMuted)
                    }
                    Text(
                      passButtonTitle(
                        price: passPrice, allowsPurchase: entitlement.offerState.allowsPassPurchase
                      ).uppercased()
                    )
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .tracking(0.7)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
                  }
                  .foregroundStyle(canBuyPass ? theme.palette.inkOnDark : theme.palette.inkMuted)
                  .frame(maxWidth: .infinity, minHeight: 48)
                  .background {
                    GazettePanelChrome.primaryButtonBackground(theme: theme, isEnabled: canBuyPass)
                  }
                }
                .buttonStyle(.plain)
                .disabled(!canBuyPass)
                .accessibilityIdentifier("passPurchase.buyPassButton")
                .accessibilityHint(
                  isBusy
                    ? "Purchase or restore in progress."
                    : (!model.status.purchasesEnabled
                      ? "Purchases open on Election Day 1."
                      : (passPrice == nil
                        ? "Waiting for App Store pricing."
                        : "One-time non-consumable purchase that never expires."))
                )
              }
            }
            .padding(10)
            .background(
              theme.palette.youGoldSurface.opacity(0.65), in: GazettePanelChrome.ledgerShape
            )
            .overlay(
              GazettePanelChrome.ledgerShape.stroke(
                theme.palette.youGold.opacity(0.80), lineWidth: 1.4)
            )
            .overlay { GazettePanelChrome.cornerDiamonds(theme: theme) }

            // Secondary Quiet Section: Discouraged Pass Completion (ONLY for Pass owners < Lv 11)
            if showCompletion {
              VStack(alignment: .leading, spacing: 6) {
                Text(
                  completionPrice.map { "OPTIONAL PASS COMPLETION · \($0)" }
                    ?? "OPTIONAL PASS COMPLETION"
                )
                .font(theme.typography.jewelBadge)
                .tracking(0.6)
                .foregroundStyle(theme.palette.inkSecondary)

                Text(
                  "Skip the full 20-stage climb · Support the developer. Every stage is earnable just by playing. This optional one-time unlock is intentionally priced higher so earned Capstones stay meaningful."
                )
                .font(theme.typography.caption)
                .foregroundStyle(theme.palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

                Button {
                  Task {
                    await model.purchaseCompletion(
                      seasonId: season.id, appAccountToken: appAccountToken)
                  }
                } label: {
                  HStack(spacing: 8) {
                    if model.isPurchasing || (model.isLoadingProducts && completionPrice == nil) {
                      ProgressView().controlSize(.small)
                    }
                    Text(completionButtonTitle(price: completionPrice).uppercased())
                      .font(.system(.caption, design: .serif, weight: .bold))
                      .tracking(0.7)
                      .lineLimit(1)
                      .minimumScaleFactor(0.74)
                  }
                  .foregroundStyle(
                    canBuyCompletion ? theme.palette.inkPrimary : theme.palette.inkMuted
                  )
                  .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                  .background {
                    GazettePanelChrome.secondaryButtonBackground(
                      theme: theme, fill: theme.palette.vellumElevated
                    )
                  }
                }
                .buttonStyle(.plain)
                .disabled(!canBuyCompletion)
                .accessibilityIdentifier("passPurchase.buyCompletionButton")
                .accessibilityHint(
                  isBusy
                    ? "Purchase or restore in progress."
                    : (!model.status.purchasesEnabled
                      ? "Purchases open on Election Day 1."
                      : (completionPrice == nil
                        ? "Waiting for App Store pricing."
                        : "Optional one-time purchase to unlock all \(season.maxLevel) stages immediately."))
                )
              }
              .padding(10)
              .background(theme.palette.vellumSheet, in: GazettePanelChrome.ledgerShape)
              .overlay(
                GazettePanelChrome.ledgerShape.stroke(
                  theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
                  lineWidth: 1.2
                )
              )
            }

            if let termsURL = URL(string: "https://surrealdente.com/surrealpolitik/terms/"),
              let privacyURL = URL(string: "https://surrealdente.com/surrealpolitik/privacy/")
            {
              HStack(spacing: 16) {
                Link("Terms of Service", destination: termsURL)
                  .font(theme.typography.caption)
                  .foregroundStyle(theme.palette.inkSecondary)
                  .underline()
                  .frame(minHeight: theme.metrics.minTapTarget)
                  .accessibilityIdentifier("passPurchase.termsLink")
                Link("Privacy Policy", destination: privacyURL)
                  .font(theme.typography.caption)
                  .foregroundStyle(theme.palette.inkSecondary)
                  .underline()
                  .frame(minHeight: theme.metrics.minTapTarget)
                  .accessibilityIdentifier("passPurchase.privacyLink")
              }
              .frame(maxWidth: .infinity, alignment: .center)
            }

          }
          .padding(.horizontal, 18)
          .padding(.top, 18)
          .padding(.bottom, 12)
        }

        // Strict two-slot Gazette dialog action row (leading Close, trailing Restore; Guideline 3.1.1)
        VStack(spacing: 10) {
          GazettePanelChrome.doubleRule(theme: theme)
          HStack(spacing: 10) {
            Button {
              onDismiss()
            } label: {
              Text("CLOSE")
                .font(.system(.subheadline, design: .serif, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(isBusy ? theme.palette.inkMuted : theme.palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background { GazettePanelChrome.secondaryButtonBackground(theme: theme) }
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("passPurchase.closeButton")
            .accessibilityLabel("Close Election Pass purchase sheet")

            Button {
              Task { await model.restorePurchases(isSignedIn: appAccountToken != nil) }
            } label: {
              HStack(spacing: 6) {
                if model.isRestoring {
                  ProgressView().controlSize(.small)
                }
                Text(model.isRestoring ? "RESTORING…" : "RESTORE")
                  .font(.system(.subheadline, design: .serif, weight: .bold))
                  .tracking(0.7)
                  .lineLimit(1)
                  .minimumScaleFactor(0.78)
              }
              .foregroundStyle(isBusy ? theme.palette.inkMuted : theme.palette.inkPrimary)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background { GazettePanelChrome.secondaryButtonBackground(theme: theme) }
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("passPurchase.restoreButton")
            .accessibilityLabel("Restore App Store purchases")
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("passPurchase.sheet")
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.purchaseNotice)
    .task {
      await model.loadStoreProducts()
    }
  }

  private func passButtonTitle(price: String?, allowsPurchase: Bool) -> String {
    guard model.status.purchasesEnabled else {
      return price.map { "Available on Election Day 1 · \($0)" } ?? "Available on Election Day 1"
    }
    guard allowsPurchase else {
      return "Season Vault Closed · Restore Below"
    }
    if let price {
      return "Buy Election Pass · \(price)"
    }
    return model.isLoadingProducts ? "Loading App Store Price…" : "App Store Price Unavailable"
  }

  private func completionButtonTitle(price: String?) -> String {
    if let price {
      return "Unlock All \(season.maxLevel) Stages · \(price)"
    }
    return model.isLoadingProducts ? "Loading App Store Price…" : "App Store Price Unavailable"
  }

  private func bulletRow(_ text: String) -> some View {
    HStack(alignment: .top, spacing: 6) {
      Text("·")
        .font(theme.typography.hudPill)
        .foregroundStyle(theme.palette.youGoldDeep)
        .accessibilityHidden(true)
      Text(text)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkPrimary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
