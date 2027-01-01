/// How faithful a chosen stance is to a candidate's 2× base for the active topic category.
public enum LoyaltyTier: String, CaseIterable, Codable, Hashable, Sendable {
  /// Circular distance 0 from the category base (2× payoff).
  case trueBeliever
  /// Circular distance 1 from the category base (1× payoff).
  case pivot
  /// Circular distance 2 from the category base (0.5× payoff).
  case betrayal

  public static func tier(pick: Ideology, categoryBase: Ideology) -> LoyaltyTier {
    switch pick.circularDistance(to: categoryBase) {
    case 0: .trueBeliever
    case 1: .pivot
    default: .betrayal
    }
  }

  public var badgeLabel: String {
    switch self {
    case .trueBeliever: "TRUE BELIEVER · 2×"
    case .pivot: "PRAGMATIC PIVOT · 1×"
    case .betrayal: "SHAMELESS BETRAYAL · 0.5×"
    }
  }

  /// Brief debate-hall crowd reaction shown in the fixed response card header.
  public var crowdCue: String {
    switch self {
    case .trueBeliever: "Base roars!"
    case .pivot: "Gallery leans in"
    case .betrayal: "Gallery gasps!"
    }
  }
}

/// How a chosen stance aligns with both the candidate's personal base and their party platform under v5 dual scoring.
public enum DualStanceAlignment: String, CaseIterable, Codable, Hashable, Sendable {
  case alignedBoth
  case personalOnly
  case partyOnly
  case crossedBoth

  public var badgeLabel: String {
    switch self {
    case .alignedBoth: "BASE & PARTY · +3"
    case .personalOnly: "YOUR STANCE · +2"
    case .partyOnly: "PARTY LINE · +2"
    case .crossedBoth: "CROSSED THE AISLE · +1"
    }
  }

  public var crowdCue: String {
    switch self {
    case .alignedBoth: "Chamber erupts!"
    case .personalOnly: "Base cheers!"
    case .partyOnly: "Whips applaud!"
    case .crossedBoth: "Gallery gasps!"
    }
  }
}

/// Bespoke debate lines for one prompt and one ideology across all three loyalty tiers.
public struct ResponseTiers: Hashable, Sendable {
  public let trueBeliever: [String]
  public let pivot: [String]
  public let betrayal: [String]

  public init(
    trueBeliever: [String],
    pivot: [String],
    betrayal: [String]
  ) {
    self.trueBeliever = trueBeliever
    self.pivot = pivot
    self.betrayal = betrayal
  }

  public func lines(for tier: LoyaltyTier) -> [String] {
    switch tier {
    case .trueBeliever: trueBeliever
    case .pivot: pivot
    case .betrayal: betrayal
    }
  }
}

/// Live rebuttal preview shown in the debate tray when a candidate tests a stance on the pinwheel.
public struct CandidateRebuttal: Codable, Hashable, Sendable {
  public let ideology: Ideology
  public let loyaltyTier: LoyaltyTier
  public let dualAlignment: DualStanceAlignment?
  public let line: String

  public init(
    ideology: Ideology,
    loyaltyTier: LoyaltyTier,
    dualAlignment: DualStanceAlignment? = nil,
    line: String
  ) {
    self.ideology = ideology
    self.loyaltyTier = loyaltyTier
    self.dualAlignment = dualAlignment
    self.line = line
  }

  private enum CodingKeys: String, CodingKey {
    case ideology
    case loyaltyTier
    case dualAlignment
    case line
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.ideology = try container.decode(Ideology.self, forKey: .ideology)
    self.loyaltyTier = try container.decode(LoyaltyTier.self, forKey: .loyaltyTier)
    self.dualAlignment = try container.decodeIfPresent(
      DualStanceAlignment.self, forKey: .dualAlignment)
    self.line = try container.decode(String.self, forKey: .line)
  }
}

/// Post-turn punchline delivered on stage during Reveal.
public struct RevealPunchline: Codable, Hashable, Sendable {
  public let speaker: RelativeWinner
  public let loyaltyTier: LoyaltyTier?
  public let dualAlignment: DualStanceAlignment?
  public let line: String

  public init(
    speaker: RelativeWinner,
    loyaltyTier: LoyaltyTier?,
    dualAlignment: DualStanceAlignment? = nil,
    line: String
  ) {
    self.speaker = speaker
    self.loyaltyTier = loyaltyTier
    self.dualAlignment = dualAlignment
    self.line = line
  }

  private enum CodingKeys: String, CodingKey {
    case speaker
    case loyaltyTier
    case dualAlignment
    case line
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.speaker = try container.decode(RelativeWinner.self, forKey: .speaker)
    self.loyaltyTier = try container.decodeIfPresent(LoyaltyTier.self, forKey: .loyaltyTier)
    self.dualAlignment = try container.decodeIfPresent(
      DualStanceAlignment.self, forKey: .dualAlignment)
    self.line = try container.decode(String.self, forKey: .line)
  }
}

/// Pure, deterministic 1920s debate-stage rebuttals and reveal punchlines.
/// Never inspects unrevealed opponent moves.
public enum DebateResponses {
  /// Computes a candidate's overall party alignment as the circular median of their 7 category bases,
  /// breaking ties by exact mode count and then deterministic rawValue order.
  public static func overallAlignment(for profile: CategoryBaseProfile) -> Ideology {
    let bases = TopicCategory.allCases.map { profile.base(for: $0) }
    var bestIdeology = Ideology.moderate
    var bestDistance = Int.max
    var bestExactCount = -1

    for candidate in Ideology.allCases {
      let totalDistance = bases.reduce(0) { $0 + candidate.circularDistance(to: $1) }
      let exactCount = bases.count { $0 == candidate }
      if totalDistance < bestDistance
        || (totalDistance == bestDistance && exactCount > bestExactCount)
      {
        bestDistance = totalDistance
        bestExactCount = exactCount
        bestIdeology = candidate
      }
    }
    return bestIdeology
  }

  /// Classifies a v5 pick against both the candidate's personal category base and their party platform base.
  public static func dualAlignment(
    pick: Ideology,
    categoryBase: Ideology,
    partyBase: Ideology?
  ) -> DualStanceAlignment {
    let matchesPersonal = pick == categoryBase
    let matchesParty = partyBase.map { pick == $0 } ?? false
    switch (matchesPersonal, matchesParty) {
    case (true, true): return .alignedBoth
    case (true, false): return .personalOnly
    case (false, true): return .partyOnly
    case (false, false): return .crossedBoth
    }
  }

  /// Deterministically builds a live rebuttal preview using only public and own-seat information.
  public static func previewResponse(
    prompt: DebatePrompt,
    selectedIdeology: Ideology,
    yourCategoryBase: Ideology,
    yourOverallAlignment: Ideology,
    opponentPublicCategoryBase: Ideology,
    lastRevealedTurn: VisibleTurnResolution?,
    turnIndex: Int,
    yourPartyBase: Ideology? = nil,
    useDualPartyScoring: Bool = false
  ) -> CandidateRebuttal {
    let dual: DualStanceAlignment? =
      useDualPartyScoring
      ? dualAlignment(
        pick: selectedIdeology, categoryBase: yourCategoryBase, partyBase: yourPartyBase)
      : nil
    let tier: LoyaltyTier =
      if let dual {
        voiceTier(for: dual)
      } else {
        LoyaltyTier.tier(pick: selectedIdeology, categoryBase: yourCategoryBase)
      }
    let baseVariants = lines(for: prompt, ideology: selectedIdeology, tier: tier)
    let seed = stableHash(
      promptId: prompt.id,
      ideology: selectedIdeology,
      categoryBase: yourCategoryBase,
      overallAlignment: yourOverallAlignment,
      opponentBase: opponentPublicCategoryBase,
      turnIndex: turnIndex
    )

    let baseLine =
      pickLine(from: baseVariants, seed: seed)
      ?? fallbackLine(category: prompt.category, ideology: selectedIdeology, tier: tier)
    return CandidateRebuttal(
      ideology: selectedIdeology,
      loyaltyTier: tier,
      dualAlignment: dual,
      line: baseLine
    )
  }

