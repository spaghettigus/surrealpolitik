import GameClient
import SwiftUI

/// Apple Guideline 1.2 player report form with 3 selectable reasons, optional details with
/// Unicode-scalar soft (800) / hard (1000) limits, and a strict two-control action row.
public struct ReportPlayerSheet: View {
  public static let detailsSoftLimit = 800
  public static let detailsHardLimit = 1_000

  public let reportedUserId: UUID
  public let reportedUsername: String?
  public let isWorking: Bool
  public let errorMessage: String?
  public let onSubmit: (ClientReportReason, String?) -> Void
  public let onCancel: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var selectedReason: ClientReportReason?
  @State private var details: String = ""
  @State private var isConfirmingDiscard = false
  @State private var measuredFormHeight: CGFloat = 290

  public init(
    reportedUserId: UUID,
    reportedUsername: String?,
    isWorking: Bool = false,
    errorMessage: String? = nil,
    onSubmit: @escaping (ClientReportReason, String?) -> Void,
    onCancel: @escaping () -> Void
  ) {
    self.reportedUserId = reportedUserId
    self.reportedUsername = reportedUsername
    self.isWorking = isWorking
    self.errorMessage = errorMessage
    self.onSubmit = onSubmit
    self.onCancel = onCancel
  }

  private var scalarCount: Int {
    details.unicodeScalars.count
  }

  private var hasUnsavedDetails: Bool {
    !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private var isOverHardLimit: Bool {
    scalarCount > Self.detailsHardLimit
  }

  private var isOverSoftLimit: Bool {
    scalarCount > Self.detailsSoftLimit && !isOverHardLimit
  }

  private var canSubmit: Bool {
    selectedReason != nil && !isOverHardLimit && !isWorking
  }

  private func requestDismiss() {
    guard !isWorking else { return }
    if hasUnsavedDetails {
      isConfirmingDiscard = true
    } else {
      onCancel()
    }
  }

  private static let reasons: [(ClientReportReason, String)] = [
    (.inappropriateUsername, "Inappropriate Name"),
    (.abusiveBehavior, "Abusive Behavior"),
    (.cheating, "Cheating"),
  ]

  public var body: some View {
    EditorialModalCard(maxWidth: 420, isBarrierDismissDisabled: isWorking) {
      requestDismiss()
    } content: {
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Report Candidate")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text(
            reportedUsername.map { "Select a reason for reporting \($0)." }
              ?? "Select a reason for this report."
          )
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
        }

        // Single ScrollView preserves TextField identity and keyboard focus when keyboard opens on SE.
        ScrollView {
          reportFormBody
            .padding(.bottom, 4)
            .onGeometryChange(for: CGFloat.self) { proxy in
              proxy.size.height
            } action: { newHeight in
              if newHeight > 0 {
                measuredFormHeight = newHeight
              }
            }
        }
        .scrollIndicators(.visible)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: min(max(180, measuredFormHeight), 340))

        if let errorMessage {
          Text(errorMessage)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("report.errorMessage")
        } else if selectedReason == nil {
          Text("Select a reason above to submit.")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("report.selectReasonHint")
        }

        // Strict two-control action row: Cancel | Submit
        HStack(spacing: 10) {
          Button(action: requestDismiss) {
            Text("Cancel")
              .font(theme.typography.actionButton)
              .foregroundStyle(theme.palette.inkPrimary)
              .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumSheet, in: Capsule())
              .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
          }
          .buttonStyle(.plain)
          .disabled(isWorking)
          .accessibilityIdentifier("report.cancelButton")

          Button {
            guard let reason = selectedReason else { return }
            let trimmed = details.trimmingCharacters(in: .whitespacesAndNewlines)
            onSubmit(reason, trimmed.isEmpty ? nil : trimmed)
          } label: {
            HStack(spacing: 6) {
              if isWorking {
                ProgressView()
                  .tint(theme.palette.inkOnDark)
              }
              Text("Submit")
            }
            .font(theme.typography.actionButton)
            .foregroundStyle(canSubmit ? theme.palette.inkOnDark : theme.palette.inkMuted)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              canSubmit ? theme.palette.loseCrimson : theme.palette.lockedStone,
              in: Capsule()
            )
          }
          .buttonStyle(.plain)
          .disabled(!canSubmit)
          .accessibilityIdentifier("report.submitButton")
        }
      }
      .padding(20)
    }
    .confirmationDialog(
      "Discard Report?",
      isPresented: $isConfirmingDiscard,
      titleVisibility: .visible
    ) {
      Button("Discard", role: .destructive) {
        onCancel()
      }
      Button("Keep Editing", role: .cancel) {}
    } message: {
      Text("Your written report details will be lost.")
    }
    .accessibilityIdentifier("online.reportPlayerSheet")
  }

  private var reportFormBody: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(spacing: 8) {
        ForEach(Self.reasons, id: \.0) { reason, title in
          let isSelected = selectedReason == reason
          Button {
            selectedReason = reason
          } label: {
            HStack {
              Text(title)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.palette.inkPrimary)
              Spacer()
              Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(
                  isSelected ? theme.palette.youGold : theme.palette.inkMuted
                )
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected
                ? theme.palette.controlSelectedFill : theme.palette.controlInactiveFill,
              in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .stroke(
                  isSelected ? theme.palette.controlSelectedBorder : theme.palette.hairline,
                  lineWidth: isSelected ? 1.5 : 1
                )
            )
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier(
            "report.reason.\(title.lowercased().replacingOccurrences(of: " ", with: "_"))"
          )
          .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
      }

      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text("DETAILS (OPTIONAL)")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkSecondary)
          Spacer()
          Text("\(scalarCount)/\(Self.detailsHardLimit)")
            .font(theme.typography.jewelBadge)
            .monospacedDigit()
            .foregroundStyle(
              isOverHardLimit
                ? theme.palette.loseCrimson
                : (isOverSoftLimit ? theme.palette.youGoldDeep : theme.palette.inkMuted)
            )
            .accessibilityIdentifier("report.detailsCounter")
        }

        ZStack(alignment: .topLeading) {
          if details.isEmpty {
            Text("Optional context…")
              .font(theme.typography.body)
              .foregroundStyle(theme.palette.inkSecondary)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
          }
          TextField("", text: $details, axis: .vertical)
            .lineLimit(3...5)
            .font(theme.typography.body)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityLabel("Optional report details")
            .accessibilityIdentifier("report.detailsField")
        }
        .padding(10)
        .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
          RoundedRectangle(cornerRadius: 10)
            .stroke(
              isOverHardLimit ? theme.palette.loseCrimson : theme.palette.hairline,
              lineWidth: 1.2
            )
        )

        if isOverHardLimit {
          Text("Shorten details to \(Self.detailsHardLimit) characters or fewer to submit.")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
        } else if isOverSoftLimit {
          Text("Approaching the \(Self.detailsHardLimit)-character limit.")
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.youGoldDeep)
        }
      }
    }
  }
}
