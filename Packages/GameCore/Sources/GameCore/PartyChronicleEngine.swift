import Foundation

/// 1920s rubber-stamp rating from your Party Boss based on your seasonal caucus standing,
/// Cabinet Gate progress, upsets, and discipline.
public enum BossApprovalStamp: String, CaseIterable, Codable, Hashable, Sendable {
  case cabinetMaterial
  case loyalWardBoss
  case chaosMaverick
  case underInternalAudit

  public var stampText: String {
    switch self {
    case .cabinetMaterial: "CABINET MATERIAL"
    case .loyalWardBoss: "LOYAL WARD BOSS"
    case .chaosMaverick: "CHAOS MAVERICK"
    case .underInternalAudit: "UNDER INTERNAL AUDIT"
    }
  }

  public var subtitle: String {
    switch self {
    case .cabinetMaterial: "Vetted for the Grand Spittoon dais."
    case .loyalWardBoss: "Reliable votes, crisp rhetoric, warm presses."
    case .chaosMaverick: "Loud upsets, wild swings, zero predictability."
    case .underInternalAudit: "The Boss wants more public ballots on the ledger."
    }
  }
}

/// Pure input snapshot fed to `PartyChronicleEngine` to generate a deterministic Society Page
/// chronicle for Party Headquarters.
public struct PartyChronicleInput: Equatable, Hashable, Sendable {
  public let partyId: String
  public let seasonId: String
  public let hasLiveStandings: Bool
  public let displayRank: Int
  public let electoralVotesTenths: Int
  public let totalActiveVoters: Int
  public let presidentUsername: String?
  public let vicePresidentUsername: String?
  public let yourEffectiveVotes: Int
  public let yourPublicGEMatches: Int
  public let yourCaucusRank: Int?
  public let yourBestArena: TopicCategory?
  public let yourWorstArena: TopicCategory?
  public let yourSeasonUpsets: Int
  public let yourLoyaltyRateBps: Int?

  public init(
    partyId: String,
    seasonId: String,
    hasLiveStandings: Bool = true,
    displayRank: Int = 1,
    electoralVotesTenths: Int = 0,
    totalActiveVoters: Int = 0,
    presidentUsername: String? = nil,
    vicePresidentUsername: String? = nil,
    yourEffectiveVotes: Int = 0,
    yourPublicGEMatches: Int = 0,
    yourCaucusRank: Int? = nil,
    yourBestArena: TopicCategory? = nil,
    yourWorstArena: TopicCategory? = nil,
    yourSeasonUpsets: Int = 0,
    yourLoyaltyRateBps: Int? = nil
  ) {
    self.partyId = partyId
    self.seasonId = seasonId
    self.hasLiveStandings = hasLiveStandings
    self.displayRank = max(1, min(8, displayRank))
    self.electoralVotesTenths = max(0, electoralVotesTenths)
    self.totalActiveVoters = max(0, totalActiveVoters)
    self.presidentUsername = presidentUsername
    self.vicePresidentUsername = vicePresidentUsername
    self.yourEffectiveVotes = max(0, yourEffectiveVotes)
    self.yourPublicGEMatches = max(0, yourPublicGEMatches)
    self.yourCaucusRank = yourCaucusRank
    self.yourBestArena = yourBestArena
    self.yourWorstArena = yourWorstArena
    self.yourSeasonUpsets = max(0, yourSeasonUpsets)
    self.yourLoyaltyRateBps = yourLoyaltyRateBps
  }
}

/// Deterministically rendered 1920s Society Page chronicle for Party HQ.
public struct PartyChronicleReport: Equatable, Hashable, Sendable {
  public let mastheadKicker: String
  public let headline: String
  public let datelineStats: String
  public let paragraphs: [String]
  public let approvalStamp: BossApprovalStamp
  public let isPartyLeading: Bool
  public let isPartyTrailing: Bool

  public init(
    mastheadKicker: String,
    headline: String,
    datelineStats: String,
    paragraphs: [String],
    approvalStamp: BossApprovalStamp,
    isPartyLeading: Bool,
    isPartyTrailing: Bool
  ) {
    self.mastheadKicker = mastheadKicker
    self.headline = headline
    self.datelineStats = datelineStats
    self.paragraphs = paragraphs
    self.approvalStamp = approvalStamp
    self.isPartyLeading = isPartyLeading
    self.isPartyTrailing = isPartyTrailing
  }
}

