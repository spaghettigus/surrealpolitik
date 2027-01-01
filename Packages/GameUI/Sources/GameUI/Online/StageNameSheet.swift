import SwiftUI

/// Compact Stage Name form honoring soft limit (12) and hard limit (16) without truncating
/// pasted text, with explicit in-place guidance when `Claim` is disabled.
public struct StageNameSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var draftName: String = ""
  @State private var isConfirmingDiscard: Bool = false
  @FocusState private var isFieldFocused: Bool

  public init(model: AccountSessionModel) {
    self.model = model
  }

  private var validation: StageNameValidation {
    AccountSessionModel.validateStageName(draftName)
  }

  private var trimmedCount: Int {
    draftName.trimmingCharacters(in: .whitespacesAndNewlines).count
  }

  private var hasUnsavedChanges: Bool {
    let initial = model.account?.username ?? ""
    return draftName != initial
      && !draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 400,
      kicker: "OFFICIAL FILING",
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      requestCancel()
    } content: {
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(model.hasUsername ? "Change Stage Name" : "Claim Your Stage Name")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text("Pick a stage name, not your real name.")
            .font(theme.typography.body)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

          BroadsheetDoubleRule()
            .padding(.top, 4)
        }

        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("STAGE NAME")
              .font(theme.typography.jewelBadge)
              .foregroundStyle(theme.palette.inkSecondary)
            Spacer()
            Text("\(trimmedCount)/\(AccountSessionModel.usernameHardLimit)")
              .font(theme.typography.jewelBadge)
              .monospacedDigit()
              .foregroundStyle(counterColor)
              .accessibilityIdentifier("stagename.counter")
          }

          TextField("GildedBoar", text: $draftName)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .submitLabel(.done)
            .focused($isFieldFocused)
            .onChange(of: draftName) { _, _ in
              if model.modalErrorMessage != nil {
                model.clearModalError()
              }
            }
            .onSubmit {
              submitIfValid()
            }
            .font(theme.typography.body)
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .frame(minHeight: theme.metrics.minTapTarget)
            .broadsheetInputFrame(borderColor: fieldBorderColor)
            .accessibilityIdentifier("stagename.textField")

          // Explicit in-place guidance or server error
          if let serverError = model.modalErrorMessage {
            Text(serverError)
              .font(theme.typography.caption)
              .foregroundStyle(theme.palette.loseCrimson)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("stagename.errorMessage")
          } else if let guidance = validation.guidanceMessage {
            Text(guidance)
              .font(theme.typography.caption)
              .foregroundStyle(guidanceColor)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("stagename.guidance")
          }

          Text("First name is free; later changes once every 30 days.")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
        }

        // Two-slot action row: leading Cancel, trailing Claim
        EditorialActionRow(showTopRule: true) {
          Button {
            requestCancel()
          } label: {
            BroadsheetButtonLabel("Cancel", role: .secondary, isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("stagename.cancelButton")

          Button {
            submitIfValid()
          } label: {
            BroadsheetButtonLabel(
              model.hasUsername ? "Save" : "Claim",
              role: .primary,
              isEnabled: canSubmit,
              isWorking: model.isWorking
            )
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(!canSubmit)
          .accessibilityIdentifier("stagename.claimButton")
        }
      }
      .padding(20)
    }
    .onAppear {
      if draftName.isEmpty, let existing = model.account?.username {
        draftName = existing
      }
      isFieldFocused = true
    }
    .confirmationDialog(
      "Discard Stage Name Changes?",
      isPresented: $isConfirmingDiscard,
      titleVisibility: .visible
    ) {
      Button("Discard", role: .destructive) {
        model.dismissModal()
      }
      Button("Keep Editing", role: .cancel) {}
    } message: {
      Text("Your unsaved stage name edit will be lost.")
    }
  }

  private func requestCancel() {
    if hasUnsavedChanges {
      isConfirmingDiscard = true
    } else {
      model.dismissModal()
    }
  }

  private var canSubmit: Bool {
    validation.canSubmit && !model.isWorking
  }

  private var counterColor: Color {
    switch validation {
    case .tooLong: theme.palette.loseCrimson
    case .softWarning: theme.palette.youGold
    default: theme.palette.inkMuted
    }
  }

  private var fieldBorderColor: Color {
    if model.modalErrorMessage != nil {
      return theme.palette.loseCrimson
    }
    switch validation {
    case .tooLong, .invalidCharacters, .tooManyDigits:
      return theme.palette.loseCrimson
    case .softWarning:
      return theme.palette.youGold
    default:
      return theme.palette.hairline
    }
  }

  private var guidanceColor: Color {
    switch validation {
    case .tooLong, .invalidCharacters, .tooManyDigits:
      return theme.palette.loseCrimson
    case .softWarning:
      return theme.palette.youGoldDeep
    default:
      return theme.palette.inkSecondary
    }
  }

  private func submitIfValid() {
    guard canSubmit else { return }
    isFieldFocused = false
    Task {
      await model.claimUsername(draftName)
    }
  }
}
