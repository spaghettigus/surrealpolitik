import GameClient
import GameCore
import SwiftUI

/// Front-Page Gazette modal for issuing and accepting stateless 6-character Friend Challenges.
/// Polls conditionally (`If-None-Match` 304) ONLY while visible in the foreground, preserving
/// the Idle Zero-Socket Invariant and Cloud Run scale-to-zero behavior.
public struct FriendChallengeSheet: View {
  public let accountModel: AccountSessionModel
  public let playerBases: CategoryBaseProfile
  public let playerPartyId: String
  public let playerLook: CandidateLook
  public let playerStageLook: StageLook

  private enum Mode: String, CaseIterable {
    case issue
    case redeem

    var title: String {
      switch self {
      case .issue: "Issue Code"
      case .redeem: "Enter Code"
      }
    }
  }

  @Environment(\.surrealpolitikTheme) private var theme
  @State private var mode: Mode = .issue
  @State private var codeInput: String = ""

  public init(
    accountModel: AccountSessionModel,
    playerBases: CategoryBaseProfile,
    playerPartyId: String,
    playerLook: CandidateLook,
    playerStageLook: StageLook
  ) {
    self.accountModel = accountModel
    self.playerBases = playerBases
    self.playerPartyId = playerPartyId
    self.playerLook = playerLook
    self.playerStageLook = playerStageLook
  }

  private var normalizedInput: FriendInviteCode? {
    FriendInviteCode(normalizing: codeInput)
  }

  private var trimmedCount: Int {
    codeInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(
      of: "-", with: ""
    )
    .count
  }

  public var body: some View {
    EditorialModalCard(
      maxWidth: 400,
      kicker: "PRIVATE SALON DISPATCH",
      isBarrierDismissDisabled: accountModel.isBarrierDismissDisabled,
      onBarrierDismiss: { accountModel.dismissModal() }
    ) {
      VStack(alignment: .leading, spacing: 14) {
        BroadsheetKickerHeader(
          title: "Challenge a Friend",
          subtitle: "Private 6-character code debate with anti-farm weekly stakes.",
          titleIdentifier: "online.friendChallengeTitle"
        )

        modePicker

        if let error = accountModel.modalErrorMessage {
          noticeBox(text: error, isError: true)
            .accessibilityIdentifier("online.friendChallengeError")
        } else if let notice = accountModel.friendChallengeNotice {
          noticeBox(text: notice, isError: false)
            .accessibilityIdentifier("online.friendChallengeNotice")
        }

        if mode == .issue {
          issueBody
        } else {
          redeemBody
        }

        // Strict two-slot dialog-row (leading Close = sole dismiss, trailing primary/cancel action)
        actionRow
      }
      .padding(20)
    }
    .onAppear {
      if accountModel.activeFriendChallenge != nil {
        accountModel.startForegroundChallengePolling()
      }
    }
    .onDisappear {
      accountModel.stopFriendChallengePolling()
    }
    .accessibilityIdentifier("online.friendChallengeSheet")
  }

  // MARK: - Mode Switcher