/// Pure deterministic Society Page chronicle & Tomorrow's Front Page generator for Ballyhoo lore.
public enum PartyChronicleEngine {
  /// Evaluates the player's humorous Boss Approval Stamp from real seasonal performance metrics.
  public static func approvalStamp(for input: PartyChronicleInput) -> BossApprovalStamp {
    let cabinetGate = PartyElectionConfig.v1.cabinetMinPublicGEMatches
    if input.yourPublicGEMatches >= cabinetGate
      || (input.yourCaucusRank.map { $0 <= 3 } == true && input.yourEffectiveVotes >= 400)
    {
      return .cabinetMaterial
    }
    if input.yourSeasonUpsets >= 3
      || (input.yourLoyaltyRateBps.map { $0 < 4_500 } == true && input.yourPublicGEMatches >= 5)
    {
      return .chaosMaverick
    }
    if input.yourEffectiveVotes >= 150 || input.yourPublicGEMatches >= 5 {
      return .loyalWardBoss
    }
    return .underInternalAudit
  }

  /// Formats electoral votes stored as integer basis points (10 bps = 1.0 EV, 1 bps = 0.1 EV).
  public static func formatElectoralVotes(bps: Int) -> String {
    let clamped = max(0, bps)
    let whole = clamped / 10
    let tenths = clamped % 10
    return tenths == 0 ? "\(whole)" : "\(whole).\(tenths)"
  }

