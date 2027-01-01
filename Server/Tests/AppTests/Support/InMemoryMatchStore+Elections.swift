import Foundation
import GameCore
import GameWire

@testable import App

struct InMemoryAffiliation: Sendable {
  var currentPartyId: String
  var graceSwitchUsed: Bool = false
  var midSeasonSwitchCount: Int = 0
}

struct InMemoryPartyTotals: Sendable {
  var isActive: Bool = true
  var publicNetVotes: Int = 0
  var friendNetVotes: Int = 0
  var publicGEMatches: Int = 0
  var publicGEWins: Int = 0
  var crossPartyWinsTotal: Int = 0
  var seasonUpsets: Int = 0
  var personalEloSnapshot: Int = Elo.start
  var firstGE25MatchAt: Date? = nil

  var effectiveVotes: Int {
    PartyElectionCalculator.effectiveVotes(
      publicNetVotes: publicNetVotes, friendNetVotes: friendNetVotes)
  }

  var cabinetScore: Int {
    PartyElectionCalculator.cabinetScore(
      seasonalElo: personalEloSnapshot, publicNetVotes: publicNetVotes)
  }
}

struct InMemoryFriendChallenge: Sendable {
  var challengeId: UUID
  var code: String
  var challengerId: UUID
  var challengerBases: CategoryBaseProfile
  var challengerPartyId: String
  var challengerLook: CandidateLook
  var challengerStageLook: StageLook?
  var redeemerId: UUID?
  var matchId: UUID?
  var efficiencyBps: Int?
  var status: String
  var expiresAt: Date
}

extension InMemoryMatchStore {
  func currentSeasonInfo() -> (id: String, startsAt: Date, endsAt: Date, nowDate: Date) {
    let current = now()
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let year = cal.component(.year, from: current)
    let month = cal.component(.month, from: current)
    let quarter = ((month - 1) / 3) + 1
    let startMonth = (quarter - 1) * 3 + 1
    let startsAt = cal.date(from: DateComponents(year: year, month: startMonth, day: 1)) ?? current
    let endsAt = cal.date(byAdding: .month, value: 3, to: startsAt) ?? current
    let id = "\(year)-Q\(quarter)"
    if seasons[id] == nil {
      seasons[id] = Season(endsAt: endsAt, resetCompletedAt: nil, winningPartyId: nil)
    }
    return (id, startsAt, endsAt, current)
  }

  public func loadLatestPartyMultiplierRanks() async throws -> (
    snapshotId: Int64?, ranks: [String: Int]
  ) {
    let info = currentSeasonInfo()
    guard let snap = electionSnapshots[info.id] else {
      return (nil, [:])
    }
    var ranks: [String: Int] = [:]
    for s in snap.result.standings {
      ranks[s.partyId] = s.multiplierRank
    }
    return (snap.id, ranks)
  }

