import SwiftUI

/// Account management sheet reachable immediately after Sign in with Apple (even before claiming
/// a stage name, per Apple Guideline 5.1.1(v)).
public struct AccountSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var isConfirmingWithdrawConsent: Bool = false

  public init(model: AccountSessionModel) {
    self.model = model
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 420,
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
    } content: {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Account")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          if let account = model.account {
            Text("Season Rating \(account.currentSeasonElo) · Best \(account.lifetimeBestElo)")
              .font(theme.typography.questionDetail)
              .monospacedDigit()
              .foregroundStyle(theme.palette.inkSecondary)
          } else if model.hasOfflineStoredSession {
            Text("Offline · Couldn't refresh your account.")
              .font(theme.typography.questionDetail)
              .foregroundStyle(theme.palette.loseCrimson)
          }
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("account.errorMessage")
        }

        ScrollView {
          VStack(spacing: 8) {
            if model.isSignedIn {
              // Stage Name row
              accountRow(
                title: "Stage Name",
                subtitle: stageNameSubtitle
              ) {
                Button {
                  model.openStageNameEditor()
                } label: {
                  Text(model.hasUsername ? "Edit" : "Claim")
                    .font(theme.typography.sliceMeta)
                    .foregroundStyle(
                      model.canEditUsername ? theme.palette.inkPrimary : theme.palette.inkMuted
                    )
                    .padding(.horizontal, 14)
                    .frame(minHeight: theme.metrics.minTapTarget)
                    .background(
                      model.canEditUsername
                        ? theme.palette.vellumElevated : theme.palette.lockedStone,
                      in: Capsule()
                    )
                    .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(!model.canEditUsername || model.isWorking)
                .accessibilityIdentifier("account.editStageNameButton")
              }

              // Online Consent row
              accountRow(
                title: "Online Consent",
                subtitle: model.hasCurrentConsent ? "Agreed for online debates" : "Not agreed"
              ) {
                if model.hasCurrentConsent {
                  Button {
                    isConfirmingWithdrawConsent = true
                  } label: {
                    Text("Withdraw")
                      .font(theme.typography.sliceMeta)
                      .foregroundStyle(theme.palette.inkPrimary)
                      .padding(.horizontal, 14)
                      .frame(minHeight: theme.metrics.minTapTarget)
                      .background(theme.palette.vellumElevated, in: Capsule())
                      .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
                  }
                  .buttonStyle(.plain)
                  .disabled(model.isWorking)
                  .accessibilityIdentifier("account.withdrawConsentButton")
                }
              }
            } else {
              // Offline retry row
              accountRow(
                title: "Connection",
                subtitle: "Reconnect to manage stage name and deletion"
              ) {
                Button {
                  Task {
                    await model.refreshSessionOnForeground()
                  }
                } label: {
                  Text("Retry")
                    .font(theme.typography.sliceMeta)
                    .foregroundStyle(theme.palette.inkPrimary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: theme.metrics.minTapTarget)
                    .background(theme.palette.vellumElevated, in: Capsule())
                    .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(model.isWorking)
                .accessibilityIdentifier("account.retryRefreshButton")
              }
            }

            // Session row
            accountRow(
              title: "Session",
              subtitle: "Signed in with Apple"
            ) {
              Button {
                Task {
                  await model.signOut()
                }
              } label: {
                Text("Sign Out")
                  .font(theme.typography.sliceMeta)
                  .foregroundStyle(theme.palette.inkPrimary)
                  .padding(.horizontal, 14)
                  .frame(minHeight: theme.metrics.minTapTarget)
                  .background(theme.palette.vellumElevated, in: Capsule())
                  .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
              }
              .buttonStyle(.plain)
              .disabled(model.isWorking)
              .accessibilityIdentifier("account.signOutButton")
            }

            // Privacy Policy row (Apple Guideline 5.1.1(i))
            accountRow(
              title: "Privacy Policy",
              subtitle: "How online debate data is handled"
            ) {
              Link(destination: AccountSessionModel.privacyPolicyURL) {
                Text("Read")
                  .font(theme.typography.sliceMeta)
                  .foregroundStyle(theme.palette.youGoldDeep)
                  .padding(.horizontal, 14)
                  .frame(minHeight: theme.metrics.minTapTarget)
                  .background(theme.palette.vellumElevated, in: Capsule())
                  .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
              }
              .accessibilityIdentifier("account.privacyPolicyLink")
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
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                  RoundedRectangle(cornerRadius: 12)
                    .stroke(theme.palette.loseCrimson.opacity(0.45), lineWidth: 1)
                )
              }
              .buttonStyle(.plain)
              .disabled(model.isWorking)
              .accessibilityIdentifier("account.deleteAccountButton")
            }
          }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 360)

        // Sole leading Close control (no corner X)
        HStack {
          Button {
            model.dismissModal()
          } label: {
            Text("Close")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 20)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .disabled(model.isWorking)
          .accessibilityIdentifier("account.closeButton")

          Spacer(minLength: 0)
        }
      }
      .padding(20)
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

  private var stageNameSubtitle: String {
    if let cooldown = model.usernameCooldownDate {
      let formatted = cooldown.formatted(date: .abbreviated, time: .omitted)
      let name = model.account?.username ?? "Claimed"
      return "\(name) · Next change \(formatted)"
    }
    return model.account?.username ?? "Not claimed yet"
  }

  private func accountRow<Trailing: View>(
    title: String,
    subtitle: String,
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(theme.typography.sectionHeader)
          .foregroundStyle(theme.palette.inkPrimary)
        Text(subtitle)
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(2)
      }
      Spacer(minLength: 8)
      trailing()
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
    )
  }
}
