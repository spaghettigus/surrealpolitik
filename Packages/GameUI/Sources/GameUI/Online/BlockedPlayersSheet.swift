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
      kicker: "CHAMBERS RECORD",
      sheetIdentifier: "online.blockedPlayersSheet",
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

          BroadsheetDoubleRule()
            .padding(.top, 4)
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
            .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
            )
            .accessibilityIdentifier("blockedPlayers.emptyState")
        } else {
          ViewThatFits(in: .vertical) {
            blockedPlayersList
              .fixedSize(horizontal: false, vertical: true)

            ScrollView {
              blockedPlayersList
            }
            .scrollIndicators(.visible)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 340)
          }
        }

        // Sole full-width Close button
        EditorialActionRow(showTopRule: true) {
          Button {
            model.dismissModal()
          } label: {
            BroadsheetButtonLabel("Close", role: .secondary, isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("blockedPlayers.closeButton")
        }
      }
      .padding(20)
    }
  }

  private var blockedPlayersList: some View {
    VStack(spacing: 0) {
      ForEach(Array(model.blockedPlayers.enumerated()), id: \.element.userId) { idx, player in
        BroadsheetLedgerRow(
          title: player.username ?? "Candidate",
          subtitle:
            "Blocked \(player.blockedAt.formatted(date: .abbreviated, time: .omitted))",
          showBottomRule: idx < model.blockedPlayers.count - 1
        ) {
          Button {
            Task {
              await model.unblockPlayer(userId: player.userId)
            }
          } label: {
            BroadsheetLedgerActionLabel("Unblock", isEnabled: !model.isWorking)
          }
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(model.isWorking)
          .accessibilityIdentifier("blockedPlayers.unblock.\(player.userId.uuidString)")
        }
      }
    }
  }
}
