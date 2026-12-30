import AuthenticationServices
import SwiftUI

/// Editorial Fine Cotton Broadsheet Sign in with Apple modal requesting zero personal scopes.
public struct SignInSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme

  public init(model: AccountSessionModel) {
    self.model = model
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 400,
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
            handleAuthorization(result)
          }
          .id(hashedNonce)
          .signInWithAppleButtonStyle(theme.isDarkChrome ? .white : .black)
          .frame(height: 50)
          .clipShape(Capsule())
          .disabled(model.isWorking)
          .accessibilityIdentifier("signin.appleButton")
        } else if model.isPreparingSignInChallenge || model.isWorking {
          HStack(spacing: 8) {
            ProgressView()
            Text("Preparing Sign in with Apple…")
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.inkSecondary)
          }
          .frame(maxWidth: .infinity, minHeight: 50)
          .background(theme.palette.vellumSheet, in: Capsule())
        } else {
          Button {
            Task {
              await model.prepareSignInChallenge()
            }
          } label: {
            Text("Retry Connection")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkOnDark)
              .frame(maxWidth: .infinity, minHeight: 48)
              .background(theme.palette.hudEspresso, in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("signin.retryButton")
        }

        // Sole leading Cancel control (no corner X per dialog-row); stays enabled while challenge loads
        HStack {
          Button {
            model.dismissModal()
          } label: {
            Text("Cancel")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 20)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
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

  private func handleAuthorization(_ result: Result<ASAuthorization, any Error>) {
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
        await model.completeAppleSignIn(
          identityToken: identityToken,
          authorizationCode: authorizationCode,
          appleUserID: appleUserID
        )
      }
    case .failure(let error):
      model.handleAppleSignInFailure(error)
    }
  }
}
