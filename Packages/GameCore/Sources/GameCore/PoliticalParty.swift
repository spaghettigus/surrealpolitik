public struct PoliticalParty: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let name: String
  public let shortName: String
  public let tagline: String
  public let crestSymbol: String
  public let requirementsSummary: String
  public let isAlwaysEligible: Bool
  public let fixedPlatform: CategoryBaseProfile?

  public init(
    id: String,
    name: String,
    shortName: String,
    tagline: String,
    crestSymbol: String,
    requirementsSummary: String,
    isAlwaysEligible: Bool,
    fixedPlatform: CategoryBaseProfile?
  ) {
    self.id = id
    self.name = name
    self.shortName = shortName
    self.tagline = tagline
    self.crestSymbol = crestSymbol
    self.requirementsSummary = requirementsSummary
    self.isAlwaysEligible = isAlwaysEligible
    self.fixedPlatform = fixedPlatform
  }

  public func isQualified(by profile: CategoryBaseProfile) -> Bool {
    if isAlwaysEligible {
      return true
    }
    let compass = PoliticalPartyCatalog.compassTotal(for: profile)
    let allBases = TopicCategory.allCases.map { profile.base(for: $0) }

    switch id {
    case PoliticalPartyCatalog.witchesAndStitchesID:
      let hasRadicalPillar =
        profile.base(for: .monetarySurrealism) == .radical
        || profile.base(for: .parlorBureaucracy) == .radical
      return compass <= 9 && hasRadicalPillar

    case PoliticalPartyCatalog.taurineThicknecksID:
      let progressiveCount = allBases.count { $0 == .radical || $0 == .liberal }
      return (5...14).contains(compass) && progressiveCount >= 3

    case PoliticalPartyCatalog.honestHairplugsID:
      let moderateCount = allBases.count { $0 == .moderate }
      let nearModerateCount = allBases.count { $0.circularDistance(to: .moderate) <= 1 }
      return (10...18).contains(compass) && (moderateCount >= 2 || nearModerateCount >= 5)

    case PoliticalPartyCatalog.bleachedBrassID:
      let rightPillarCategories: [TopicCategory] = [
        .monetarySurrealism, .parlorBureaucracy, .landAndIndustry,
      ]
      let hasRightPillar = rightPillarCategories.contains {
        let base = profile.base(for: $0)
        return base == .conservative || base == .reactionary
      }
      return (15...23).contains(compass) && hasRightPillar

    case PoliticalPartyCatalog.eyesWideShutID:
      let hasReactionaryPillar =
        profile.base(for: .celestialCustoms) == .reactionary
        || profile.base(for: .publicSpectacle) == .reactionary
        || profile.base(for: .parlorBureaucracy) == .reactionary
      return compass >= 18 && hasReactionaryPillar

    case PoliticalPartyCatalog.prairiePansiesID:
      let workerCategories: [TopicCategory] = [
        .monetarySurrealism, .impossibleTransit, .healthAndWelfare,
      ]
      let orderCategories: [TopicCategory] = [
        .celestialCustoms, .publicSpectacle, .parlorBureaucracy,
      ]
      let workerLeft = workerCategories.count {
        let base = profile.base(for: $0)
        return base == .radical || base == .liberal
      }
      let orderRight = orderCategories.count {
        let base = profile.base(for: $0)
        return base == .conservative || base == .reactionary
      }
      return workerLeft >= 2 && orderRight >= 2

    case PoliticalPartyCatalog.cryptoKeepersID:
      let civilCategories: [TopicCategory] = [
        .publicSpectacle, .parlorBureaucracy, .celestialCustoms,
      ]
      let economicCategories: [TopicCategory] = [
        .monetarySurrealism, .impossibleTransit, .landAndIndustry, .healthAndWelfare,
      ]
      let civilLeft = civilCategories.count {
        let base = profile.base(for: $0)
        return base == .radical || base == .liberal
      }
      let economicRight = economicCategories.count {
        let base = profile.base(for: $0)
        return base == .conservative || base == .reactionary
      }
      return civilLeft >= 2 && economicRight >= 2

    default:
      return false
    }
  }

  public func platformProfile(for playerProfile: CategoryBaseProfile) -> CategoryBaseProfile {
    if let fixedPlatform {
      return fixedPlatform
    }
    let overall = DebateResponses.overallAlignment(for: playerProfile)
    return CategoryBaseProfile(
      bases: [
        .monetarySurrealism: overall,
        .impossibleTransit: overall,
        .publicSpectacle: overall.shifted(by: -1),
        .parlorBureaucracy: overall,
        .celestialCustoms: overall.shifted(by: 1),
        .landAndIndustry: overall.shifted(by: -1),
        .healthAndWelfare: overall,
      ],
      defaultBase: overall
    )
  }

  public func platformBase(
    for category: TopicCategory,
    playerProfile: CategoryBaseProfile
  ) -> Ideology {
    platformProfile(for: playerProfile).base(for: category)
  }
}

