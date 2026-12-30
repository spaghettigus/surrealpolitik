import GameClient
import SwiftUI

/// Manage blocked candidates with 44pt+ `Unblock` buttons and a sole `Close` button at bottom.
public struct BlockedPlayersSheet: View {
  public let model: AccountSessionModel

  @Environment(\.surrealpolitikTheme) private var theme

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
          Text("Blocked Players")
            .font(theme.typography.stageTitle)
            .foregroundStyle(theme.palette.inkPrimary)
            .accessibilityAddTraits(.isHeader)

          Text("Blocked candidates will not be paired with you in online debates.")
            .font(theme.typography.questionDetail)
            .foregroundStyle(theme.palette.inkSecondary)
        }

        if let error = model.modalErrorMessage {
          Text(error)
            .font(theme.typography.caption)
            .foregroundStyle(theme.palette.loseCrimson)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("blockedPlayers.errorMessage")
        }

        if model.isWorking && model.blockedPlayers.isEmpty {
          HStack {
            Spacer()
            ProgressView().tint(theme.palette.inkPrimary)
            Spacer()
          }
          .padding(.vertical, 20)
        } else if model.blockedPlayers.isEmpty {
          Text("No blocked players.")
            .font(theme.typography.body)
            .foregroundStyle(theme.palette.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 20)
            .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
            .accessibilityIdentifier("blockedPlayers.emptyState")
        } else {
          ScrollView {
            VStack(spacing: 8) {
              ForEach(model.blockedPlayers, id: \.userId) { player in
                HStack(spacing: 10) {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(player.username ?? "Candidate")
                      .font(theme.typography.sectionHeader)
                      .foregroundStyle(theme.palette.inkPrimary)
                      .lineLimit(1)
                      .minimumScaleFactor(0.8)
                    Text(
                      "Blocked \(player.blockedAt.formatted(date: .abbreviated, time: .omitted))"
                    )
                    .font(theme.typography.questionDetail)
                    .foregroundStyle(theme.palette.inkSecondary)
                  }
                  Spacer(minLength: 6)
                  Button {
                    Task {
                      await model.unblockPlayer(userId: player.userId)
                    }
                  } label: {
                    Text("Unblock")
                      .font(theme.typography.sliceMeta)
                      .foregroundStyle(theme.palette.inkPrimary)
                      .padding(.horizontal, 14)
                      .frame(
                        minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget
                      )
                      .background(theme.palette.vellumElevated, in: Capsule())
                      .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
                  }
                  .buttonStyle(.plain)
                  .disabled(model.isWorking)
                  .accessibilityIdentifier("blockedPlayers.unblock.\(player.userId.uuidString)")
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
          }
          .frame(maxHeight: 320)
        }

        // Sole full-width Close button
        Button {
          model.dismissModal()
        } label: {
          Text("Close")
            .font(theme.typography.actionButton)
            .foregroundStyle(theme.palette.inkPrimary)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(theme.palette.vellumSheet, in: Capsule())
            .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(model.isWorking)
        .accessibilityIdentifier("blockedPlayers.closeButton")
      }
      .padding(20)
    }
    .accessibilityIdentifier("online.blockedPlayersSheet")
  }
}