  private var modePicker: some View {
    HStack(spacing: 6) {
      ForEach(Mode.allCases, id: \.self) { item in
        let isSelected = mode == item
        Button {
          mode = item
          accountModel.clearModalError()
        } label: {
          Text(item.title.uppercased())
            .font(.system(.caption, design: .serif, weight: isSelected ? .bold : .semibold))
            .tracking(0.5)
            .foregroundStyle(
              isSelected ? theme.palette.controlSelectedTabInk : theme.palette.inkSecondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
            .background(
              isSelected
                ? theme.palette.controlSelectedTabFill : theme.palette.controlInactiveFill,
              in: RoundedRectangle(cornerRadius: 2)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 2)
                .stroke(
                  isSelected ? theme.palette.inkPrimary.opacity(0.78) : theme.palette.hairline,
                  lineWidth: isSelected ? 1.3 : theme.metrics.hairlineWidth
                )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("online.friendChallenge.mode.\(item.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
  }

  // MARK: - Issue Code Body

  private var issueBody: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let active = accountModel.activeFriendChallenge {
        stakesBanner(
          tier: active.starterEfficiencyTier,
          used: active.weeklyFriendMatchesUsed,
          fullCap: active.weeklyFullCap,
          hardCap: active.weeklyHardCap
        )

        VStack(spacing: 8) {
          Text("INVITE CODE")
            .font(theme.typography.jewelBadge)
            .tracking(0.9)
            .foregroundStyle(theme.palette.inkSecondary)

          Text(formattedCode(active.code))
            .font(.system(.title, design: .monospaced, weight: .bold))
            .tracking(3.0)
            .foregroundStyle(theme.palette.inkPrimary)
            .textSelection(.enabled)
            .accessibilityIdentifier("online.friendChallenge.codeValue")

          if let shareURL = URL(string: active.shareUrl) {
            ShareLink(
              item: shareURL,
              subject: Text("Surrealpolitik: The Debate"),
              message: Text("Debate me in Surrealpolitik! Code: \(active.code)")
            ) {
              HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                  .font(.caption.weight(.bold))
                Text("SHARE INVITE")
                  .font(.system(.caption, design: .serif, weight: .bold))
                  .tracking(0.6)
              }
              .foregroundStyle(theme.palette.inkPrimary)
              .padding(.horizontal, 14)
              .frame(minHeight: theme.metrics.minTapTarget)
              .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
              .overlay(
                RoundedRectangle(cornerRadius: 2)
                  .stroke(theme.palette.doubleRule, lineWidth: 1.2)
              )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("online.friendChallenge.shareButton")
          }

          TimelineView(.periodic(from: .now, by: 15)) { context in
            let remaining = max(0, Int(active.expiresAt.timeIntervalSince(context.date)))
            let minutes = max(1, (remaining + 59) / 60)
            HStack(spacing: 6) {
              if accountModel.isPollingFriendChallenge {
                ProgressView()
                  .controlSize(.mini)
                  .tint(theme.palette.partyBrass)
              }
              Text("Waiting for friend · Expires in \(minutes)m")
                .font(theme.typography.caption)
                .monospacedDigit()
                .foregroundStyle(theme.palette.inkSecondary)
            }
          }

          Text("Closing pauses checks; your code stays active until cancelled or expired.")
            .font(.caption2)
            .foregroundStyle(theme.palette.inkMuted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.doubleRule, lineWidth: 1.2)
        )
      } else {
        let cfg = FriendMatchConfig.v1
        let expiryMinutes = max(1, cfg.inviteExpirationSeconds / 60)
        VStack(alignment: .leading, spacing: 6) {
          Text("STATELESS SALON INVITE")
            .font(theme.typography.jewelBadge)
            .tracking(0.7)
            .foregroundStyle(theme.palette.youGoldDeep)

          Text(
            "Issue a \(FriendInviteCode.codeLength)-character code valid for \(expiryMinutes) minutes. Your first \(cfg.weeklyFullMatchesGlobal) friend debates each week play at Full Stakes (1.0×), matches \(cfg.weeklyFullMatchesGlobal + 1)-\(cfg.weeklyHardCapGlobal) step down to Reduced Stakes (0.33×), and each friend pair caps at \(cfg.weeklyFullMatchesPerPair) full and \(cfg.weeklyHardCapPerPair) rated debates per week."
          )
          .font(theme.typography.questionDetail)
          .foregroundStyle(theme.palette.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)
        )
      }
    }
  }

  // MARK: - Enter Code Body

  private var redeemBody: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("6-CHARACTER CHALLENGE CODE")
        .font(theme.typography.jewelBadge)
        .tracking(0.7)
        .foregroundStyle(theme.palette.inkSecondary)

      TextField("K7M9PX", text: $codeInput)
        .font(.system(.title3, design: .monospaced, weight: .bold))
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled(true)
        .foregroundStyle(theme.palette.inkPrimary)
        .padding(.horizontal, 14)
        .frame(minHeight: theme.metrics.minTapTarget + 4)
        .broadsheetInputFrame(
          borderColor: normalizedInput != nil
            ? theme.palette.winEmerald
            : (trimmedCount >= FriendInviteCode.codeLength
              ? theme.palette.loseCrimson : theme.palette.doubleRule)
        )
        .accessibilityIdentifier("online.friendChallenge.codeField")

      Text(inputGuidance)
        .font(theme.typography.caption)
        .foregroundStyle(
          trimmedCount >= FriendInviteCode.codeLength && normalizedInput == nil
            ? theme.palette.loseCrimson : theme.palette.inkSecondary
        )
        .fixedSize(horizontal: false, vertical: true)

      Text(
        "Friend debates count at Full Stakes (1.0×) up to 10/week (3/pair), Reduced Stakes (0.33×) up to 22/week (6/pair), or Salon Exhibition (0×) beyond caps."
      )
      .font(.caption2)
      .foregroundStyle(theme.palette.inkMuted)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var inputGuidance: String {
    if trimmedCount == 0 {
      return "Enter the 6-character code from your friend."
    }
    if normalizedInput != nil {
      return "Code format valid. Ready to take the floor."
    }
    if trimmedCount < FriendInviteCode.codeLength {
      return "\(trimmedCount)/\(FriendInviteCode.codeLength) characters entered."
    }
    return "Codes use 6 unambiguous letters and digits 2-9 (no vowels or 0/1)."
  }

  // MARK: - Stakes Banner & Action Row

  private func stakesBanner(
    tier: ClientFriendEfficiencyTier,
    used: Int,
    fullCap: Int,
    hardCap: Int
  ) -> some View {
    let title: String
    let tint: Color
    let surface: Color
    switch tier {
    case .full:
      title = "FULL STAKES (1.0×)"
      tint = theme.palette.winEmerald
      surface = theme.palette.vellumSheet
    case .reduced:
      title = "REDUCED FRIEND STAKES (0.33×)"
      tint = theme.palette.youGoldDeep
      surface = theme.palette.youGoldSurface
    case .salonExhibition:
      title = "SALON EXHIBITION (0×)"
      tint = theme.palette.inkSecondary
      surface = theme.palette.lockedStone
    case .unknown:
      title = "FRIEND STAKES"
      tint = theme.palette.inkPrimary
      surface = theme.palette.vellumSheet
    }

    return HStack(spacing: 8) {
      Image(systemName: tier == .salonExhibition ? "theatermasks" : "seal.fill")
        .font(.caption.weight(.bold))
        .foregroundStyle(tint)

      VStack(alignment: .leading, spacing: 1) {
        Text(title)
          .font(theme.typography.jewelBadge)
          .tracking(0.5)
          .foregroundStyle(tint)
          .lineLimit(1)
          .minimumScaleFactor(0.76)

        let clampedFull = min(fullCap, max(0, used))
        let clampedHard = min(hardCap, max(0, used))
        Text("\(clampedFull)/\(fullCap) full · \(clampedHard)/\(hardCap) rated this week")
          .font(.caption2)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkSecondary)
      }

      Spacer(minLength: 4)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(surface, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2)
        .stroke(tint.opacity(0.65), lineWidth: 1.1)
    )
    .accessibilityIdentifier("online.friendChallenge.stakesBanner")
  }

  private var actionRow: some View {
    HStack(spacing: 10) {
      Button {
        accountModel.dismissModal()
      } label: {
        BroadsheetButtonLabel("Close", role: .secondary, isEnabled: !accountModel.isWorking)
      }
      .buttonStyle(.plain)
      .disabled(accountModel.isWorking)
      .accessibilityIdentifier("online.friendChallenge.closeButton")

      if mode == .issue {
        if accountModel.activeFriendChallenge != nil {
          Button {
            Task { await accountModel.cancelActiveFriendChallenge() }
          } label: {
            BroadsheetButtonLabel(
              "Cancel Code",
              role: .destructive,
              isEnabled: !accountModel.isWorking,
              isWorking: accountModel.isWorking
            )
          }
          .buttonStyle(.plain)
          .disabled(accountModel.isWorking)
          .accessibilityIdentifier("online.friendChallenge.cancelCodeButton")
        } else {
          Button {
            Task {
              await accountModel.createFriendChallenge(
                bases: playerBases,
                partyId: playerPartyId,
                look: playerLook,
                stageLook: playerStageLook
              )
            }
          } label: {
            BroadsheetButtonLabel(
              "Issue Code",
              role: .primary,
              isEnabled: !accountModel.isWorking,
              isWorking: accountModel.isWorking
            )
          }
          .buttonStyle(.plain)
          .disabled(accountModel.isWorking)
          .accessibilityIdentifier("online.friendChallenge.issueButton")
        }
      } else {
        Button {
          Task {
            await accountModel.acceptFriendChallenge(
              rawCode: codeInput,
              bases: playerBases,
              partyId: playerPartyId,
              look: playerLook,
              stageLook: playerStageLook
            )
          }
        } label: {
          BroadsheetButtonLabel(
            "Accept",
            role: .primary,
            isEnabled: normalizedInput != nil && !accountModel.isWorking,
            isWorking: accountModel.isWorking
          )
        }
        .buttonStyle(.plain)
        .disabled(normalizedInput == nil || accountModel.isWorking)
        .accessibilityIdentifier("online.friendChallenge.acceptButton")
      }
    }
  }

  private func noticeBox(text: String, isError: Bool) -> some View {
    Text(text)
      .font(theme.typography.caption)
      .foregroundStyle(isError ? theme.palette.loseCrimson : theme.palette.inkPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(theme.palette.vellumSheet, in: RoundedRectangle(cornerRadius: 2))
      .overlay(
        RoundedRectangle(cornerRadius: 2)
          .stroke(
            isError ? theme.palette.loseCrimson.opacity(0.65) : theme.palette.doubleRule,
            lineWidth: 1
          )
      )
  }

  private func formattedCode(_ raw: String) -> String {
    let chars = Array(raw)
    guard chars.count == 6 else { return raw }
    return "\(String(chars[0..<3])) \(String(chars[3..<6]))"
  }
}