  /// Generates the deterministic 1920s Society Page seasonal chronicle for Party Headquarters.
  public static func generate(for input: PartyChronicleInput) -> PartyChronicleReport {
    let party =
      PoliticalPartyCatalog.party(id: input.partyId) ?? PoliticalPartyCatalog.bleachedBrass
    let boss = PartyBossCatalog.boss(for: party)
    let rivalBoss = PartyBossCatalog.boss(forPartyId: boss.rivalPartyId)
    let confidantBoss = PartyBossCatalog.boss(forPartyId: boss.confidantPartyId)
    let cabinetGate = PartyElectionConfig.v1.cabinetMinPublicGEMatches
    let cabinetOpen = input.yourPublicGEMatches >= cabinetGate
    let evText = formatElectoralVotes(bps: input.electoralVotesTenths)
    let stamp = approvalStamp(for: input)

    let seasonLabel = input.seasonId.trimmingCharacters(in: .whitespacesAndNewlines)
    let mastheadKicker =
      seasonLabel.isEmpty
      ? "THE SOCIETY PAGE · PARTY HQ"
      : "THE SOCIETY PAGE · \(seasonLabel.uppercased())"

    if !input.hasLiveStandings {
      let p1 =
        "\(boss.shortName) holds court at \(boss.headquartersName) for \(PartyBossCatalog.season1ArcTitle). \(boss.backstory)"
      let p2 =
        "Live seasonal standings sync once connected. Enter public General Election debates to post Party Votes and climb toward the \(cabinetGate)-match Cabinet Gate."
      let p3 = bossSocietyFootnote(for: boss.partyId, rival: rivalBoss)
      return PartyChronicleReport(
        mastheadKicker: mastheadKicker,
        headline: "\(party.name.uppercased()) CAUCUS HEADQUARTERS",
        datelineStats: "\(boss.headquartersName.uppercased()) · LIVE WIRE PENDING",
        paragraphs: [p1, p2, p3],
        approvalStamp: .underInternalAudit,
        isPartyLeading: false,
        isPartyTrailing: false
      )
    }

    let isLeading = input.displayRank <= 2 && input.electoralVotesTenths > 0
    let isTrailing = input.displayRank >= 6
    let isHourZero = input.electoralVotesTenths == 0 && input.yourPublicGEMatches == 0

    let partyUpper = party.name.uppercased()
    let headline: String
    if isHourZero {
      headline = "\(partyUpper) OPEN POLLS AT \(boss.headquartersName.uppercased())"
    } else if input.displayRank == 1 {
      headline = "\(partyUpper) SEIZE FIRST PLACE; \(bossShortScandalHeadline(for: boss.partyId))"
    } else if input.displayRank <= 3 {
      headline =
        "\(partyUpper) SURGE TO \(ordinalUpper(input.displayRank)); \(rivalBoss.shortName.uppercased()) SWEATS"
    } else if input.displayRank <= 5 {
      headline =
        "\(partyUpper) HOLD \(ordinalUpper(input.displayRank)) IN MOLASSES TALLY"
    } else {
      headline =
        "\(partyUpper) SLIP TO \(ordinalUpper(input.displayRank)); \(bossTrailingHeadline(for: boss.partyId))"
    }

    var statParts = [
      "Standing #\(input.displayRank)",
      "\(evText) EV",
      "Cabinet Gate \(cabinetOpen ? "OPEN" : "\(min(cabinetGate, input.yourPublicGEMatches))/\(cabinetGate)")",
    ]
    if let best = input.yourBestArena {
      statParts.append("Your Best \(best.shortName)")
    }
    if input.yourSeasonUpsets > 0 {
      statParts.append(
        "\(input.yourSeasonUpsets) \(input.yourSeasonUpsets == 1 ? "Upset" : "Upsets")")
    }
    let datelineStats = statParts.joined(separator: " · ")

    // Paragraph 1: Strictly party-level live seasonal momentum + Cabinet ticket
    let p1: String
    if isHourZero {
      p1 =
        "\(boss.shortName) has unlocked \(boss.headquartersName) for \(PartyBossCatalog.season1ArcTitle). Ballots are crisp, the ink is wet, and \(rivalBoss.shortName) is already accusing your precinct of unauthorized enthusiasm."
    } else if isLeading {
      let ticketNote: String
      if let pres = input.presidentUsername {
        let vpText = input.vicePresidentUsername.map { " and VP contender \($0)" } ?? ""
        ticketNote = " Ticket frontrunner \(pres)\(vpText) leads the internal caucus roll."
      } else {
        ticketNote = ""
      }
      p1 =
        "\(boss.shortName)'s \(party.shortName) hold #\(input.displayRank) with \(evText) EV, sending \(rivalBoss.shortName) scrambling for an alibi.\(ticketNote)"
    } else if isTrailing {
      p1 =
        "\(boss.shortName)'s \(party.shortName) sit at #\(input.displayRank) with \(evText) EV. Underdog multipliers are live, turning every cross-party win into front-page mischief against \(rivalBoss.shortName)."
    } else {
      p1 =
        "\(boss.shortName)'s caucus holds #\(input.displayRank) with \(evText) EV across Port Flimflam. One clean upset streak puts the Grand Spittoon dais within arm's reach."
    }

    // Paragraph 2: Strictly YOUR personal dossier (votes, caucus rank, personal career arenas & season upsets)
    let personalArenaPhrase: String
    if let best = input.yourBestArena, let worst = input.yourWorstArena, best != worst {
      personalArenaPhrase =
        " Your career ledger shines on \(best.shortName) while \(worst.shortName) keeps the whips nervous."
    } else if let best = input.yourBestArena {
      personalArenaPhrase = " Your career ledger shines brightest on \(best.shortName)."
    } else {
      personalArenaPhrase = ""
    }
    let upsetPhrase =
      input.yourSeasonUpsets > 0
      ? " Your \(input.yourSeasonUpsets) cross-party \(input.yourSeasonUpsets == 1 ? "upset" : "upsets") registered \(kilofaintReading(upsets: input.yourSeasonUpsets)) kilofaints this quarter."
      : ""

    let p2: String
    if input.yourEffectiveVotes > 0 {
      let caucusBit = input.yourCaucusRank.map { " (Caucus #\($0))" } ?? ""
      p2 =
        "Your tally stands at \(formatNumber(input.yourEffectiveVotes)) Party Votes\(caucusBit), earning \(boss.shortName)'s stamp: \(stamp.stampText).\(personalArenaPhrase)\(upsetPhrase) \(confidantBoss.shortName) sends discreet regards."
    } else {
      p2 =
        "Complete public General Election debates to post Party Votes and climb toward the \(cabinetGate)-match Cabinet Gate.\(personalArenaPhrase) \(confidantBoss.shortName) is already pretending not to watch your turnout."
    }

    // Paragraph 3: Petty Ballyhoo society footnote (combustion trigger flavor)
    let p3 = bossSocietyFootnote(for: boss.partyId, rival: rivalBoss)

    return PartyChronicleReport(
      mastheadKicker: mastheadKicker,
      headline: headline,
      datelineStats: datelineStats,
      paragraphs: [p1, p2, p3],
      approvalStamp: stamp,
      isPartyLeading: isLeading,
      isPartyTrailing: isTrailing
    )
  }

