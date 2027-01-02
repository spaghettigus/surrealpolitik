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
      kicker: "ELECTION PASS",
      isBarrierDismissDisabled: isBusy,
      onBarrierDismiss: onDismiss
    ) {
      VStack(alignment: .leading, spacing: 0) {
        // Pinned modal title header
        VStack(alignment: .leading, spacing: 4) {
          Text(season.title)
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text(
            "One-time non-consumable · Never expires · Strictly cosmetic vanity: zero Rating bribery allowed."
          )
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)

          BroadsheetDoubleRule()
            .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 8)

        // Hugs content naturally on iPad / tall phones (zero blank void), scrolls cleanly on SE 375pt
        ViewThatFits(in: .vertical) {
          purchaseBodyContent(
            entitlement: entitlement,
            isBusy: isBusy,
            passPrice: passPrice,
            completionPrice: completionPrice,
            showCompletion: showCompletion,
            canBuyPass: canBuyPass,
            canBuyCompletion: canBuyCompletion
          )
          .fixedSize(horizontal: false, vertical: true)

          ScrollView {
            purchaseBodyContent(
              entitlement: entitlement,
              isBusy: isBusy,
              passPrice: passPrice,
              completionPrice: completionPrice,
              showCompletion: showCompletion,
              canBuyPass: canBuyPass,
              canBuyCompletion: canBuyCompletion
            )
            .padding(.bottom, 12)
          }
          .scrollIndicators(.visible)
          .scrollBounceBehavior(.basedOnSize)
          .frame(maxHeight: 370)
          .overlay(alignment: .bottom) {
            LinearGradient(
              stops: [
                .init(color: theme.palette.vellumElevated.opacity(0), location: 0.0),
                .init(color: theme.palette.vellumElevated.opacity(0.88), location: 0.72),
                .init(color: theme.palette.vellumElevated, location: 1.0),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 16)
            .padding(.horizontal, 4)
            .allowsHitTesting(false)
          }
        }

        // Strict two-slot Gazette dialog action row (leading Close, trailing Restore; Guideline 3.1.1)
        EditorialActionRow(showTopRule: true) {
          Button {
            onDismiss()
          } label: {
            BroadsheetButtonLabel("Close", role: .secondary, isEnabled: !isBusy)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(isBusy)
          .accessibilityIdentifier("passPurchase.closeButton")
          .accessibilityLabel("Close Election Pass purchase sheet")

          Button {
            Task { await model.restorePurchases(isSignedIn: appAccountToken != nil) }
          } label: {
            BroadsheetButtonLabel(
              model.isRestoring ? "Restoring…" : "Restore",
              role: .secondary,
              isEnabled: !isBusy,
              isWorking: model.isRestoring
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(isBusy)
          .accessibilityIdentifier("passPurchase.restoreButton")
          .accessibilityLabel("Restore App Store purchases")
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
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

  private func purchaseBodyContent(
    entitlement: PassEntitlement,
    isBusy: Bool,
    passPrice: String?,
    completionPrice: String?,
    showCompletion: Bool,
    canBuyPass: Bool,
    canBuyCompletion: Bool
  ) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      if let notice = model.purchaseNotice {
        let isSuccess = model.purchaseNoticeStyle == .success
        let noticeShape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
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
        .background(theme.palette.vellumSheet, in: noticeShape)
        .overlay(
          noticeShape.stroke(
            isSuccess ? theme.palette.winEmerald.opacity(0.75) : theme.palette.hairline,
            lineWidth: 1.2)
        )
        .accessibilityIdentifier("passPurchase.receiptBanner")
      }

      if let error = model.errorMessage {
        SurrealErrorBanner(message: error, onDismiss: { model.dismissError() })
      }

      // Primary Section: Election Pass (or compact Owned Confirmation)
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

        if entitlement.ownsPass {
          Text(
            "Opening Night looted · 2× Pass EXP greased across all \(season.maxLevel) stages · Never expires."
          )
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
        } else {
          let instantCount = PassViewModel.instantPackageRewards(for: season.id).count
          bulletRow(
            "Opening Night Swag (\(instantCount) unhinged wearables & emotes, zero campaigning)")
          bulletRow(
            "2× Pass EXP (+\(season.passPointsPerMatch)/debate, +\(season.dailyFirstMatchPassBonus) Morning Edition, plus rematch kickbacks)"
          )
          bulletRow(
            "All \(season.maxLevel) Dual-Track stages up to Midnight Grand Opera & Gilded Footlights"
          )
          bulletRow(
            "Never expires: keep hoarding Free + Paid swag long after Season 1 collapses"
          )

          Button {
            Task {
              await model.purchasePass(seasonId: season.id, appAccountToken: appAccountToken)
            }
          } label: {
            BroadsheetButtonLabel(
              passButtonTitle(
                price: passPrice,
                allowsPurchase: entitlement.offerState.allowsPassPurchase
              ),
              role: .primary,
              isEnabled: canBuyPass,
              isWorking: model.isPurchasing || (model.isLoadingProducts && passPrice == nil)
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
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

          if model.status.purchasesEnabled, entitlement.offerState.allowsPassPurchase,
            passPrice == nil, !model.isLoadingProducts
          {
            Button {
              Task { await model.loadStoreProducts() }
            } label: {
              Text("Retry App Store Price")
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.palette.inkPrimary)
                .underline()
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("passPurchase.retryProductsButton")
            .accessibilityHint("Reload localized Election Pass pricing from the App Store.")
          }
        }
      }
      .padding(10)
      .background(
        theme.palette.youGoldSurface.opacity(0.65),
        in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
      )
      .overlay(
        RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
          theme.palette.youGold.opacity(0.80), lineWidth: 1.4)
      )

      // Secondary Quiet Section: Discouraged Pass Completion (ONLY for Pass owners < Lv 20)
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
            "Bribe the printing press to skip all \(season.maxLevel) stages and fund the studio. Every item is earnable by debating."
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
            BroadsheetButtonLabel(
              completionButtonTitle(price: completionPrice),
              role: .secondary,
              isEnabled: canBuyCompletion,
              isWorking: model.isPurchasing
                || (model.isLoadingProducts && completionPrice == nil)
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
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
        .background(
          theme.palette.vellumSheet,
          in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        )
        .overlay(
          RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius).stroke(
            theme.palette.inkPrimary.opacity(theme.isDarkChrome ? 0.36 : 0.45),
            lineWidth: 1.2
          )
        )
      }

      HStack(spacing: 16) {
        Link("Terms of Service", destination: AccountSessionModel.termsOfServiceURL)
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .underline()
          .frame(minHeight: theme.metrics.minTapTarget)
          .accessibilityIdentifier("passPurchase.termsLink")
        Link("Privacy Policy", destination: AccountSessionModel.privacyPolicyURL)
          .font(theme.typography.caption)
          .foregroundStyle(theme.palette.inkSecondary)
          .underline()
          .frame(minHeight: theme.metrics.minTapTarget)
          .accessibilityIdentifier("passPurchase.privacyLink")
      }
      .frame(maxWidth: .infinity, alignment: .center)
    }
    .padding(.horizontal, 18)
    .padding(.top, 2)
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