  public func loadElectionStandings(
    seasonId requestedSeasonId: String?, viewerUserId: UUID
  ) async throws -> ElectionStandingsResponse {
    let info = currentSeasonInfo()
    let targetSeasonId = requestedSeasonId ?? info.id
    let seasonWindow = PostgresMatchStore.SeasonTimeWindow(
      id: targetSeasonId, startsAt: info.startsAt, endsAt: info.endsAt, txnNow: info.nowDate)

    let snapshot: (id: Int64, computedAt: Date, result: SeasonElectionResult)
    if let existing = electionSnapshots[targetSeasonId],
      info.nowDate.timeIntervalSince(existing.computedAt) <= 15
    {
      snapshot = existing
    } else {
      var members: [PartyMemberSnapshot] = []
      for (uid, byParty) in partyTotals[targetSeasonId] ?? [:] {
        for (pid, tot) in byParty where tot.isActive {
          members.append(
            PartyMemberSnapshot(
              memberKey: uid.uuidString.lowercased(),
              partyId: pid,
              seasonalElo: tot.personalEloSnapshot,
              publicNetVotes: tot.publicNetVotes,
              friendNetVotes: tot.friendNetVotes,
              publicGEMatches: tot.publicGEMatches,
              publicGEWins: tot.publicGEWins,
              crossPartyWinsTotal: tot.crossPartyWinsTotal,
              firstGE25MatchEpochSec: tot.firstGE25MatchAt.map { Int64($0.timeIntervalSince1970) }
            ))
        }
      }
      let rollups = Array((anonRollups[targetSeasonId] ?? [:]).values)
      let priorRanks: [String: Int]? = electionSnapshots[targetSeasonId].map { existing in
        Dictionary(
          uniqueKeysWithValues: existing.result.standings.map { ($0.partyId, $0.multiplierRank) })
      }
      let result = PartyElectionCalculator.evaluateSeason(
        members: members, anonRollups: rollups, previousMultiplierRanks: priorRanks)
      let id = nextSnapshotId
      nextSnapshotId += 1
      let fresh = (id: id, computedAt: info.nowDate, result: result)
      electionSnapshots[targetSeasonId] = fresh
      snapshot = fresh
    }

    let minConsented = PartyElectionConfig.v1.minConsentedCandidatesForPublicBreakdown
    let wireStandings = snapshot.result.standings.map { s in
      let meetsPrivacy = s.activeMembers >= minConsented
      return WirePartyElectionStanding(
        partyId: s.partyId,
        displayRank: s.displayRank,
        multiplierRank: s.multiplierRank,
        activeMembers: meetsPrivacy ? s.activeMembers : 0,
        effectiveVotes: meetsPrivacy ? Int(min(Int64(Int.max), s.rawPartyVotes)) : 0,
        tier1Bps: s.tier1Bps,
        tier2Bps: s.tier2Bps,
        tier3Bps: s.tier3Bps,
        totalBps: s.totalBps,
        meetsPrivacyThreshold: meetsPrivacy,
        cabinetLeaders: []
      )
    }

    let aff = partyAffiliations[targetSeasonId]?[viewerUserId]
    let yourPartyId = aff?.currentPartyId ?? users[viewerUserId]?.partyId
    let yourTotals = yourPartyId.flatMap { partyTotals[targetSeasonId]?[viewerUserId]?[$0] }
    let switchStatus = PostgresMatchStore.buildPartySwitchStatus(
      currentPartyId: yourPartyId,
      frontrunnerPartyId: snapshot.result.winningPartyId,
      seasonHumanMatches: users[viewerUserId]?.seasonHumanMatches ?? 0,
      graceSwitchUsed: aff?.graceSwitchUsed ?? false,
      midSeasonSwitchCount: aff?.midSeasonSwitchCount ?? 0,
      season: seasonWindow
    )

    let card = reportCards[viewerUserId]?.reportCard()
    let upsets = yourTotals?.seasonUpsets ?? 0

    return ElectionStandingsResponse(
      seasonId: targetSeasonId,
      seasonEndsAt: info.endsAt,
      k2SlateSize: snapshot.result.k2SlateSize,
      k3SlateSize: snapshot.result.k3SlateSize,
      totalActiveVoters: snapshot.result.activeMemberCount,
      computedAt: snapshot.computedAt,
      standings: wireStandings,
      winningPartyId: snapshot.result.winningPartyId,
      yourPartyId: yourPartyId,
      yourPublicNetVotes: yourTotals?.publicNetVotes ?? 0,
      yourFriendNetVotes: yourTotals?.friendNetVotes ?? 0,
      yourEffectiveVotes: yourTotals?.effectiveVotes ?? 0,
      yourPublicGEMatches: yourTotals?.publicGEMatches ?? 0,
      yourCabinetScore: yourTotals?.cabinetScore,
      yourCaucusRank: nil,
      yourBestArena: card?.strongestCategory,
      yourWorstArena: card?.weakestCategory,
      yourSeasonUpsets: upsets > 0 ? upsets : nil,
      yourLoyaltyRateBps: card?.loyaltyRateBps,
      partySwitchStatus: switchStatus
    )
  }