  /// Generates a punchy 1-line "TOMORROW'S FRONT PAGE" satire headline for `MatchResultView`.
  public static func tomorrowsFrontPageHeadline(
    yourPartyId: String,
    opponentPartyId: String?,
    didWin: Bool,
    isDraw: Bool,
    isSweepOrKO: Bool,
    isUpset: Bool,
    hadFlipFlop: Bool,
    stakesMultiplier: Int
  ) -> String {
    let yourParty =
      PoliticalPartyCatalog.party(id: yourPartyId) ?? PoliticalPartyCatalog.bleachedBrass
    let yourBoss = PartyBossCatalog.boss(for: yourParty)
    let oppParty = opponentPartyId.flatMap { PoliticalPartyCatalog.party(id: $0) }
    let oppName = oppParty?.shortName.uppercased() ?? "RIVAL CAUCUS"

    if isDraw {
      return "DEADLOCK AT THE GRAND SPITTOON! \(yourBoss.shortName.uppercased()) DEMANDS RECOUNT"
    }
    if didWin {
      if isSweepOrKO {
        return "LANDSLIDE! \(yourParty.shortName.uppercased()) ROUT \(oppName) OFF THE FLOOR"
      }
      if isUpset {
        return "KILOFAINT UPSET! \(yourParty.shortName.uppercased()) TOPPLE \(oppName)"
      }
      if stakesMultiplier >= 3 {
        return "REALPOLITIK TRIUMPH! \(yourBoss.shortName.uppercased()) CLAIMS TRIPLE SPOILS"
      }
      if stakesMultiplier == 2 {
        return "DOUBLE DOWN PAYS OFF! \(yourParty.shortName.uppercased()) SWEEP THE PARLOUR"
      }
      return "EXTRA! \(yourParty.shortName.uppercased()) OUTTALK \(oppName) IN PORT FLIMFLAM"
    } else {
      if isSweepOrKO {
        return "STOP PRESS! \(oppName) HANDS \(yourParty.shortName.uppercased()) A LANDSLIDE LOSS"
      }
      if hadFlipFlop {
        return "FLIP-FLOP SCANDAL! \(yourBoss.shortName.uppercased()) BLAMES SHUTTERED WEDGE"
      }
      return "UPHILL BATTLE: \(yourBoss.shortName.uppercased()) VOWS SWIFT REMATCH"
    }
  }

  /// Picks the right `PartyBossQuipEvent` for a finished match's Boss Dispatch telegram.
  public static func resultQuipEvent(
    didWin: Bool,
    isDraw: Bool,
    isSweepOrKO: Bool,
    isUpset: Bool,
    hadFlipFlop: Bool,
    canOfferDoubleDown: Bool
  ) -> PartyBossQuipEvent {
    if didWin {
      if isSweepOrKO { return .sweep }
      if isUpset { return .upset }
      if canOfferDoubleDown { return .doubleDown }
      return .win
    }
    if isDraw {
      return .gossip
    }
    if hadFlipFlop {
      return .flipFlop
    }
    return .loss
  }

  // MARK: - Helpers

  private static func formatNumber(_ value: Int) -> String {
    let digits = String(abs(value))
    guard digits.count > 3 else { return value < 0 ? "-\(digits)" : digits }
    var result = ""
    for (offset, char) in digits.reversed().enumerated() {
      if offset > 0, offset % 3 == 0 {
        result.append(",")
      }
      result.append(char)
    }
    let formatted = String(result.reversed())
    return value < 0 ? "-\(formatted)" : formatted
  }

  private static func kilofaintReading(upsets: Int) -> String {
    let tenths = max(12, min(98, 14 + upsets * 7))
    return "\(tenths / 10).\(tenths % 10)"
  }

  private static func ordinalUpper(_ rank: Int) -> String {
    switch rank {
    case 1: "FIRST"
    case 2: "SECOND"
    case 3: "THIRD"
    case 4: "FOURTH"
    case 5: "FIFTH"
    case 6: "SIXTH"
    case 7: "SEVENTH"
    default: "EIGHTH"
    }
  }

