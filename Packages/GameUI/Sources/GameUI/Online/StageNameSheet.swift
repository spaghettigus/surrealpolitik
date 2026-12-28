import SwiftUI

/// Compact Stage Name form honoring soft limit (12) and hard limit (16) without truncating
/// pasted text, with explicit in-place guidance when `Claim` is disabled.
public struct StageNameSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var draftName: String = ""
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

  public var body: some View {
    EditorialModalCard(
      maxWidth: 400,
      isBarrierDismissDisabled: model.isBarrierDismissDisabled
    ) {
      model.dismissModal()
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
            .onSubmit {
              submitIfValid()
            }
            .font(theme.typography.body)
            .foregroundStyle(theme.palette.inkPrimary)
            .padding(.horizontal, 12)
            .frame(minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
              RoundedRectangle(cornerRadius: 10)
                .stroke(fieldBorderColor, lineWidth: 1.2)
            )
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
          .disabled(model.isWorking)
          .accessibilityIdentifier("stagename.cancelButton")

          Button {
            submitIfValid()
          } label: {
            HStack(spacing: 6) {
              if model.isWorking {
                ProgressView()
                  .tint(theme.palette.inkOnDark)
              }
              Text(model.hasUsername ? "Save" : "Claim")
            }
            .font(theme.typography.actionButton)
            .foregroundStyle(
              canSubmit ? theme.palette.inkOnDark : theme.palette.inkMuted
            )
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              canSubmit ? theme.palette.hudEspresso : theme.palette.lockedStone,
              in: Capsule()
            )
          }
          .buttonStyle(.plain)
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
