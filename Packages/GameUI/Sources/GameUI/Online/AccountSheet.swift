import GameCore
import SwiftUI

/// Account management sheet reachable immediately after Sign in with Apple (even before claiming
/// a stage name, per Apple Guideline 5.1.1(v)).
public struct AccountSheet: View {
  public let model: AccountSessionModel
  public let activeParty: PoliticalParty?

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var isConfirmingWithdrawConsent: Bool = false

  public init(model: AccountSessionModel, activeParty: PoliticalParty? = nil) {
    self.model = model
    self.activeParty = activeParty
  }

  private var resolvedParty: PoliticalParty? {
    if let activeParty { return activeParty }
    if let partyId = model.account?.partyId {
      return PoliticalPartyCatalog.party(id: partyId)
    }
    return nil
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 420,
      kicker: "CANDIDATE LEDGER",
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
    } content: {
      VStack(alignment: .leading, spacing: 8) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Account")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          if let account = model.account {
            Text(
              "Season Rating \(LeagueViewModel.formatElo(account.currentSeasonElo)) · Best \(LeagueViewModel.formatElo(account.lifetimeBestElo))"
            )
            .font(theme.typography.questionDetail)
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkSecondary)
          } else if model.hasOfflineStoredSession {
            Text("Offline · Couldn't refresh your account.")
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.loseCrimson)
          }

          BroadsheetDoubleRule()
            .padding(.top, 4)
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("account.errorMessage")
        }

        ViewThatFits(in: .vertical) {
          accountRowsContent
            .fixedSize(horizontal: false, vertical: true)
          ScrollView {
            accountRowsContent
              .padding(.bottom, 18)
          }
          .scrollIndicators(.visible)
          .scrollBounceBehavior(.basedOnSize)
          .frame(maxHeight: 480)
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

        // Sole full-width Close control (no corner X)
        Button {
          model.dismissModal()
        } label: {
          BroadsheetButtonLabel("Close", role: .secondary, isEnabled: !model.isWorking)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(model.isWorking)
        .accessibilityIdentifier("account.closeButton")
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 10)
    }
    .confirmationDialog(
      "Withdraw Online Consent?",
      isPresented: $isConfirmingWithdrawConsent,
      titleVisibility: .visible
    ) {
      Button("Withdraw Consent", role: .destructive) {
        Task {
          await model.withdrawConsent()
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "Your saved stances from past online debates will be cleared and online play will pause until you agree again."
      )
    }
  }

  @ViewBuilder
  private var accountRowsContent: some View {
    VStack(spacing: 0) {
      if let party = resolvedParty {
        VStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 4) {
            Text("Political Party")
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.inkPrimary)

            HStack(spacing: 6) {
              PartyCrestBadgeView(party: party, size: 24)

              Text(party.name)
                .font(theme.typography.questionDetail)
                .foregroundStyle(theme.palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

              Text(party.shortName.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(theme.palette.youGoldDeep)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.palette.youGoldSurface, in: RoundedRectangle(cornerRadius: 3))
                .overlay(
                  RoundedRectangle(cornerRadius: 3)
                    .stroke(theme.palette.youGold.opacity(0.45), lineWidth: 0.75)
                )
                .accessibilityIdentifier("account.politicalPartyBadge")

              Spacer(minLength: 0)
            }
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget, alignment: .leading)

          Rectangle()
            .fill(theme.palette.hairline)
            .frame(height: theme.metrics.hairlineWidth)
        }
      }

      if model.isSignedIn {
        // Stage Name row
        BroadsheetLedgerRow(
          title: "Stage Name",
          subtitle: stageNameSubtitle
        ) {
          Button {
            model.openStageNameEditor()
          } label: {
            BroadsheetLedgerActionLabel(
              model.hasUsername ? "Edit" : "Claim",
              isEnabled: model.canEditUsername && !model.isWorking
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(!model.canEditUsername || model.isWorking)
          .accessibilityIdentifier("account.editStageNameButton")
        }

        // Season Badges shelf (when earned)
        if let badges = model.account?.badges, !badges.isEmpty {
          SeasonBadgesShelfView(badges: badges)
            .padding(.vertical, 8)
          Rectangle()
            .fill(theme.palette.hairline)
            .frame(height: theme.metrics.hairlineWidth)
        }

        // Online Consent row
        BroadsheetLedgerRow(
          title: "Online Consent",
          subtitle: model.hasCurrentConsent ? "Agreed for online debates" : "Not agreed"
        ) {
          if model.hasCurrentConsent {
            Button {
              isConfirmingWithdrawConsent = true
            } label: {
              BroadsheetLedgerActionLabel("Withdraw", isEnabled: !model.isWorking)
            }
            .buttonStyle(BroadsheetPressButtonStyle())
            .disabled(model.isWorking)
            .accessibilityIdentifier("account.withdrawConsentButton")
          }
        }

        // Blocked Players row (Apple Guideline 1.2)
        BroadsheetLedgerRow(
          title: "Blocked Players",
          subtitle: "Manage candidates you have blocked"
        ) {
          Button {
            model.openBlockedPlayers()
          } label: {
            BroadsheetLedgerActionLabel("Manage", isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("account.blockedPlayersButton")
        }
      } else {
        // Offline retry row
        BroadsheetLedgerRow(
          title: "Connection",
          subtitle: "Reconnect to manage stage name and deletion"
        ) {
          Button {
            Task {
              await model.refreshSessionOnForeground()
            }
          } label: {
            BroadsheetLedgerActionLabel("Retry", isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("account.retryRefreshButton")
        }
      }

      // Session row
      BroadsheetLedgerRow(
        title: "Session",
        subtitle: "Signed in with Apple"
      ) {
        Button {
          Task {
            await model.signOut()
          }
        } label: {
          BroadsheetLedgerActionLabel("Sign Out", isEnabled: !model.isWorking)
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(model.isWorking)
        .accessibilityIdentifier("account.signOutButton")
      }

      // Privacy Policy row (Apple Guideline 5.1.1(i))
      BroadsheetLedgerRow(
        title: "Privacy Policy",
        subtitle: "How online debate data is handled",
        showBottomRule: true
      ) {
        Link(destination: AccountSessionModel.privacyPolicyURL) {
          BroadsheetLedgerActionLabel("Read")
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("account.privacyPolicyLink")
      }

      // Terms of Service row (Apple Guideline 3.1.2 / paid Election Pass)
      BroadsheetLedgerRow(
        title: "Terms of Service",
        subtitle: "Rules, conduct, and Election Pass terms",
        showBottomRule: true
      ) {
        Link(destination: AccountSessionModel.termsOfServiceURL) {
          BroadsheetLedgerActionLabel("Read")
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("account.termsOfServiceLink")
      }

      // Support row (Account, billing, and moderation appeals)
      BroadsheetLedgerRow(
        title: "Support",
        subtitle: "Account help, billing, and appeals",
        showBottomRule: model.isSignedIn
      ) {
        Link(destination: AccountSessionModel.supportURL) {
          BroadsheetLedgerActionLabel("Help")
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("account.supportLink")
      }

      // Destructive Delete Account row
      if model.isSignedIn {
        Button {
          model.openDeleteConfirmation()
        } label: {
          HStack {
            Text("Delete Account")
              .font(theme.typography.sectionHeader)
              .foregroundStyle(theme.palette.loseCrimson)
            Spacer()
            Image(systemName: "trash")
              .font(.footnote.weight(.bold))
              .foregroundStyle(theme.palette.loseCrimson)
          }
          .padding(.horizontal, 12)
          .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
          .background(
            theme.palette.vellumSheet,
            in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          )
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
              .stroke(theme.palette.loseCrimson.opacity(0.65), lineWidth: 1.2)
          )
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .disabled(model.isWorking)
        .padding(.top, 10)
        .accessibilityIdentifier("account.deleteAccountButton")
      }
    }
  }

  private var stageNameSubtitle: String {
    if let cooldown = model.usernameCooldownDate {
      let formatted = cooldown.formatted(date: .abbreviated, time: .omitted)
      let name = model.account?.username ?? "Claimed"
      return "\(name) · Next change \(formatted)"
    }
    return model.account?.username ?? "Not claimed yet"
  }
}