  private static func bossShortScandalHeadline(for partyId: String) -> String {
    switch partyId {
    case PoliticalPartyCatalog.witchesAndStitchesID: "VIENNESE SPOON STILL UNVERIFIED"
    case PoliticalPartyCatalog.taurineThicknecksID: "PRIZE TURKEY RIBBON POLISHED"
    case PoliticalPartyCatalog.honestHairplugsID: "FLOOR WAX SALES SPIKE MYSTERIOUSLY"
    case PoliticalPartyCatalog.bleachedBrassID: "COURTHOUSE BLAMED FOR SIDEBURN TILT"
    case PoliticalPartyCatalog.eyesWideShutID: "FORTY NOTARIES APPLAUD IN SILENCE"
    case PoliticalPartyCatalog.prairiePansiesID: "BUTTER CROCK UNACCOUNTED FOR"
    case PoliticalPartyCatalog.cryptoKeepersID: "SUITCASE FOURTEEN DECLARED TAX-FREE"
    case PoliticalPartyCatalog.hornedUpID: "THREE PLATFORMS PASSED BEFORE LUNCH"
    default: "PORT FLIMFLAM PRESSES OVERHEAT"
    }
  }

  private static func bossTrailingHeadline(for partyId: String) -> String {
    switch partyId {
    case PoliticalPartyCatalog.witchesAndStitchesID: "TRAM CHARGED EIGHT FARES AGAIN"
    case PoliticalPartyCatalog.taurineThicknecksID: "GATE LATCH INSPECTED TWICE"
    case PoliticalPartyCatalog.honestHairplugsID: "SUBCOMMITTEE EXTENDS DEBATE NINE HOURS"
    case PoliticalPartyCatalog.bleachedBrassID: "SIDEBURN SLIPS ANOTHER QUARTER-INCH"
    case PoliticalPartyCatalog.eyesWideShutID: "CLIP-ON BOW TIE RESCUED FROM PUNCH"
    case PoliticalPartyCatalog.prairiePansiesID: "PIER NINE DOG QUESTIONED OVER BUTTER"
    case PoliticalPartyCatalog.cryptoKeepersID: "LUGGAGE UNDER HEAVY GUARD"
    case PoliticalPartyCatalog.hornedUpID: "ELBOW PATCH TAG SPOTTED ON FLOOR"
    default: "EMERGENCY CAUCUS CALLED"
    }
  }

  private static func bossSocietyFootnote(for partyId: String, rival: PartyBoss) -> String {
    switch partyId {
    case PoliticalPartyCatalog.witchesAndStitchesID:
      "Inspectors near the Sinking Courthouse declined to verify the Viennese teaspoon, while \(rival.shortName) still refuses to offer a group tram discount."
    case PoliticalPartyCatalog.taurineThicknecksID:
      "Two harbor lamps remain lit over the prize turkey ribbon; \(rival.shortName) insists the bird clucked twice during roll call."
    case PoliticalPartyCatalog.honestHairplugsID:
      "A fly from the Molasses Tide remains peacefully seated atop the homburg; \(rival.shortName) has demanded a receipt for the shine."
    case PoliticalPartyCatalog.bleachedBrassID:
      "Architects confirm the Sinking Courthouse tilted half a degree, though \(rival.shortName) blames the migrating left sideburn."
    case PoliticalPartyCatalog.eyesWideShutID:
      "Forty masked notaries swore never to mention the punchbowl incident; \(rival.shortName) is already selling tickets to the silence."
    case PoliticalPartyCatalog.prairiePansiesID:
      "The Pier Nine dog declined to comment on the porch butter crock, and \(rival.shortName) offered to settle the matter over dock sandwiches."
    case PoliticalPartyCatalog.cryptoKeepersID:
      "Suitcase #14 is reportedly lighter than last Tuesday; \(rival.shortName) offered a free tram pass, which Boss Bozos called an insult."
    case PoliticalPartyCatalog.hornedUpID:
      "The scholarly elbow patches survived another heated filibuster with the 35-Pearl tag tucked safely away from \(rival.shortName)'s gaze."
    default:
      "The Grand Spittoon bell rings again at dusk."
    }
  }
}
