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
  @State private var selectedPartyId: String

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
    let activeInvitePartyId =
      accountModel.activeFriendChallenge != nil
      ? accountModel.friendChallengeStatus?.challengerPartyId
      : nil
    let initialPartyId =
      activeInvitePartyId.flatMap { PoliticalPartyCatalog.party(id: $0)?.id }
      ?? PoliticalPartyCatalog.resolve(partyId: playerPartyId, for: playerBases).id
    _selectedPartyId = State(initialValue: initialPartyId)
  }

  private var selectedParty: PoliticalParty {
    PoliticalPartyCatalog.party(id: selectedPartyId)
      ?? PoliticalPartyCatalog.resolve(partyId: playerPartyId, for: playerBases)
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
      sheetIdentifier: "online.friendChallengeSheet",
      isBarrierDismissDisabled: accountModel.isBarrierDismissDisabled,
      onBarrierDismiss: { accountModel.dismissModal() }
    ) {
      VStack(alignment: .leading, spacing: 10) {
        BroadsheetKickerHeader(
          title: "Challenge a Friend",
          subtitle: "Private custom debate · Personal Rating active · 0 Campaign Votes.",
          titleIdentifier: "online.friendChallengeTitle"
        )

        ViewThatFits(in: .vertical) {
          challengeSheetBody
            .fixedSize(horizontal: false, vertical: true)

          ScrollView {
            challengeSheetBody
              .padding(.bottom, 12)
          }
          .scrollIndicators(.visible)
          .scrollBounceBehavior(.basedOnSize)
          .frame(maxHeight: 410)
          .overlay(alignment: .bottom) {
            LinearGradient(
              stops: [
                .init(color: theme.palette.vellumElevated.opacity(0), location: 0.0),
                .init(color: theme.palette.vellumElevated.opacity(0.88), location: 0.72),
                .init(color: theme.palette.vellumElevated, location: 1.0),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: 16)
            .allowsHitTesting(false)
          }
        }

        // Strict two-slot dialog-row (leading Close = sole dismiss, trailing primary/cancel action)
        actionRow
      }
      .padding(16)
    }
    .onAppear {
      if let prefilled = accountModel.consumePrefilledFriendChallengeCode() {
        codeInput = prefilled
        mode = .redeem
      }
      if accountModel.activeFriendChallenge != nil {
        if let activePartyId = accountModel.friendChallengeStatus?.challengerPartyId,
          PoliticalPartyCatalog.party(id: activePartyId) != nil
        {
          selectedPartyId = activePartyId
        }
        accountModel.startForegroundChallengePolling()
      }
    }
    .onChange(of: accountModel.prefilledFriendChallengeCode) { _, nextCode in
      guard nextCode != nil, let prefilled = accountModel.consumePrefilledFriendChallengeCode()
      else {
        return
      }
      codeInput = prefilled
      mode = .redeem
    }
    .onChange(of: accountModel.friendChallengeStatus?.challengerPartyId) { _, updatedPartyId in
      if accountModel.activeFriendChallenge != nil,
        let updatedPartyId,
        PoliticalPartyCatalog.party(id: updatedPartyId) != nil
      {
        selectedPartyId = updatedPartyId
      }
    }
    .onDisappear {
      accountModel.stopFriendChallengePolling()
    }
  }

  // MARK: - Scroll-Safe Body Content

  private var challengeSheetBody: some View {
    VStack(alignment: .leading, spacing: 10) {
      modePicker

      customPartyPicker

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
    }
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
            .background {
              GazetteLiftedTabBackground(isSelected: isSelected)
            }
        }
        .buttonStyle(BroadsheetPressButtonStyle())
        .accessibilityIdentifier("online.friendChallenge.mode.\(item.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
  }

  // MARK: - Custom Match Party Picker (this round only)

  private var customPartyPicker: some View {
    let isLocked = accountModel.activeFriendChallenge != nil || accountModel.isWorking
    let defaultPartyId = PoliticalPartyCatalog.resolve(partyId: playerPartyId, for: playerBases).id
    let isCustomGuest = selectedPartyId != defaultPartyId

    return VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Text("MATCH PARTY (THIS ROUND ONLY)")
          .font(theme.typography.jewelBadge)
          .tracking(0.6)
          .foregroundStyle(theme.palette.inkSecondary)

        Spacer(minLength: 4)

        if isCustomGuest {
          Text("GUEST TICKET")
            .font(.caption2.weight(.heavy))
            .tracking(0.5)
            .foregroundStyle(theme.palette.youGoldDeep)
        }
      }

      Menu {
        ForEach(PoliticalPartyCatalog.all) { party in
          Button {
            selectedPartyId = party.id
          } label: {
            if party.id == selectedPartyId {
              Label(party.name, systemImage: "checkmark")
            } else {
              Label(party.name, systemImage: party.crestSymbol)
            }
          }
          .accessibilityIdentifier("online.friendChallenge.party.\(party.id)")
        }
      } label: {
        HStack(spacing: 8) {
          Image(systemName: selectedParty.crestSymbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(theme.palette.partyBrass)
            .frame(width: 22)

          Text(selectedParty.name)
            .font(.system(.subheadline, design: .serif, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)

          Spacer(minLength: 4)

          Image(systemName: "chevron.up.chevron.down")
            .font(.caption.weight(.bold))
            .foregroundStyle(theme.palette.inkSecondary)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: theme.metrics.minTapTarget)
        .background(
          isLocked ? theme.palette.controlInactiveFill : theme.palette.controlSelectedFill,
          in: RoundedRectangle(cornerRadius: 2)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(
              isLocked ? theme.palette.hairline : theme.palette.doubleRule,
              lineWidth: isLocked ? theme.metrics.hairlineWidth : 1.2
            )
        )
      }
      .disabled(isLocked)
      .accessibilityIdentifier("online.friendChallenge.partyPicker")
      .accessibilityLabel("Match party for this round only: \(selectedParty.name)")

      Text("Play any of the 8 parties here without changing your seasonal campaign party.")
        .font(.caption2)
        .foregroundStyle(theme.palette.inkMuted)
        .fixedSize(horizontal: false, vertical: true)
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

        VStack(spacing: 6) {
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
            .buttonStyle(BroadsheetPressButtonStyle())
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
        .padding(.vertical, 10)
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
            "Issue a \(FriendInviteCode.codeLength)-character code valid for \(expiryMinutes) minutes. Custom friend matches count for Personal Rating (1.0× for your first \(cfg.weeklyFullMatchesGlobal)/week and \(cfg.weeklyFullMatchesPerPair)/pair, stepping down to 0.33× up to \(cfg.weeklyHardCapGlobal)/week and \(cfg.weeklyHardCapPerPair)/pair) and award 0 Campaign Votes."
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
        "Custom friend matches count for Personal Rating (1.0× up to 10/week, 0.33× up to 22/week, 0× exhibition beyond caps) and award 0 Campaign Votes."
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
        Text(
          "\(clampedFull)/\(fullCap) full rating · \(clampedHard)/\(hardCap) rated this week"
        )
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
    EditorialActionRow(showTopRule: true) {
      Button {
        accountModel.dismissModal()
      } label: {
        BroadsheetButtonLabel("Close", role: .secondary, isEnabled: !accountModel.isWorking)
      }
      .buttonStyle(BroadsheetPressButtonStyle())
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
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(accountModel.isWorking)
          .accessibilityIdentifier("online.friendChallenge.cancelCodeButton")
        } else {
          Button {
            Task {
              await accountModel.createFriendChallenge(
                bases: playerBases,
                partyId: selectedPartyId,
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
          .buttonStyle(BroadsheetPressButtonStyle())
          .disabled(accountModel.isWorking)
          .accessibilityIdentifier("online.friendChallenge.issueButton")
        }
      } else {
        Button {
          Task {
            await accountModel.acceptFriendChallenge(
              rawCode: codeInput,
              bases: playerBases,
              partyId: selectedPartyId,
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
        .buttonStyle(BroadsheetPressButtonStyle())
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
