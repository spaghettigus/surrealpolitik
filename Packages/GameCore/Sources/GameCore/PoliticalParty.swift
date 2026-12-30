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
    case PoliticalPartyCatalog.breadAndBarricadesID:
      let hasEconomicRadical =
        profile.base(for: .monetarySurrealism) == .radical
        || profile.base(for: .impossibleTransit) == .radical
      return compass <= 8 && hasEconomicRadical

    case PoliticalPartyCatalog.civicLanternLeagueID:
      let progressiveCount = allBases.count { $0 == .radical || $0 == .liberal }
      return (5...13).contains(compass) && progressiveCount >= 4

    case PoliticalPartyCatalog.velvetTechnocratCaucusID:
      let moderateCount = allBases.count { $0 == .moderate }
      let nearModerateCount = allBases.count { $0.circularDistance(to: .moderate) <= 1 }
      return (10...18).contains(compass) && (moderateCount >= 2 || nearModerateCount >= 5)

    case PoliticalPartyCatalog.brassLedgerUnionID:
      let fiscalRight =
        profile.base(for: .monetarySurrealism) == .conservative
        || profile.base(for: .monetarySurrealism) == .reactionary
      let institutionalRight =
        profile.base(for: .parlorBureaucracy) == .conservative
        || profile.base(for: .parlorBureaucracy) == .reactionary
        || profile.base(for: .landAndIndustry) == .conservative
        || profile.base(for: .landAndIndustry) == .reactionary
      return (15...23).contains(compass) && fiscalRight && institutionalRight

    case PoliticalPartyCatalog.ironMonocleOrderID:
      let hasReactionaryPillar =
        profile.base(for: .celestialCustoms) == .reactionary
        || profile.base(for: .parlorBureaucracy) == .reactionary
        || profile.base(for: .publicSpectacle) == .reactionary
      return compass >= 20 && hasReactionaryPillar

    case PoliticalPartyCatalog.wildcardLibertineFrontID:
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

    case PoliticalPartyCatalog.fortressGuildPopulistsID:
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

    default:
      return false
    }
  }

  public func platformProfile(for playerProfile: CategoryBaseProfile) -> CategoryBaseProfile {
    if let fixedPlatform {
      return fixedPlatform
    }
    return .uniform(DebateResponses.overallAlignment(for: playerProfile))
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
  public static let breadAndBarricadesID = "bread_and_barricades"
  public static let civicLanternLeagueID = "civic_lantern_league"
  public static let velvetTechnocratCaucusID = "velvet_technocrat_caucus"
  public static let brassLedgerUnionID = "brass_ledger_union"
  public static let ironMonocleOrderID = "iron_monocle_order"
  public static let wildcardLibertineFrontID = "wildcard_libertine_front"
  public static let fortressGuildPopulistsID = "fortress_guild_populists"
  public static let grandMaverickCoalitionID = "grand_maverick_coalition"

  public static let breadAndBarricades = PoliticalParty(
    id: breadAndBarricadesID,
    name: "Bread & Barricades Syndicate",
    shortName: "Syndicate",
    tagline: "Seize the zeppelins, melt the monocles, feed the whole avenue.",
    crestSymbol: "flame.fill",
    requirementsSummary: "Compass 0-8 and Radical on Taxes or Labor.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .radical,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .radical,
        .celestialCustoms: .liberal,
        .landAndIndustry: .radical,
        .healthAndWelfare: .radical,
      ],
      defaultBase: .radical
    )
  )

  public static let civicLanternLeague = PoliticalParty(
    id: civicLanternLeagueID,
    name: "Civic Lantern League",
    shortName: "Lanterns",
    tagline: "Public trams, free clinics, and jazz halls lit till dawn.",
    crestSymbol: "lightbulb.max.fill",
    requirementsSummary: "Compass 5-13 and at least 4 Radical or Liberal arenas.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .liberal,
        .impossibleTransit: .liberal,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .moderate,
        .landAndIndustry: .liberal,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .liberal
    )
  )

  public static let velvetTechnocratCaucus = PoliticalParty(
    id: velvetTechnocratCaucusID,
    name: "Velvet Technocrat Caucus",
    shortName: "Technocrats",
    tagline: "Measure twice, compromise thrice, adjourn before lunch.",
    crestSymbol: "scale.3d",
    requirementsSummary: "Compass 10-18 with 2 Moderate arenas or 5 near Moderate.",
    isAlwaysEligible: false,
    fixedPlatform: .uniform(.moderate)
  )

  public static let brassLedgerUnion = PoliticalParty(
    id: brassLedgerUnionID,
    name: "Brass Ledger Union",
    shortName: "Ledger",
    tagline: "Sound bullion, stern courts, and an orderly parlor ledger.",
    crestSymbol: "building.columns.fill",
    requirementsSummary:
      "Compass 15-23, right on Taxes, and right on Power or Industry.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .conservative,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .conservative,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .conservative,
      ],
      defaultBase: .conservative
    )
  )

  public static let ironMonocleOrder = PoliticalParty(
    id: ironMonocleOrderID,
    name: "Iron Monocle Order",
    shortName: "Monocle",
    tagline: "Lock the harbor, silence the jazz, salute the brass crest.",
    crestSymbol: "shield.lefthalf.filled",
    requirementsSummary: "Compass 20-28 and Reactionary on Borders, Power, or Speech.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .reactionary,
        .publicSpectacle: .reactionary,
        .parlorBureaucracy: .reactionary,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .reactionary,
        .healthAndWelfare: .reactionary,
      ],
      defaultBase: .reactionary
    )
  )

  public static let wildcardLibertineFront = PoliticalParty(
    id: wildcardLibertineFrontID,
    name: "Wildcard Libertine Front",
    shortName: "Libertines",
    tagline: "No taxmen, no censors, no warrants, and open docks.",
    crestSymbol: "wind",
    requirementsSummary: "2+ left on Speech/Power/Borders and 2+ right on economic arenas.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .conservative,
        .publicSpectacle: .radical,
        .parlorBureaucracy: .radical,
        .celestialCustoms: .liberal,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .moderate,
      ],
      defaultBase: .conservative
    )
  )

  public static let fortressGuildPopulists = PoliticalParty(
    id: fortressGuildPopulistsID,
    name: "Fortress Guild Populists",
    shortName: "Fortress",
    tagline: "High tariffs at the pier, fat pensions at the mill.",
    crestSymbol: "lock.shield.fill",
    requirementsSummary: "2+ left on Taxes/Labor/Welfare and 2+ right on Borders/Speech/Power.",
    isAlwaysEligible: false,
    fixedPlatform: CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .moderate,
        .healthAndWelfare: .liberal,
      ],
      defaultBase: .moderate
    )
  )

  public static let grandMaverickCoalition = PoliticalParty(
    id: grandMaverickCoalitionID,
    name: "Grand Maverick Coalition",
    shortName: "Mavericks",
    tagline: "Too stubborn for any caucus, armed with your own banner.",
    crestSymbol: "star.circle.fill",
    requirementsSummary: "Always eligible. Platform mirrors your overall alignment.",
    isAlwaysEligible: true,
    fixedPlatform: nil
  )

  public static let all: [PoliticalParty] = [
    breadAndBarricades,
    civicLanternLeague,
    velvetTechnocratCaucus,
    brassLedgerUnion,
    ironMonocleOrder,
    wildcardLibertineFront,
    fortressGuildPopulists,
    grandMaverickCoalition,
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

    var bestParty = grandMaverickCoalition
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