public struct PartyRequirementStatus: Codable, Hashable, Sendable, Identifiable {
  public var id: String { party.id }
  public let party: PoliticalParty
  public let isQualified: Bool
  public let exactMatchCount: Int
  public let totalCircularDistance: Int

  public init(
    party: PoliticalParty,
    isQualified: Bool,
    exactMatchCount: Int,
    totalCircularDistance: Int
  ) {
    self.party = party
    self.isQualified = isQualified
    self.exactMatchCount = exactMatchCount
    self.totalCircularDistance = totalCircularDistance
  }
}

public struct QuizEvaluation: Codable, Hashable, Sendable {
  public let profile: CategoryBaseProfile
  public let compassTotal: Int
  public let overallAlignment: Ideology
  public let qualifiedParties: [PoliticalParty]
  public let partyStatuses: [PartyRequirementStatus]
  public let recommendedParty: PoliticalParty

  public init(
    profile: CategoryBaseProfile,
    compassTotal: Int,
    overallAlignment: Ideology,
    qualifiedParties: [PoliticalParty],
    partyStatuses: [PartyRequirementStatus],
    recommendedParty: PoliticalParty
  ) {
    self.profile = profile
    self.compassTotal = compassTotal
    self.overallAlignment = overallAlignment
    self.qualifiedParties = qualifiedParties
    self.partyStatuses = partyStatuses
    self.recommendedParty = recommendedParty
  }
}

public enum PoliticalPartyCatalog {
  public static let witchesAndStitchesID = "witches_and_stitches"
  public static let taurineThicknecksID = "taurine_thicknecks"
  public static let honestHairplugsID = "honest_hairplugs"
  public static let bleachedBrassID = "bleached_brass"
  public static let eyesWideShutID = "eyes_wide_shut"
  public static let prairiePansiesID = "prairie_pansies"
  public static let cryptoKeepersID = "crypto_keepers"
  public static let hornedUpID = "horned_up"