  public func switchParty(
    userId: UUID, partyId: String, bases: CategoryBaseProfile
  ) async throws -> SwitchPartyResponse {
    guard PoliticalPartyCatalog.strictResolve(partyId: partyId, for: bases) != nil else {
      throw MatchStoreError.invalidParty
    }
    guard var user = users[userId] else { throw MatchStoreError.accountNotFound }
    guard user.consentVersion == GameWire.currentConsentVersion else {
      throw MatchStoreError.consentRequired(userId: userId)
    }
    let basesChanged = user.bases != bases
    if basesChanged, let updatedAt = user.basesUpdatedAt {
      let deadline = updatedAt.addingTimeInterval(
        Double(PostgresMatchStore.basesRetakeCooldownHours) * 3_600)
      if deadline > now() {
        throw MatchStoreError.basesCooldown(retryAfter: deadline)
      }
    }
    let info = currentSeasonInfo()
    let seasonWindow = PostgresMatchStore.SeasonTimeWindow(
      id: info.id, startsAt: info.startsAt, endsAt: info.endsAt, txnNow: info.nowDate)
    let frontrunner = electionSnapshots[info.id]?.result.winningPartyId
    let existingAff = partyAffiliations[info.id]?[userId]

    let switchKind: String
    var nextAff: InMemoryAffiliation
    if let existingAff {
      let decision = PartyElectionCalculator.evaluatePartySwitch(
        currentPartyId: existingAff.currentPartyId,
        targetPartyId: partyId,
        currentFrontrunnerPartyId: frontrunner,
        seasonalHumanMatches: user.seasonHumanMatches,
        graceSwitchUsed: existingAff.graceSwitchUsed,
        midSeasonSwitchCount: existingAff.midSeasonSwitchCount,
        seasonDayZeroIndexed: PostgresMatchStore.seasonDayZeroIndexed(season: seasonWindow),
        daysUntilRollover: PostgresMatchStore.daysUntilRollover(season: seasonWindow)
      )
      switch decision {
      case .allowedGrace:
        switchKind = "grace"
        nextAff = InMemoryAffiliation(
          currentPartyId: partyId, graceSwitchUsed: true,
          midSeasonSwitchCount: existingAff.midSeasonSwitchCount)
      case .allowedMidSeason:
        switchKind = "mid_season"
        nextAff = InMemoryAffiliation(
          currentPartyId: partyId, graceSwitchUsed: existingAff.graceSwitchUsed,
          midSeasonSwitchCount: existingAff.midSeasonSwitchCount + 1)
      case .deniedSameParty, .deniedFrontrunnerEmbargo, .deniedFilingFreeze,
        .deniedAlreadyUsedMidSeasonSwitch:
        throw MatchStoreError.partySwitchDenied(decision)
      }
      if var oldTot = partyTotals[info.id]?[userId]?[existingAff.currentPartyId], oldTot.isActive {
        let prev = anonRollups[info.id]?[existingAff.currentPartyId]
        let eff = Int64(oldTot.effectiveVotes)
        let units = Int64(
          PartyElectionCalculator.voterUnits(crossPartyWins: oldTot.crossPartyWinsTotal))
        let wins = Int64(oldTot.crossPartyWinsTotal)
        anonRollups[info.id, default: [:]][existingAff.currentPartyId] = PartyAnonRollup(
          partyId: existingAff.currentPartyId,
          anonVotesTotal: (prev?.anonVotesTotal ?? 0) + eff,
          anonVoterUnits: (prev?.anonVoterUnits ?? 0) + units,
          anonCrossPartyWins: (prev?.anonCrossPartyWins ?? 0) + wins
        )
        oldTot.isActive = false
        partyTotals[info.id, default: [:]][userId, default: [:]][existingAff.currentPartyId] =
          oldTot
      }
    } else {
      switchKind = "initial"
      nextAff = InMemoryAffiliation(currentPartyId: partyId)
    }

    partyAffiliations[info.id, default: [:]][userId] = nextAff
    partySwitchHadPrior[info.id, default: []].insert(userId)
    partyTotals[info.id, default: [:]][userId, default: [:]][partyId] = InMemoryPartyTotals(
      isActive: true, personalEloSnapshot: user.currentSeasonElo)
    user.partyId = partyId
    if user.bases == nil || basesChanged {
      user.bases = bases
      user.basesUpdatedAt = basesChanged ? now() : (user.basesUpdatedAt ?? now())
    }
    users[userId] = user

    let status = PostgresMatchStore.buildPartySwitchStatus(
      currentPartyId: partyId,
      frontrunnerPartyId: frontrunner,
      seasonHumanMatches: user.seasonHumanMatches,
      graceSwitchUsed: nextAff.graceSwitchUsed,
      midSeasonSwitchCount: nextAff.midSeasonSwitchCount,
      season: seasonWindow
    )
    return SwitchPartyResponse(
      partyId: partyId, switchKind: switchKind, partySwitchStatus: status)
  }