  /// Deterministically builds the post-turn reveal punchline for the winning candidate (or tie).
  public static func revealResponse(
    prompt: DebatePrompt,
    resolution: VisibleTurnResolution,
    yourOverallAlignment: Ideology,
    opponentOverallAlignment: Ideology,
    yourPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    useDualPartyScoring: Bool = false
  ) -> RevealPunchline {
    let seed = stableHash(
      promptId: prompt.id,
      ideology: resolution.yourMove ?? resolution.yourBase,
      categoryBase: resolution.yourBase,
      overallAlignment: yourOverallAlignment,
      opponentBase: opponentOverallAlignment,
      turnIndex: resolution.turnIndex
    )
    let resolvedYourPartyBase = yourPartyBase ?? resolution.yourPartyBase
    let resolvedOpponentPartyBase = opponentPartyBase ?? resolution.opponentPartyBase

    switch resolution.winner {
    case .none:
      if resolution.yourMove == nil && resolution.opponentMove == nil {
        return RevealPunchline(
          speaker: .none,
          loyaltyTier: nil,
          dualAlignment: nil,
          line: "Both lecterns fell silent! Not a single ballot hit the box."
        )
      }
      let tieLine = pickLine(from: tieDeadlockLines, seed: seed) ?? tieDeadlockLines[0]
      return RevealPunchline(
        speaker: .none,
        loyaltyTier: nil,
        dualAlignment: nil,
        line: tieLine
      )

    case .you:
      guard let yourMove = resolution.yourMove else {
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: nil,
          dualAlignment: nil,
          line: "The rival missed the gavel, and the floor is yours."
        )
      }
      let winDual: DualStanceAlignment? =
        useDualPartyScoring
        ? dualAlignment(
          pick: yourMove, categoryBase: resolution.yourBase, partyBase: resolvedYourPartyBase)
        : nil
      let winTier: LoyaltyTier =
        if let winDual {
          voiceTier(for: winDual)
        } else {
          LoyaltyTier.tier(pick: yourMove, categoryBase: resolution.yourBase)
        }
      let loserBetrayed: Bool =
        if useDualPartyScoring {
          resolution.opponentMove.map {
            dualAlignment(
              pick: $0,
              categoryBase: resolution.opponentBase,
              partyBase: resolvedOpponentPartyBase
            ) == .crossedBoth
          } ?? false
        } else {
          resolution.opponentMove.map {
            LoyaltyTier.tier(pick: $0, categoryBase: resolution.opponentBase) == .betrayal
          } ?? false
        }

      if resolution.opponentMove == nil {
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: "My rival froze at the podium while I carried the chamber!"
        )
      }
      if winDual == .partyOnly {
        let variants = lines(for: prompt, ideology: yourMove, tier: .pivot)
        let line =
          pickLine(from: variants, seed: seed)
          ?? partyLineReveal(category: prompt.category, seed: seed)
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: line
        )
      }
      if winTier == .betrayal {
        let variants = lines(for: prompt, ideology: yourMove, tier: .betrayal)
        let line =
          pickLine(from: variants, seed: seed)
          ?? "I betrayed my own base and still stole the floor!"
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: .betrayal,
          dualAlignment: winDual,
          line: line
        )
      }
      if loserBetrayed {
        let line =
          pickLine(from: loserBetrayalTaunts, seed: seed) ?? loserBetrayalTaunts[0]
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: line
        )
      }
      let variants = lines(for: prompt, ideology: yourMove, tier: winTier)
      let line =
        pickLine(from: variants, seed: seed)
        ?? fallbackLine(category: prompt.category, ideology: yourMove, tier: winTier)
      return RevealPunchline(
        speaker: .you,
        loyaltyTier: winTier,
        dualAlignment: winDual,
        line: line
      )

    case .opponent:
      guard let oppMove = resolution.opponentMove else {
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: nil,
          dualAlignment: nil,
          line: "You missed the bell, and the rival took the floor."
        )
      }
      let winDual: DualStanceAlignment? =
        useDualPartyScoring
        ? dualAlignment(
          pick: oppMove,
          categoryBase: resolution.opponentBase,
          partyBase: resolvedOpponentPartyBase
        )
        : nil
      let winTier: LoyaltyTier =
        if let winDual {
          voiceTier(for: winDual)
        } else {
          LoyaltyTier.tier(pick: oppMove, categoryBase: resolution.opponentBase)
        }
      let loserBetrayed: Bool =
        if useDualPartyScoring {
          resolution.yourMove.map {
            dualAlignment(
              pick: $0,
              categoryBase: resolution.yourBase,
              partyBase: resolvedYourPartyBase
            ) == .crossedBoth
          } ?? false
        } else {
          resolution.yourMove.map {
            LoyaltyTier.tier(pick: $0, categoryBase: resolution.yourBase) == .betrayal
          } ?? false
        }

      if resolution.yourMove == nil {
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: "No ballot from your lectern? I will gladly take the applause!"
        )
      }
      if winDual == .partyOnly {
        let variants = lines(for: prompt, ideology: oppMove, tier: .pivot)
        let line =
          pickLine(from: variants, seed: seed)
          ?? partyLineReveal(category: prompt.category, seed: seed)
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: line
        )
      }
      if winTier == .betrayal {
        let variants = lines(for: prompt, ideology: oppMove, tier: .betrayal)
        let line =
          pickLine(from: variants, seed: seed)
          ?? "Shameless heresy, yet the gallery applauds my ambush!"
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: .betrayal,
          dualAlignment: winDual,
          line: line
        )
      }
      if loserBetrayed {
        let line =
          pickLine(from: loserBetrayalTaunts, seed: seed) ?? loserBetrayalTaunts[0]
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: winTier,
          dualAlignment: winDual,
          line: line
        )
      }
      let variants = lines(for: prompt, ideology: oppMove, tier: winTier)
      let line =
        pickLine(from: variants, seed: seed)
        ?? fallbackLine(category: prompt.category, ideology: oppMove, tier: winTier)
      return RevealPunchline(
        speaker: .opponent,
        loyaltyTier: winTier,
        dualAlignment: winDual,
        line: line
      )
    }
  }

  private static func voiceTier(for dual: DualStanceAlignment) -> LoyaltyTier {
    switch dual {
    case .alignedBoth: .trueBeliever
    case .personalOnly: .trueBeliever
    case .partyOnly: .pivot
    case .crossedBoth: .betrayal
    }
  }

  private static func partyLineReveal(category: TopicCategory, seed: UInt64) -> String {
    let topic = category.shortName.lowercased()
    let lines = [
      "The party whips locked the doors on \(topic) and carried the floor!",
      "Caucus discipline bulldozed \(topic) right past every protest!",
      "The backroom machine marched in lockstep on \(topic) and stole the applause!",
    ]
    return pickLine(from: lines, seed: seed) ?? lines[0]
  }

  // MARK: - Private Selection & Fallback Helpers

  private static func lines(
    for prompt: DebatePrompt,
    ideology: Ideology,
    tier: LoyaltyTier
  ) -> [String] {
    if let found = catalog[prompt.id]?[ideology]?.lines(for: tier), !found.isEmpty {
      return found
    }
    return [fallbackLine(category: prompt.category, ideology: ideology, tier: tier)]
  }

  private static func pickLine(from pool: [String], seed: UInt64) -> String? {
    guard !pool.isEmpty else { return nil }
    let index = Int(seed % UInt64(pool.count))
    return pool[index]
  }

  private static func stableHash(
    promptId: String,
    ideology: Ideology,
    categoryBase: Ideology,
    overallAlignment: Ideology,
    opponentBase: Ideology,
    turnIndex: Int
  ) -> UInt64 {
    var hash: UInt64 = 14_695_981_039_346_656_037
    let prime: UInt64 = 1_099_511_628_211
    for byte in promptId.utf8 {
      hash ^= UInt64(byte)
      hash &*= prime
    }
    let ints: [Int] = [
      ideology.rawValue,
      categoryBase.rawValue,
      overallAlignment.rawValue,
      opponentBase.rawValue,
      turnIndex,
    ]
    for value in ints {
      hash ^= UInt64(bitPattern: Int64(value))
      hash &*= prime
    }
    return hash
  }

  private static let tieDeadlockLines: [String] = [
    "We barked the exact same slogan! The stenographer just bit her pencil in half.",
    "Identical talking points! Both podiums are now legally wedded in a draw.",
    "Great demagogues plagiarize alike, and neither of us gets a crumb of poll share!",
    "A dead heat! Even the brass chandelier voted to adjourn without applause.",
    "Same stance! The gallery assumes we rehearsed this duet behind the velvet!",
    "Nose-to-nose in total deadlock! Both campaign managers just fainted in two-part harmony!",
  ]

  private static let loserBetrayalTaunts: [String] = [
    "You torched your own voters and STILL lost the podium! Spectacular self-sabotage!",
    "All that ideological treason for zero poll share? Your donors want their spats back!",
    "You betrayed your entire manifesto just to hand me the front-page headline!",
    "You crawled across the aisle and still got flattened by the gavel!",
    "Flirting with the enemy AND losing the floor? Even the gossip rags feel pity!",
    "You ditched your own base just to get stood up in front of the press box!",
  ]

  private static func fallbackLine(
    category: TopicCategory,
    ideology: Ideology,
    tier: LoyaltyTier
  ) -> String {
    let topic = category.shortName.lowercased()
    switch tier {
    case .trueBeliever:
      return "The whole gallery is on its feet for \(topic)!"
    case .pivot:
      return "A clever \(ideology.displayName) pivot on \(topic) keeps the gallery guessing."
    case .betrayal:
      return "My voters will riot over this \(ideology.displayName) heresy on \(topic)!"
    }
  }

  // MARK: - Complete 119 Prompts × 5 Ideologies × 3 Loyalty Tiers Matrix

  public static let catalog: [String: [Ideology: ResponseTiers]] = {
    var combined = baseCatalog
    combined.merge(expansionMonetaryAndTransit()) { _, new in new }
    combined.merge(expansionSpectacleAndBureaucracy()) { _, new in new }
    combined.merge(expansionCustomsIndustryAndWelfare()) { _, new in new }
    return combined
  }()

  private static let baseCatalog: [String: [Ideology: ResponseTiers]] = [
    // MARK: Monetary Surrealism
    "gold-standard-butter": [
      .radical: ResponseTiers(
        trueBeliever: ["Melt the vaults and spread free salted butter on every worker's toast!"],
        pivot: ["Fine, let the dairy co-ops audit the churns before we smash the banks."],
        betrayal: ["Forget my ledger! Let us nationalize the creameries and burn the gold!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Appoint a bipartisan Butter Standards Board with chilled marble vaults!"],
        pivot: ["A modest butter-backed note could steady prices without scaring bakers."],
        betrayal: ["I mocked technocrats all week, yet now I want a federal churn inspector!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Back half the treasury in gold and half in lightly salted table butter."],
        pivot: ["Let us test butter notes on Tuesdays before committing the whole mint."],
        betrayal: ["My firebrands hate half-measures, so I propose a sensible margarine blend!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Sound money stays in gold bars! Butter belongs on scones, not bonds!"],
        pivot: ["Only aged estate butter from licensed vaults should back small change."],
        betrayal: ["My own base is choking as I hug the bankers and ban butter currency!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Return to silver ducats stamped with the Duke's cow and ban paper!"],
        pivot: ["If we must use dairy, let the landed gentry guard the ancestral churns."],
        betrayal: ["I just traded my entire manifesto for feudal cows and gilded coins!"]
      ),
    ],
    "mustard-tariff": [
      .radical: ResponseTiers(
        trueBeliever: ["Smash all borders! Every handlebar mustache belongs to the workers!"],
        pivot: ["Tax luxury velvet wax, not the humble whiskers of dockside laborers."],
        betrayal: ["My protectionist friends are weeping, yet I scream for free whiskers!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Create a fair-trade grooming treaty with transparent mustache inspection!"],
        pivot: ["A gentle sliding tariff protects domestic waxers without beard wars."],
        betrayal: ["I promised chaos, and instead I am drafting a polite barber tariff!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Tax curls wider than four inches and let modest mustaches stroll free."],
        pivot: ["Hold a six-month dockside trial before we raid anyone's vanity kit."],
        betrayal: ["My zealots want blood, yet I am measuring whiskers with a tiny ruler!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Slap a 40% duty on foreign wax and defend our domestic mustache guilds!"],
        pivot: ["Tighter customs inspections will keep contraband whiskers off our piers."],
        betrayal: ["I swore I hated tariffs, yet suddenly I am hugging the mustache guild!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Outlaw foreign facial hair entirely and restore royal chin-curtains!"],
        pivot: ["Only hereditary barbers should certify imported pomades at the port."],
        betrayal: ["My modern donors are horrified as I demand medieval whisker laws!"]
      ),
    ],
    "calendar-reform": [
      .radical: ResponseTiers(
        trueBeliever: ["Add a thirteenth month of paid carnival and erase all rent dates!"],
        pivot: ["If we add a month, workers get half of it as a roaring street holiday."],
        betrayal: ["I preached austerity all year, yet tonight I abolish rent in Novembuary!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Standardize thirteen neat 28-day months so every clerk balances on time!"],
        pivot: ["A clean extra Thursday fixes municipal math without confusing the choirs."],
        betrayal: ["My loyalists think I lost my mind proposing tidy calendar spreadsheets!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Add just one leap-Thursday in November and leave the rest alone."],
        pivot: ["Let the accounting guild vote on a half-month pilot next autumn."],
        betrayal: ["Everyone expected fireworks, so I am bravely splitting the calendar!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Twelve months built this republic! Balance the budget, not the almanac!"],
        pivot: ["Keep twelve months and simply extend fiscal filing by three quiet days."],
        betrayal: ["My radical pals are booing as I clutch the old twelve-month ledger!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Burn the modern calendar and tax estates by the lunar harvest bells!"],
        pivot: ["Restore the old saint-day ledger before bureaucrats invent fake weeks."],
        betrayal: ["I am betraying the entire century by demanding medieval harvest bells!"]
      ),
    ],
    "banknote-perfume": [
      .radical: ResponseTiers(
        trueBeliever: ["Money already stinks of greed! Compost the banknotes into lavender!"],
        pivot: ["Scent only hundred-note bills so we can smell tax dodgers at ten paces."],
        betrayal: ["My bankers are fainting as I tell voters to compost their wallets!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Hypoallergenic lavender ink deters forgery and brightens public transit!"],
        pivot: ["Let citizens opt into scented bills at certified post office windows."],
        betrayal: ["Forgive my treachery, base, I suddenly adore regulated floral currency!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Perfume the five-note bills lightly and keep coins gloriously odorless."],
        pivot: ["Run a fragrant pilot in two wards before misting the whole treasury."],
        betrayal: ["My faction wanted drama, so I am bravely negotiating subtle lavender!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Treasury ink should smell of solemn paper, not a boulevard boudoir!"],
        pivot: ["Keep banknotes unscented and spend the mint budget on thicker vaults."],
        betrayal: ["I promised whimsy, yet tonight I am defending dry, odorless ink!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Ditch paper notes altogether! Real nobles carry heavy, scentless gold!"],
        pivot: ["If paper must exist, seal it with beeswax and royal cedar oil."],
        betrayal: ["My progressive base is gasping as I demand heavy gold and beeswax!"]
      ),
    ],
    "debt-balloon-bond": [
      .radical: ResponseTiers(
        trueBeliever: ["Cut the tether ropes and let municipal debt drift into the stratosphere!"],
        pivot: ["Make bondholders climb two hundred rungs before collecting a penny!"],
        betrayal: ["My creditors are panicking as I hand scissors to the balloon crew!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Equip every debt dirigible with safety harnesses and clear interest rates!"
        ],
        pivot: ["Float infrastructure bonds aloft, with elevators for elderly creditors."],
        betrayal: ["I scoffed at regulations, yet now I am inspecting zeppelin ladders!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Tether the debt balloons at roof height so only agile bankers climb."],
        pivot: ["Float half the bonds on dirigibles and keep savings accounts on earth."],
        betrayal: ["My purists are furious at this sensible roof-height debt compromise!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Pay our debts on solid mahogany desks! Stop turning finance into a circus!"
        ],
        pivot: ["Keep bonds earthbound and reserve zeppelins for solemn parade banners."],
        betrayal: ["I mocked stuffed shirts all campaign, yet now I defend mahogany desks!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Ban municipal borrowing! Only the Crown's treasury may issue ledgers!"],
        pivot: ["Let aristocratic patrons underwrite the city from their stone manors."],
        betrayal: ["I just ditched my whole platform to worship stone manors and kings!"]
      ),
    ],
    "triangular-coins": [
      .radical: ResponseTiers(
        trueBeliever: ["Mint razor triangles for bankers' pockets and soft bread tokens for us!"],
        pivot: ["Make large coins pointy so hoarders literally feel their heavy wealth."],
        betrayal: ["My wealthy donors are shrieking as I weaponize their own loose change!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Bevel the triangle edges with union safety specs so tailors stay busy!"],
        pivot: ["Issue rounded triangles for easy tactile sorting by night clerks."],
        betrayal: ["I promised a revolution, and instead I am beveling pocket change!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep dimes round and make only the rare half-crown a blunted triangle."],
        pivot: ["Give tailors a stitching grant while we test octagonal pennies first."],
        betrayal: ["My extremists are booing my cowardly love of blunted triangles!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Round coins have rolled cleanly for centuries! Protect our waistcoats!"],
        pivot: ["Keep standard circles and leave novelty shapes to commemorative medals."],
        betrayal: ["My surrealist base is appalled as I defend boring round nickels!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Strike heavy octagonal sovereigns and punish anyone who clips a corner!"],
        pivot: ["Only the Royal Mint's ancient round dies deserve a citizen's purse."],
        betrayal: ["I sold out my creed to preach ancient royal dies and coin-clipping!"]
      ),
    ],

    // MARK: Impossible Transit
    "clockwork-tram": [
      .radical: ResponseTiers(
        trueBeliever: ["Give the brass conductors Tuesdays off and hand them the tram depot!"],
        pivot: ["Grant soul-repair Tuesdays now, before the streetcars unionize our clocks!"],
        betrayal: ["My factory owners are fainting as I cheer for striking brass robots!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Fund certified oil-and-philosophy Tuesdays with staggered replacement crews!"
        ],
        pivot: ["Arbitrate a half-day Tuesday tune-up so commuters still catch brunch."],
        betrayal: ["I promised fire and brimstone, yet now I am scheduling robot therapy!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Rotate soul repair on alternate Tuesdays so half the trams keep clanging."],
        pivot: ["Offer oiled Tuesdays to senior automatons and review fares in spring."],
        betrayal: ["My base hates middle ground, yet here I am splitting the robot week!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Wind them up on Sunday night! Commuters cannot wait for gears to brood!"],
        pivot: ["Keep trams running daily and schedule oiling strictly after midnight."],
        betrayal: ["I championed every strike until today, when I told gears to get back!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Scrap these impudent tin men and bring back horse-drawn carriages!"],
        pivot: ["Machines have no souls! Put uniformed human coachmen back on the reins."],
        betrayal: ["My futurist voters are sobbing as I demand horse-drawn carriages!"]
      ),
    ],
    "zeppelins-over-opera": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Seize the cargo blimps and turn the opera roof into a free workers' sky-garden!",
          "Shipping barons parking freight over public seats? Pop their gasbags and share the boxes!",
        ],
        pivot: [
          "Bar private freight monopolies from civic roofs and hand airship berths to public transit.",
          "Make cargo magnates pay triple wharfage instead of squatting on the people's opera house!",
        ],
        betrayal: [
          "My opera-box tycoons are choking on their truffles as I seize their midnight blimps!",
          "Forget freight contracts! Turn the gilded roof spire into a free rooftop union terrace!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Keep private freight off public landmarks! Build regulated municipal airship docks instead!",
          "Protect civic arts from corporate noise monopolies with clear zoning and harbor berths!",
        ],
        pivot: [
          "Bar daytime cargo over the opera and steer airships to audited commercial piers.",
          "Require muffled rotors, public safety bonds, and citizen review before any rooftop mooring.",
        ],
        betrayal: [
          "I promised wild sky deregulation, yet here I am drafting a municipal airship zoning code!",
          "My firebrands groan while I regulate dirigible decibels around civic landmarks!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Allow one hushed midnight cargo drop after the final aria and use the fee to fix the roof.",
          "Split the sky: opera owns dusk until eleven, quiet freight rents the spire at 2 AM.",
        ],
        pivot: [
          "Build a mooring mast two blocks over so sopranos and shipping barons stop brawling.",
          "Trial silent midnight berths for ninety days before signing any long-term spire lease.",
        ],
        betrayal: [
          "Both sopranos and shipping moguls hiss at my polite midnight airship noise compromise!",
          "My zealots demanded sky war, and I negotiated a two-block mooring mast!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Lease the spire to private shippers! Commercial docking fees keep the opera off tax rolls!",
          "Private enterprise turns dead rooftop iron into booming harbor trade without a dime of debt!",
        ],
        pivot: [
          "Let private airship lines bid for spire leases while insurers cover every chandelier below.",
          "Unlock commercial freight corridors so our port beats rival cities to market.",
        ],
        betrayal: [
          "My artsy picket line is shrieking as I auction the opera spire to freight barons!",
          "I swore off corporate rooftops all week, yet tonight I am leasing the spire to blimps!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Reserve the opera spire strictly for aristocratic air-yachts and shoot down union balloons!",
          "Common freight barges near Verdi? Only hereditary patrons may moor above the grand dome!",
        ],
        pivot: [
          "Charter exclusive rooftop berths for noble syndicates and clear riffraff out of the skies.",
          "Grant our grandest merchant houses sovereign airspace over every civic spire.",
        ],
        betrayal: [
          "My egalitarian base is fainting as I reserve the opera dome for aristocratic air-yachts!",
          "I betrayed the whole balcony to hand the skyline over to gilded lords!",
        ]
      ),
    ],
    "umbrella-licensing": [
      .radical: ResponseTiers(
        trueBeliever: ["Burn the umbrella permits! Spin your parasol wherever the wind blows!"],
        pivot: ["Only silk-hatted jaywalkers should face ferrule fines, never workers."],
        betrayal: ["My law-and-order donors are choking as I yell to burn umbrella exams!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Free weekend umbrella-signal clinics will halve poked monocles overnight!"],
        pivot: ["Offer voluntary brass-tap lessons and reward polite walkers with rebates."],
        betrayal: ["I mocked nanny rules, yet now I am running parasol-safety workshops!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Require ferrule signals only on rainy rush hours, never on sunny strolls."],
        pivot: ["Skip the exam and post clear sidewalk diagrams at major boulevards."],
        betrayal: ["My purists demand extremes, so I am mediating rainy-day umbrella taps!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Pass the brass ferrule test or stay indoors! Orderly sidewalks save ribs!"],
        pivot: ["License commercial parasols first so grand promenades stay civilized."],
        betrayal: ["I preached total freedom, yet suddenly I am ticketing rogue umbrellas!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Only gentlemen of rank may carry brass-tipped canes on the avenue!"],
        pivot: ["Restore strict promenade etiquette enforced by white-gloved beadles."],
        betrayal: ["My democratic base is stunned as I summon white-gloved beadles!"]
      ),
    ],
    "pneumatic-commuter": [
      .radical: ResponseTiers(
        trueBeliever: ["Fire every citizen downtown for free in velvet tubes! Smash fareboxes!"],
        pivot: ["Build the tubes with public steel so no rail baron tolls our vertigo."],
        betrayal: ["My fiscal hawks are fainting as I promise free pneumatic cannon rides!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Fund velvet commuter tubes with motion-sickness bags and union valves!"],
        pivot: ["Test one suburban line with padded hats before scaling citywide."],
        betrayal: ["I mocked brass tubes all month, yet now I am ordering velvet cushions!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Use pneumatic tubes for urgent parcels first, and brave volunteers second."
        ],
        pivot: ["Cap tube velocity at a gentle whoosh so nobody loses their bowler."],
        betrayal: ["My faction wanted glory, and I offered a gentle, hat-safe whoosh!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Taxpayers are not letters! Stick to sturdy streetcars on honest iron rails!"
        ],
        pivot: ["Let private daredevils fund the brass tubes without one city dime."],
        betrayal: ["I promised wild inventions, yet tonight I am hugging boring streetcars!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["God never meant gentry to travel like stuffed sausages through pipes!"],
        pivot: ["Forbid subterranean whooshing and widen the carriage boulevards."],
        betrayal: ["My modern base is horrified as I curse pipes and praise carriages!"]
      ),
    ],
    "escalator-ferry": [
      .radical: ResponseTiers(
        trueBeliever: ["Build a giant free oak staircase across the bay and sink the tollboats!"],
        pivot: ["Let ferrymen run the gears at double wages so no sailor is stranded."],
        betrayal: ["My harbor captains are furious as I cheer to replace them with stairs!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Install a weatherproof oak escalator with lifeboats bolted to every step!"],
        pivot: ["Pair one sleek harbor escalator with our cleanest electric ferries."],
        betrayal: ["I swore off grand projects, yet now I am designing buoyant stairs!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep the ferries for fog days and run the oak escalator in fair weather."],
        pivot: ["Span only the narrow cove first to see if seagulls chew the steps."],
        betrayal: ["My base hates hedging, yet I am cautiously testing seagull resistance!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Saltwater eats oak gears in a week! Keep our proven harbor ferries!"],
        pivot: ["Upgrade ferry boilers before wasting millions on a soggy staircase."],
        betrayal: ["I demanded bold spectacle, yet tonight I am defending soggy budgets!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["A harbor is crossed by oars and sails, not a moving parlor staircase!"],
        pivot: ["Charter noble bridge tolls instead of this noisy wooden contraption."],
        betrayal: ["I ditched my whole platform to demand oars, sails, and noble tolls!"]
      ),
    ],
    "velvet-trampoline-boulevard": [
      .radical: ResponseTiers(
        trueBeliever: ["Rip up the cobblestones! Let the proletariat bounce over the mansions!"],
        pivot: ["Put velvet springs on worker lanes first so commutes feel like revolt!"],
        betrayal: ["My dignified donors are reeling as I promise proletarian trampolines!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Approve padded bounce lanes with chin-strap grants for every hatmaker!"],
        pivot: ["Install gentle spring-paths in parks with clear altitude speed limits."],
        betrayal: ["I laughed at bouncy streets, yet now I am funding hat chin-straps!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Lay one velvet bounce lane beside a flat sidewalk for stiff knees."],
        pivot: ["Trial bouncy curbs on Sunday mornings before springing the whole avenue."],
        betrayal: ["My zealots want pure chaos, and I am pitching a sensible flat lane!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Granite paving never flung an alderman into a lamp post! Keep stone!"],
        pivot: ["Save velvet for theater seats and repair the cobblestones instead."],
        betrayal: ["I mocked granite yesterday, yet tonight I am kissing the cobblestones!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Bouncing in public is pure degeneracy! Restore solemn carriage gravel!"],
        pivot: ["Ban elastic footwear and keep our avenues dignified and motionless."],
        betrayal: ["My party is gasping as I outlaw fun and praise solemn gravel!"]
      ),
    ],

    // MARK: Public Spectacle
    "gaslamp-curfew": [
      .radical: ResponseTiers(
        trueBeliever: ["Dim every merchant billboard and hand the midnight streets to poets!"],
        pivot: ["Lower the boulevard glare at dusk so workers see the stars again."],
        betrayal: ["My shopkeeper allies are livid as I side with brooding midnight poets!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Install dimmer dials on every lamp so poets and shops share the night!"],
        pivot: ["Give poets dimmed park lanes while keeping busy markets warmly lit."],
        betrayal: ["I promised a grand clash, yet here I am pitching brass dimmer knobs!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Full wattage until nine for merchants, soft twilight after for verses."],
        pivot: ["Alternate bright and dim blocks so nobody trips over a sonnet."],
        betrayal: ["My base wanted a crusade, and I delivered a nine-o'clock dimmer!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Keep the boulevard blazing! Bright shops mean full tills and safe hats!"],
        pivot: ["Maintain full street lighting and let poets buy darker curtains."],
        betrayal: ["I wrote twilight odes all week, yet now I am backing full wattage!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Send both poets and peddlers indoors at sundown by iron curfew bell!"],
        pivot: ["Light only the grand manor squares and snuff the rest at dusk."],
        betrayal: ["My carefree voters are horrified as I ring an iron curfew bell!"]
      ),
    ],
    "monocle-subsidy": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Free brass monocles for every worker so we spot gilded crooks twice as fast!"
        ],
        pivot: ["Tax two-lens spectacles on tycoons to fund free monocles for all."],
        betrayal: ["My austerity crowd is choking as I toss free monocles to the gallery!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A universal optical grant lets every voter read the fine print cleanly!"],
        pivot: ["Subsidize monocles on a sliding scale with free chain-clip fittings."],
        betrayal: ["I mocked subsidies all term, yet suddenly I love universal monocles!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Fund free monocles for first-time voters and discount repairs for all."],
        pivot: ["Offer a modest optical voucher so folks can pick monocles or glasses."],
        betrayal: ["My firebrands are groaning at my polite little optical voucher!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Earn your own brass rim! Taxpayers should not bankroll parlor vanity!"],
        pivot: ["Leave eyewear to private opticians and cut the excise on glass lenses."],
        betrayal: ["I wore three monocles on stage, yet now I am slashing optical aid!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["A monocle is a crest of breeding, not a handout for street urchins!"],
        pivot: ["Reserve gilded monocles for titled citizens and tax common spectacles."],
        betrayal: ["My egalitarian base is fainting as I gatekeep monocles for nobles!"]
      ),
    ],
    "dream-zoning": [
      .radical: ResponseTiers(
        trueBeliever: ["Abolish all zoning! Let surreal daydreams bloom inside every factory!"],
        pivot: ["Declare the entire downtown a protected daydream sanctuary at noon."],
        betrayal: ["My industrial backers are sweating as I legalize factory daydreams!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Create mixed-use daydream parks with licensed benches and soft chimes!"],
        pivot: ["Keep harbor reverie zones open, plus quiet daydream corners uptown."],
        betrayal: ["I mocked dream boards, yet now I am zoning polite reverie benches!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Allow quiet daydreams on lunch breaks and save grand visions for piers."],
        pivot: ["Zone loud surrealism to the harbor while sparing harmless woolgathering."],
        betrayal: ["My extremists are booing my sensible lunch-break daydream rule!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Confine daytime hallucinations to the harbor ward so offices stay sharp!"],
        pivot: ["Keep financial streets brisk and put surrealist salons by the docks."],
        betrayal: ["I preached wild dreams all month, yet now I am herding poets to piers!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Ban daytime dreaming outright! Idle minds breed modern art and ruin!"],
        pivot: ["Fine any commoner caught staring wistfully at clouds before sundown."],
        betrayal: ["My bohemian voters are gasping as I outlaw staring at clouds!"]
      ),
    ],
    "orchestra-foghorns": [
      .radical: ResponseTiers(
        trueBeliever: ["Retune every cargo horn to a roaring workers' anthem at midnight!"],
        pivot: ["Let dockhands pick the harbor chord instead of snobby conductors."],
        betrayal: ["My conservatory donors are weeping as I hand foghorns to dockhands!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Tune the fleet to C minor with civic grants so dusk sounds sublime!"],
        pivot: ["Standardize harbor chords gradually as old brass horns come due."],
        betrayal: ["I mocked arts grants, yet now I am tuning freighters to C minor!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Harmonize passenger liners in C minor and let tugboats honk as needed."],
        pivot: ["Try harmonic foghorns on weekends so captains still warn in storms."],
        betrayal: ["My purists want total symphony, and I am sparing the humble tugboat!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Foghorns prevent shipwrecks, not win applause! Leave maritime pitch alone!"
        ],
        pivot: ["Safety first: keep loud warning blasts and save C minor for concert halls."],
        betrayal: ["I promised a weeping harbor, yet tonight I am defending ugly honks!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Silence the steamers! Bring back grand cathedral bells over the bay!"],
        pivot: ["Only royal flagships should sound brass chords; cargo scows stay mute."],
        betrayal: ["My modern base is baffled as I ban steam horns for cathedral bells!"]
      ),
    ],
    "statue-rotation": [
      .radical: ResponseTiers(
        trueBeliever: ["Spin the bronze pompous fools every Tuesday, or melt them into soup pots!"],
        pivot: ["Let neighborhood raffles aim every statue away from snooty parlors."],
        betrayal: ["My heritage donors are fainting as I put bronze generals on turntables!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Install greased brass turntables so every ward gets a fair weekly view!"],
        pivot: ["Rotate newer civic busts by lottery while keeping landmarks steady."],
        betrayal: ["I scoffed at statue lotteries, yet now I am greasing the pedestals!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Spin the statues once a season instead of dizzying pigeons every week."],
        pivot: ["Try a rotating plinth in Central Square before touching the avenues."],
        betrayal: ["My zealots want weekly dizziness, and I offered a polite seasonal turn!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Founders face the boulevard for a reason! Stop treating granite like roulette!"
        ],
        pivot: ["Bolting statues down saves grease, cranes, and civic dignity."],
        betrayal: ["I promised kinetic art, yet tonight I am bolting bronze boots down!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Every statue must face the Old Palace forever, as providence decreed!"],
        pivot: ["Punish anyone who dares spin a noble ancestor for cheap amusement."],
        betrayal: ["My playful voters are stunned as I point every statue at the Palace!"]
      ),
    ],
    "kazoo-sneeze-fanfare": [
      .radical: ResponseTiers(
        trueBeliever: ["Pass out free brass kazoos and drown out the snobs in the royal box!"],
        pivot: ["Let gallery seats honk freely while silk boxes learn to tolerate lungs."],
        betrayal: ["My etiquette club is gasping as I arm the balcony with loud kazoos!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Issue sanitized pocket kazoos at the coat check for crisp acoustic cues!"],
        pivot: ["Encourage gentle kazoo trills in grand halls with optional mute-caps."],
        betrayal: ["I hated theater rules, yet now I am sanitizing civic sneeze kazoos!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Require kazoo fanfares during solos, and let folks sneeze plain at intermission."
        ],
        pivot: ["Set aside one kazoo-free balcony so quiet coughers have a refuge."],
        betrayal: ["My purists demand pure brass, yet I am building a quiet sneeze zone!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["A clean linen handkerchief beats a tin kazoo! Stop this acoustic farce!"],
        pivot: ["Leave manners to ushers instead of legislating pocket noisemakers."],
        betrayal: ["I led a kazoo parade yesterday, yet now I am preaching handkerchiefs!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Ban anyone with a sniffle from the theater and confiscate all kazoos!"],
        pivot: ["Common noise ruins high art; restore silent, gloved gallery discipline."],
        betrayal: ["My rowdy base is appalled as I outlaw sneezes and kazoos alike!"]
      ),
    ],

    // MARK: Parlor Bureaucracy
    "telegraph-censorship": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash corporate wire monopolies and wire revolutionary poetry free from every hall!",
          "Taxing fiery adverbs? Abolish state wiretaps and hand every telegraph key to workers!",
        ],
        pivot: [
          "Scrap sedition speech-taxes immediately and tax gilded stock tickers instead!",
          "Keep political wires wide open and charge monopolists double for lobbyist cables.",
        ],
        betrayal: [
          "My court censors are choking on their wigs as I legalize wildly seditious adverbs!",
          "Forget wire discipline! Flood every provincial key with untaxed radical adjectives!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Strike down the adverb tax! Constitutional free speech protects even melodramatic prose!",
          "Magistrates have zero business billing citizens for spirited dissent across public wires!",
        ],
        pivot: [
          "Keep political grammar 100% tax-free and enforce neutral common-carrier wire rates.",
          "Defend civil liberties on every telegraph line while banning arbitrary clerk censorship.",
        ],
        betrayal: [
          "I promised wild bonfires, yet here I am citing common-carrier civil-liberties statutes!",
          "My firebrands yawn as I dismantle the adverb tax with a crisp free-speech brief!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Keep political telegrams untaxed and levy flat word rates on bloated commercial hype.",
          "Give every citizen three free dramatic adverbs before standard wire tariffs apply.",
        ],
        pivot: [
          "Ban courts from taxing opinions while letting postmasters curb bucket-shop stock-touting.",
          "Charge cleanly by word count so neither censors nor windbags hijack the wires.",
        ],
        betrayal: [
          "Both poets and magistrates glare at my polite word-count neutrality rule!",
          "My base wanted a revolution, and I handed them a flat telegraph rate card!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Reckless incendiary wires rattle markets and stir street mobs! Fine seditious hype!",
          "Orderly commerce requires sober public wires, not rabble-rousers wiring arsonist adverbs!",
        ],
        pivot: [
          "Let courts penalize reckless agitation on public lines while keeping trade cables swift.",
          "Uphold civil decorum and bill inflammatory wire hoaxes that panic honest merchants.",
        ],
        betrayal: [
          "My bohemian pals are shrieking as I hand telegraph clerks an adverb-fine ledger!",
          "I defended spicy grammar all week, yet tonight I am taxing inflammatory modifiers!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Silence rebellious wires outright! Jail any scribbler transmitting subversive adverbs!",
          "Seize the telegraph keys for the state! Only loyal edicts travel faster than a horse!",
        ],
        pivot: [
          "Restrict provincial wires to approved civic notices and outlaw insolent modifiers.",
          "An iron realm never lets street agitators wire mockery across sovereign lines.",
        ],
        betrayal: [
          "My free-press voters are fainting as I padlock every telegraph office in town!",
          "I burned my free-speech banner to arrest clerks for unauthorized adjectives!",
        ]
      ),
    ],
    "phantom-census": [
      .radical: ResponseTiers(
        trueBeliever: ["Smash the gilded parlor mirrors! Only living workers deserve a ballot!"],
        pivot: ["Count zero reflections and redistribute parlor seats to crowded wards!"],
        betrayal: ["My parlor landlords are screaming as I throw out their mirror voters!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Send certified census takers with velvet drapes to cover every glass!"],
        pivot: ["Count mirrors only for lamp-tax brackets, never for parliamentary seats."],
        betrayal: ["I mocked census clerks, yet now I am issuing official mirror drapes!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Count full-length mirrors as zero voters and handheld compacts as decor."],
        pivot: ["Audit parlor halls twice so neither vanity nor undercounts distort seats."],
        betrayal: ["My radicals wanted shattered glass, and I offered a polite mirror audit!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Reflections pay no taxes and cast no ballots! Count solid citizens only!"],
        pivot: ["Keep the traditional hearth roll and ignore every parlor looking-glass."],
        betrayal: ["I defended parlor illusions yesterday, yet now I demand solid heads!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["A grand ancestral portrait gallery deserves triple votes over commoners!"],
        pivot: ["If mirrors stay, let estate acreage outweigh mere parlor reflections."],
        betrayal: ["My voters are fainting as I award votes to ancestral oil paintings!"]
      ),
    ],
    "espresso-ration": [
      .radical: ResponseTiers(
        trueBeliever: ["Pour bottomless espresso for the people and unplug the filibuster bell!"],
        pivot: ["Ration chamber coffee only for landlords; union speakers get double shots!"],
        betrayal: ["My sleepy caucus is panicking as I demand endless revolutionary steam!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Cap floor espresso at two demitasses per bill with metered steam valves!"],
        pivot: ["Pair reasonable espresso rations with fair speaking clocks for every seat."],
        betrayal: ["I vowed never to touch coffee, yet now I am metering parliamentary steam!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Allow full espresso until sunset and switch the chamber to tea at dusk."],
        pivot: ["Limit steam pressure on marathon speeches without starving tired clerks."],
        betrayal: ["My extremists are booing my sensible switch to evening chamomile!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Defend the sacred filibuster! No bureaucrat shall ration a senator's cup!"],
        pivot: ["Keep espresso flowing freely and curb abuse through proper floor rules."],
        betrayal: ["I blasted caffeine all week, yet tonight I am hugging the espresso pot!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Ban jittery foreign steam-beans! Real statesmen debate over vintage port!"],
        pivot: ["Close the brass coffee bar and restore solemn, silent council decrees."],
        betrayal: ["My coffeehouse base is gasping as I swap espresso for vintage port!"]
      ),
    ],
    "phonograph-ballot": [
      .radical: ResponseTiers(
        trueBeliever: ["Let the whole street chorus belt their votes into giant brass horns!"],
        pivot: ["Record sung ballots free in every union hall so nobody buys silence."],
        betrayal: ["My solemn clerks are weeping as I turn election day into a choir riot!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Approve wax-cylinder ballots with certified acoustics and lyric sheets!"],
        pivot: ["Offer singing booths alongside paper slips for voters with sore throats."],
        betrayal: ["I mocked brass horns all month, yet now I am printing civic sheet music!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Allow sung ballots at noon sharp, and plain paper pencils all afternoon."],
        pivot: ["Test phonograph voting in local arts boards before parliament tries it."],
        betrayal: ["My purists hate splitting the bill, yet here I am pairing horns and ink!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Ballots belong in ink and locked wood boxes, not melting wax cylinders!"],
        pivot: ["Keep paper tallies binding and save brass horns for victory parades."],
        betrayal: ["I sang my whole campaign, yet tonight I demand silent paper slips!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish noisy public balloting! Restore quiet voice votes by landed peers!"
        ],
        pivot: ["Wax horns invite vulgar ditties; keep elections hushed and aristocratic."],
        betrayal: ["My popular base is stunned as I ban singing for landed voice votes!"]
      ),
    ],
    "pigeon-post": [
      .radical: ResponseTiers(
        trueBeliever: ["Grant the carrier pigeons full union pensions and fire the ministers!"],
        pivot: ["Keep the birds flying free while stripping stuffed clerks of roof perks."],
        betrayal: ["My bureaucrats are fainting as I negotiate pensions with rooftop birds!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Modernize the Pigeon Ministry with banded flight logs and rooftop lofts!"],
        pivot: ["Grant limited dispatch immunity while auditing every ounce of birdseed."],
        betrayal: ["I promised to axe the ministry, yet now I am upgrading pigeon lofts!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep the pigeons for urgent rooftop notes and give clerks plain mailbags."],
        pivot: ["Grant immunity only to on-duty birds wearing stamped brass leg-rings."],
        betrayal: ["My zealots want feathers flying, and I offered stamped brass leg-rings!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Abolish the Pigeon Ministry! No bird should outrank a sworn postman!"],
        pivot: ["Cut the bloated seed budget and transfer dispatches to regular couriers."],
        betrayal: ["I hugged carrier pigeons all week, yet tonight I am firing the flock!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Elevate the Royal Pigeonry to a Duchy and bow when a bird glides past!"],
        pivot: ["Protect the ancient rooftop charters from meddling modern abolitionists."],
        betrayal: ["My reformers are horrified as I crown the pigeons a hereditary duchy!"]
      ),
    ],
    "tuba-sigh-tax": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Hand the whole public gallery brass tubas to drown out billionaire filibusters!",
          "Fining loud sighs while crooks loot the floor? Blast trombones until every whip bolts!",
        ],
        pivot: [
          "Outlaw gag fines on floor dissent and fine absentee aristocrats instead!",
          "Workers can groan as loud as foghorns whenever oligarchs dodge the budget!",
        ],
        betrayal: [
          "My dignified elders are trembling as I pass out free tubas to the angry gallery!",
          "Forget chamber hush! Bring a twelve-piece brass band straight onto the senate floor!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Ban party whips from weaponizing acoustic fines to gag minority floor opposition!",
          "Open democracy protects noisy dissent! Toss the clerks' brass silencing horns today!",
        ],
        pivot: [
          "Replace partisan sigh fines with fair, non-partisan speaking clocks for every caucus.",
          "Protect parliamentary speech rights so whips never fine rivals out of the chamber.",
        ],
        betrayal: [
          "I promised acoustic chaos, yet here I am drafting a fair non-partisan floor-clock rule!",
          "My radicals sigh as I outlaw sigh fines via a tidy parliamentary-rights statute!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Give each senator two free theatrical groans and settle rowdy brawls with the gavel.",
          "Skip the tuba meters; a polite five-minute speaking clock keeps debate civil enough.",
        ],
        pivot: [
          "Keep whips' acoustic horns in the closet unless someone literally brings a foghorn.",
          "Balance lively dissent with plain chamber courtesy without fining human lungs.",
        ],
        betrayal: [
          "Both loudmouths and whips boo my polite two-groan parliamentary allowance!",
          "My fiery base wanted blood, and I handed them a sensible speaking stopwatch!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Enforce strict chamber decorum! Fine juvenile floor histrionics so real bills pass!",
          "Parliament is a solemn hall of law, not a rowdy vaudeville pit for barnyard groans!",
        ],
        pivot: [
          "Back the Speaker's authority to levy crisp decorum fines on deliberate disruption.",
          "Keep brass standards sharp so theatrical obstruction never hijacks the budget.",
        ],
        betrayal: [
          "My rowdy street crew is booing as I arm parliamentary whips with sigh-fine books!",
          "I groaned like a foghorn all term, yet tonight I am fining theatrical floor sighs!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Muzzle insolent commoners completely! Fine anyone breathing audibly while lords speak!",
          "Opposition groans are veiled mutiny! Eject every noisy upstart straight into the alley!",
        ],
        pivot: [
          "Restore marble silence in the chamber and strip floor rights from disruptive plebeians.",
          "Let the whip's brass horn silence every irreverent tongue before it finishes a sigh.",
        ],
        betrayal: [
          "My rowdy voters are gasping as I outlaw audible breathing during noble speeches!",
          "I ditched street protest to cheer iron parliamentary muzzles and marble silence!",
        ]
      ),
    ],

    // MARK: Celestial Customs
    "eclipse-toll": [
      .radical: ResponseTiers(
        trueBeliever: [
          "The sky belongs to everybody! Smash the toll booths and hand out free smoked glass!",
          "Billing workers to watch the sun vanish? Seize the port gates and tax penthouse roofs!",
        ],
        pivot: [
          "Abolish sky customs on street crowds and bill only private champagne viewing decks!",
          "Tear down the eclipse tollgates; nobody owns shadow and moonlight!",
        ],
        betrayal: [
          "My customs chiefs are hyperventilating as I sledgehammer their eclipse tollbooths!",
          "Forget harbor duties! Hand every dockhand free smoked glass and storm the roof!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Reject arbitrary sky tolls! Keep totality free and fund public science telescopes cleanly!",
          "Borders do not reach the stratosphere! End silly port levies on shared celestial events!",
        ],
        pivot: [
          "Keep eclipse viewing 100% toll-free and sign open scientific treaties with rival ports.",
          "Pass out free eye shields through public schools instead of hassling crowds with stamps.",
        ],
        betrayal: [
          "I promised wild rooftop riots, yet I drafted a crisp Open-Skies Science Treaty!",
          "My radicals yawn as I abolish sky tolls via a multilateral astronomy charter!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Keep streets and parks completely toll-free; license only commercial rooftop stands.",
          "Skip customs stamps on eyeballs and collect normal vendor fees from glass peddlers.",
        ],
        pivot: [
          "Charge zero viewing duty while letting the port sell optional souvenir eclipse stamps.",
          "Keep borders on the ground and let citizens watch totality without a clerk hovering.",
        ],
        betrayal: [
          "Both border hawks and sky rebels groan at my humble street-vendor fee split!",
          "My base wanted fireworks, and I negotiated optional commemorative ink stamps!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Sovereign airspace pays its upkeep! Stamp smoked-glass imports and protect local guilds!",
          "Foreign lens peddlers flood our piers every eclipse; collect fair customs duty at port!",
        ],
        pivot: [
          "Enforce orderly port tariffs on imported viewing gear to balance the harbor ledger.",
          "Collect a modest border viewing fee from foreign tourists crowding our waterfront.",
        ],
        betrayal: [
          "My open-sky pals are choking as I stamp every eclipse lens at the harbor wall!",
          "I mocked customs clerks all week, yet tonight I am taxing foreign totality tourists!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Only the Royal Astronomer may view an eclipse! Bolt every commoner's shutters tight!",
          "Seal the piers and levy a Crown Omen Tithe before foreign stardust spooks the realm!",
        ],
        pivot: [
          "Post armed wardens on every roof and reserve celestial omens strictly for titled peers.",
          "Impose punitive sky duties on alien astronomers trespassing near our sovereign horizon.",
        ],
        betrayal: [
          "My free-sky base is stunned as I nail every citizen's shutters shut for totality!",
          "I abandoned open horizons to collect a feudal Crown Omen Tithe at bayonet point!",
        ]
      ),
    ],
    "moonlight-excise": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Taxing moonlight is gilded robbery! Abolish port tariffs and share the silver sky free!",
          "Protectionist bosses metering moonbeams? Torch the customs ledgers and open the piers!",
        ],
        pivot: [
          "Exempt tenement roofs forever and tax only monopolist glass-domed palace spas!",
          "Replace petty tariff wars with international workers' solidarity across every sea!",
        ],
        betrayal: [
          "My tariff wardens are weeping as I declare international moonbeams 100% duty-free!",
          "Forget harbor walls! Smash the customs scales and drown the city in free silver light!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Strike down absurd moonlight tariffs! Open trade and shared skies beat port paranoia!",
          "Free cultural and commercial exchange thrives when customs stops harassing nature itself!",
        ],
        pivot: [
          "Keep cross-border skies duty-free under a clean reciprocal maritime trade treaty.",
          "Reject protectionist moonbeam taxes and invest in modern port efficiency instead.",
        ],
        betrayal: [
          "I cheered wild smuggling yesterday, yet today I am negotiating a clean maritime treaty!",
          "My radicals roll their eyes at my textbook reciprocal free-trade moonlight pact!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Tax only bulk commercial bottled-moonlight crates, never beams landing on rooftops.",
          "Keep standard port customs calm and skip measuring silver light with brass buckets.",
        ],
        pivot: [
          "Apply normal freight duties to rival luxury imports while leaving the night sky untaxed.",
          "Run a joint port committee before slapping punitive levies on foreign moonshine.",
        ],
        betrayal: [
          "Both free-traders and hawks sigh at my sensible bottled-vs-unbottled moonlight split!",
          "My base wanted drama, and I drafted a calm cargo-manifest clarification!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Foreign lunar beams undercut our domestic gaslamp guilds! Levy a stout harbor tariff!",
          "Strong customs duties shield homegrown candle makers from cheap imported moonshine!",
        ],
        pivot: [
          "Enforce protective port tariffs on rival celestial goods to defend local payrolls.",
          "Keep our harbor treasury flush by taxing every luxury silver beam crossing the pier.",
        ],
        betrayal: [
          "My free-market friends are gasping as I slap a 50% customs tariff on foreign moonlight!",
          "I mocked protectionists all month, yet tonight I am shielding domestic gaslamp guilds!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "All nocturnal glow over our waters is Crown property! Tax alien moonlight at 200%!",
          "Erect blackout border curtains along the coast! Patriots burn stout native tallow!",
        ],
        pivot: [
          "Grant hereditary harbor lords sole monopoly to confiscate untaxed foreign moonbeams.",
          "Seal every pier against rival silver light and punish smugglers with iron chains.",
        ],
        betrayal: [
          "My open-border base is fainting as I erect blackout walls against foreign moonlight!",
          "I ditched internationalism to declare the night sky exclusive Crown property!",
        ]
      ),
    ],
    "comet-quarantine": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Open the skies and waltz wildly in the stardust! Xenophobic quarantines kill joy!",
          "Fourteen days locked down over 'unpatriotic waltzes'? Fire the customs spies and dance!",
        ],
        pivot: [
          "Quarantine paranoid border hawks instead and let every neighborhood waltz at dusk!",
          "Tear down fearmongering sky barriers and welcome foreign comet dust with open arms!",
        ],
        betrayal: [
          "My panicked customs pals are clutching their chests as I lead a stardust street waltz!",
          "Forget fourteen-day lockdowns! Open the gates and spin in alien comet sparkles!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Base sky policy on real astronomy, never xenophobic panic over foreign waltz dust!",
          "Reject arbitrary border quarantines! Open scientific exchange beats customs hysteria!",
        ],
        pivot: [
          "Let independent astronomers verify comet safety in an hour instead of 14-day border bans.",
          "End fear-driven sky detentions and protect free cross-border cultural festivals.",
        ],
        betrayal: [
          "I promised wild comet riots, yet here I am citing peer-reviewed astronomy protocols!",
          "My firebrands groan at my calm, science-backed rejection of border waltz panic!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Run a quick 24-hour dust test at the observatory without shutting down parlor dances.",
          "Check incoming ships normally and skip quarantining the entire solar system for two weeks.",
        ],
        pivot: [
          "Post sensible evening advisories while keeping borders and ballrooms open as usual.",
          "Split the difference: test bright tail samples, ban zero citizens from waltzing.",
        ],
        betrayal: [
          "Both dancers and border hawks glare at my polite 24-hour observatory swab!",
          "My zealots demanded spectacle, and I ordered a calm evening dust advisory!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Enforce the full fourteen-day border quarantine! Reckless foreign waltzes wreck order!",
          "Prudent border screening protects domestic poise before alien stardust floods the port!",
        ],
        pivot: [
          "Keep foreign comet cargo sealed at the pier until sober customs doctors clear the air.",
          "Better fourteen cautious days at port than unvetted foreign fever on our avenues.",
        ],
        betrayal: [
          "My carefree jazz crowd is booing as I slam a fourteen-day quarantine on the harbor!",
          "I waltzed in comet dust all week, yet tonight I am sealing every pier for two weeks!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Foreign comets are decadent omens! Bolt the city gates and outlaw three-quarter time!",
          "Quarantine the entire sky for a month and fire coastal mortars at every passing tail!",
        ],
        pivot: [
          "Seal every border against alien stardust and march suspicious dancers straight to jail.",
          "An iron nation never lets foreign space dust corrupt its ancestral march tempo.",
        ],
        betrayal: [
          "My joyful base is gasping as I bar the city gates and outlaw foreign waltzing!",
          "I torched free skies to bombard passing comets with patriotic harbor mortars!",
        ]
      ),
    ],
    "cloud-anchorage": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Invoice a passing cloud? Torch the harbor manifests and let rain fall border-free!",
          "Border guards taxing drifting cumulus? Abolish customs tolls and soak the smokestacks!",
        ],
        pivot: [
          "Fine billionaire coal plumes instead of billing honest rainclouds drifting off the bay!",
          "End absurd border shakedowns on weather and open the harbor to every flag!",
        ],
        betrayal: [
          "My harbor masters are apoplectic as I shred every fluffy cloud tariff on the pier!",
          "Forget port fees! Let foreign rainclouds park free over every mansion roof!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Outlaw bogus cloud tariffs! Sign clean cross-border weather treaties instead of tolls!",
          "Customs exists for real trade rules, never harassing cumulus clouds for port manifests!",
        ],
        pivot: [
          "Share open international weather charts and waive every absurd coastal shade duty.",
          "Keep maritime trade predictable by dropping theatrical sky-anchorage shakedowns.",
        ],
        betrayal: [
          "I promised to burn the customhouse, yet I drafted a crisp Cross-Border Weather Pact!",
          "My radicals yawn as I cancel cloud tariffs via multilateral maritime law!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Let ordinary rainclouds drift free; log only monster fogbanks blocking ship channels.",
          "Skip billing fluffy puffs and focus port manifests strictly on real cargo tonnage.",
        ],
        pivot: [
          "Give harbor clouds a generous free-drift window and bill only commercial rainmakers.",
          "Keep border checks focused on actual hulls without turning customs into a circus.",
        ],
        betrayal: [
          "Both border hawks and sky rebels groan at my humble cargo-only manifest truce!",
          "My crowd wanted chaos, and I calmly exempted ordinary afternoon cumulus!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "No foreign cloud loiters past noon without paying fair coastal wharfage to our port!",
          "Firm border manifests protect sovereign airspace and keep harbor revenues rock-solid!",
        ],
        pivot: [
          "Enforce brisk anchorage fees on lingering foreign weather banks blocking trade lanes.",
          "Every vessel and stormcloud using our harbor waters must file papers and pay dues.",
        ],
        betrayal: [
          "My free-sky friends are choking as I slap coastal wharfage bills on foreign clouds!",
          "I mocked customs red tape all term, yet suddenly I am ticketing loitering cumulus!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Only clouds flying the Admiral's pennant may anchor here! Blast alien cumulus to sea!",
          "Seal our sovereign skyline with coastal flak! Foreign rain is an act of border trespass!",
        ],
        pivot: [
          "Drive unflagged clouds back beyond the three-mile line with patriotic cannon volleys.",
          "No rival empire's fog shall cast a shadow over our proud docks without royal tribute.",
        ],
        betrayal: [
          "My peaceful voters are stunned as I open coastal cannon fire on foreign rainclouds!",
          "I tossed aside open borders to demand naval pennants on every harbor cloud!",
        ]
      ),
    ],
    "aurora-permit": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Shred the passport ribbons! Let wild northern lights riot border-free over every roof!",
          "Making the sky clear customs inspection? Burn the border gates and dance in green fire!",
        ],
        pivot: [
          "Abolish sky entry papers and spend customs wages on free tenement observatory roofs!",
          "No state clerk gets to stamp a passport on the solar wind!",
        ],
        betrayal: [
          "My border wardens are choking as I cheer unlicensed northern lights blazing overhead!",
          "Forget sovereignty ribbons! Tear up the sky passports and let the heavens riot!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Reject xenophobic sky passports! Open borders and shared science beat ribbon paranoia!",
          "A modern republic welcomes northern lights freely instead of harassing the stratosphere!",
        ],
        pivot: [
          "Scrap arbitrary aurora entry stamps and coordinate clean solar forecasts internationally.",
          "Keep customs focused on lawful commerce, never stamping ribbons onto polar light shows.",
        ],
        betrayal: [
          "I vowed to storm the border fence, yet I wrote an Open Polar-Science Resolution!",
          "My wild base sighs as I repeal sky ribbons through a calm diplomatic treaty!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Skip nightly sky passports; simply log major magnetic storms that rattle ship compasses.",
          "Let green auroras shimmer free and keep customs officers down at the actual docks.",
        ],
        pivot: [
          "Post one seasonal navigation notice instead of stamping individual midnight light ribbons.",
          "Balance maritime compass safety with common sense: zero border forms for sunlight.",
        ],
        betrayal: [
          "Both hawks and dreamers boo my sensible compass-safety navigation notice!",
          "My crowd wanted cosmic war, and I cut nightly sky paperwork to one logbook!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Countersign every foreign shimmer! Unvetted northern lights spook horses and mock law!",
          "Sovereign borders run from bedrock to starlight! Keep firm port inspection on every glow!",
        ],
        pivot: [
          "Maintain an orderly customs ribbon registry so nocturnal displays respect our borders.",
          "Strong border vigilance means nothing foreign crosses our horizon without clearance.",
        ],
        betrayal: [
          "My starry-eyed crowd is shrieking as I stamp customs ribbons onto every northern light!",
          "I praised untamed skies yesterday, yet tonight I am ticketing foreign auroras at port!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "The sky shimmers ONLY by royal decree on coronation nights! Black out alien auroras!",
          "Unstamped polar fire is foreign subversion! Confiscate telescopes and guard the roof!",
        ],
        pivot: [
          "Ban unapproved foreign sky displays and enforce strict blackout curfews across the coast.",
          "No alien solar curtain shall dazzle our citizens without an imperial wax seal.",
        ],
        betrayal: [
          "My dreamers are horrified as I ban every aurora except on royal coronation nights!",
          "I betrayed open horizons to enforce imperial blackout curtains against polar light!",
        ]
      ),
    ],
    "shooting-star-deposit": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash the imperial wish tax! Every worker gets free meteors and zero customs bonds!",
          "Billing fire-escape wishes as 'cross-border imports'? Torch the customs house tonight!",
        ],
        pivot: [
          "Tax tycoon rooftop yachts for wishes and keep every tenement skylight 100% bond-free!",
          "Abolish predatory harbor duties on falling stars and open every border wide!",
        ],
        betrayal: [
          "My customs auditors are sobbing as I abolish every brass meteor-wishing bond!",
          "Forget harbor duties! Hand every street kid a free handful of untaxed shooting stars!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Abolish absurd meteor bonds! Free cross-border wonder never owes an imperial toll!",
          "Customs auditors have zero right taxing private wishes or policing falling space dust!",
        ],
        pivot: [
          "End arbitrary celestial customs fees and sign open astronomical-access agreements.",
          "Keep wishing completely bond-free and fund city parks honestly through fair taxes.",
        ],
        betrayal: [
          "I promised to smash the vaults, yet I drafted a crisp Open-Skies Taxpayer Charter!",
          "My radicals groan at my civilized repeal of cross-border meteor customs bonds!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Keep personal wishes completely free; bond only commercial meteorite salvage ships.",
          "Drop individual sky deposits and apply normal customs strictly to landed space iron.",
        ],
        pivot: [
          "Skip taxing rooftop wishes and collect standard salvage duties if a rock actually hits.",
          "Keep harbor audits practical: real cargo pays, midnight daydreams stroll free.",
        ],
        betrayal: [
          "Both empire hawks and stargazers yawn at my meteorite-salvage-only customs split!",
          "My base wanted fireworks, and I quietly exempted private wishes from port duty!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "No brass customs bond, no foreign meteor wish! Sovereign duties start at the horizon!",
          "Cross-border wishes dodge fair harbor revenue! Enforce orderly deposits on every pier!",
        ],
        pivot: [
          "Keep the customs ledger balanced with a crisp refundable bond on foreign celestial trade.",
          "Firm border accounting prevents smugglers from hiding luxury imports under wish tags.",
        ],
        betrayal: [
          "My carefree stargazers are gasping as I demand brass customs bonds for every wish!",
          "I wished on free stars all week, yet tonight I am auditing cross-border meteors!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Commoners wishing on foreign meteors? Reserve every falling star for titled peers!",
          "Seize all cross-border starlight for the Crown and jail unlicensed rooftop wishers!",
        ],
        pivot: [
          "Require an imperial heraldic seal and heavy border tribute before petitioning the sky.",
          "Only noble houses of pedigree hold charter rights to sovereign celestial omens.",
        ],
        betrayal: [
          "My voters are fainting as I reserve falling stars exclusively for hereditary peers!",
          "I sold out the street crowd to enforce Crown monopolies on every shooting star!",
        ]
      ),
    ],
    "accordion-interest-rates": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash the bankers' brass bellows! Socialize credit and set zero interest for workers!",
          "Squeezing borrowers to a banker's waltz? Seize the central bank and cancel usury!",
        ],
        pivot: [
          "Put worker credit unions in charge of the treasury bellows instead of gilded vaults!",
          "Freeze predatory loan rates immediately and pump public credit straight to neighborhoods!",
        ],
        betrayal: [
          "My central bankers are fainting as I hand the interest-rate bellows to angry debtors!",
          "Forget banker independence! Cancel every loan note and play a zero-percent street jig!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Keep an independent expert bellows that pumps credit in slumps and cools wild bubbles!",
          "Counter-cyclical central banking beats gold-standard panic every time, brass reeds or not!",
        ],
        pivot: [
          "Publish transparent minutes before every accordion squeeze so shops can plan cleanly.",
          "Pair responsive interest management with strict bank oversight and deposit insurance.",
        ],
        betrayal: [
          "I promised wild monetary arson, yet here I am defending independent central-bank minutes!",
          "My firebrands groan while I praise textbook counter-cyclical accordion rate policy!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Nudge the bellows one quiet semitone a quarter and spare borrowers sudden whiplash.",
          "Keep interest moves small, predictable, and boring so neither savers nor debtors panic.",
        ],
        pivot: [
          "Set a narrow brass corridor so rates never scream too high or collapse overnight.",
          "Let a bipartisan monetary board keep the treasury waltz strictly slow and steady.",
        ],
        betrayal: [
          "Both goldbugs and radicals hiss at my polite quarterly half-semitone compromise!",
          "My base wanted drama, and I proposed a sleepy central-bank interest corridor!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Sound money is no jazz polka! Bind rates to strict hard-money rules, not state whims!",
          "Politicians pumping credit accordions breed ruinous inflation! Defend thrifty savers!",
        ],
        pivot: [
          "Tie interest strictly to balanced budgets and bullion reserves instead of brass gimmicks.",
          "Keep the central bank quiet, restrained, and firmly anchored against easy-money bloat.",
        ],
        betrayal: [
          "My easy-credit friends are choking as I lock interest rates to stern hard-money rules!",
          "I cheered loose bellows yesterday, yet tonight I am defending thrifty savers' gold!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish paper credit and smash the minstrel bank! Return to heavy Crown gold bullion!",
          "Only sovereign royal decrees and hereditary lending houses should command the mint!",
        ],
        pivot: [
          "Confiscate paper lending schemes and enforce austere bullion discipline across all wards.",
          "Let spendthrift debtors face the ledger without central-bank mercy or musical tricks.",
        ],
        betrayal: [
          "My modern voters are stunned as I abolish paper credit for feudal gold bullion!",
          "I ditched modern finance to hand the mint straight back to hereditary bullion houses!",
        ]
      ),
    ],
    "velvet-tax-receipts": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Tycoons eating their own fraud? Seize their estates and audit every yacht down to the rivets!",
          "Jail billionaires who chew up tax proof! Confiscate hidden wealth and burn every loophole!",
        ],
        pivot: [
          "Ban edible corporate receipts immediately and force millionaires to open every ledger!",
          "Give workers simple tax relief while strapping wealthy dodgers to public audit boards!",
        ],
        betrayal: [
          "My millionaire donors are gagging on licorice as I seize their offshore trust ledgers!",
          "Forget sweet write-offs! Confiscate every yacht belonging to a receipt-chewing baron!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Outlaw edible tax receipts today! Mandate indelible duplicate ink and real Treasury audits!",
          "Stopping wealthy tax dodgers takes strict public filings and funded auditors, not candy!",
        ],
        pivot: [
          "Print binding tax returns on fireproof linen and fund forensic clerks to catch cheaters.",
          "Close the licorice loophole cleanly so every tycoon pays their full progressive bracket.",
        ],
        betrayal: [
          "I mocked dull paperwork all week, yet tonight I am mandating duplicate indelible ink!",
          "My wild crowd yawns as I draft a crisp Anti-Confectionery Tax Compliance Act!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Hand out licorice mints at the clerk desk, but print real receipts on boring paper.",
          "Keep candy for tiny parking fines and enforce plain stamped parchment on real wealth.",
        ],
        pivot: [
          "Require carbon-paper backups at the treasury so chewing your copy fools nobody.",
          "Simplify filing forms cleanly without letting clever barons snack away their taxes.",
        ],
        betrayal: [
          "Both tycoons and auditors roll their eyes at my polite carbon-copy receipt fix!",
          "My base wanted a bonfire, and I handed them indelible treasury carbon paper!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Slash bloated tax codes and audit harassment! Lower flat rates end clever dodging fast!",
          "Keep receipts on plain paper, cut tax complexity in half, and stop hounding job creators!",
        ],
        pivot: [
          "Ditch silly novelty receipts AND trim intrusive treasury squads choking honest shops.",
          "A lean, low-rate tax roll needs fewer auditors and zero candy gimmicks.",
        ],
        betrayal: [
          "My tax-hawk caucus is gasping as I slash audit squads and flatten corporate tax tiers!",
          "I begged for more auditors yesterday, yet tonight I am cutting the whole tax roll!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Noble patrons answer to no petty clerk! Let lords chew their stubs while plebs pay!",
          "Hammer commoners' tax bills into lead plates and grant hereditary houses audit immunity!",
        ],
        pivot: [
          "Shield grand estates from insolent treasury inspectors and collect dues from the docks.",
          "A lord's contribution is voluntary honor, never a candy stub weighed by jealous clerks.",
        ],
        betrayal: [
          "My populist voters are shrieking as I grant hereditary lords total tax-audit immunity!",
          "I betrayed the whole ledger to hammer plebeian bills in lead while barons snack free!",
        ]
      ),
    ],
    "monogrammed-nickel": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Melt the mayor's smug winking face! Stamp public credit with a worker's clenched wrench!",
          "Mocking poor savers while oligarchs hoard vaults? Tax idle mansions and mint people's scrip!",
        ],
        pivot: [
          "Spend mint budgets on worker wages, not vanity coins winking at hungry renters!",
          "Put dockhands on our metal and fund neighborhood co-ops instead of city-hall ego!",
        ],
        betrayal: [
          "My city-hall buddies are turning pale as I melt down the mayor's winking vanity nickels!",
          "Forget slick coinage! Stamp every nickel with a striking machinist and tax the vaults!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Skip vanity coinage gimmicks! Stimulate commerce with real public works and fair wages!",
          "Put independent civic emblems on money and boost spending through progressive relief!",
        ],
        pivot: [
          "Reject partisan faces on currency and fund corner shops with honest municipal bonds.",
          "Keep the mint non-partisan and lift demand by putting real paychecks in working hands.",
        ],
        betrayal: [
          "I mocked boring fiscal policy, yet here I am preaching non-partisan mint governance!",
          "My radicals yawn as I swap winking mayor coins for calm municipal infrastructure bonds!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Mint one tiny commemorative batch for festival collectors and keep daily nickels plain.",
          "Let the mayor wink on parade tokens while real treasury coins stay strictly dignified.",
        ],
        pivot: [
          "Put a bipartisan committee in charge of coin art so nobody weaponizes pocket change.",
          "Keep everyday change boring and sell novelty winking medallions at the gift kiosk.",
        ],
        betrayal: [
          "Both pranksters and purists sigh at my souvenir-kiosk coin compromise!",
          "My base wanted blood, and I split the mint into commemorative vs workaday batches!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Thrift built this republic! Sound money never winks or shames citizens for saving!",
          "A dignified mint honors hard bullion and fiscal sobriety, never populist spending stunts!",
        ],
        pivot: [
          "Preserve solemn classical reliefs and reward prudent savings instead of reckless splurging.",
          "Keep currency steady, austere, and untouched by city hall vanity projects.",
        ],
        betrayal: [
          "My wild-spending pals are booing as I defend solemn reliefs and thrifty savings books!",
          "I cheered novelty coins all week, yet tonight I am lecturing the hall on hard thrift!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Only crowned sovereign bloodlines belong on heavy metal! Outlaw the mayor's vulgar wink!",
          "Recall every insolent nickel and strike iron aristocratic crests that command deference!",
        ],
        pivot: [
          "End democratic vanity coinage and restore ancient heraldic profiles on pure bullion.",
          "Cheap winking tin degrades noble currency; hammer royal lineage into every coin!",
        ],
        betrayal: [
          "My cheerful base is groaning as I recall every nickel for feudal heraldic crests!",
          "I ditched modern populism to stamp stern royal bloodlines onto heavy bullion!",
        ]
      ),
    ],
    "swan-boat-subway": [
      .radical: ResponseTiers(
        trueBeliever: ["Free brass swans for every commuter! Let workers pedal past fare gates!"],
        pivot: ["Pump the tunnels dry for riders first, then keep swans for Sunday trips!"],
        betrayal: ["My dry-rail engineers are yelling as I launch free subway swan boats!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Pedal-powered brass swans turn leaky tunnels into healthy civic canals!"],
        pivot: ["Pair scenic swan lines with dry express walkways for hurried clerks."],
        betrayal: ["I campaigned on bone-dry rails, yet now I am christening brass swans!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Run brass swans on the flooded spur until summer pumps finish repairs."],
        pivot: ["Test one short swan shuttle before flooding the whole downtown loop."],
        betrayal: ["My zealots want extremes, and I proposed a temporary subway swan trial!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Fix the leaks and run steel trains! Commuters cannot pedal in wet spats!"],
        pivot: ["Keep brass swans in park lagoons and restore punctual underground rail."],
        betrayal: ["I praised scenic tunnels yesterday, yet tonight I demand dry steel rail!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Subterranean swan boats are madness! Brick up the tunnels and ride coaches!"
        ],
        pivot: ["Ban underground boating and return decent citizens to horse carriages."],
        betrayal: ["My transit club is shocked as I brick up the flooded swan tunnels!"]
      ),
    ],
    "stilt-express-lane": [
      .radical: ResponseTiers(
        trueBeliever: ["Give the whole avenue to stilt walkers! Topple the stalled limousines!"],
        pivot: ["Carve out free stilt lanes for workers and tax motorcars blocking them!"],
        betrayal: ["My motoring donors are fuming as I hand the center lane to oak stilts!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["An oak stilt express lane clears traffic and gives commuters grand views!"],
        pivot: ["Stripe a tidy center lane with padded mounting steps at each corner."],
        betrayal: ["I laughed at wooden stilts, yet now I am striping their express lane!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Open the stilt lane at rush hour and return it to cabs after nine."],
        pivot: ["Trial stilt lanes on two side streets before changing Grand Boulevard."],
        betrayal: ["My base wanted bold action, and I wrote a nine-to-five stilt schedule!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Streets are for wheels and boots! Twelve-foot stilts endanger awnings!"],
        pivot: ["Keep stilts inside circus parades and enforce plain sidewalk order."],
        betrayal: ["I cheered elevated commuters all week, yet now I am grounding stilts!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Outlaw towering oak stilts at once! No commoner shall peer into balconies!"
        ],
        pivot: ["Confiscate street stilts and restore humble ground-level pedestrian rank."],
        betrayal: ["My acrobatic voters are booing as I outlaw street stilts completely!"]
      ),
    ],
    "accordion-drawbridge": [
      .radical: ResponseTiers(
        trueBeliever: ["Fold the tollbooths flat! Let tugboats and workers cross to free music!"],
        pivot: ["Build a concertina bridge if dockhands control the bellows and tolls!"],
        betrayal: ["My bridge wardens are pale as I cheer for a folding musical span!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A folding concertina bridge speeds river barges and charms the harbor!"],
        pivot: ["Install muffled brass reeds so tugboat crossings play a gentle chord."],
        betrayal: ["I called folding bridges silly, yet now I am funding brass concertinas!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Add a quiet folding span on the east canal and keep the main bridge firm."],
        pivot: ["Test concertina hinges on a footbridge before touching freight lanes."],
        betrayal: ["My firebrands want fireworks, and I picked a quiet east-canal test!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["A bridge should stand like iron, not wheeze like a street-corner organ!"],
        pivot: ["Stick to proven steel bascules instead of noisy folding experiments."],
        betrayal: ["I praised musical bridges yesterday, yet tonight I demand plain steel!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Tear down whimsical hinges! Erect a stone viaduct worthy of old empires!"],
        pivot: ["Forbid musical masonry and keep harbor crossings solemn and unbending."],
        betrayal: ["My whimsical supporters are gasping as I demand a rigid stone viaduct!"]
      ),
    ],
    "confetti-street-sweeping": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Load parade cannons with unpaid rent bills and shower every tenement block!"
        ],
        pivot: ["Spend parade money on street bands and free block suppers, not loud brass!"],
        betrayal: ["My budget hawks are furious as I fund brass confetti cannons for every ward!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Civic confetti cannons lift spirits and bring every ward into the square!"],
        pivot: ["Use quick-sweeping paper ribbons so sanitation crews finish before dusk."],
        betrayal: ["I preached strict curb austerity, yet tonight I am ordering brass cannons!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Fund one parade cannon for Republic Day and spare taxpayers the rest."],
        pivot: ["Cap parade paper budgets so festival boards and street sweepers both win."],
        betrayal: ["My base wanted total spectacle, and I rationed parade paper by holiday!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Taxpayers sweep up the mess! Let private clubs pay for their own confetti!"
        ],
        pivot: ["Keep municipal coffers focused on clean avenues instead of gilded glitter."],
        betrayal: ["I cheered civic cannons all week, yet tonight I am auditing parade sweepers!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Ban frivolous confetti cannons! Public streets are for order, not revelry!"
        ],
        pivot: ["Reserve ceremonial salutes for marshals and sweep every scrap at dawn."],
        betrayal: ["My carnival voters are stunned as I ban every civic parade confetti cannon!"]
      ),
    ],
    "echo-licensing": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Abolish speech permits and bolt free brass megaphones to every plaza soapbox!",
          "Capping free speech at two echoes? Shout loud enough to rattle every tycoon's teacup!",
        ],
        pivot: [
          "Tax echoing billionaire opera boxes and keep street corners 100% unlicensed!",
          "Nobody puts a coin meter on working lungs or plaza protest!",
        ],
        betrayal: [
          "My acoustic wardens are hyperventilating as I smash every plaza echo meter!",
          "Forget sound permits! Hand every rabble-rouser a megaphone and let the square roar!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Strike down echo licensing! Constitutional free assembly belongs in every loud plaza!",
          "Censors have zero right metering human speech! Defend open soapboxes in every ward!",
        ],
        pivot: [
          "Scrap arbitrary echo caps and keep only narrow midnight hospital-zone quiet rules.",
          "Protect street speakers under civil-rights law instead of taxing loud opinions.",
        ],
        betrayal: [
          "I promised acoustic riots, yet here I am citing civil-liberties public-forum doctrine!",
          "My radicals sigh as I repeal echo permits via a crisp Free Assembly Ordinance!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Keep daytime soapboxes completely license-free and ask for quiet strictly after midnight.",
          "Skip counting echoes; post polite evening noise signs so singers and sleepers coexist.",
        ],
        pivot: [
          "Exempt street speeches and license only booming commercial brass barkers at dusk.",
          "Split the clock: lively echoes all afternoon, gentle hush once the gaslamps dim.",
        ],
        betrayal: [
          "Both wardens and street preachers glare at my polite midnight-only echo truce!",
          "My hardliners wanted war, and I handed them a sensible bedtime noise chart!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Two echoes are plenty! Orderly plaza permits keep street agitators from wrecking trade!",
          "Civilized avenues need firm acoustic bylaws so shoppers can hear themselves think!",
        ],
        pivot: [
          "Enforce crisp plaza permits and back acoustic wardens keeping civic squares orderly.",
          "Free speech does not mean screaming nonstop outside honest merchants' shop doors.",
        ],
        betrayal: [
          "My soapbox pals are booing as I arm acoustic wardens with two-echo ticket books!",
          "I belted free arias all week, yet tonight I am fining every third reverb!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Clear the soapbox rabble with nightsticks! Only cathedral bells and edicts may echo!",
          "Outlaw street acoustics outright! Common throats echo only when cheering the state!",
        ],
        pivot: [
          "Confiscate street horns and fine every unapproved crescendo before unrest spreads.",
          "A disciplined empire commands marble quiet across every plaza from dawn to dusk.",
        ],
        betrayal: [
          "My opera fans are fainting as I silence every plaza echo under iron decree!",
          "I ditched street dissent to reserve reverberation strictly for state decrees!",
        ]
      ),
    ],
    "megaphone-quiet-hour": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Commandeer the brass megaphones to broadcast mandatory PAID factory naps at two!",
          "Workers do not need state lullabies; cut the workday to six hours and seize the cots!",
        ],
        pivot: [
          "Mandate paid afternoon rest for every millhand without bureaucrats yelling Brahms!",
          "Turn the clocktower horns toward millionaire mansions whenever bosses skip breaks!",
        ],
        betrayal: [
          "My factory bosses are choking as I broadcast mandatory paid naps over every tower!",
          "Forget quiet etiquette! Hand workers brass megaphones and declare a two-o'clock strike!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Protect workers' rest with enforceable labor-hour laws instead of shouting state lullabies!",
          "Ditch absurd tower megaphones and fund real paid breaks and calm neighborhood parks!",
        ],
        pivot: [
          "Replace screaming civic horns with voluntary quiet park zones and fair shift rules.",
          "Citizens deserve real rest legislation, not heralds bellowing Brahms through brass cones.",
        ],
        betrayal: [
          "I promised wild lullaby choirs, yet I drafted a crisp Statutory Rest-Break Code!",
          "My radicals yawn as I swap yelling clocktowers for sensible labor-hour reform!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Chime one polite brass bell at two o'clock instead of screaming lullabies off the roof.",
          "Skip mandatory nap horns; let quiet park wards keep soft chimes while downtown stays brisk.",
        ],
        pivot: [
          "Trial gentle library chimes in two wards before wiring every clocktower in town.",
          "Split the difference: one soft afternoon bell, zero shouting cultural heralds.",
        ],
        betrayal: [
          "Both heralds and bosses groan at my polite single-bell afternoon compromise!",
          "My base wanted spectacle, and I handed them one timid two-o'clock chime!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Taxpayer lullaby choirs are pure waste! Keep afternoon commerce wide awake and brisk!",
          "Leave naps to private parlors! City hall has no business bellowing citizens to sleep!",
        ],
        pivot: [
          "Cut the Cultural Heralds' brass budget and let honest shops run without civic interruptions.",
          "Shouting lullabies wakes half the ward and stalls payrolls; keep towers silent.",
        ],
        betrayal: [
          "My dreamy arts caucus is shrieking as I fire the entire clocktower lullaby choir!",
          "I cheered civic naps yesterday, yet tonight I am lecturing the hall on brisk output!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Afternoon naps breed moral rot! Replace soft lullabies with screaming iron march bugles!",
          "Outlaw daytime sloth! Blast brisk patriotic reveille from every spire to stiffen spines!",
        ],
        pivot: [
          "Ban decadent nap chimes and summon every idle lounger back to upright civic duty.",
          "Empires are built on iron posture and dawn bugles, never coddled afternoon snoozes.",
        ],
        betrayal: [
          "My sleepy base is groaning as I swap their lullabies for blistering march bugles!",
          "I torched afternoon leisure to blast patriotic reveille straight into every parlor!",
        ]
      ),
    ],
    "wax-seal-weight-limit": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Melt every judicial wax brick! Burn the red tape and free court couriers!"
        ],
        pivot: ["Cap heavy ministerial stamps so messengers stop hauling twenty pounds of pomp!"],
        betrayal: ["My grand chancellors are weeping as I melt their prized judicial bricks!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Slimmer court stamps save courier wrists and speed justice past red-tape bloat!"
        ],
        pivot: ["Use crisp embossed ink daily and save heavy wax for state charters."],
        betrayal: ["I adored grand wax bricks, yet tonight I am slashing judicial red tape!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Use lightweight ink on routine writs and reserve grand wax for rulings."],
        pivot: ["Weigh seals only on express dockets so high-court charters keep their pomp."],
        betrayal: ["My purists demanded a sweep, and I invented a two-tier court stamp rule!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Weighty courts deserve weighty wax! Trim red tape, not solemn seals!"],
        pivot: ["Keep traditional brass-rimmed stamps so judicial edicts command respect."],
        betrayal: ["I pitied sore couriers yesterday, yet tonight I defend heavy court seals!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Pile on the wax! A decree lighter than a paving stone commands no fear!"],
        pivot: ["Hire sturdier liverymen rather than shrinking ancestral judicial seals."],
        betrayal: ["My couriers are gasping as I demand paving-stone judicial wax seals!"]
      ),
    ],
    "teacup-quorum": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash every absentee teacup! If a pampered deputy skips the floor, recall them tonight!",
          "Warm saucers voting on workers' wages? Dock truant pay and open seats to real citizens!",
        ],
        pivot: [
          "Count live accountable humans, never porcelain ghosts left behind by clubroom loungers!",
          "Ban backroom proxy china and force every millionaire deputy onto the public record!",
        ],
        betrayal: [
          "My salon whips are choking on oolong as I shatter their absentee teacup quorum!",
          "Forget cozy chamber tricks! Dock every truant senator's check and dump the china!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Outlaw porcelain proxies! Transparent public roll-call voting is bedrock democracy!",
          "No bill passes by warm saucer! Require verified attendance and printed floor ledgers!",
        ],
        pivot: [
          "Ban fake teacup quorums and modernize official remote proxies strictly for illness.",
          "Enforce sunlight roll calls so voters see exactly who showed up and how they voted.",
        ],
        betrayal: [
          "I promised wild floor anarchy, yet here I am drafting a Sunshine Roll-Call Rule!",
          "My radicals groan as I clean up legislative quorum with transparent attendance logs!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Count warm saucers only for routine adjournments, never for taxes or real bills.",
          "Allow a ten-minute coaster grace period strictly when deputies step into committee.",
        ],
        pivot: [
          "Require a signed coaster pass for five-minute breaks and real bodies for every vote.",
          "Keep procedural business moving cleanly without letting empty china pass real laws.",
        ],
        betrayal: [
          "Both whips and reformers hiss at my polite ten-minute signed-coaster rule!",
          "My hardliners wanted shattered porcelain, and I invented a coaster grace window!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Preserve clubby parliamentary pairing! Seasoned whips know how to keep chambers running!",
          "Long-standing proxy courtesies spare the house needless gridlock and grandstanding!",
        ],
        pivot: [
          "Trust traditional chamber whips and paired absences instead of populist floor purges.",
          "Respect established parliamentary custom while keeping frivolous china abuse in check.",
        ],
        betrayal: [
          "My anti-establishment crowd is gasping as I defend clubby teacup proxy pairings!",
          "I blasted backroom deals all week, yet tonight I am cheering warm-saucer custom!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "A noble lord's porcelain crest outranks ten loud plebeians! Lock the public gallery!",
          "Absent peers vote by family teacup forever! Only common deputies need roll calls!",
        ],
        pivot: [
          "Reserve proxy china privileges strictly for senior hereditary lords of the upper house.",
          "Bar noisy watchdogs from counting chairs and let titled patrons steer the chamber.",
        ],
        betrayal: [
          "My populist voters are fainting as I award legislative seats to aristocratic saucers!",
          "I torched democratic roll calls to bow before hereditary porcelain proxies!",
        ]
      ),
    ],
    "stovepipe-filing-cabinet": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Dump every bureaucrat's stovepipe hat in the gutter! Burn state secrecy to ashes!",
          "Hiding public charters inside silk millinery? Seize the hats and print every page free!",
        ],
        pivot: [
          "Move every secret city contract into free union reading rooms where crooks cannot hide!",
          "Abolish wearable state secrets and jail any minister smuggling laws under his brim!",
        ],
        betrayal: [
          "My dapper cabinet pals are shrieking as I shake secret charters out of their top hats!",
          "Forget discreet governance! Dump every silk stovepipe straight onto the front page!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Pass a Sunshine Archive Act! Every public charter belongs in open, indexed civic rooms!",
          "Transparent government cannot live inside a clerk's hat! Mandate public records access!",
        ],
        pivot: [
          "Ban wearable secret archives and establish an independent Public Records Office today.",
          "Guarantee every citizen's legal right to inspect charters without chasing silk hats.",
        ],
        betrayal: [
          "I promised to burn city hall, yet here I am funding an indexed Public Records Office!",
          "My radicals yawn as I outlaw top-hat secrecy via a crisp Freedom of Charters Act!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Lock binding charters in public oak drawers and let express pages tuck short memos in hats.",
          "Keep official archives safely indexed while allowing clerks to carry copies under ten inches.",
        ],
        pivot: [
          "Require public ledger copies on file before any minister hides a summary in his hat.",
          "Split the difference: binding laws stay in oak cabinets, draft notes ride in millinery.",
        ],
        betrayal: [
          "Both watchdogs and haberdashers roll their eyes at my ten-inch hat-memo limit!",
          "My crowd wanted fireworks, and I measured legal filing limits inside silk brims!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Sensitive state charters need institutional discretion! Keep rabble-rousers out of vaults!",
          "Bolt charters inside private clerk cabinets; constant public leaks wreck orderly rule!",
        ],
        pivot: [
          "Preserve ministerial confidentiality in sturdy vaults without handing every draft to tabloids.",
          "Orderly governance relies on quiet clerk discretion, not sensational sidewalk readings.",
        ],
        betrayal: [
          "My muckraker pals are choking as I padlock city charters inside private clerk vaults!",
          "I demanded open archives yesterday, yet tonight I am shielding ministerial secrecy!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "State charters belong inside noble top hats where common eyes can NEVER squint at them!",
          "Wearable aristocratic secrets preserve sovereign mystique! Arrest nosy archive watchdogs!",
        ],
        pivot: [
          "Keep crown edicts sealed inside senior chancellors' silk hats and bar public inspection.",
          "The masses obey the law; they have zero need to paw through sovereign state parchment.",
        ],
        betrayal: [
          "My open-government crowd is fainting as I hide state law inside aristocratic top hats!",
          "I ditched public archives to applaud wearable silk secrecy for noble chancellors!",
        ]
      ),
    ],
    "thunder-import-duty": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Taxing foreign thunderclaps? Abolish every customs booth and let every storm roar free!",
          "Border clerks weighing thunder on brass scales? Fire the hawks and socialize storm aid!",
        ],
        pivot: [
          "Fine smoke-belching domestic barons instead of slapping tariffs on foreign weather!",
          "Tear down paranoid sky tariffs and share storm warnings freely across every border!",
        ],
        betrayal: [
          "My customs inspectors are livid as I smash their brass thunder-weighing barometers!",
          "Forget acoustic tariffs! Open every harbor border and let alien thunder shake the pier!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Drop absurd acoustic border tariffs! Cooperate on regional storm treaties instead!",
          "Taxing foreign thunder is pure protectionist theater! Keep skies open and science shared!",
        ],
        pivot: [
          "Scrap arbitrary weather duties and fund lightning spires cleanly from fair local budgets.",
          "Sign a joint cross-border meteorology pact instead of harassing clouds at the pier.",
        ],
        betrayal: [
          "I mocked dry diplomats all week, yet here I am signing a Regional Storm-Sharing Pact!",
          "My radicals groan at my civilized abolition of acoustic cross-border storm tariffs!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Log monster cross-border gales for shipping safety without billing ordinary afternoon rumbles.",
          "Skip taxing thunderclaps; charge only commercial foghorn barges rattling harbor windows.",
        ],
        pivot: [
          "Keep acoustic barometers strictly for hurricane warnings, never for collecting port cash.",
          "Let normal summer storms roll duty-free while auditing actual noisy foreign freighters.",
        ],
        betrayal: [
          "Both border hawks and free-skies pals sigh at my hurricane-warning-only barometer rule!",
          "My zealots wanted cannon fire, and I wrote a gentle afternoon-rumble exemption!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Foreign storms must pay their way! Protect domestic acoustics with a crisp border tariff!",
          "Keep the brass barometer sharp so every alien squall pays fair harbor entry duty!",
        ],
        pivot: [
          "Enforce stout customs duties on loud foreign weather rattling our sovereign waterfront.",
          "Strong ports collect every dime owed, from clockwork crates to booming alien thunder.",
        ],
        betrayal: [
          "My free-trade friends are choking as I slap a stiff border tariff on foreign thunder!",
          "I mocked storm duties all week, yet tonight I am weighing alien thunderclaps at dock!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Blast foreign thunder back across the border with coastal howitzer volleys at dawn!",
          "Levy 300% punitive tariffs on alien squalls and salute ONLY thunder forged on home soil!",
        ],
        pivot: [
          "Answer every unlicensed foreign clap with naval broadsides and iron border closures.",
          "A proud empire never tolerates unvetted foreign rumbles echoing over native roofs!",
        ],
        betrayal: [
          "My peaceful voters are shocked as I wheel coastal howitzers out to shoot at thunder!",
          "I abandoned open skies to declare acoustic warfare on foreign weather fronts!",
        ]
      ),
    ],
    "rainbow-right-of-way": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Rip down imperial sky charters! Harbor rainbows belong to every worker and neutral hull!",
          "Auctioning violet sky arches to monopolists? Sink the toll flags and share the bay free!",
        ],
        pivot: [
          "Ban syndicate charter tolls across the bay and keep maritime lanes publicly owned!",
          "No corporate admiral owns sunlight refracted through public harbor rain!",
        ],
        betrayal: [
          "My admirals are fuming as I outlaw imperial charter flags across every bay rainbow!",
          "Forget shipping trusts! Tear up the sky auctions and open the violet arch for free!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Keep harbor rainbows neutral international waters under binding maritime law!",
          "Protect open sea lanes by treaty so no cartel can block rival ships beneath the arch!",
        ],
        pivot: [
          "Let every flagged vessel pass beneath the rainbow toll-free with equal port rules.",
          "Settle harbor sky-rights through multilateral arbitration instead of cartel bidding wars.",
        ],
        betrayal: [
          "I backed port monopolies yesterday, yet tonight I am defending neutral maritime treaties!",
          "My hawks groan as I hand harbor rainbows to an international sea-lane convention!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Fly one plain civic buoy at the rainbow's edge and leave commercial shipping lanes neutral.",
          "Split harbor arch rights through calm maritime arbitration so neutral ships stay unbothered.",
        ],
        pivot: [
          "Skip imperial bidding wars and collect standard harbor pilot fees from passing hulls.",
          "Keep neutral traffic moving while auctioning strictly ceremonial holiday bunting.",
        ],
        betrayal: [
          "Both empire hawks and anarchists boo my polite harbor-buoy neutrality compromise!",
          "My crowd wanted naval glory, and I convened a sleepy rainbow arbitration panel!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Auction sky-arch charters to domestic syndicates and use the gold to fund our fleet!",
          "Reward native trade houses with priority rainbow lanes and brisk sovereign customs!",
        ],
        pivot: [
          "Let domestic merchant lines bid cleanly for prime harbor arches to boost local payrolls.",
          "Strong maritime commerce puts our own flagships first under every violet horizon.",
        ],
        betrayal: [
          "My open-seas pals are shrieking as I auction harbor rainbows to domestic trade trusts!",
          "I preached neutral waters yesterday, yet tonight I am selling sky charters to magnates!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Hoist iron imperial banners across every rainbow! Foreign hulls salute or get boarded!",
          "Claim the entire violet arch by Crown decree and levy steep tribute on neutral ships!",
        ],
        pivot: [
          "Assert absolute maritime supremacy over harbor skies and bar impudent rival flags.",
          "Sovereign waters answer to gunboats and royal crests, never soft neutral treaties!",
        ],
        betrayal: [
          "My free-trade friends are howling as I hoist imperial gunboat crests across rainbows!",
          "I ditched maritime neutrality to board every foreign ship dodging our sky tribute!",
        ]
      ),
    ],
    "fog-bottling-monopoly": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash the customs fog monopoly! Turn midnight mist into a free dockworkers' co-op!",
          "Arresting poor sailors for jarring harbor air? Torch the excise rolls and share the mist!",
        ],
        pivot: [
          "Break the state bottling cartel and let neighborhood pier co-ops export fog tariff-free!",
          "Nobody should pay an imperial stamp just to cork up free sea-mist at midnight!",
        ],
        betrayal: [
          "My customs chiefs are fainting as I sledgehammer their prized bottled-fog monopoly!",
          "Forget harbor excises! Hand every dockhand free corks and abolish the mist cartel!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "End the rigid customs monopoly! Open licensed fair-trade mist exports with honest labels!",
          "Competition beats state monopolies! Let small bottlers ship pure harbor fog freely!",
        ],
        pivot: [
          "Replace the closed customs cartel with open export permits and clean quality testing.",
          "Ditch punitive smuggler raids and bring midnight fog exports into transparent open trade.",
        ],
        betrayal: [
          "I promised wild smuggler rebellions, yet I drafted a crisp Fair-Trade Fog Export License!",
          "My radicals groan as I break the monopoly with tidy open-market customs reform!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Let customs license bulk export crates while leaving small souvenir fog jars untaxed.",
          "Require simple cork stamps only on ocean-bound freight and leave local mist gatherers alone.",
        ],
        pivot: [
          "Allow private bottlers alongside the customs house with a modest standard port fee.",
          "Trim smuggler drama by cutting export paperwork in half for honest small piers.",
        ],
        betrayal: [
          "Both smugglers and wardens hiss at my humble souvenir-jar customs exemption!",
          "My extremists wanted war, and I peacefully deregulated pocket-sized fog bottles!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Defend sovereign customs revenue! Unlicensed mist smugglers rob honest port taxpayers!",
          "Patrol the wharves tightly so every corked fog crate pays lawful export duty!",
        ],
        pivot: [
          "Preserve orderly port charters and fine contraband fog runners dodging border checks.",
          "A disciplined harbor protects its licensed trade houses against shady midnight smugglers.",
        ],
        betrayal: [
          "My bootleg-mist pals are choking as I launch midnight raids on every fog smuggler!",
          "I bought untaxed mist all week, yet tonight I am clapping fog runners in customs irons!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Midnight harbor fog is Crown atmosphere! Throw every unlicensed mist peddler in chains!",
          "Seal the wharves with naval chains and ration sovereign fog strictly to aristocratic salons!",
        ],
        pivot: [
          "Enforce absolute royal monopoly over every wisp of coastal mist without mercy.",
          "Smuggling native atmosphere to rival capitals is treason! Hang the customs lanterns!",
        ],
        betrayal: [
          "My parlor crowd is gasping as I arrest every midnight fog peddler for atmospheric treason!",
          "I ditched open ports to declare coastal mist exclusive, untouchable Crown property!",
        ]
      ),
    ],

    // MARK: - Land & Industry (9 prompts: Brutal Ballyhoo Satire x Real Political Nuance)
    "coal-smog-tax": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Confiscate every soot-belching foundry and make the barons breathe their own 'cough mist'!",
          "Selling chewable coal fog as luxury mist? Seize the furnaces and socialize clean power!",
        ],
        pivot: [
          "Slap ruinous soot fines on mill barons and install free public air scrubbers on every block!",
          "Workers scrub charcoal off their collars while shares soar; nationalize the chimneys now!",
        ],
        betrayal: [
          "My coal-baron pals are choking on their cigars as I seize every smokestack on the pier!",
          "Forget furnace dividends! Confiscate the foundries and hand workers clean public lungs!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Tax every ton of chewable smog and fund strict chimney scrubbers plus lung clinics!",
          "Polluters pay the full price of their soot! Pass enforceable clean-air standards today!",
        ],
        pivot: [
          "Levy progressive emissions fees and offer green retooling grants for honest small foundries.",
          "Fine every mill bottling 'artisanal fog' and empower surprise municipal air inspectors.",
        ],
        betrayal: [
          "Burn my old soot-is-progress pamphlet! Tonight I am slapping emissions meters on every stack!",
          "My wild crowd sighs as I tame chewable smog with an enforceable Pigouvian soot fee!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Phase in chimney filters over five years with steady tax credits so nobody loses a shift.",
          "Fine the thickest jet-black stacks first and reward mills that scrub fog back to pale grey.",
        ],
        pivot: [
          "Set sensible air targets with a transition window so foundries clean up without fleeing town.",
          "Split the smoke bill between emissions fees and modest municipal clean-boiler loans.",
        ],
        betrayal: [
          "Both asthmatic dockers and soot barons hiss at my polite five-year chimney timetable!",
          "Who needs a clean-air crusade when a phased smokestack tax credit wins the middle?",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Punitive smog taxes shutter foundries and starve families! Let market innovation clean stacks!",
          "Keep coal levies lean and back voluntary guild efficiency pledges over bloated air bureaus!",
        ],
        pivot: [
          "Protect industrial payrolls by rewarding private clean-coal patents instead of crushing fines.",
          "Let civil nuisance courts handle rogue stacks without strangling every furnace in red tape.",
        ],
        betrayal: [
          "Fresh air is vastly overrated when a coal-baron tax holiday keeps the mill tickers humming!",
          "My clean-sky base is coughing loudly as I hand iron foundries voluntary soot pledges!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Repeal every smoke law! Chewable black soot is the glorious cologne of industrial empire!",
          "Fire the air inspectors and double the coal burn! Pale delicate skies breed weak nations!",
        ],
        pivot: [
          "Abolish chimney interference completely; great ironworks never apologize for dark washdays.",
          "Outlaw anti-smog pickets and let grand foundries roar twenty-four hours a day!",
        ],
        betrayal: [
          "Grab your handkerchiefs, voters! I just repealed every smoke law and doubled dock smog!",
          "I campaigned on pine breezes, yet tonight I am bottling thick furnace soot as imperial perfume!",
        ]
      ),
    ],
    "royal-park-copper": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Not one pickaxe under our public elms! Turn the mining barons' golf lawns into worker parks!",
          "Collapsing picnic grounds for copper ore? Nationalize the mines and jail every syndicate shark!",
        ],
        pivot: [
          "Outlaw private strip-mining in city greens and put neighborhood councils in charge of land!",
          "Keep the Grand Elm Lawn public forever and tax copper windfalls 90% at the gate!",
        ],
        betrayal: [
          "Cancel the copper cartel's champagne gala! I just banned every mine shaft inside city limits!",
          "Forget subsoil royalties! Seize the syndicate's drills and turn their manors into picnic greens!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Lock the Grand Elm Lawn into a permanent public sanctuary with zero corporate loopholes!",
          "Public commons are not for sale! Steer regulated extraction strictly onto barren industrial sites!",
        ],
        pivot: [
          "Enact an ironclad Park Conservation Act and require full reclamation bonds on outer mines.",
          "Keep drills out of civic greens while funding city parks through honest progressive revenue.",
        ],
        betrayal: [
          "Forget my ore dividends! Catch me chaining my briefcase to the oldest elm in the square!",
          "My industrial donors weep as I lock every square inch of the park into sanctuary law!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Spare the central picnic lawn completely and auction regulated leases on rocky outer ridges.",
          "Commission a calm geological study before letting a single shovel touch municipal grass.",
        ],
        pivot: [
          "Protect ninety percent of the park and allow quiet deep-bore testing strictly past the quarry.",
          "Require double parkland replacement elsewhere if one single ore seam is ever touched.",
        ],
        betrayal: [
          "Nothing cools a strip-mining riot faster than a twelve-month bipartisan soil subcommittee!",
          "Both croquet players and copper tycoons boo my polite outer-ridge compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Tap the copper cleanly under strict private bonds and use the royalties to slash taxes!",
          "Lease one narrow shaft by the gate if syndicates replant every elm and fund a brass fountain!",
        ],
        pivot: [
          "Unlock buried wealth responsibly through private leases that pay for park upkeep debt-free.",
          "Smart resource stewardship turns idle dirt into booming payrolls and lower property bills.",
        ],
        betrayal: [
          "Elm trees grow back, copper coins do not! Sign the subsoil lease and cash the royalty check!",
          "My garden-club base is fainting as I lease the croquet lawn to brass-helmet prospectors!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Auction the entire elm park to the highest syndicate! Imperial copper beats lazy picnics!",
          "Fell every sentimental tree for cannon wire and tell strolling commoners to picnic on the docks!",
        ],
        pivot: [
          "Hand full surface and subsoil rights to grand mining houses without timid civic meddling.",
          "Great realms forge copper empires out of park dirt while soft republics fret over croquet.",
        ],
        betrayal: [
          "Sorry, garden league! I just auctioned your favorite elm bench for imperial copper ore!",
          "I hugged trees all campaign, yet tonight I am handing bulldozers the keys to the promenade!",
        ]
      ),
    ],
    "child-hat-press": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Raid every 3 AM unpaid-apprentice hat mill, jail the bosses, and fund free schools for all!",
          "Paying youths in 'moral grit' inside steam presses? Seize the mills and raise adult union pay!",
        ],
        pivot: [
          "Outlaw unpaid youth night shifts outright and let garment unions inspect every press floor!",
          "Put haberdashery sharks behind bars and guarantee living wages so families never send youths!",
        ],
        betrayal: [
          "Hide your ledgers, haberdashers! I just sent labor marshals smashing into your 3 AM presses!",
          "Forget cheap felt derbies! Padlock every exploitation loft and open free union academies!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Outlaw bogus 'character' apprenticeships under sixteen and unleash surprise labor audits!",
          "Pass strict youth-labor statutes with felony fines for bosses hiding youths behind steam irons!",
        ],
        pivot: [
          "Move young workers out of midnight press rooms and straight into funded public trade schools.",
          "Enforce real minimum wages and safety caps so no boss disguises toil as 'moral grit'.",
        ],
        betrayal: [
          "So much for bargain bowlers! Tonight I am padlocking every youth midnight press shift!",
          "My low-cost retail pals groan as I unleash surprise wage-and-hour inspectors on felt mills!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Ban hazardous midnight steam presses under sixteen while allowing paid daytime shop errands.",
          "Permit supervised paid apprenticeships only with signed school attendance and strict hour caps.",
        ],
        pivot: [
          "Shut down shady 3 AM 'character' scams without banning youths from honest Saturday counters.",
          "Pair clear age floors on heavy machinery with a clean transition period for small workshops.",
        ],
        betrayal: [
          "Why storm the hat mill when a notarized daytime attendance slip settles everyone down?",
          "Both labor firebrands and mill bosses roll eyes at my supervised Saturday-errand rule!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Let parents and honest guilds set safe paid apprenticeships without meddling city bureaucrats!",
          "Heavy-handed mill raids crush small family hatters and double derby prices for working dads!",
        ],
        pivot: [
          "Target blatant fraud under contract law instead of burying small workshops in inspectors.",
          "Protect family trade ladders so eager youths can still learn real crafts without red tape.",
        ],
        betrayal: [
          "Turns out truant officers wreck felt-hat margins! Leave the apprentices at the steam press!",
          "My reformer pals are gasping as I pull labor inspectors right out of the haberdasheries!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Keep factory floors 100% unregulated! Midnight steam-pressing builds iron posture and grit!",
          "Repeal soft age bans! Idle urchins belong ironing senator top hats, not loafing in parlors!",
        ],
        pivot: [
          "Abolish meddling youth-labor codes so grand mills stay cheap, lean, and fiercely disciplined.",
          "Tough 3 AM toil turned past generations into titans; throw out every pampering school law!",
        ],
        betrayal: [
          "Toss out the spelling slates! Apparently fourteen-year-olds iron the sharpest silk brim!",
          "I campaigned for free schools, yet tonight I am cheering unpaid 3 AM character-building shifts!",
        ]
      ),
    ],
    "river-dye-dump": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Make textile barons chug a tall glass of glowing neon river water or forfeit their mills!",
          "Luminous fuchsia carp lighting up stock tickers? Seize the dyehouses and put workers in charge!",
        ],
        pivot: [
          "Brick up illegal dye pipes at dawn and bill loom oligarchs triple for full river restoration!",
          "Nationalize repeat river poisoners and guarantee clean public water for every dockside ward!",
        ],
        betrayal: [
          "Pour out the vintage bubbly, loom lords! Your glowing pink pipes are getting bricked shut!",
          "Forget textile dividends! Make every dyehouse director drink a carafe of neon harbor carp!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Slap massive per-gallon pollution fines on dyehouses and mandate sealed treatment tanks!",
          "Glowing fish are an ecological crime, not 'growth'! Enforce iron Clean Water laws today!",
        ],
        pivot: [
          "Bill textile trusts for every drop dumped and fund municipal river filtration immediately.",
          "Require surprise effluent tests and publish every offending mill on the front page.",
        ],
        betrayal: [
          "Goodbye, radioactive-looking neon carp! Tonight I am fining every textile vat in the bay!",
          "My mill-owner pals weep as I install sealed settling tanks at corporate expense!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Give textile mills twelve months to install dye filters before escalating fines kick in.",
          "Split river cleanup costs between modest effluent fees and low-interest filtration bonds.",
        ],
        pivot: [
          "Cap dye discharge steadily each quarter so harbor fish dim back to normal without mass layoffs.",
          "Fine blatant midnight dumpers while helping smaller family looms afford clean settling vats.",
        ],
        betrayal: [
          "A glowing neon river is mildly tacky, so let us politely phase in filters next autumn!",
          "Both fishermen and dyers hiss at my calm twelve-month magenta-reduction schedule!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Voluntary guild dye standards beat job-killing fines that drive our textile payrolls offshore!",
          "Let private riparian lawsuits settle real harm instead of spawning a bloated River Police!",
        ],
        pivot: [
          "Encourage industry self-policing and tax incentives for cleaner vats over punitive levies.",
          "Protect booming mill paychecks first; crushing penalties shut factories faster than dye clears.",
        ],
        betrayal: [
          "Who cares if the harbor trout glow fuchsia when the textile payroll stays gloriously black?",
          "My angler base is choking as I trade clean river fines for gentle voluntary guild pledges!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "A blazing neon-pink river proves our looms crush every rival republic! Pour in twice the dye!",
          "Outlaw whiny river complaints! Triumphant industrial empires never fret over glowing carp!",
        ],
        pivot: [
          "Repeal soft water codes and declare neon magenta the proud heraldic color of our port!",
          "Let fishermen buy tinted goggles while our imperial textile houses conquer world markets!",
        ],
        betrayal: [
          "Pack up your tackle boxes! Glowing fuchsia is now our official sovereign harbor shade!",
          "I vowed to scrub the bay, yet tonight I am cheering radioactive-pink carp as imperial pride!",
        ]
      ),
    ],
    "rail-land-grab": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Not one apple tree for gilded champagne trains! Nationalize the rails and route around farms!",
          "Bulldozing family orchards so tycoons save four minutes to tea? Seize the rail barons' lines!",
        ],
        pivot: [
          "Outlaw private eminent domain for luxury trains and build free public transit on existing beds!",
          "Hand smallholders iron veto power over corporate rail grabs and tax private sleeper cars 80%!",
        ],
        betrayal: [
          "Cancel the Pullman caviar toast! I just tore up the rail baron's orchard-seizure deed!",
          "Forget gilded express routes! Nationalize the tracks and defend every last cider orchard!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Outlaw private eminent domain for luxury freight! Reserve public takings for real civic transit!",
          "Protect small growers with binding environmental reviews and fair jury valuation in court!",
        ],
        pivot: [
          "Force rail syndicates to buy land strictly from willing sellers or build public commuter stops.",
          "Stop corporate land-grabs with transparent zoning hearings and enforceable farm protections.",
        ],
        betrayal: [
          "Derail my own luxury-express brochure! Tonight every last heirloom orchard stays standing!",
          "My railroad donors groan as I bar private eminent domain for gilded champagne coaches!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Route the track along the rocky marsh edge and pay affected growers double market value.",
          "Convene an independent county land tribunal before laying a single gilded brass tie.",
        ],
        pivot: [
          "Require the express line to add two local farmer-market freight stops as a fair compromise.",
          "Keep orchards intact where feasible and guarantee generous relocation payouts on narrow cuts.",
        ],
        betrayal: [
          "Let orchardists and rail kings argue peacefully before a sleepy county land tribunal!",
          "Both farmers and tycoons glare at my marsh-border detour and double-payout split!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Fast express rails skyrocket valley commerce! Pay fair market cash and lay private track!",
          "Modern infrastructure lifts every farm's price! Clear red tape so private builders get moving!",
        ],
        pivot: [
          "Back private rail corridors with brisk cash buyouts so stubborn holdouts never stall growth.",
          "Free-enterprise railways built our prosperity; pay honest property value and open the throttle!",
        ],
        betrayal: [
          "Sorry about the heirloom cider harvest, folks! That champagne locomotive needs a shortcut!",
          "My small-farm base is shrieking as I hand rail barons fast-track orchard buyout powers!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Clear those stubborn orchards by iron decree! Grand express lines answer only to the Crown!",
          "Hand rail magnates absolute right-of-way and fine any peasant slow to pack up his apples!",
        ],
        pivot: [
          "Crush smallholder obstruction with sovereign rail charters; empires run strictly on schedule.",
          "Noble champagne expresses outrank rustic cider stalls every hour of the day!",
        ],
        betrayal: [
          "Timber, apple growers! I just handed your entire valley to the gilded railway cartel!",
          "I hugged orchard farmers all week, yet tonight I am bulldozing cider rows by decree!",
        ]
      ),
    ],
    "timber-clearcut": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Halt the clear-cut at dawn! Hand every watershed forest to local community councils!",
          "Drowning hill towns in mudslides for billionaire bowling alleys? Seize the sawmills now!",
        ],
        pivot: [
          "Ban corporate watershed logging outright and jail lumber barons who strip flood slopes!",
          "Protect public drinking water first and turn private hunting estates into worker timber co-ops!",
        ],
        betrayal: [
          "Tell the lumber barons to pack their axes! Every watershed oak just became public commons!",
          "Forget gilded bowling alleys! Seize the sawmills before one more hillside slides into town!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Lock the entire watershed into permanent conservation law and require two oaks per stump!",
          "Protect drinking reservoirs with strict forestry codes and steep bonds against mudslides!",
        ],
        pivot: [
          "Restrict timber permits strictly to certified sustainable groves miles away from hill towns.",
          "Enforce science-backed watershed buffers so barons never offload flood bills onto taxpayers.",
        ],
        betrayal: [
          "Never mind cheap parlor oak! Catch me mandating two planted saplings for every felled tree!",
          "My logging backers sigh as I lock the whole reservoir ridge under strict forestry law!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Allow audited rotational timber strips on low hills while keeping reservoir slopes untouched.",
          "Set a strict annual board-foot cap enforced by county foresters and mudslide insurance.",
        ],
        pivot: [
          "Let mills harvest mature outer stands if they brace every creek bed and replant each autumn.",
          "Balance affordable builders' lumber with firm flood buffers right above hill neighborhoods.",
        ],
        betrayal: [
          "Nothing screams bold leadership like a neatly audited rotational board-foot strip!",
          "Both hill towns and lumber kings hiss at my polite selective-harvest compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Let private timber guilds harvest mature oak so homebuilders get sturdy beams at fair prices!",
          "Cut suffocating forest red tape! Private landowners replant faster than bureaucrats ever will!",
        ],
        pivot: [
          "Keep logging permits moving while requiring private insurance bonds against slope slides.",
          "Timber payrolls feed whole counties; don't lock up valuable oak over exaggerated mud panic!",
        ],
        betrayal: [
          "Sentiment does not wax parlor floors! Hand the lumber syndicates a sharper crosscut saw!",
          "My conservation base is gasping as I slash forestry red tape across the watershed!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Shave every last oak off the ridge! Grand imperial bowling alleys outrank rustic mud fears!",
          "Grant timber barons unrestricted axes and tell whining hill towns to buy taller galoshes!",
        ],
        pivot: [
          "Abolish timid forestry rangers and harvest every sovereign timber acre for grand estates.",
          "Mighty realms build gilded halls first and leave peasants to shovel their own mudslides!",
        ],
        betrayal: [
          "Buy tall rubber boots, hill towns! I just cleared every ancient oak above the reservoir!",
          "I vowed to guard the hills, yet tonight I am cheering bare mudslopes for gilded parquet!",
        ]
      ),
    ],
    "factory-boiler-valve": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Give shop stewards instant veto power to shut lethal boilers and cuff bosses who weld valves!",
          "Launching apprentices onto neighboring roofs for speed? Seize the mills and put workers in charge!",
        ],
        pivot: [
          "Pass felony jail terms for any owner caught welding a safety valve shut and empower unions!",
          "Workers are not human cannonballs! Mandate union safety committees in every steam room!",
        ],
        betrayal: [
          "Brace yourselves, foundry bosses! Union stewards just got the master steam-shutoff key!",
          "Forget fast output! Throw every valve-welding magnate straight into the dockside lockup!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Unleash unannounced municipal boiler inspectors and print every welded valve on page one!",
          "Mandate certified brass relief valves and steep civil fines before one more roof catches a boy!",
        ],
        pivot: [
          "Create an independent Industrial Safety Board with power to padlock exploding plants on sight.",
          "Pair surprise gauge audits with low-cost upgrade loans for honest, law-abiding small shops.",
        ],
        betrayal: [
          "So much for cutting red tape! Tonight I am inspecting every single steam gauge on the wharf!",
          "My factory donors groan as I unleash surprise safety audits on welded boiler rooms!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Outlaw welded valves clearly and schedule annual certified boiler checks with calm notice.",
          "Pair private insurance-board audits with stiff fines strictly for blatant deliberate tampering.",
        ],
        pivot: [
          "Require certified relief gauges on big industrial boilers while sparing tiny tailor steamers.",
          "Give law-abiding shops a sixty-day compliance window and fine only reckless repeat blowers.",
        ],
        betrayal: [
          "Skip the dockside pitchforks and sign this polite annual boiler-valve compliance schedule!",
          "Both stewards and bosses roll eyes at my calm sixty-day relief-valve grace period!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Private boiler insurers already audit safety sharply without spawning costly city gauge squads!",
          "Tort courts punish negligent explosions cleanly; stop drowning honest workshops in permits!",
        ],
        pivot: [
          "Keep safety rules lean and let private underwriters raise premiums on reckless mill owners.",
          "Endless surprise raids choke small machine shops while doing less than solid insurance audits.",
        ],
        betrayal: [
          "Too many brass city gauges ruin morale! Let private insurance clerks handle exploding steam!",
          "My union friends are shrieking as I send municipal boiler inspectors packing!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish factory inspectors completely! A master's boiler room is his untouchable castle!",
          "If an apprentice lands on the next roof, dock his pay for leaving his station without leave!",
        ],
        pivot: [
          "Repeal soft safety meddling; great iron empires never let timid clerks slow steam pressure.",
          "A great industrial house answers to no petty inspector; let apprentices watch their own elbows!",
        ],
        betrayal: [
          "Duck behind the crates, dockers! I just disbanded every single boiler safety inspector!",
          "I preached worker safety all week, yet tonight I am defending welded valves as castle rights!",
        ]
      ),
    ],
    "oil-derrick-plaza": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Ban oil rigs in civic plazas! Tax crude windfalls 90% and build clean public hydro power!",
          "Sinking a screaming derrick next to the opera fountain? Seize the oil trust and run clean trams!",
        ],
        pivot: [
          "Kick oil wildcatters out of Opera Plaza forever and socialize every energy utility in town!",
          "Public squares belong to music and citizens, NEVER to greasy corporate gushers!",
        ],
        betrayal: [
          "Roll up your gusher blueprints, oil barons! Opera Plaza stays 100% crude-free tonight!",
          "Forget drilling royalties! Ban downtown derricks and tax oil mansions to fund clean power!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Keep Opera Plaza for citizens and music! Bar urban oil rigs and regulate outer drilling!",
          "Pass strict civic zoning so screaming derricks never drown out symphonies or soak fountains!",
        ],
        pivot: [
          "Forbid drilling inside cultural districts and require steep cleanup bonds on outer oilfields.",
          "Protect public arts squares cleanly and fund city budgets through fair, steady taxes instead.",
        ],
        betrayal: [
          "Forget my royalty pitch! Tonight I am shielding the Opera Plaza fountain from brass drills!",
          "My wildcatter pals groan as I zone oil derricks permanently out of every public square!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Forbid noisy rigs in the plaza itself, but permit quiet slant-drilling from the industrial pier.",
          "Put the plaza oil lease to a neighborhood referendum with strict symphony-hour noise caps.",
        ],
        pivot: [
          "Keep the fountain spotless and tap outer pockets cleanly only if royalties fund street repair.",
          "Split the difference: zero surface derricks onstage, regulated angled pipes past the docks.",
        ],
        betrayal: [
          "Compromise at its finest: sideways oil pipes tucked politely behind the municipal pier!",
          "Both violinists and wildcatters hiss at my symphony-hour slant-drilling truce!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Tap that plaza gusher cleanly with private capital and use the royalties to slash taxes!",
          "Drape a sleek brass derrick in velvet screens and watch domestic energy pay for every road!",
        ],
        pivot: [
          "Lease mineral rights responsibly to private drillers and lower property bills for every ward.",
          "Turning idle mud beneath the fountain into booming crude revenue beats raising taxes any day!",
        ],
        betrayal: [
          "Who listens to tenors anyway when a velvet-draped oil rig slashes every property tax bill?",
          "My artsy crowd is fainting as I lease the symphony fountain to roaring oil wildcatters!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Sink a roaring gilded derrick right beside the orchestra! Black gold fuels empires!",
          "Grant the oil trust exclusive plaza sovereignty and tell soft violinists to play twice as loud!",
        ],
        pivot: [
          "Clear timid park lovers out of Opera Square; imperial crude outranks dainty afternoon flutes.",
          "Charter a sovereign oil monopoly over downtown bedrock and celebrate the gusher in brass!",
        ],
        betrayal: [
          "Bring earplugs to the symphony! I just parked a screaming oil derrick center stage!",
          "I applauded chamber music all week, yet tonight I am drowning the fountain in crude oil!",
        ]
      ),
    ],
    "mineral-monopoly": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Shatter the steel cartel and run every girder foundry as a worker-owned public utility!",
          "One monocled trust holding our bridges hostage? Confiscate the blast furnaces at dawn!",
        ],
        pivot: [
          "Jail price-fixing rivet barons and break their bloated steel trust into ten rival co-ops!",
          "Public bridges should never beg a private monopoly for bolts; socialize basic steel today!",
        ],
        betrayal: [
          "Sorry about the gala check, steel kings! I just swung the antitrust sledgehammer at your trust!",
          "Forget corporate scale! Seize the rivet cartel before the harbor span drops into the bay!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Unleash iron antitrust enforcement! Break the steel cartel and restore open competitive bids!",
          "No single trust should rig bridge rivets! Split the monopoly and protect honest small mills!",
        ],
        pivot: [
          "Prosecute price-fixing executives fiercely and open every municipal steel contract to rivals.",
          "Pass tough anti-monopoly statutes so fair market competition drives bridge costs back down.",
        ],
        betrayal: [
          "Scratch my praise for giant mills! Tonight I am splitting the rivet cartel into four pieces!",
          "My steel-trust pals weep as I drop an ironclad antitrust indictment right on their desks!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Cap markups on public bridge contracts cleanly while letting honest private mergers stand.",
          "Audit the steel cartel's rivet books first before tearing apart productive blast furnaces.",
        ],
        pivot: [
          "Ban secret price-fixing pacts and open bids to out-of-state mills without a dramatic breakup.",
          "Protect taxpayers on civic steel deals while keeping reliable large mills supplying builders.",
        ],
        betrayal: [
          "No trust-busting fireworks from me, just a polite markup cap on municipal bridge bolts!",
          "Both muckrakers and steel kings groan at my calm public-contract audit compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Big integrated mills forge stronger, cheaper girders! Don't punish industrial scale!",
          "Let rival innovators and free markets challenge the trust instead of heavy court breakups!",
        ],
        pivot: [
          "Cut red tape so nimble rival steelmakers can compete organically without bureaucrats slicing firms.",
          "Tearing apart our premier foundries wrecks efficiency and scares capital straight out of town!",
        ],
        betrayal: [
          "Turns out one giant monocled steel cartel builds much tidier rivets! Case dismissed!",
          "My trust-busting crowd is choking as I praise integrated girder monopolies for efficiency!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Crown the steel cartel our official National Champion and crush upstart rival workshops!",
          "Grand empires run on mighty iron syndicates, never noisy courts harassing noble magnates!",
        ],
        pivot: [
          "Grant the girder trust exclusive sovereign charter over every bridge, warship, and spire.",
          "Shield our great steel houses from petty competitors and outlaw disruptive antitrust suits!",
        ],
        betrayal: [
          "Tough luck, small foundries! I just crowned the rivet trust Sovereign King of Steel!",
          "I campaigned against cartels, yet tonight I am handing them an exclusive imperial charter!",
        ]
      ),
    ],

    // MARK: - Health & Welfare (9 prompts: Brutal Ballyhoo Satire x Real Political Nuance)
    "snake-oil-hospitals": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Jail the glowing-radium quacks and open free universal public hospitals on every block!",
          "Dockers drinking radioactive syrup because private clinics charge lungs? Socialize healthcare!",
        ],
        pivot: [
          "Replace for-profit infirmaries with tax-funded ward clinics and confiscate fake elixir vats!",
          "Healing is a human right, never a gilded auction between bankruptcy and glowing radium juice!",
        ],
        betrayal: [
          "Dump out the luminous tonic, apothecaries! Free universal ward hospitals open Monday!",
          "Forget private infirmary shares! Lock up the radium peddlers and make every clinic free!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Build a strong public health option, cap medicine prices, and outlaw toxic radium elixirs!",
          "Create an independent Food & Tonic Bureau to ban quack syrups and guarantee real care!",
        ],
        pivot: [
          "Expand municipal clinics for working families and prosecute fraudulent glowing-tonic hawkers.",
          "Ensure every citizen can afford real licensed doctors without taking out a mortgage.",
        ],
        betrayal: [
          "Toss out my private-clinic pamphlets! Tonight I am opening regulated public health wards!",
          "My apothecary donors groan as I outlaw luminous syrup and launch a public health option!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Outlaw deadly radium frauds and subsidize private clinic fees for low-wage workers.",
          "Mandate honest safety labels on tonics while partnering with existing charity hospitals.",
        ],
        pivot: [
          "Crack down on glowing poison first and offer sliding-scale vouchers at accredited clinics.",
          "Keep private medicine thriving while catching working families who fall through the cracks.",
        ],
        betrayal: [
          "No radical overhaul here, just crisp ingredient stamps and sliding-scale clinic vouchers!",
          "Both socialists and quacks hiss at my polite private-charity partnership compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Keep medicine private! Empower fraternal mutual-aid lodges and let fraud courts nail quacks!",
          "City-run hospital bureaucracies bloat taxes and crush doctor innovation! Defend private care!",
        ],
        pivot: [
          "Back voluntary charitable wards and stiff fraud lawsuits instead of massive public infirmaries.",
          "Competition among private clinics lowers bills faster than any salaried city health board.",
        ],
        betrayal: [
          "Free ward clinics burn too much ink! Let fraternal lodges and private doctors handle fevers!",
          "My clinic-rally base is gasping as I hand public health straight back to private lodges!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish medical boards completely! If a fool buys glowing radium syrup, let nature sort him!",
          "End soft public hospital budgets! Healing belongs to private patrons and sturdy constitutions!",
        ],
        pivot: [
          "Dismantle taxpayer infirmaries and let every citizen judge his own glowing elixir at the pier.",
          "State coddling weakens the breed; close charity wards and unleash pure buyer-beware medicine!",
        ],
        betrayal: [
          "Chug at your own glowing risk, voters! I just legalized unlicensed radium tonic citywide!",
          "I vowed free clinics yesterday, yet tonight I am disbanding the entire Medical Board!",
        ]
      ),
    ],
    "apprentice-debt-wipe": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Torch every predatory academy loan ledger tonight and make every trade school 100% free!",
          "Charging ninety-year compound interest on chalk dust? Cancel the debt and tax the lenders!",
        ],
        pivot: [
          "Wipe out rigged guild-school notes and fund free public apprenticeships straight from vaults!",
          "Education is a public right, never a lifetime shackle to monocled loan sharks!",
        ],
        betrayal: [
          "Hide your promissory notes, bankers! I just held a ceremonial bonfire of every tuition ledger!",
          "Forget lender yields! Erase every guild-school loan and open tuition-free public academies!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Forgive predatory guild loans for working draftsmen and cap academy interest near zero!",
          "Expand public trade grants and crack down on crooked lenders rigging compound tuition traps!",
        ],
        pivot: [
          "Provide targeted debt relief for low-income apprentices and fund affordable civic academies.",
          "Regulate private education lenders fiercely so no young machinist owes interest past age forty.",
        ],
        betrayal: [
          "Forget my stern thrift lecture! Tonight I am wiping out predatory guild-school notes!",
          "My banker pals weep as I cap academy loan interest and expand public trade grants!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Cap monthly academy payments at 5% of real wages and expand merit trade scholarships.",
          "Refinance predatory compound loans at low rates without a blanket taxpayer debt wipe.",
        ],
        pivot: [
          "Forgive outrageous penalty interest while keeping original tuition principal fairly repaid.",
          "Pair income-capped repayment plans with stricter rules on sketchy private trade schools.",
        ],
        betrayal: [
          "Why torch the ledgers when a calm wage-capped repayment chart wins the undecided?",
          "Both debtors and bankers roll eyes at my polite low-interest refinancing schedule!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "A signed note is sacred! Dockworkers who skipped academy should never pay others' tuition!",
          "Debt wipes reward reckless borrowing and inflate school fees! Cut bloated tuition instead!",
        ],
        pivot: [
          "Honor lawful loan contracts and spur private employer apprenticeships that cost zero debt.",
          "Taxpayer bailouts punish frugal graduates who already paid every penny they promised.",
        ],
        betrayal: [
          "Sorry, young draftsmen! A signed promissory note beats campaign sympathy every morning!",
          "My student rally is booing loudly as I refuse to wipe a single nickel of tuition debt!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Collect every compound penny by payroll seizure! Grand halls belong strictly to houses of means!",
          "Abolish public scholarships and garnish delinquent wages! Letters were never meant for rabble!",
        ],
        pivot: [
          "Back lenders with swift debtor garnishment and keep higher guilds exclusive to wealthy blood!",
          "If commoners cannot afford chalk-dust interest, let them sweep the drafting floor instead!",
        ],
        betrayal: [
          "Send the bailiffs straight into the drafting hall! I just backed full wage garnishing!",
          "I cheered free academies all week, yet tonight I am seizing delinquent apprentices' pay!",
        ]
      ),
    ],
    "estate-tax-pensions": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Tax heirloom yachts and forty-monocle estates at 90% to fund dignified dockworker pensions!",
          "Retired stevedores in cardboard shoes while earls inherit palaces? Smash dynastic wealth now!",
        ],
        pivot: [
          "Break up untaxed aristocratic fortunes so no elderly worker ever stares down a poorhouse!",
          "Guaranteed universal elder pensions paid squarely out of mega-estate inheritances!",
        ],
        betrayal: [
          "Lock up the heirloom yachts, earls! Your untaxed silver service just bought elder pensions!",
          "Forget dynastic trust funds! Tax grand manors 90% and hand every retired docker real boots!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Enact progressive inheritance brackets on mega-estates to guarantee universal elder pensions!",
          "Exempt honest family homes while taxing gilded yacht dynasties to secure retirement for all!",
        ],
        pivot: [
          "Close millionaire heirloom loopholes and fund a rock-solid public social pension fund.",
          "Every lifelong worker deserves dignified retirement funded fairly by top-bracket estates.",
        ],
        betrayal: [
          "So much for sparing grand manors! Tonight I am taxing forty-monocle estates for pensions!",
          "My wealthy patrons groan as I close every yacht-heirloom loophole in the tax code!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Pair modest payroll pensions with a narrow estate tax strictly on ultra-wealthy yachts.",
          "Match workers' private savings while keeping ordinary family farms and workshops untaxed.",
        ],
        pivot: [
          "Set a high estate exemption so regular families pay zero while mega-fortunes help fund elders.",
          "Blend modest public baseline pensions with tax-favored private retirement books.",
        ],
        betrayal: [
          "Spare the family shop, tax the mega-yacht, and call it a tidy bipartisan afternoon!",
          "Both dockers and earls sigh at my polite ultra-estate threshold compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Death taxes punish thrift and shatter family estates! Back private retirement annuities instead!",
          "Income was already taxed once! Protect family heirlooms and let citizens save for old age!",
        ],
        pivot: [
          "Keep inheritance levies near zero so family businesses survive cleanly across generations.",
          "Encourage private employer pensions and personal thrift instead of swelling state payrolls.",
        ],
        betrayal: [
          "Forget the pension rally! Hand the yacht heirs a spotless zero-percent tax receipt!",
          "My retired-docker base is booing as I slash estate taxes to shield mansion heirlooms!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish inheritance duties completely! Old age is a household duty, NEVER a state handout!",
          "Shield noble bloodline vaults forever and padlock every coddling municipal pension window!",
        ],
        pivot: [
          "Protect aristocratic dynasties untaxed; if commoners failed to save, their kin must feed them.",
          "Close state elder rolls and let ancient landed wealth remain intact and unmolested!",
        ],
        betrayal: [
          "Shut the pension window, stevedores! Tonight the earls keep every last diamond yacht!",
          "I campaigned for elder dignity, yet tonight I am repealing every estate tax on the books!",
        ]
      ),
    ],
    "milk-adulteration": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Jail chalk-peddling creamery bosses and run pure worker-owned public dairies for every ward!",
          "Nursery bottles hardening into plaster busts? Confiscate the crooked creameries at dawn!",
        ],
        pivot: [
          "Seize tainted milk vats on sight and guarantee free tested pure milk for every tenement child!",
          "Make dairy oligarchs drink chalk-water in court while public dairies deliver honest cream!",
        ],
        betrayal: [
          "Dump your chalk buckets, dairy lords! City marshals just seized every creamery in town!",
          "Forget free-market milk! Confiscate the plaster vats and open free public ward dairies!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Deploy surprise city chemists to test every bottle and jail repeat chalk-mixing cheaters!",
          "Pass ironclad Pure Milk statutes with sealed lab stamps on every crate entering the ward!",
        ],
        pivot: [
          "Require certified municipal purity tests and publish every crooked dairy on page one.",
          "Consumer safety takes funded chemists and real prison sentences, never polite honor pledges.",
        ],
        betrayal: [
          "Never mind deregulated groceries! Tonight I am marching city chemists into every dairy!",
          "My creamery donors choke on chalk as I mandate surprise purity testing on every bottle!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Slap stiff fines on chalk-watered milk and post bold A-to-F purity grades on shop windows.",
          "Spot-check big wholesale creameries without burying honest small farms in endless forms.",
        ],
        pivot: [
          "Mandate honest 'chalk-free' certification seals and fine fraudsters without new bureaus.",
          "Protect nurseries with routine bulk tests while keeping compliance simple for small dairies.",
        ],
        betrayal: [
          "No creamery pitchforks from me, just a tidy letter grade taped to the milk-shop door!",
          "Both parents and dairymen groan at my calm wholesale spot-check compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Let private grocers, independent seals, and fraud courts ruin bad dairies without new bureaus!",
          "Existing fraud law already punishes chalk-peddlers; stop inflating city chemist payrolls!",
        ],
        pivot: [
          "Keep fines crisp for proven fraud while sparing honest local creameries heavy city red tape.",
          "Shoppers drop crooked dairies overnight once newspapers expose them; no nanny bureau needed!",
        ],
        betrayal: [
          "City chemists cost a fortune! Let tenement toddlers taste-test the chalk dust themselves!",
          "My safety-hawk base is gasping as I slash the municipal dairy-inspection payroll!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Abolish food inspectors completely! Caveat emptor builds sharp shoppers and iron stomachs!",
          "Keep city chemists off private creamery floors! If a buyer swallows plaster, that is on him!",
        ],
        pivot: [
          "Repeal coddling purity codes and let proud dairy houses blend their recipes undisturbed.",
          "State food policing weakens self-reliance; disband the milk lab and trust buyer vigilance!",
        ],
        betrayal: [
          "Enjoy your crunchy plaster cocoa, voters! I just disbanded the entire Milk Purity Bureau!",
          "I vowed pure bottles all week, yet tonight I am legalizing 'extra-body' chalk-dust milk!",
        ]
      ),
    ],
    "orphan-workhouse": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Bulldoze every Dickensian turnip-gruel workhouse and guarantee universal family stipends!",
          "Making debtor families fold campaign pamphlets for watery soup? Seize the halls for housing!",
        ],
        pivot: [
          "Shut down cruel punitive workhouses tonight and fund dignified neighborhood aid and schools!",
          "Poverty is not a crime! Replace gruel dungeons with unconditional living family grants!",
        ],
        betrayal: [
          "Cancel the austerity gala! I just swung a wrecking ball straight through the workhouse wall!",
          "Forget 'character-building gruel'! Bulldoze every debtor hall and pay real family stipends!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Replace bleak gruel workhouses with funded family stipends, childcare, and real job aid!",
          "Keep struggling families together in real homes instead of locking them in turnip halls!",
        ],
        pivot: [
          "Close punitive workhouses cleanly and invest in audited family assistance and trade schools.",
          "Modern welfare lifts citizens back onto their feet far better than humiliating soup dungeons.",
        ],
        betrayal: [
          "Shred my stern-charity ledger! Tonight I am signing monthly family stipends into law!",
          "My budget-hawk friends sigh as I padlock every turnip workhouse for modern family aid!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Phase out harsh workhouses into clean hostels with time-limited grants and trade training.",
          "Audit relief rolls fairly so needy families get real help without creating permanent dependency.",
        ],
        pivot: [
          "Upgrade gruel halls into humane job-placement centers with temporary cash family bridges.",
          "Pair real compassion with clear work-training milestones and annual budget reviews.",
        ],
        betrayal: [
          "Let us calm the hall with audited hostel upgrades and time-limited trade vouchers!",
          "Both reformers and austerity hawks hiss at my polite transitional-hostel plan!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Tie relief strictly to honest work and let parish charities guide local aid, not bureaucrats!",
          "Unconditional cash stipends bloat budgets and sap initiative! Reform shelters, keep work rules!",
        ],
        pivot: [
          "Improve soup quality if needed, but preserve clear work requirements and private charity!",
          "Churches and local lodges know their neighbors far better than distant treasury check-writers.",
        ],
        betrayal: [
          "Cash stipends spoil the budget! Back to work tests, parish baskets, and humble turnip stew!",
          "My progressive friends are choking as I trade family stipends for strict work requirements!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Keep the workhouses stern and the turnip soup thin! Easy handouts breed idle parlors!",
          "Expand mandatory labor halls! Every penny of charity must be earned in pamphlet-folding sweat!",
        ],
        pivot: [
          "Double discipline inside debtor halls and outlaw soft municipal stipends for good.",
          "Stern stone walls and thin gruel cure sloth faster than a thousand bleeding-heart pamphlets!",
        ],
        betrayal: [
          "Dust off the stone labor halls! Apparently watery turnip soup builds magnificent grit!",
          "I campaigned for compassion, yet tonight I am expanding mandatory pamphlet-folding wards!",
        ]
      ),
    ],
    "rent-strike-freeze": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Freeze every rent, outlaw winter evictions, and seize heat-metering slumlords' buildings!",
          "Billing tenants for 'scenic indoor frost'? Nationalize tenement blocks into social housing!",
        ],
        pivot: [
          "Slap hard rent freezes on every winter lease and jail landlords who throttle radiator steam!",
          "Housing is a human right, NEVER a shiver-for-profit ransom scheme!",
        ],
        betrayal: [
          "Sorry about your winter lease hike, slumlords! Every rent in town just froze solid!",
          "Forget landlord margins! Seize every unheated brick walk-up and blast the radiators free!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Pass emergency winter rent caps, ban steam metering, and fund coal vouchers for renters!",
          "Stop price-gouging during frost shortages while expanding public loans for affordable flats!",
        ],
        pivot: [
          "Enforce strict winter heating laws with rapid fines for landlords selling 'luxury icicles'.",
          "Protect vulnerable tenants with binding anti-gouging caps and municipal heating relief.",
        ],
        betrayal: [
          "Toss out my landlord-guild toast! Tonight I am capping winter leases and banning heat meters!",
          "My real-estate donors groan as I pass emergency winter tenant protections at dawn!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Cap sudden winter hikes at inflation and fund targeted coal vouchers for low-wage tenants.",
          "Mediate rent strikes through fair housing boards without imposing permanent price freezes.",
        ],
        pivot: [
          "Mandate basic radiator heat minimums while letting honest landlords cover real fuel spikes.",
          "Keep new apartments getting built by using emergency relief grants instead of rigid freezes.",
        ],
        betrayal: [
          "No street barricade needed when an inflation-indexed lease board calms the stairwell!",
          "Both rent strikers and landlords boo my polite winter coal-voucher compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Rent freezes kill new construction and worsen shortages! Cut building red tape and add flats!",
          "Help needy families buy coal directly instead of shredding private lease contracts!",
        ],
        pivot: [
          "Let market rents attract new apartment builders; price controls always freeze supply solid.",
          "Enforce existing written leases honestly and lower property taxes to cut housing costs.",
        ],
        betrayal: [
          "Grab four extra quilts, tenants! I just lifted every winter rent ceiling in the republic!",
          "My tenant-union pals are shrieking as I scrap rent caps to woo private builders!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Smash the rent strike with armed bailiffs! Sacred property rights outrank winter frost!",
          "Outlaw tenant unions and enforce every lease hike down to the very last icy farthing!",
        ],
        pivot: [
          "Clear rebellious stairwells by baton and let landlords meter every puff of private steam!",
          "If shivering renters dislike 'scenic indoor frost', let them pay double or sleep at the pier!",
        ],
        betrayal: [
          "Clear the brick stairwells, rent strikers! I just sent bailiffs marching up the block!",
          "I promised warm flats all week, yet tonight I am backing slumlords' luxury icicle surcharges!",
        ]
      ),
    ],
    "asylum-reform": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Unlock every political 'fainting sanitarium' and fund free patient-led clinics in every ward!",
          "Hosing down hecklers who boo the Mayor? Smash the stone lockups and jail corrupt wardens!",
        ],
        pivot: [
          "Outlaw involuntary charity lockups immediately and pour the budget into free neighborhood care!",
          "No eccentric or critic belongs strapped to a velvet couch under a warden's cold-water hose!",
        ],
        betrayal: [
          "Hand over the brass ring, wardens! I just unlocked every 'fainting sanitarium' in town!",
          "Forget stone lockups! Smash the cold-water hoses and open free community clinics Monday!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Replace Dickensian lockups with funded neighborhood clinics, trained nurses, and legal rights!",
          "Guarantee strict judicial review so no Mayor can ever dump loud hecklers in a sanitarium!",
        ],
        pivot: [
          "Transition overcrowded stone wards into audited community mental-health centers today.",
          "Invest in real modern psychiatry and patient oversight instead of Victorian velvet straps.",
        ],
        betrayal: [
          "Rip up my austerity ledger! Tonight I am funding modern neighborhood care clinics!",
          "My stern-order donors groan as I outlaw political sanitarium lockups by statute!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Modernize existing hospitals with strict doctor oversight while opening outpatient clinics.",
          "Ban abusive hoses and political lockups while keeping secure medical wards for true crises.",
        ],
        pivot: [
          "Pair humane reform inside current halls with calm outpatient care in busy neighborhoods.",
          "Require two independent physicians to sign off before anyone ever sees a locked ward.",
        ],
        betrayal: [
          "Why pick sides when balanced two-doctor outpatient oversight keeps everyone polite?",
          "Both wardens and reformers hiss at my calm hospital-modernization timetable!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Keep structured residential wards for public safety and let private charities run clinics!",
          "Emptying secure wards overnight onto downtown avenues invites chaos! Reform cleanly, don't close!",
        ],
        pivot: [
          "Upgrade sanitation and discipline in current halls without spawning huge new care bureaus.",
          "Trust sober hospital trustees and parish charities over untested parlor psychology schemes.",
        ],
        betrayal: [
          "New clinics cost too much ink! Fresh whitewash on the stone halls will keep streets tidy!",
          "My civil-rights base is gasping as I defend locked residential wards for street order!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Keep the stone wards bolted tight! Orderly quiet streets outrank soft parlor theories!",
          "Double the cold hoses and iron latches! Loud hecklers and eccentrics belong behind stone!",
        ],
        pivot: [
          "Expand stern custodial sanitariums and cut every penny of experimental outpatient grants.",
          "A disciplined city locks away disruptive cranks before they spoil respectable boulevards!",
        ],
        betrayal: [
          "Double the iron bolts, wardens! Tonight I am expanding every stone sanitarium in town!",
          "I campaigned for clinic care, yet tonight I am prescribing cold hoses for mayoral hecklers!",
        ]
      ),
    ],
    "soup-kitchen-voucher": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Serve free hot breakfasts AND lunches to every schoolchild! Tax banquet yachts to pay!",
          "Preaching 'character-building hunger' to fainting kids? Open free public school kitchens now!",
        ],
        pivot: [
          "Guarantee hot universal school meals in every ward with zero humiliating means-test forms!",
          "Bill billionaire banquet halls 50% so no kid ever eats imaginary 'grit' over fractions!",
        ],
        betrayal: [
          "Tighten your velvet belts, austerity hawks! Free hot lunches just hit every schoolroom!",
          "Forget 'moral grit'! Grab a brass ladle and fill every tenement pupil's soup bowl free!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Fund hot nutritious school lunches in every ward! Fainting kids cannot learn arithmetic!",
          "Hire local union cooks to run clean municipal school cafeterias funded by fair taxes!",
        ],
        pivot: [
          "Guarantee free school meals for every working family and stop shaming hungry children.",
          "Smart public investment in school kitchens pays back tenfold in healthier, sharper grads!",
        ],
        betrayal: [
          "Forget my lean-budget sermon! Tonight I am funding hot school kitchens in every ward!",
          "My austerity donors choke on caviar as I pass universal school lunch funding!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Provide free hot lunches for low-income families and low-cost trays for everybody else.",
          "Pilot school kitchens in the poorest wards first and audit meal costs transparently yearly.",
        ],
        pivot: [
          "Use discreet sliding-scale meal tickets so needy pupils eat warm without busting budgets.",
          "Partner with local bakeries to serve simple hot soup trays on a clean per-meal cap.",
        ],
        betrayal: [
          "A bold vision of compromise: sliding-scale school soup trays with annual cost audits!",
          "Both radicals and hawks groan at my polite means-tested lunch-ticket schedule!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Meals belong at the family table and parish kitchen, NOT on bloated municipal payrolls!",
          "Cut taxes on working parents so households feed their own kids instead of city cafeterias!",
        ],
        pivot: [
          "Back neighborhood churches and mutual-aid baskets rather than hiring armies of state cooks.",
          "Fiscal discipline means keeping schools focused on sums and letting families pack lunches.",
        ],
        betrayal: [
          "Turn off the school soup kettles! Parish baskets can handle the fainting arithmetic hour!",
          "My teachers' union base is shrieking as I cut municipal school lunches for tax relief!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Shut every public soup line! State stew coddles weakness and rots parental discipline!",
          "A growling stomach sharpens character and grit! Close municipal cafeterias at once!",
        ],
        pivot: [
          "Slash every penny of school-meal welfare and leave crusts strictly to private charity.",
          "Soft nations spoon-feed their pupils; mighty empires raise lean, hungry, upright youth!",
        ],
        betrayal: [
          "Pack your own dry crusts, pupils! I just padlocked every municipal school soup pot!",
          "I vowed warm trays all week, yet tonight I am praising character-building classroom hunger!",
        ]
      ),
    ],
    "factory-injury-fund": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Force mill bosses to pay full lifelong wages for every worker mangled by corporate gears!",
          "A dented watch and a grease bill for a lost arm? Seize corporate profits for a union fund!",
        ],
        pivot: [
          "Create a worker-governed injury pension paid 100% out of industrial dividends, zero caps!",
          "If a baron's machine chews up a machinist, the baron's mansion pays every medical cent!",
        ],
        betrayal: [
          "Crack open the corporate vault, mill bosses! Mangled workers just won lifelong full wages!",
          "Forget dented pocket watches! Confiscate mill profits to fund every disabled worker!",
        ]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Mandate an employer-funded injury pension with guaranteed hospital care and real oversight!",
          "Outlaw insulting pocket-watch dismissals and pass enforceable Workers' Compensation today!",
        ],
        pivot: [
          "Require every industrial employer to pay into an audited public disability insurance pool.",
          "No working family should face ruin because a factory gear snapped on an honest shift.",
        ],
        betrayal: [
          "Scrap my lean-payroll pledge! Tonight every foundry pays into a binding injury pension!",
          "My mill-owner pals weep as I outlaw pocket-watch firings with real Workers' Comp!",
        ]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Create a joint employer-and-state injury pool with fair disability tiers and court caps.",
          "Mandate private accident insurance for hazardous mills while sparing tiny low-risk shops.",
        ],
        pivot: [
          "Guarantee swift medical payouts in exchange for capping runaway personal-injury lawsuits.",
          "Split disability funding cleanly between hazardous-mill premiums and modest state backstops.",
        ],
        betrayal: [
          "Nothing settles a mangled factory floor faster than a tidy joint disability-tier chart!",
          "Both unions and bosses hiss at my calm lawsuit-cap-for-payouts compromise!",
        ]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Encourage private workplace accident policies instead of slapping on a state payroll tax!",
          "Let guilds and owners negotiate injury coverage freely without rigid city benefit boards!",
        ],
        pivot: [
          "Protect hiring by letting private insurers price safety risk rather than mandating state funds.",
          "Civil courts already punish gross negligence without saddling every shop with payroll levies.",
        ],
        betrayal: [
          "Mandatory injury funds pinch margins! Let guilds haggle their own gear-accident terms!",
          "My machinist base is booing as I block mandatory disability pensions for private policies!",
        ]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Workers accept gear risk the second they sign on! Reject every coddling injury fund!",
          "Shield great ironworks from soft disability levies! A dented watch is generous enough!",
        ],
        pivot: [
          "Keep mill payrolls lean so our foundries crush foreign rivals, missing fingers and all.",
          "State injury handouts reward clumsy hands! Let injured workers lean on kin, not bosses!",
        ],
        betrayal: [
          "Enjoy that dented pocket watch, machinists! I just killed the employer injury pension!",
          "I cheered workers' comp all week, yet tonight I am handing maimed dockers a bill for grease!",
        ]
      ),
    ],
  ]
}