  public static let witchesAndStitches = PoliticalParty(
    id: witchesAndStitchesID,
    name: "Witches & Stitches",
    shortName: "Stitches",
    tagline: "Knit the scarves, hex the tycoons, seize the guild looms.",
    crestSymbol: "scissors",
    requirementsSummary: "Compass 0-9 and Radical on Taxes or Power.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .radical,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .radical,
        .celestialCustoms: .liberal,
        .landAndIndustry: .radical,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .radical
    )
  )

  public static let taurineThicknecks = PoliticalParty(
    id: taurineThicknecksID,
    name: "Taurine Thicknecks",
    shortName: "Thicknecks",
    tagline: "Bust every trust, guard the harbor, swing a heavy brass cane.",
    crestSymbol: "bolt.shield.fill",
    requirementsSummary: "Compass 5-14 and at least 3 Radical or Liberal arenas.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .liberal,
        .impossibleTransit: .liberal,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .conservative,
        .landAndIndustry: .radical,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .liberal
    )
  )

  public static let honestHairplugs = PoliticalParty(
    id: honestHairplugsID,
    name: "Honest Hairplugs",
    shortName: "Hairplugs",
    tagline: "Crisp cuffs, vetted commissions, and dignified parlor deals.",
    crestSymbol: "scale.3d",
    requirementsSummary: "Compass 10-18 with 2 Moderate arenas or 5 near Moderate.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .moderate,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .moderate,
        .landAndIndustry: .moderate,
        .healthAndWelfare: .conservative,
      ],
      defaultBase: .moderate
    )
  )

  public static let bleachedBrass = PoliticalParty(
    id: bleachedBrassID,
    name: "Bleached Brass",
    shortName: "Brass",
    tagline: "Launder the ledgers, hand out ward turkeys, own every court.",
    crestSymbol: "building.columns.fill",
    requirementsSummary:
      "Compass 15-23 and Conservative or Reactionary on Taxes, Power, or Industry.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .liberal,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .reactionary,
        .celestialCustoms: .liberal,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .conservative
    )
  )

  public static let eyesWideShut = PoliticalParty(
    id: eyesWideShutID,
    name: "Eyes Wide Shut",
    shortName: "Nightwatch",
    tagline: "Saw nothing at the docks, heard nothing at the lodge, padlock the pier.",
    crestSymbol: "eye.slash.fill",
    requirementsSummary: "Compass 18-28 and Reactionary on Borders, Speech, or Power.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .moderate,
        .impossibleTransit: .conservative,
        .publicSpectacle: .reactionary,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .moderate,
      ],
      defaultBase: .reactionary
    )
  )

  public static let prairiePansies = PoliticalParty(
    id: prairiePansiesID,
    name: "Prairie Pansies",
    shortName: "Pansies",
    tagline: "Cheap silver for the millhands, iron tariffs at the port.",
    crestSymbol: "sun.horizon.fill",
    requirementsSummary: "2+ left on Taxes/Labor/Welfare and 2+ right on Borders/Speech/Power.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .liberal,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .moderate
    )
  )

  public static let cryptoKeepers = PoliticalParty(
    id: cryptoKeepersID,
    name: "Crypto Keepers",
    shortName: "Keepers",
    tagline: "Hoard the bullion in the crypt, burn the tax rolls, open every dock.",
    crestSymbol: "key.horizontal.fill",
    requirementsSummary: "2+ left on Speech/Power/Borders and 2+ right on economic arenas.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .reactionary,
        .impossibleTransit: .reactionary,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .liberal,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .conservative,
      ],
      defaultBase: .conservative
    )
  )

  public static let hornedUp = PoliticalParty(
    id: hornedUpID,
    name: "Horned Up",
    shortName: "Horned Up",
    tagline: "Repeal gravity, charge the podium, answer to no caucus.",
    crestSymbol: "flame.fill",
    requirementsSummary: "Always eligible. Anchors 4 arenas to your leaning with 3 wild shifts.",
    isAlwaysEligible: true,
    fixedPlatform: nil
  )

  public static let all: [PoliticalParty] = [
    witchesAndStitches,
    taurineThicknecks,
    honestHairplugs,
    bleachedBrass,
    eyesWideShut,
    prairiePansies,
    cryptoKeepers,
    hornedUp,
  ]

  public static func compassTotal(for profile: CategoryBaseProfile) -> Int {
    TopicCategory.allCases.reduce(0) { total, category in
      total + profile.base(for: category).rawValue
    }
  }

  public static func party(id: String) -> PoliticalParty? {
    all.first { $0.id == id }
  }

  public static func qualifiedParties(for profile: CategoryBaseProfile) -> [PoliticalParty] {
    all.filter { $0.isQualified(by: profile) }
  }

  public static func isQualified(partyId: String, for profile: CategoryBaseProfile) -> Bool {
    guard let party = party(id: partyId) else { return false }
    return party.isQualified(by: profile)
  }

  public static func bestMatch(for profile: CategoryBaseProfile) -> PoliticalParty {
    let qualified = qualifiedParties(for: profile)
    let specificQualified = qualified.filter { !$0.isAlwaysEligible }
    let candidates = specificQualified.isEmpty ? qualified : specificQualified

    var bestParty = hornedUp
    var bestDistance = Int.max
    var bestExact = -1

    for party in candidates {
      let platform = party.platformProfile(for: profile)
      let distance = totalCircularDistance(between: profile, and: platform)
      let exact = exactMatchCount(between: profile, and: platform)
      if distance < bestDistance || (distance == bestDistance && exact > bestExact) {
        bestDistance = distance
        bestExact = exact
        bestParty = party
      }
    }
    return bestParty
  }

  public static func strictResolve(
    partyId: String,
    for profile: CategoryBaseProfile
  ) -> PoliticalParty? {
    guard let found = party(id: partyId), found.isQualified(by: profile) else {
      return nil
    }
    return found
  }

  public static func resolve(
    partyId: String?,
    for profile: CategoryBaseProfile
  ) -> PoliticalParty {
    if let partyId, let found = strictResolve(partyId: partyId, for: profile) {
      return found
    }
    return bestMatch(for: profile)
  }

  public static func evaluateQuiz(
    answersByCategory: [TopicCategory: [Ideology]],
    defaultBase: Ideology = .moderate
  ) -> QuizEvaluation {
    let profile = AlignmentQuiz.computeProfile(
      answersByCategory: answersByCategory,
      defaultBase: defaultBase
    )
    let compass = compassTotal(for: profile)
    let overall = DebateResponses.overallAlignment(for: profile)
    let qualified = qualifiedParties(for: profile)
    let recommended = bestMatch(for: profile)
    let statuses = all.map { party in
      let platform = party.platformProfile(for: profile)
      return PartyRequirementStatus(
        party: party,
        isQualified: party.isQualified(by: profile),
        exactMatchCount: exactMatchCount(between: profile, and: platform),
        totalCircularDistance: totalCircularDistance(between: profile, and: platform)
      )
    }
    return QuizEvaluation(
      profile: profile,
      compassTotal: compass,
      overallAlignment: overall,
      qualifiedParties: qualified,
      partyStatuses: statuses,
      recommendedParty: recommended
    )
  }

  private static func exactMatchCount(
    between lhs: CategoryBaseProfile,
    and rhs: CategoryBaseProfile
  ) -> Int {
    TopicCategory.allCases.count { lhs.base(for: $0) == rhs.base(for: $0) }
  }

  private static func totalCircularDistance(
    between lhs: CategoryBaseProfile,
    and rhs: CategoryBaseProfile
  ) -> Int {
    TopicCategory.allCases.reduce(0) { sum, category in
      sum + lhs.base(for: category).circularDistance(to: rhs.base(for: category))
    }
  }
}