  public func createFriendChallenge(
    challengerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?
  ) async throws -> CreateFriendChallengeResponse {
    guard PoliticalPartyCatalog.party(id: partyId) != nil else {
      throw MatchStoreError.invalidParty
    }
    guard var user = users[challengerId] else { throw MatchStoreError.accountNotFound }
    if try await isUserSuspended(userId: challengerId) {
      throw MatchStoreError.accountSuspended
    }
    guard let name = user.username, !name.isEmpty else {
      throw MatchStoreError.usernameRequired(userId: challengerId)
    }
    guard user.consentVersion == GameWire.currentConsentVersion else {
      throw MatchStoreError.consentRequired(userId: challengerId)
    }
    let authoritativeBases: CategoryBaseProfile
    if let existing = user.bases, TopicCategory.allCases.allSatisfy({ existing.bases[$0] != nil }) {
      authoritativeBases = existing
    } else {
      authoritativeBases = bases
      user.bases = bases
      user.basesUpdatedAt = user.basesUpdatedAt ?? now()
      users[challengerId] = user
    }

    for (code, var row) in friendChallenges
    where row.challengerId == challengerId && row.status == "open" {
      row.status = "cancelled"
      friendChallenges[code] = row
    }

    var rng = SystemRandomNumberGenerator()
    let code = FriendInviteCode.generate(using: &rng).value
    let expiresAt = now().addingTimeInterval(Double(FriendMatchConfig.v1.inviteExpirationSeconds))
    friendChallenges[code] = InMemoryFriendChallenge(
      challengeId: UUID(),
      code: code,
      challengerId: challengerId,
      challengerBases: authoritativeBases,
      challengerPartyId: partyId,
      challengerLook: look,
      challengerStageLook: stageLook,
      redeemerId: nil,
      matchId: nil,
      efficiencyBps: nil,
      status: "open",
      expiresAt: expiresAt
    )

    let eval = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0)
    return CreateFriendChallengeResponse(
      code: code,
      shareUrl: "\(shareBaseURL)/c/\(code)",
      expiresAt: expiresAt,
      starterEfficiencyBps: eval.efficiencyBps,
      starterEfficiencyTier: PostgresMatchStore.wireEfficiencyTier(eval.tier),
      weeklyFriendMatchesUsed: 0,
      weeklyFullCap: FriendMatchConfig.v1.weeklyFullMatchesGlobal,
      weeklyHardCap: FriendMatchConfig.v1.weeklyHardCapGlobal
    )
  }

  public func loadFriendChallengeStatus(
    code rawCode: String, viewerUserId: UUID
  ) async throws -> (response: FriendChallengeStatusResponse, etag: String) {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value,
      var row = friendChallenges[normalized]
    else {
      throw MatchStoreError.challengeNotFound
    }
    if viewerUserId != row.challengerId {
      let blocked =
        playerBlocks[row.challengerId]?[viewerUserId] != nil
        || playerBlocks[viewerUserId]?[row.challengerId] != nil
      if blocked { throw MatchStoreError.challengeNotFound }
      if row.status != "open" && row.redeemerId != viewerUserId {
        throw MatchStoreError.challengeNotFound
      }
    }
    if row.status == "open" && row.expiresAt <= now() {
      row.status = "expired"
      friendChallenges[normalized] = row
    }
    let tier: WireFriendEfficiencyTier? = row.efficiencyBps.map { bps in
      bps <= 0 ? .salonExhibition : (bps >= 10_000 ? .full : .reduced)
    }
    let response = FriendChallengeStatusResponse(
      code: normalized,
      status: WireFriendChallengeStatus(rawValue: row.status),
      expiresAt: row.expiresAt,
      matchId: row.matchId,
      efficiencyBps: row.efficiencyBps,
      efficiencyTier: tier,
      challengerUsername: users[row.challengerId]?.username,
      challengerPartyId: row.challengerPartyId
    )
    let etag = PostgresMatchStore.challengeETag(
      code: normalized, status: row.status, matchId: row.matchId, expiresAt: row.expiresAt)
    return (response, etag)
  }

  public func acceptFriendChallenge(
    code rawCode: String,
    redeemerId: UUID,
    bases: CategoryBaseProfile,
    partyId: String,
    look: CandidateLook,
    stageLook: StageLook?,
    ownerInstance: UUID,
    rules: RuleSet,
    schedule: TopicSchedule,
    stageHostSeat: PlayerSeat?,
    introMs: Int,
    revealMs: Int,
    graceMs: Int
  ) async throws -> AcceptFriendChallengeResponse {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value,
      var row = friendChallenges[normalized]
    else {
      throw MatchStoreError.challengeNotFound
    }
    guard let redeemerParty = PoliticalPartyCatalog.party(id: partyId) else {
      throw MatchStoreError.invalidParty
    }
    if row.challengerId == redeemerId {
      throw MatchStoreError.cannotChallengeSelf
    }
    let blocked =
      playerBlocks[row.challengerId]?[redeemerId] != nil
      || playerBlocks[redeemerId]?[row.challengerId] != nil
    if blocked {
      throw MatchStoreError.challengeNotFound
    }
    if row.status == "open" && row.expiresAt <= now() {
      row.status = "expired"
      friendChallenges[normalized] = row
      throw MatchStoreError.challengeExpired
    }
    if row.status == "expired" {
      throw MatchStoreError.challengeExpired
    }
    guard row.status == "open" else {
      throw MatchStoreError.challengeNotFound
    }
    guard let challengerParty = PoliticalPartyCatalog.party(id: row.challengerPartyId) else {
      throw MatchStoreError.invalidParty
    }

    if try await isUserSuspended(userId: redeemerId) {
      throw MatchStoreError.accountSuspended
    }
    if try await isUserSuspended(userId: row.challengerId) {
      row.status = "cancelled"
      friendChallenges[normalized] = row
      throw MatchStoreError.challengeNotFound
    }
    let authoritativeRedeemerBases: CategoryBaseProfile
    if var redeemer = users[redeemerId] {
      if let existing = redeemer.bases,
        TopicCategory.allCases.allSatisfy({ existing.bases[$0] != nil })
      {
        authoritativeRedeemerBases = existing
      } else {
        authoritativeRedeemerBases = bases
        redeemer.bases = bases
        redeemer.basesUpdatedAt = redeemer.basesUpdatedAt ?? now()
        users[redeemerId] = redeemer
      }
    } else {
      authoritativeRedeemerBases = bases
    }

    let matchId = UUID()
    let eval = FriendMatchPolicy.evaluate(
      priorGlobalMatchesPlayerA: 0, priorGlobalMatchesPlayerB: 0, priorPairMatchesThisWeek: 0)
    let electionContext: PersistedElectionContext =
      eval.efficiencyBps <= 0
      ? .friendSalonExhibition
      : (challengerParty.id == redeemerParty.id ? .partyPrimary : .generalElection)
    let created = try await createMatch(
      NewMatchInput(
        matchId: matchId,
        ownerInstance: ownerInstance,
        rules: rules,
        schedule: schedule,
        playerOne: NewMatchPlayer(
          userId: row.challengerId,
          bases: row.challengerBases,
          look: row.challengerLook,
          eloBefore: users[row.challengerId]?.currentSeasonElo,
          username: users[row.challengerId]?.username,
          stageLook: row.challengerStageLook ?? .standardBroadsheet,
          partyId: challengerParty.id,
          partyBases: challengerParty.platformProfile(for: row.challengerBases)
        ),
        playerTwo: NewMatchPlayer(
          userId: redeemerId,
          bases: authoritativeRedeemerBases,
          look: look,
          eloBefore: users[redeemerId]?.currentSeasonElo,
          username: users[redeemerId]?.username,
          stageLook: stageLook ?? .standardBroadsheet,
          partyId: redeemerParty.id,
          partyBases: redeemerParty.platformProfile(for: authoritativeRedeemerBases)
        ),
        stageHostSeat: stageHostSeat,
        matchOrigin: .friendMatch,
        electionContext: electionContext,
        friendEfficiencyBps: eval.efficiencyBps,
        introMs: introMs,
        revealMs: revealMs,
        graceMs: graceMs
      ))

    row.status = "accepted"
    row.redeemerId = redeemerId
    row.matchId = matchId
    row.efficiencyBps = eval.efficiencyBps
    friendChallenges[normalized] = row

    return AcceptFriendChallengeResponse(
      matchId: matchId,
      efficiencyBps: eval.efficiencyBps,
      efficiencyTier: PostgresMatchStore.wireEfficiencyTier(eval.tier),
      electionBanner: created.p2ElectionBanner
    )
  }

  public func cancelFriendChallenge(code rawCode: String, challengerId: UUID) async throws {
    guard let normalized = FriendInviteCode(normalizing: rawCode)?.value,
      var row = friendChallenges[normalized],
      row.challengerId == challengerId,
      row.status == "open"
    else {
      throw MatchStoreError.challengeNotFound
    }
    row.status = "cancelled"
    friendChallenges[normalized] = row
  }

  public func markSeatJoined(matchId: UUID, roomEpoch: Int, seat: PlayerSeat) async throws {
    _ = (matchId, roomEpoch, seat)
  }

  @discardableResult
  public func purgeExpiredFriendChallenges() async throws -> Int {
    let current = now()
    var count = 0
    for (code, var row) in friendChallenges where row.status == "open" && row.expiresAt <= current {
      row.status = "expired"
      friendChallenges[code] = row
      count += 1
    }
    return count
  }
}
