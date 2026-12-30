import Foundation
import GameClient
import GameCore
import Testing

/// Proves that a consumer importing ONLY `GameClient` and `GameCore` (without `GameWire`)
/// can use every public domain type without any `GameWire` leakage, and verifies token redaction.
@Suite("GameClient Public Visibility Boundary")
struct VisibilityBoundaryTests {
  @Test("ClientAuthSession redacts sessionToken in description and debugDescription")
  func authSessionRedactsToken() {
    let secretToken = "super-secret-session-token-99999"
    let account = ClientAccount(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1250,
      consentVersion: 1,
      requiredConsentVersion: 1
    )
    let session = ClientAuthSession(
      sessionToken: secretToken,
      expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
      account: account
    )

    #expect(!String(describing: session).contains(secretToken))
    #expect(!String(reflecting: session).contains(secretToken))
    #expect(session.description.contains("<redacted>"))
    #expect(session.debugDescription.contains("<redacted>"))

    var dumped = ""
    dump(session, to: &dumped)
    #expect(!dumped.contains(secretToken))
    #expect(dumped.contains("<redacted>"))

    let mirrorValues = Mirror(reflecting: session).children.map { String(describing: $0.value) }
    #expect(!mirrorValues.contains { $0.contains(secretToken) })
  }

  @Test("Public types compile cleanly without importing GameWire")
  func publicSurfaceHasNoWireLeakage() {
    let lastMatch = ClientLastMatch(
      matchId: UUID(),
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      opponentUsername: "Babbage",
      opponentLook: .vultureSenator,
      yourTotalHalfPoints: 12,
      opponentTotalHalfPoints: 8,
      finishedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
    let account = ClientAccount(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      requiredConsentVersion: 1,
      activeMatchId: nil,
      lastMatch: lastMatch,
      partyId: PoliticalPartyCatalog.taurineThicknecksID
    )
    let computerOffer = ClientComputerOffer(
      options: [
        ClientComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
        ClientComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
      ],
      isCapped: false,
      seasonNetGain: 6,
      seasonCap: 30
    )
    let queueProgress = ClientQueueProgress(
      waitSeconds: 30,
      ratingWindow: 250,
      queueSize: nil,
      computerOffer: computerOffer
    )
    let series = ClientRematchSeries(
      seriesId: "ser-1",
      stage: .opening,
      gameNumber: 1,
      stakesMultiplier: 1,
      yourWins: 1,
      opponentWins: 0,
      draws: 0,
      nextAvailableStage: .doubleDown
    )
    let rematchOffer = ClientRematchOffer(
      seriesId: "ser-1",
      nextStage: .doubleDown,
      stakesMultiplier: 2,
      offeredByOpponent: true,
      expiresInMs: 12_000
    )
    let finished = ClientMatchFinished(
      outcome: .youWon,
      reason: .completed,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 16,
      series: series,
      rematchWindowMs: 15_000,
      opponentIsComputer: false
    )
    let historyPoint = ClientRatingHistoryPoint(
      recordedAt: Date(timeIntervalSince1970: 1_800_000_000),
      rating: 1240,
      delta: 20,
      stakesMultiplier: 2
    )
    let stats = ClientYourStats(
      summary: PlayerStatsAggregator.buildSummary(from: []),
      ratingHistory: [historyPoint],
      seasonComputerNetGain: 6,
      seasonComputerNetGainCap: 30,
      stageLook: .standardBroadsheet
    )
    let profile = ClientPlayerProfile(
      userId: UUID(),
      username: "Babbage",
      currentSeasonElo: 1250,
      lifetimeBestElo: 1300,
      look: .vultureSenator,
      stageLook: .midnightGrandOpera,
      badges: [],
      reportCard: stats.summary.reportCard,
      isBlocked: false,
      partyId: PoliticalPartyCatalog.bleachedBrassID
    )
    let standing = ClientSeasonStandingEntry(
      rank: 1,
      username: "Ada",
      currentSeasonElo: 1400,
      lifetimeBestElo: 1450,
      matchesPlayed: 12,
      partyId: PoliticalPartyCatalog.taurineThicknecksID
    )
    let hof = ClientHallOfFameEntry(
      rank: 1,
      displayName: "Ada",
      isFormerCandidate: false,
      finalElo: 1400,
      partyId: PoliticalPartyCatalog.taurineThicknecksID
    )
    let reportReason = ClientReportReason.inappropriateUsername
    let serverError = ClientServerError(code: .queueCooldown, retryAfterSeconds: 30)
    let invalidPartyError = ClientServerError(code: .invalidParty)
    let rematchEvent = ClientMatchEvent.rematchOffer(rematchOffer)
    let unavailableEvent = ClientMatchEvent.rematchUnavailable(.expired)
    let error = ClientHTTPError.server(
      statusCode: 409,
      code: .reportAlreadySubmitted,
      retryAfter: nil,
      message: "Already reported"
    )
    let link = ClientLinkState.stopped(reason: .sessionReplaced)

    let standings = ClientElectionStandings(
      seasonId: "2026-Q1",
      seasonEndsAt: Date(timeIntervalSince1970: 1_800_000_000),
      k2SlateSize: 10,
      k3SlateSize: 3,
      totalActiveVoters: 0,
      computedAt: Date(timeIntervalSince1970: 1_800_000_000),
      standings: [],
      yourPublicNetVotes: 0,
      yourFriendNetVotes: 0,
      yourEffectiveVotes: 0,
      yourPublicGEMatches: 0,
      partySwitchStatus: ClientPartySwitchStatus(
        canSwitch: true,
        graceSwitchUsed: false,
        midSeasonSwitchCount: 0,
        filingFreezeActive: false,
        daysUntilRollover: 30
      )
    )
    let challenge = ClientCreatedFriendChallenge(
      code: "BCDFGH",
      shareUrl: "https://surrealpolitik.app/c/BCDFGH",
      expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
      starterEfficiencyBps: 10_000,
      starterEfficiencyTier: .full,
      weeklyFriendMatchesUsed: 0,
      weeklyFullCap: 10,
      weeklyHardCap: 22
    )

    #expect(standings.partySwitchStatus.canSwitch)
    #expect(challenge.starterEfficiencyTier == .full)
    #expect(account.lastMatch?.outcome.visibleOutcome == VisibleMatchOutcome.youWon)
    #expect(queueProgress.waitedMs == 30_000)
    #expect(queueProgress.computerOffer?.options.count == 2)
    #expect(series.visibleSeries?.stage == .opening)
    #expect(finished.rematchWindowMs == 15_000)
    #expect(stats.seasonComputerNetGainCap == 30)
    #expect(profile.username == "Babbage")
    #expect(profile.partyId == PoliticalPartyCatalog.bleachedBrassID)
    #expect(account.partyId == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(standing.partyId == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(hof.partyId == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(invalidPartyError.code == .invalidParty)
    #expect(reportReason == .inappropriateUsername)
    #expect(serverError.retryAfterSeconds == 30)
    #expect(rematchEvent != unavailableEvent)
    #expect(error != .invalidResponse)
    #expect(link == .stopped(reason: .sessionReplaced))
  }
}
