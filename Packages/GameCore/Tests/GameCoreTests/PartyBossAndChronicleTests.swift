import Foundation
import GameCore
import Testing

@Suite("PartyBossCatalog & PartyChronicleEngine — 8 Ballyhoo Bosses, 10 Banners & Society Lore")
struct PartyBossAndChronicleTests {
  @Test("All 8 political parties map 1:1 to valid Rive-ready Party Bosses with zero em dashes")
  func allEightBossesValidAndZeroEmDashes() {
    #expect(PartyBossCatalog.all.count == PoliticalPartyCatalog.all.count)
    #expect(Set(PartyBossCatalog.all.map(\.partyId)) == Set(PoliticalPartyCatalog.all.map(\.id)))
    #expect(Set(PartyBossCatalog.all.map(\.name)).count == 8)

    for party in PoliticalPartyCatalog.all {
      let boss = PartyBossCatalog.boss(for: party)
      #expect(boss.partyId == party.id)
      #expect(
        boss.look.isValid,
        "Boss \(boss.name) look has invalid parts/emotes: \(boss.look.validationIssues)")
      #expect(CandidateBodyBuild(rawValue: boss.look.bodyBuild) != nil)
      #expect(StageCatalog.theme(id: boss.preferredStageThemeId) != nil)
      #expect(PoliticalPartyCatalog.party(id: boss.confidantPartyId) != nil)
      #expect(PoliticalPartyCatalog.party(id: boss.rivalPartyId) != nil)
      #expect(boss.confidantPartyId != party.id)
      #expect(boss.rivalPartyId != party.id)

      // Every PartyBossQuipEvent must exist and carry zero em dashes!
      for event in PartyBossQuipEvent.allCases {
        let line = boss.quips[event]
        #expect(line != nil && !line!.isEmpty, "Missing quip \(event) for \(boss.name)")
        #expect(!(line?.contains("\u{2014}") ?? false), "Em dash in \(boss.name).\(event)")
      }

      let dossierStrings = [
        boss.name, boss.shortName, boss.epithet, boss.headquartersName,
        boss.confidantSummary, boss.rivalSummary, boss.combustionTrigger, boss.backstory,
      ]
      for text in dossierStrings {
        #expect(!text.isEmpty)
        #expect(!text.contains("\u{2014}"), "Em dash found in \(boss.name): \(text)")
      }
    }
  }

  @Test(
    "All 12 Rival Grudge and Awkward Friends matchup banners are unique, symmetric, and cover every dossier link"
  )
  func twelveMatchupBannersUniqueSymmetricAndComplete() {
    #expect(PartyBossCatalog.matchupBanners.count == 12)
    #expect(PartyBossCatalog.matchupBanners.count { $0.kind == .rivalGrudge } == 6)
    #expect(PartyBossCatalog.matchupBanners.count { $0.kind == .awkwardFriends } == 6)

    var seenPairs: Set<String> = []
    for banner in PartyBossCatalog.matchupBanners {
      #expect(PoliticalPartyCatalog.party(id: banner.partyAId) != nil)
      #expect(PoliticalPartyCatalog.party(id: banner.partyBId) != nil)
      #expect(banner.partyAId != banner.partyBId)

      let pairKey = [banner.partyAId, banner.partyBId].sorted().joined(separator: "::")
      #expect(
        seenPairs.insert(pairKey).inserted, "Duplicate unordered pair in matchupBanners: \(pairKey)"
      )

      let forward = PartyBossCatalog.matchupBanner(
        partyAId: banner.partyAId, partyBId: banner.partyBId)
      let reverse = PartyBossCatalog.matchupBanner(
        partyAId: banner.partyBId, partyBId: banner.partyAId)
      #expect(forward == banner)
      #expect(reverse == banner)

      for text in [banner.kicker, banner.headline, banner.subhead] {
        #expect(!text.contains("\u{2014}"), "Em dash in banner \(banner.id): \(text)")
      }
    }

    // Every Boss's Backroom Dossier confidant and mortal rival must resolve to a live splash banner!
    for boss in PartyBossCatalog.all {
      let rivalBanner = PartyBossCatalog.matchupBanner(
        partyAId: boss.partyId, partyBId: boss.rivalPartyId)
      #expect(rivalBanner?.kind == .rivalGrudge, "Missing rival grudge banner for \(boss.name)")
      let confidantBanner = PartyBossCatalog.matchupBanner(
        partyAId: boss.partyId, partyBId: boss.confidantPartyId)
      #expect(
        confidantBanner?.kind == .awkwardFriends,
        "Missing awkward friends banner for \(boss.name)")
    }

    // Same-party primaries and nil opponents never return a cross-party grudge banner
    #expect(
      PartyBossCatalog.matchupBanner(
        partyAId: PoliticalPartyCatalog.bleachedBrassID,
        partyBId: PoliticalPartyCatalog.bleachedBrassID) == nil)
    #expect(
      PartyBossCatalog.matchupBanner(
        partyAId: PoliticalPartyCatalog.bleachedBrassID, partyBId: nil) == nil)
  }

  @Test("BossApprovalStamp evaluates every threshold branch independently")
  func approvalStampIndependentBranches() {
    let pid = PoliticalPartyCatalog.taurineThicknecksID
    // Cabinet Material by >= 25 public GE matches alone (no caucus rank, 0 votes)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(partyId: pid, seasonId: "2026-Q4", yourPublicGEMatches: 25)
      ) == .cabinetMaterial)
    // Cabinet Material by caucus <= 3 + votes >= 400 alone (fewer than 25 matches)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourEffectiveVotes: 400, yourPublicGEMatches: 4,
          yourCaucusRank: 3)
      ) == .cabinetMaterial)
    // Caucus <= 3 with < 400 votes does NOT grant Cabinet Material
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourEffectiveVotes: 399, yourPublicGEMatches: 4,
          yourCaucusRank: 1)
      ) == .loyalWardBoss)
    // Chaos Maverick by >= 3 upsets alone (high loyalty)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourSeasonUpsets: 3, yourLoyaltyRateBps: 9_000)
      ) == .chaosMaverick)
    // Chaos Maverick by low loyalty (< 45%) + >= 5 public matches alone (0 upsets)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourPublicGEMatches: 5, yourSeasonUpsets: 0,
          yourLoyaltyRateBps: 4_499)
      ) == .chaosMaverick)
    // Loyal Ward Boss by >= 150 votes alone (0 matches)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(partyId: pid, seasonId: "2026-Q4", yourEffectiveVotes: 150)
      ) == .loyalWardBoss)
    // Loyal Ward Boss by >= 5 matches alone (0 votes, normal loyalty)
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourPublicGEMatches: 5, yourLoyaltyRateBps: 6_000)
      ) == .loyalWardBoss)
    // Under Internal Audit below all thresholds
    #expect(
      PartyChronicleEngine.approvalStamp(
        for: PartyChronicleInput(
          partyId: pid, seasonId: "2026-Q4", yourEffectiveVotes: 149, yourPublicGEMatches: 4,
          yourSeasonUpsets: 2, yourLoyaltyRateBps: 4_000)
      ) == .underInternalAudit)
  }

  @Test(
    "PartyChronicleEngine handles offline/unsynced HQ, Hour-0, Leading, Trailing, and result helpers"
  )
  func deterministicChronicleAcrossStatesAndAllParties() {
    #expect(PartyChronicleEngine.formatElectoralVotes(bps: 3_125) == "312.5")
    #expect(PartyChronicleEngine.formatElectoralVotes(bps: 1_670) == "167")

    for party in PoliticalPartyCatalog.all {
      // Unsynced / signed-out Party HQ must NOT invent #1, 0 EV, or fake OPEN POLLS
      let unsynced = PartyChronicleEngine.generate(
        for: PartyChronicleInput(partyId: party.id, seasonId: "", hasLiveStandings: false))
      #expect(unsynced.mastheadKicker == "THE SOCIETY PAGE · PARTY HQ")
      #expect(unsynced.headline.contains("CAUCUS HEADQUARTERS"))
      #expect(unsynced.datelineStats.contains("LIVE WIRE PENDING"))
      #expect(!unsynced.datelineStats.contains("#1"))
      #expect(!unsynced.datelineStats.contains("0 EV"))
      #expect(unsynced.paragraphs.count == 3)

      // Hour-0 synced season
      let h0 = PartyChronicleEngine.generate(
        for: PartyChronicleInput(partyId: party.id, seasonId: "2026-Q4", displayRank: 1))
      #expect(h0.approvalStamp == .underInternalAudit)
      #expect(h0.paragraphs.count == 3)
      #expect(!h0.headline.contains("\u{2014}"))

      // Leading #1 with Cabinet Gate open — personal arena belongs strictly in paragraph 2 ("Your career ledger")
      let leadInput = PartyChronicleInput(
        partyId: party.id,
        seasonId: "2026-Q4",
        displayRank: 1,
        electoralVotesTenths: 3_125,
        totalActiveVoters: 140,
        presidentUsername: "MayorBallyhoo",
        vicePresidentUsername: "LadyVellum",
        yourEffectiveVotes: 1_240,
        yourPublicGEMatches: 26,
        yourCaucusRank: 1,
        yourBestArena: .monetarySurrealism,
        yourWorstArena: .publicSpectacle,
        yourSeasonUpsets: 5,
        yourLoyaltyRateBps: 7_200
      )
      let lead = PartyChronicleEngine.generate(for: leadInput)
      #expect(lead == PartyChronicleEngine.generate(for: leadInput))
      #expect(lead.isPartyLeading)
      #expect(!lead.isPartyTrailing)
      #expect(lead.approvalStamp == .cabinetMaterial)
      #expect(lead.datelineStats.contains("312.5 EV"))
      #expect(lead.datelineStats.contains("Cabinet Gate OPEN"))
      #expect(lead.paragraphs[0].contains("MayorBallyhoo"))
      #expect(!lead.paragraphs[0].contains(TopicCategory.monetarySurrealism.shortName))
      #expect(lead.paragraphs[1].contains("Your career ledger"))
      #expect(lead.paragraphs[1].contains(TopicCategory.monetarySurrealism.shortName))
      #expect(!lead.paragraphs.joined().contains("\u{2014}"))

      // Trailing #7 chaos maverick
      let trail = PartyChronicleEngine.generate(
        for: PartyChronicleInput(
          partyId: party.id,
          seasonId: "2026-Q4",
          displayRank: 7,
          electoralVotesTenths: 640,
          yourEffectiveVotes: 120,
          yourPublicGEMatches: 8,
          yourBestArena: .publicSpectacle,
          yourWorstArena: .impossibleTransit,
          yourSeasonUpsets: 4,
          yourLoyaltyRateBps: 3_800
        ))
      #expect(trail.isPartyTrailing)
      #expect(trail.approvalStamp == .chaosMaverick)
      #expect(!trail.headline.contains("\u{2014}"))
      #expect(!trail.paragraphs.joined().contains("\u{2014}"))
    }

    // Verify every Tomorrow's Front Page headline branch
    let sweepWin = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      opponentPartyId: PoliticalPartyCatalog.cryptoKeepersID,
      didWin: true, isDraw: false, isSweepOrKO: true, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 1)
    #expect(sweepWin.hasPrefix("LANDSLIDE!"))

    let upsetWin = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.prairiePansiesID,
      opponentPartyId: PoliticalPartyCatalog.bleachedBrassID,
      didWin: true, isDraw: false, isSweepOrKO: false, isUpset: true, hadFlipFlop: false,
      stakesMultiplier: 2)
    #expect(upsetWin.hasPrefix("KILOFAINT UPSET!"))

    let realpolitikWin = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      opponentPartyId: PoliticalPartyCatalog.honestHairplugsID,
      didWin: true, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 3)
    #expect(realpolitikWin.hasPrefix("REALPOLITIK TRIUMPH!"))

    let doubleDownWin = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      opponentPartyId: PoliticalPartyCatalog.honestHairplugsID,
      didWin: true, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 2)
    #expect(doubleDownWin.hasPrefix("DOUBLE DOWN PAYS OFF!"))

    let standardWin = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      opponentPartyId: PoliticalPartyCatalog.honestHairplugsID,
      didWin: true, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 1)
    #expect(standardWin.hasPrefix("EXTRA!"))

    let sweepLoss = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.hornedUpID,
      opponentPartyId: PoliticalPartyCatalog.eyesWideShutID,
      didWin: false, isDraw: false, isSweepOrKO: true, isUpset: false, hadFlipFlop: true,
      stakesMultiplier: 1)
    #expect(sweepLoss.hasPrefix("STOP PRESS!"))

    let flipFlopLoss = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.hornedUpID,
      opponentPartyId: PoliticalPartyCatalog.eyesWideShutID,
      didWin: false, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: true,
      stakesMultiplier: 1)
    #expect(flipFlopLoss.hasPrefix("FLIP-FLOP SCANDAL!"))

    let standardLoss = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.hornedUpID,
      opponentPartyId: PoliticalPartyCatalog.eyesWideShutID,
      didWin: false, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 1)
    #expect(standardLoss.hasPrefix("UPHILL BATTLE:"))

    let drawLine = PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: PoliticalPartyCatalog.honestHairplugsID,
      opponentPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      didWin: false, isDraw: true, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
      stakesMultiplier: 3)
    #expect(drawLine.hasPrefix("DEADLOCK AT THE GRAND SPITTOON!"))

    for h in [
      sweepWin, upsetWin, realpolitikWin, doubleDownWin, standardWin,
      sweepLoss, flipFlopLoss, standardLoss, drawLine,
    ] {
      #expect(!h.contains("\u{2014}"))
    }

    // Verify resultQuipEvent priority ordering
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: true, isDraw: false, isSweepOrKO: true, isUpset: true, hadFlipFlop: false,
        canOfferDoubleDown: true) == .sweep)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: true, isDraw: false, isSweepOrKO: false, isUpset: true, hadFlipFlop: false,
        canOfferDoubleDown: true) == .upset)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: true, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
        canOfferDoubleDown: true) == .doubleDown)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: true, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
        canOfferDoubleDown: false) == .win)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: false, isDraw: true, isSweepOrKO: false, isUpset: false, hadFlipFlop: true,
        canOfferDoubleDown: false) == .gossip)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: false, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: true,
        canOfferDoubleDown: false) == .flipFlop)
    #expect(
      PartyChronicleEngine.resultQuipEvent(
        didWin: false, isDraw: false, isSweepOrKO: false, isUpset: false, hadFlipFlop: false,
        canOfferDoubleDown: false) == .loss)
  }
}
