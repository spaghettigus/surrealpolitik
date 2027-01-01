import AuthenticationServices
import SwiftUI

/// Editorial Fine Cotton Broadsheet Sign in with Apple modal requesting zero personal scopes.
public struct SignInSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var isConfirmingSuspendedDelete: Bool = false

  public init(model: AccountSessionModel) {
    self.model = model
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 400,
      kicker: "OFFICIAL FILING",
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
    } content: {
      VStack(alignment: .leading, spacing: 16) {
        VStack(alignment: .leading, spacing: 6) {
          Text("Sign In to Debate Online")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text(
            "Sign in with Apple keeps your rating and stage name across sessions. We request no email address and no real name."
          )
          .font(theme.typography.body)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)

          BroadsheetDoubleRule()
            .padding(.top, 2)
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("signin.errorMessage")
        }

        if let hashedNonce = model.signInHashedNonce {
          SignInWithAppleButton(.signIn) { request in
            // Zero personal scopes: no name or email is ever requested.
            request.requestedScopes = []
            request.nonce = hashedNonce
          } onCompletion: { result in
            handleAuthorization(result, deleteSuspended: false)
          }
          .id(hashedNonce)
          .signInWithAppleButtonStyle(theme.isDarkChrome ? .white : .black)
          .frame(height: 50)
          .clipShape(RoundedRectangle(cornerRadius: 2))
          .disabled(model.isWorking)
          .accessibilityIdentifier("signin.appleButton")

          if model.isAccountSuspended {
            VStack(alignment: .leading, spacing: 8) {
              Text(
                "Suspended accounts cannot play online, but you may still verify with Apple to permanently delete your account data."
              )
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
              .fixedSize(horizontal: false, vertical: true)

              Link("Contact Support", destination: AccountSessionModel.supportURL)
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(theme.palette.youGoldDeep)
                .accessibilityIdentifier("signin.supportLink")

              if isConfirmingSuspendedDelete {
                SignInWithAppleButton(.continue) { request in
                  request.requestedScopes = []
                  request.nonce = hashedNonce
                } onCompletion: { result in
                  isConfirmingSuspendedDelete = false
                  handleAuthorization(result, deleteSuspended: true)
                }
                .id("delete-\(hashedNonce)")
                .signInWithAppleButtonStyle(theme.isDarkChrome ? .white : .black)
                .frame(height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .disabled(model.isWorking)
                .accessibilityIdentifier("signin.deleteSuspendedConfirmAppleButton")
              } else {
                Button {
                  isConfirmingSuspendedDelete = true
                } label: {
                  BroadsheetButtonLabel(
                    "Delete My Account",
                    role: .destructive,
                    isEnabled: !model.isWorking
                  )
                }
                .buttonStyle(BroadsheetPressButtonStyle())
                .disabled(model.isWorking)
                .accessibilityIdentifier("signin.deleteSuspendedButton")
              }
            }
            .padding(10)
            .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(theme.palette.loseCrimson.opacity(0.45), lineWidth: 1)
            )
          }
        } else if model.isPreparingSignInChallenge || model.isWorking {
          HStack(spacing: 8) {
            ProgressView()
            Text("Preparing Sign in with Apple…")
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
          }
          .frame(maxWidth: .infinity, minHeight: 50)
          .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
          )
        } else {
          Button {
            Task {
              await model.prepareSignInChallenge()
            }
          } label: {
            BroadsheetButtonLabel("Retry Connection", role: .primary)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .accessibilityIdentifier("signin.retryButton")
        }

        // Sole leading Cancel control (no corner X per dialog-row); stays enabled while challenge loads
        HStack {
          Button {
            model.dismissModal()
          } label: {
            BroadsheetButtonLabel(
              "Cancel",
              role: .secondary,
              isEnabled: !model.isWorking,
              expandsHorizontally: false
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("signin.cancelButton")

          Spacer(minLength: 0)
        }
      }
      .padding(22)
    }
    .task {
      if model.signInHashedNonce == nil {
        await model.prepareSignInChallenge()
      }
    }
  }

  private func handleAuthorization(
    _ result: Result<ASAuthorization, any Error>, deleteSuspended: Bool
  ) {
    switch result {
    case .success(let authorization):
      guard
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
        let tokenData = credential.identityToken,
        let identityToken = String(data: tokenData, encoding: .utf8),
        let codeData = credential.authorizationCode,
        let authorizationCode = String(data: codeData, encoding: .utf8)
      else {
        model.handleAppleSignInFailure(ASAuthorizationError(.invalidResponse))
        return
      }
      let appleUserID = credential.user
      Task {
        if deleteSuspended {
          await model.completeSuspendedAccountDeletion(
            identityToken: identityToken,
            authorizationCode: authorizationCode
          )
        } else {
          await model.completeAppleSignIn(
            identityToken: identityToken,
            authorizationCode: authorizationCode,
            appleUserID: appleUserID
          )
        }
      }
    case .failure(let error):
      model.handleAppleSignInFailure(error)
    }
  }
}
