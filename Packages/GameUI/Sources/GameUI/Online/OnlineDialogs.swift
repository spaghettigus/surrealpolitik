import SwiftUI

/// Single-confirmation account deletion dialog with scannable bullets, leading Cancel,
/// and trailing destructive Delete.
public struct DeleteAccountConfirmDialog: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: AccountSessionModel) {
    self.model = model
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 410,
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
    } content: {
      VStack(alignment: .leading, spacing: 14) {
        Text("Delete Your Account?")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        ViewThatFits(in: .vertical) {
          deleteBullets
            .fixedSize(horizontal: false, vertical: true)
          ScrollView {
            deleteBullets
          }
          .scrollBounceBehavior(.basedOnSize)
          .frame(maxHeight: 240)
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("deleteConfirm.errorMessage")
        }

        HStack(spacing: 10) {
          Button {
            model.dismissModal()
          } label: {
            Text("Cancel")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("deleteConfirm.cancelButton")

          Button {
            Task {
              await model.deleteAccount()
            }
          } label: {
            Text("Delete")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkOnDark)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.loseCrimson, in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("deleteConfirm.confirmButton")
        }
      }
      .padding(22)
    }
  }

  private var deleteBullets: some View {
    VStack(alignment: .leading, spacing: 8) {
      bullet("Permanently deletes your stage name, season badges, rating, and online profile.")
      bullet("Signs you out and forfeits any active online debate.")
      bullet(
        "Past matches and any Hall of Fame place stay listed as \u{201C}Former Candidate\u{201D}.")
      bullet("This cannot be undone.")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func bullet(_ text: String) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Text("•")
        .font(theme.typography.questionDetail.weight(.bold))
        .foregroundStyle(theme.palette.loseCrimson)
        .frame(width: 10, alignment: .leading)
      Text(text)
        .font(theme.typography.questionDetail)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// Non-dismissible progress dialog shown while `DELETE /v1/account` is in flight.
public struct DeletingAccountDialog: View {
  @Environment(\.surrealpolitikTheme) private var theme

  public init() {}

  public var body: some View {
    EditorialModalCard(maxWidth: 340, isBarrierDismissDisabled: true) {
      VStack(spacing: 14) {
        ProgressView()
          .controlSize(.large)
          .tint(theme.palette.loseCrimson)

        Text("Deleting…")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        Text("Removing your online account and signing you out.")
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .multilineTextAlignment(.center)
      }
      .padding(24)
    }
    .accessibilityIdentifier("delete.progressDialog")
  }
}

/// Completion receipt shown only after `DELETE /v1/account` returns 204. Sole trailing Done.
public struct AccountDeletedReceiptDialog: View {
  public let onDone: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(onDone: @escaping () -> Void) {
    self.onDone = onDone
  }

  public var body: some View {
    EditorialModalCard(maxWidth: 380, isBarrierDismissDisabled: true) {
      VStack(alignment: .leading, spacing: 14) {
        Text("Account Deleted")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        Text(
          "Your online account has been deleted. Your local candidate and Alignment Quiz answers remain on this device."
        )
        .font(theme.typography.body)
        .foregroundStyle(theme.palette.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)

        HStack {
          Spacer(minLength: 0)
          Button {
            onDone()
          } label: {
            Text("Done")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkOnDark)
              .padding(.horizontal, 26)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.hudEspresso, in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("deleteReceipt.doneButton")
        }
      }
      .padding(22)
    }
  }
}

/// Read-only `4003 Session Moved` notice dialog with neutral leading OK.
public struct SessionMovedDialog: View {
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(onDismiss: @escaping () -> Void) {
    self.onDismiss = onDismiss
  }

  public var body: some View {
    EditorialModalCard(maxWidth: 380, isBarrierDismissDisabled: true) {
      VStack(alignment: .leading, spacing: 14) {
        Text("Session Moved")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        Text("This debate moved to another device.")
          .font(theme.typography.body)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)

        HStack {
          Button {
            onDismiss()
          } label: {
            Text("OK")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 26)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("sessionMoved.okButton")

          Spacer(minLength: 0)
        }
      }
      .padding(22)
    }
  }
}

/// Online debate quit confirmation: leading Stay, trailing destructive Forfeit.
public struct ForfeitConfirmDialog: View {
  public let onStay: () -> Void
  public let onForfeit: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(onStay: @escaping () -> Void, onForfeit: @escaping () -> Void) {
    self.onStay = onStay
    self.onForfeit = onForfeit
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 380,
      isBarrierDismissDisabled: false,
      onBarrierDismiss: onStay
    ) {
      VStack(alignment: .leading, spacing: 14) {
        Text("Forfeit This Debate?")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        Text("Leaving now ends the online debate and awards victory by forfeit to your rival.")
          .font(theme.typography.body)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 10) {
          Button {
            onStay()
          } label: {
            Text("Stay")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("forfeit.stayButton")

          Button {
            onForfeit()
          } label: {
            Text("Forfeit")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkOnDark)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.loseCrimson, in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("forfeit.confirmButton")
        }
      }
      .padding(22)
    }
  }
}

/// Online debate stopped-connection dialog: leading Home, optional trailing Retry.
public struct ConnectionStoppedDialog: View {
  public let message: String
  public let canRetry: Bool
  public let onHome: () -> Void
  public let onRetry: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    message: String,
    canRetry: Bool,
    onHome: @escaping () -> Void,
    onRetry: @escaping () -> Void
  ) {
    self.message = message
    self.canRetry = canRetry
    self.onHome = onHome
    self.onRetry = onRetry
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 380,
      isBarrierDismissDisabled: true
    ) {
      VStack(alignment: .leading, spacing: 14) {
        Text(canRetry ? "Connection Stopped" : "Debate Ended")
          .font(theme.typography.stageTitle)
          .foregroundStyle(theme.palette.inkPrimary)
          .accessibilityAddTraits(.isHeader)

        Text(message)
          .font(theme.typography.body)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("connectionStopped.message")

        HStack(spacing: 10) {
          Button {
            onHome()
          } label: {
            Text("Home")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(maxWidth: canRetry ? .infinity : nil, minHeight: theme.metrics.minTapTarget)
              .padding(.horizontal, canRetry ? 0 : 24)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("connectionStopped.homeButton")

          if canRetry {
            Button {
              onRetry()
            } label: {
              Text("Retry")
                .font(theme.typography.actionButton)
                .foregroundStyle(theme.palette.inkOnDark)
                .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
                .background(theme.palette.hudEspresso, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("connectionStopped.retryButton")
          } else {
            Spacer(minLength: 0)
          }
        }
      }
      .padding(22)
    }
  }
}
