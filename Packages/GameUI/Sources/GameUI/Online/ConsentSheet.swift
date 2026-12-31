import SwiftUI

/// Unified Online Consent sheet with pinned header, scrollable disclosure cards, and pinned
/// bottom `Not now` / `Agree` action row.
public struct ConsentSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: AccountSessionModel) {
    self.model = model
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 440,
      kicker: "ONLINE CONSENT · EDITION III",
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
    } content: {
      VStack(alignment: .leading, spacing: 0) {
        // Pinned header
        VStack(alignment: .leading, spacing: 4) {
          Text("Before You Debate Online")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text("To run an online debate, our server needs your candidate's stances and party.")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)

          BroadsheetDoubleRule()
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 8)

        // Disclosure cards: show in full when height allows; fall back to scroll on compact/AX sizes.
        ViewThatFits(in: .vertical) {
          disclosureContent
            .fixedSize(horizontal: false, vertical: true)

          ScrollView {
            disclosureContent
              .padding(.bottom, 14)
          }
          .scrollIndicators(.visible)
          .scrollBounceBehavior(.basedOnSize)
          .frame(maxHeight: 460)
          .overlay(alignment: .bottom) {
            LinearGradient(
              colors: [theme.palette.vellumElevated.opacity(0), theme.palette.vellumElevated],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 24)
            .padding(.horizontal, 4)
            .allowsHitTesting(false)
          }
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .accessibilityIdentifier("consent.errorMessage")
        }

        Divider().overlay(theme.palette.hairline)

        // Pinned bottom two-slot action row: leading Not now, trailing Agree
        HStack(spacing: 10) {
          Button {
            model.dismissModal()
          } label: {
            BroadsheetButtonLabel("Not now", role: .secondary, isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("consent.declineButton")

          Button {
            Task {
              await model.acceptConsent()
            }
          } label: {
            BroadsheetButtonLabel(
              "Agree",
              role: .primary,
              isEnabled: !model.isWorking,
              isWorking: model.isWorking
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("consent.agreeButton")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
      }
    }
  }

  private var disclosureContent: some View {
    VStack(alignment: .leading, spacing: 0) {
      disclosureCard(
        title: "Saved with each debate",
        detail:
          "Your candidate's stances on 5 of 7 debate topics, your political party affiliation, your candidate's look, your stage name, and the moves you play."
      )

      disclosureCard(
        title: "Shared with your rival",
        detail:
          "Your candidate's look, your political party affiliation, your drawn topic stances, and your stage name are visible to your rival during the debate."
      )

      disclosureCard(
        title: "Rival report cards",
        detail:
          "After 10 completed human debates, high-level play habits (strongest topic, loyalty, hold rate, pace, and recent form, excluding computer matches and auto-picks) appear on your rival report card. Raw past stances are never shown."
      )

      disclosureCard(
        title: "Never leaves this device",
        detail: "Your Alignment Quiz answers stay on this device."
      )

      disclosureCard(
        title: "Leaderboard & season stats",
        detail:
          "Your stage name, party crest, and rating appear in season standings. If you delete your account, finished debates remain in opponents' history as \"Former Candidate\" with your look and stances removed.",
        showBottomRule: false
      )

      Text(
        "These are your candidate's game stances, not a record of your real political views. You can withdraw this or delete your account at any time in Account."
      )
      .font(theme.typography.questionDetail)
      .foregroundStyle(theme.palette.inkSecondary)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, 8)

      Link(destination: AccountSessionModel.privacyPolicyURL) {
        HStack(spacing: 6) {
          Text("Privacy Policy")
            .font(theme.typography.sectionHeader)
          Image(systemName: "arrow.up.right")
            .font(.caption.weight(.bold))
        }
        .foregroundStyle(theme.palette.youGoldDeep)
        .frame(minHeight: theme.metrics.minTapTarget)
      }
      .accessibilityIdentifier("consent.privacyPolicyLink")
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 6)
  }

  private func disclosureCard(
    title: String,
    detail: String,
    showBottomRule: Bool = true
  ) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(theme.typography.sectionHeader)
        .foregroundStyle(theme.palette.inkPrimary)
      Text(detail)
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)

      if showBottomRule {
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
          .padding(.top, 6)
      }
    }
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
